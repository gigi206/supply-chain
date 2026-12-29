#!/usr/bin/env bash
# Passage à Go 1.26.12, étape I4 à sec : ce que « SIGNER=construire-image BUILDER=…@<neuf> construction.sh taches » signerait.
# Rendu recopié de construction.sh etape_taches (gabarit, Dockerfile de la 04, BUILDKIT), lu dans la principale par git show.
# Témoin : rendue avec 8c11e856, la tâche doit égaler la tâche signée en service. Clé JETABLE : la clé des tâches n'est pas lue.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=${1:?journal}; h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain REF=claude/focused-fermi-ul5y20
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
W=$(mktemp -d -p "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12"); trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT
TKN=$(mise -C "$PR" which tkn) CO=$(mise -C "$PR" which cosign)
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
lire() { git show "$REF:$1"; }
B=poc/bricks/08-trust-plane
lire $B/politique/taches/construire-image.yaml > "$W/gabarit"; lire $B/politique/taches/construire-image.signee.yaml > "$W/service.yaml"
lire poc/bricks/04-hermetic-repro/Dockerfile > "$W/Dockerfile"
BK=$(lire $B/construction.sh | sed -n 's/^BUILDKIT=\$REG\(\/[^ ]*\).*/\1/p') REG=$(lire $B/commun.sh | sed -n 's/^REG=\([^ ]*\).*/\1/p')
VIEUX=sha256:8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7 NEUF=sha256:$(awk -F'\t' '$1 == "image_de_build" {print $2}' "$h/predits.tsv")
rendre() { s=$(sha256sum < "$W/Dockerfile" | cut -c1-64)
  awk -v f="$W/Dockerfile" '$1 == "@DOCKERFILE@" && NF == 1 { match($0, /^ */); i = substr($0, 1, RLENGTH)
    while ((getline l < f) > 0) print (l == "" ? "" : i l); next } { print }' "$W/gabarit" \
    | sed -e "s#@BUILDKIT@#$REG$BK#g" -e "s#@BUILDER_DIGEST@#$1#g" -e "s#@DOCKERFILE_SHA@#$s#g"; }
sans() { grep -v 'tekton.dev/signature:' "$1"; }
{
echo "# rendu de construire-image, $(date -u +%FT%TZ), principale $(git rev-parse --short=8 "$REF"), tkn $("$TKN" version --component client), clé jetable"
(cd "$W" && COSIGN_PASSWORD= "$CO" generate-key-pair > /dev/null 2>&1)
for x in "vieux $VIEUX" "neuf $NEUF"; do set -- $x
  rendre "$2" > "$W/$1.yaml"
  attendu "$1 : variables non rendues" "$(grep '@[A-Z_]*@' "$W/$1.yaml" | grep -vc '^#')" 0
  COSIGN_PASSWORD= PRIVATE_PASSWORD= "$TKN" task sign "$W/$1.yaml" -K "$W/cosign.key" -f "$W/$1-signee.yaml" > "$W/out" 2>&1 < /dev/null || tail -2 "$W/out"
  "$TKN" task verify "$W/$1-signee.yaml" -K "$W/cosign.pub" > "$W/out" 2>&1 < /dev/null; attendu "$1 : tkn task verify" "$?" 0
done
sed "s/$NEUF/$VIEUX/" "$W/neuf-signee.yaml" > "$W/alteree.yaml"; "$TKN" task verify "$W/alteree.yaml" -K "$W/cosign.pub" > "$W/out" 2>&1 < /dev/null; attendu "témoin : tâche altérée après signature, refusée" "$([ $? != 0 ] && echo oui || echo non)" oui
attendu "témoin : rendue avec 8c11e856 = tâche signée en service, signature exceptée" "$(cmp -s <(sans "$W/vieux-signee.yaml") <(sans "$W/service.yaml") && echo oui || echo non)" oui
diff <(sans "$W/service.yaml") <(sans "$W/neuf-signee.yaml") > "$W/diff"
sed 's/^/  /' "$W/diff" | cut -c1-170
attendu "neuve : lignes changées" "$(grep -c '^<' "$W/diff") $(grep -c '^>' "$W/diff")" "2 2"
attendu "neuve : seul le digest change" "$(cmp -s <(sans "$W/service.yaml" | sed "s/$VIEUX/$NEUF/g") <(sans "$W/neuf-signee.yaml") && echo oui || echo non)" oui
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"
grep -q ' contrôles, 0 écart(s), 20' "$J"
