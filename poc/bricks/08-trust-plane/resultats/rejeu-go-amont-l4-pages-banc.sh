#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont » : banc hors ligne d'exporter_pages (19b-journalisation/journalisation.sh), correction de l'arrêt de
# go-amont-1-reprise à « 19b (L4) » (message gRPC interne de Loki au-delà de 4 Mo sur une page de 1 000 lignes, mesuré dans
# rejeu-go-amont-l4-mesure.log). Hôte seul : la fonction est extraite par texte ; lki est remplacée par un faux Loki qui sert des
# lignes synthétiques et rend HTTP 000 au-delà d'un seuil de lignes par page. Ni cluster, ni Loki, ni VM.
set -euo pipefail
export LC_ALL=C TZ=UTC
racine=$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)
J=$racine/poc/bricks/19b-journalisation/journalisation.sh
ok=0 ko=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; ok=$((ok + 1)); else echo "KO   $1 : $2 (attendu : $3)"; ko=$((ko + 1)); fi; }
echo "# rejeu-go-amont-l4-pages-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$racine" rev-parse --short=8 HEAD)"
egal "A1 journalisation.sh : syntaxe" "$(bash -n "$J" && echo OK)" OK
egal "A2 fonction exporter_pages définie une fois" "$(grep -c '^exporter_pages() {' "$J")" 1
# shellcheck disable=SC2016  # appel cherché tel quel, sans expansion
egal "A3 etape_secrets appelle exporter_pages" "$(awk '/^etape_secrets\(\) \{/{f=1} f&&/^}/{f=0} f' "$J" | grep -c 'exporter_pages "\$x" "\$debut" "\$fin" || exit 1')" 1
egal "A4 plus de limite fixe de 1 000 dans une requête" "$(grep -c 'limit=1000 ' "$J" || true)" 0
W=$(mktemp -d); trap 'rm -rf "${W:?}"' EXIT
f=$W/fonction.sh
awk '/^exporter_pages\(\) \{/{f=1} f{print} f&&/^}/{exit}' "$J" > "$f"
# shellcheck disable=SC1090  # fonction extraite à l'exécution
. "$f"
sleep() { :; }
SEUIL=0 DATA=$W/data
lki() { # faux Loki : start, limit lus dans les arguments ; lignes « horodatage message » de $DATA, horodatages de 19 chiffres
  local a s='' l=''
  for a in "$@"; do case $a in start=*) s=${a#start=} ;; limit=*) l=${a#limit=} ;; esac; done
  if [ "$l" -gt "$SEUIL" ]; then echo "curl: (56) simulé : page de $l lignes au-delà de $SEUIL" > "$W/lki.err"; printf 000; return; fi
  awk -v s="$s" '($1 "") >= (s "")' "$DATA" | head -n "$l" \
    | jq -R -s -c '{data: {result: [{stream: {source: "banc"}, values: [split("\n")[] | select(length > 0) | [(split(" ")[0]), (split(" ")[1:] | join(" "))]]}]}}' > "$W/lki.out"
  : > "$W/lki.err"; printf 200
}
donnees() { # nombre pas : lignes distinctes, horodatage = base + (i / pas) * 1000 (pas lignes par horodatage)
  awk -v n="$1" -v p="$2" 'BEGIN { for (i = 0; i < n; i++) printf "1796141%012d ligne-%d\n", int(i / p) * 1000, i }' > "$DATA"
}
cas() { # libellé nombre pas seuil code-attendu uniques-attendues limite-finale-attendue
  local x=$W/cas c u m
  rm -rf "${x:?}" && mkdir -p "$x"
  donnees "$2" "$3"; SEUIL=$4
  c=0; exporter_pages "$x" 1796141000000000000 1796142000000000000 > "$W/sortie" 2> "$W/erreur" || c=$?
  u=$(sort -u "$x/export" | wc -l)
  m=$(grep -oE 'limite ramenée à [0-9]+' "$W/sortie" | tail -1 | grep -oE '[0-9]+$' || echo 1000)
  egal "$1 : code" "$c" "$5"
  egal "$1 : lignes exportées, doublons retirés" "$u" "$6"
  egal "$1 : limite finale" "$m" "$7"
}
cas "B1 2 500 lignes, aucun refus" 2500 1 2000 0 2500 1000
cas "B2 2 500 lignes, refus au-delà de 300" 2500 1 300 0 2500 250
cas "B3 cas de la reprise, refus au-delà de 999" 2500 1 999 0 2500 500
cas "B4 1 500 lignes par groupes de 3 horodatages égaux, refus au-delà de 300" 1500 3 300 0 1500 250
cas "B5 refus permanent" 100 1 0 1 0 1
egal "B5 : KO écrit" "$(grep -c "^KO   page d'export : HTTP 000" "$W/erreur")" 1
egal "B5 : essais à la limite 1 avant le KO" "$(grep -c 'nouvel essai' "$W/sortie")" 2
cas "B6 600 lignes au même horodatage, refus au-delà de 300" 600 600 300 1 250 250
egal "B6 : KO écrit" "$(grep -c '^KO   plus de 250 lignes au même horodatage' "$W/erreur")" 1
echo "bilan : $ok OK, $ko KO"
[ "$ko" = 0 ]
