#!/usr/bin/env bash
# Passage à Go 1.26.12, étape I4 : bundles signés (sortie de signer-taches.sh) poussés dans Zot sous l'étiquette NEUVE go1.26.12.
# SUR ACCORD NOMMÉ (ACCORD='<réponse>'). Lit, sans l'afficher, le mot de passe de poc-ecriture ; ne lit pas la clé des tâches. Zot seul
# (sc-stockage). publier-essai est contrôlée mais PAS poussée : politique.sh la publie au rejeu, comme en 07c. Tout est contrôlé avant la première poussée ; les étiquettes présentes doivent garder leur digest.
# Répétition (REPETITION=1) : Z_REP sur 127.0.0.1, MDP_REP, PUB_REP ; TLS et image de build non exercés.
# Usage (racine du dépôt) : ACCORD='…' bash <ce fichier> <dossier signé> <journal>
set -uo pipefail
export LC_ALL=C
E=${1:?dossier signé} J=${2:?journal}; : "${ACCORD:?accord du propriétaire requis (écriture dans Zot)}"
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain V=go1.26.12
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
test -s "$E/refs.tsv" || { echo "refs.tsv absent : $E"; exit 1; }
O=$HOME/.cache/supply-chain-poc/08 HOTE=192.168.161.13:5000 ins=(); MDP=$O/secrets/zot-poc-ecriture.password PUB=$O/pki/taches.pub
export SSL_CERT_FILE=$O/pki/ca-poc.crt
if [ "${REPETITION:-}" = 1 ]; then HOTE=${Z_REP:?} MDP=${MDP_REP:?} PUB=${PUB_REP:?} ins=(--insecure); case $HOTE in 127.0.0.1:*) ;; *) echo "répétition : 127.0.0.1 seulement"; exit 1 ;; esac; fi
W=$(mktemp -d -p "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12" pousser.XXXXXX); mkdir "$W/vide"; trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT
TKN=$(mise -C "$PR" which tkn) CR=$(mise -C "$PR" which crane)
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
anon() { DOCKER_CONFIG=$W/vide "$CR" "$@" "${ins[@]}" 2>/dev/null; }
etat() { local d t; while IFS=$'\t' read -r _ d _; do for t in $(anon ls "$HOTE/$d" | sort); do [ "$t" = $V ] || echo "$d:$t=$(anon digest "$HOTE/$d:$t")"; done; done < "$E/refs.tsv"; }
{
echo "# bundles Go 1.26.12 vers $HOTE, $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD)${REPETITION:+, RÉPÉTITION}"
echo "accord du propriétaire (verbatim) : « $ACCORD »"
attendu "objets à pousser" "$(cut -f1 "$E/refs.tsv" | paste -sd' ')" "construire-image publier-essai sample-app"
while IFS=$'\t' read -r o d r s; do
  attendu "$o : fichier signé intact" "$(sha256sum < "$E/$o.signee.yaml" | cut -c1-64)" "$s"
  g=task; [ $o != sample-app ] || g=pipeline
  attendu "$o : signature, clé publique" "$("$TKN" $g verify "$E/$o.signee.yaml" -K "$PUB" > /dev/null 2>&1 < /dev/null && echo acceptée || echo refusée)" acceptée
  attendu "$o : dépôt déjà présent dans Zot" "$([ -n "$(anon ls "$HOTE/$d")" ] && echo oui || echo non)" oui
  attendu "$o : étiquette $V absente avant" "$(anon ls "$HOTE/$d" | grep -cx "$V")" 0
done < "$E/refs.tsv"
if [ "${REPETITION:-}" = 1 ]; then echo "image de build dans Zot : non exercé en répétition"
else b=sha256:$(awk -F'\t' '$1 == "image_de_build" {print $2}' "$h/predits.tsv"); attendu "image de build dans Zot" "$(anon digest "$HOTE/plateforme/builder-go-voie-d@$b" || echo absente)" "$b"; fi
etat > "$W/avant"; echo "étiquettes présentes avant : $(wc -l < "$W/avant")"
if [ "$KO" = 0 ]; then
  (umask 077 && mkdir "$W/doc" && printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$HOTE" "$(printf '%s:%s' poc-ecriture "$(cat "$MDP")" | base64 -w0)" > "$W/doc/config.json")
  while IFS=$'\t' read -r o d r s; do
    [ $o != publier-essai ] || { echo "publier-essai : non poussée (I8)"; continue; }
    [ "$KO" = 0 ] || { echo "ARRÊT avant $o"; break; }
    DOCKER_CONFIG=$W/doc "$TKN" bundle push "$HOTE/$d:$V" -f "$E/$o.signee.yaml" > "$W/tkn" 2>&1 < /dev/null; c=$?
    [ $c = 0 ] || tail -1 "$W/tkn" | cut -c1-200
    attendu "$o : poussée" "$c" 0; attendu "$o : relu en anonyme = digest calculé à la signature" "$(anon digest "$HOTE/$d:$V" || echo absente)" "$r"
  done < "$E/refs.tsv"
  rm -r -f -- "${W:?}/doc"
  etat > "$W/apres"; attendu "étiquettes présentes avant : inchangées" "$(cmp -s "$W/avant" "$W/apres" && echo oui || echo non)" oui
else echo "RIEN POUSSÉ : écart avant la poussée"; fi
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"
grep -q ' contrôles, 0 écart(s), 20' <(tail -1 "$J")
