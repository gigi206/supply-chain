#!/usr/bin/env bash
# Jalon B37 (30/11/2026) : contrôles en lecture seule, après b35-publier.sh avec provenance (banc ou réel), de ce que
# b35-publier.sh ne contrôle pas lui-même. Prédictions : resultats/b37-predictions.md.
#   C1 : chaque sujet de la provenance SIGNÉE (celle du cache, attestations/) contre le narinfo publié : NarHash du narinfo
#        (nix32) converti en hex et en SRI, égal au nixNarSha256 (sujets-dossiers) ou à l'annotation nixNarHash ; pour les
#        sujets-fichiers, sha256 du fichier dans le store source. b16-attester.py ne vérifie que le sujet passé en argument.
#   C2 : longueur réelle des lignes d'audit nix-transit/sign/attestation (requête et réponse), limite de Loki 983 040.
#   C3 : (réel seulement) Loki voit sign/attestation du jeton token-nix-<NOM>-attestation.
#   C4 : store vide, cache seul comme substitut : nix build --dry-run des 5 attributs, aucune dérivation à construire.
#   C5 : chemins entrés dans le store source après la fin du passage de B36 (22:32:52Z).
# Paramètres : NOM, DEST (cache), AUDIT (fichier d'audit, une entrée JSON par ligne), RSRC, CLES (clés de confiance),
# BANC (si non vide : C3 sauté). Sortie sur la sortie standard. Usage : depuis la racine du dépôt, arbre propre.
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
DEPOT=$(git -C "$ICI" rev-parse --show-toplevel)
REL=${ICI#"$DEPOT"/}
REV=$(git -C "$DEPOT" rev-parse HEAD)
F="git+file://$DEPOT?dir=$REL/b34&rev=$REV"
NOM=${NOM:?}; DEST=${DEST:?}; AUDIT=${AUDIT:?}; RSRC=${RSRC:?}; CLES=${CLES:?}; BANC=${BANC:-}
ATTRS=(liaisonRolldownFinale liaisonLightningcssFinale webuiFinale traefikFinal imageFinale)
FIN_B36=$(date -u -d 2026-11-30T22:32:52Z +%s)
T=$(mktemp -d "$HOME/.cache/supply-chain-poc/nix-$NOM-controles.XXXXXX")
ko() { echo "KO   $*"; }
echo "début : $(date -u +%FT%TZ) ; b37-controles.sh $(sha256sum < "${BASH_SOURCE[0]}" | cut -c1-16)… ; commit $REV${BANC:+ ; BANC}"

echo "## C1 : sujets de la provenance signée contre les narinfo publiés"
E=$(ls "$DEST"/attestations/95qpcgni6lbx3431792rwp93j2ps9c1h.provenance.dsse.json 2>/dev/null)
[ -n "$E" ] || { ko "enveloppe de l'image absente de $DEST/attestations"; }
if [ -n "$E" ]; then
  echo "     enveloppe : ${E#"$DEST"/} ($(wc -c < "$E") octets) ; énoncé sha256 $(jq -r .payload "$E" | base64 -d | sha256sum | cut -c1-16)…"
  jq -r .payload "$E" | base64 -d | jq -c '.subject[]' > "$T/sujets.jsonl"
  echo "     sujets : $(wc -l < "$T/sujets.jsonl")"
  while read -r s; do
    p=$(jq -r .annotations.nixStorePath <<<"$s"); a=$(jq -r .annotations.nixAttribute <<<"$s"); sri=$(jq -r .annotations.nixNarHash <<<"$s")
    nh=$(sed -n 's/^NarHash: //p' "$DEST/${p:11:32}.narinfo" 2>/dev/null)
    [ -n "$nh" ] || { ko "$a : narinfo ${p:11:32} absent du cache"; continue; }
    hex=$(nix hash convert --hash-algo sha256 --to base16 "$nh"); sri_n=$(nix hash convert --hash-algo sha256 --to sri "$nh")
    if [ "$(jq -r '.digest.nixNarSha256 // empty' <<<"$s")" != "" ]; then
      d=$(jq -r .digest.nixNarSha256 <<<"$s")
      [ "$d" = "$hex" ] && [ "$sri" = "$sri_n" ] && echo "OK   $a (dossier) : nixNarSha256 ${d:0:16}… = NarHash du narinfo ; annotation SRI égale" \
        || ko "$a : nixNarSha256 $d, narinfo $hex, annotation $sri / $sri_n"
    else
      d=$(jq -r .digest.sha256 <<<"$s"); n=$(jq -r .name <<<"$s"); f=$RSRC/nix/store/$n
      h=$(sha256sum < "$f" | cut -c1-64)
      [ "$sri" = "$sri_n" ] && [ "$d" = "$h" ] && echo "OK   $a (fichier ${n#*/}) : sha256 ${d:0:16}… = fichier du store source ; annotation nixNarHash = NarHash du narinfo" \
        || ko "$a : sha256 énoncé $d, fichier $h ; annotation $sri, narinfo $sri_n"
    fi
  done < "$T/sujets.jsonl"
fi

echo "## C2 : longueur des lignes d'audit nix-transit/sign/attestation"
n=0
while IFS= read -r l; do
  t=$(jq -r 'select(.request.path=="nix-transit/sign/attestation") | "\(.type) \(.auth.display_name // "-") \(.response.data.signature // "" | length > 0)"' <<<"$l" 2>/dev/null)
  [ -n "$t" ] || continue; n=$((n+1)); o=$(printf '%s\n' "$l" | wc -c)
  [ "$o" -lt 983040 ] && echo "OK   $t : $o octets, sous 983 040" || ko "$t : $o octets, au-delà de 983 040"
done < <(grep -F '"nix-transit/sign/attestation"' "$AUDIT")
[ "$n" -gt 0 ] || ko "aucune ligne sign/attestation dans l'audit"

if [ -z "$BANC" ]; then
  echo "## C3 : Loki, sign/attestation (lecture seule, compte auditeur)"
  O8=$HOME/.cache/supply-chain-poc/08; CA=$O8/pki/ca-poc.crt; GRAF=https://192.168.161.13:3001
  q='sum by (auth_display_name) (count_over_time({source="pods", espace="openbao"} | json | type="response" | request_path="nix-transit/sign/attestation" | error="" [2h]))'
  body=$(jq -nc --arg q "$q" --arg t "$(date -u +%s)000" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  v=$(printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -sS -K - --cacert "$CA" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" \
    | jq -r '[.results.A.frames[]? | select((.data.values | length) > 1) | "\(.schema.fields[1].labels.auth_display_name // "-") \(.data.values[1][0])"] | if length == 0 then "aucune série" else sort | join(",") end')
  echo "     sign/attestation réussies (2 h), par identité : $v"
  grep -q "token-nix-$NOM-attestation" <<<"$v" && echo "OK   Loki voit token-nix-$NOM-attestation" || ko "Loki ne voit pas token-nix-$NOM-attestation"
fi

echo "## C4 : store vide, cache seul : nix build --dry-run des 5 attributs"
echo "     $(date -u +%FT%TZ)"
mkdir -p "$T/xdg"; REFS=(); for a in "${ATTRS[@]}"; do REFS+=("$F#$a"); done
XDG_CACHE_HOME=$T/xdg nix build --dry-run --store "local?root=$T/racine" --option substituters "file://$DEST" \
  --option trusted-public-keys "$CLES" --option require-sigs true "${REFS[@]}" > "$T/c4.out" 2>&1; c=$?
grep -E 'will be (built|fetched)|^error' "$T/c4.out" | sed 's/^/     /'
[ "$c" = 0 ] && ! grep -q 'will be built' "$T/c4.out" && echo "OK   code 0, aucune dérivation à construire" || ko "code $c ou dérivations à construire"
echo "     $(date -u +%FT%TZ)"

echo "## C5 : chemins entrés dans le store source après la fin de B36 (22:32:52Z)"
nix path-info --store "local?root=$RSRC" --all --json --json-format 1 2>/dev/null \
  | jq -r --argjson t "$FIN_B36" 'to_entries[] | select(.value.registrationTime > $t) | "     \(.value.registrationTime | todate) \(.key[44:]) \(.value.narHash)"'

chmod -R u+w -- "$T" 2>/dev/null; rm -rf --one-file-system -- "$T"
echo "fin : $(date -u +%FT%TZ)"
