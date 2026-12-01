#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont » : mesure de l'arrêt de go-amont-1-reprise à « 19b (L4) » (page d'export à 16:04:43Z, HTTP 000,
# « bad decrypt »). Lecture seule vers Loki depuis l'hôte (certificat controle, comme etape_secrets) ; aucun ssh, aucune écriture.
# Corps des réponses sous $W/mesure-l4 (0700), jamais affichés, effacés en sortie ; seuls le code, la taille, la durée, le nombre
# de lignes et la longueur maximale d'une ligne sont écrits.
set -uo pipefail
export LC_ALL=C TZ=UTC
racine=$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)
J=$racine/poc/bricks/19b-journalisation/journalisation.sh
O=$HOME/.cache/supply-chain-poc/08; S=$O/secrets; P=$O/pki; W=$O/travail
HOTE=$(sed -n 's/^HOTE=//p' "$J")
x=$W/mesure-l4
trap 'rm -rf "${x:?}" "${W:?}/lki.out" "${W:?}/lki.err"' EXIT
rm -rf "${x:?}" && (umask 077 && mkdir -p "$x")
f=$x/lki.sh
awk '/^lki\(\) \{/{f=1} f{print} f&&/^}/{exit}' "$J" > "$f"
# shellcheck disable=SC1090  # fonction extraite à l'exécution
. "$f"
DEBUT=1796141083744337759                                   # page en échec (journal de la reprise)
FIN=$(date -u -d 2026-12-01T16:13:36Z +%s)000000000         # fin de la fenêtre d'export de la reprise
echo "# rejeu-go-amont-l4-mesure.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$racine" rev-parse --short=8 HEAD), Loki $HOTE"
echo "requête : {source=~\".+\"}, start $DEBUT, end $FIN, direction forward"
resume() { # page.json : lignes et longueur maximale d'une ligne (octets), sans le contenu
  jq -r '[.data.result[].values[][1] | utf8bytelength] | "\(length) ligne(s), ligne la plus longue : \(max // 0) octets, somme : \(add // 0) octets"' "$1"
}
echo "## curl de linuxbrew ($(curl -V | head -1 | cut -d' ' -f1-2,5))"
for l in 1000 100 10 1; do
  r=$(lki controle /loki/api/v1/query_range -G --data-urlencode 'query={source=~".+"}' --data-urlencode "start=$DEBUT" \
    --data-urlencode "end=$FIN" --data-urlencode "limit=$l" --data-urlencode direction=forward -w '%{http_code} %{size_download} %{time_total}')
  e=$(tail -1 "$W/lki.err" | cut -c1-160)
  if [ "${r%% *}" = 200 ]; then echo "limit=$l : HTTP $r s ; $(resume "$W/lki.out")"; else echo "limit=$l : HTTP $r s ($e)"; fi
done
echo "## /usr/bin/curl ($(/usr/bin/curl -V | head -1 | cut -d' ' -f1-2,5))"
for l in 1000 100; do
  r=$(/usr/bin/curl -sS --cacert "$P/ca-poc.crt" --cert "$P/controle.crt" --key "$S/controle.key" -o "$W/lki.out" \
    -w '%{http_code} %{size_download} %{time_total}' -G --data-urlencode 'query={source=~".+"}' --data-urlencode "start=$DEBUT" \
    --data-urlencode "end=$FIN" --data-urlencode "limit=$l" --data-urlencode direction=forward \
    "https://$HOTE:3100/loki/api/v1/query_range" 2>"$W/lki.err")
  e=$(tail -1 "$W/lki.err" | cut -c1-160)
  if [ "${r%% *}" = 200 ]; then echo "limit=$l : HTTP $r s ; $(resume "$W/lki.out")"; else echo "limit=$l : HTTP $r s ($e)"; fi
done
echo "## journal de Loki (unite=\"loki.service\"), lignes contenant ResourceExhausted, 16:13:00Z à 16:17:30Z et pendant cette mesure"
for fenetre in "2026-12-01T16:13:00Z 2026-12-01T16:17:30Z" "$(date -u -d '-10 min' +%Y-%m-%dT%H:%M:%SZ) $(date -u +%Y-%m-%dT%H:%M:%SZ)"; do
  # shellcheck disable=SC2086  # deux dates sans espace interne
  set -- $fenetre
  r=$(lki controle /loki/api/v1/query_range -G --data-urlencode 'query={unite="loki.service"} |= "ResourceExhausted"' \
    --data-urlencode "start=$(date -u -d "$1" +%s)000000000" --data-urlencode "end=$(date -u -d "$2" +%s)000000000" --data-urlencode limit=1000)
  if [ "$r" = 200 ]; then
    echo "$1 à $2 : $(jq '[.data.result[].values[]] | length' "$W/lki.out") ligne(s)"
    jq -r '[.data.result[].values[][1]] | first // empty' "$W/lki.out" | grep -oE 'ResourceExhausted.{0,140}' | head -1 \
      | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed 's/^/  première : /'
  else echo "$1 à $2 : HTTP $r ($(tail -1 "$W/lki.err" | cut -c1-160))"; fi
done
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
