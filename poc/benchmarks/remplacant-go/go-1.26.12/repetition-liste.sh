#!/usr/bin/env bash
# Répétition à sec de S-9 à S-11 : correctif-liste.py par parties (référence seule à I4, fichier signé à I8), avec les vrais objets signés. Clone
# jetable de la principale ; rien n'est appliqué hors du clone. Usage (racine du dépôt) : bash <ce fichier> <journal neuf>
set -uo pipefail
export LC_ALL=C; umask 022
J=${1:?journal}; test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain; B=poc/bricks/08-trust-plane
W=$(mktemp -d -p "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12" liste.XXXXXX); trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
corriger() { DEPOT=$W/d python3 -I "$h/correctif-liste.py" "$h/signees" "$1" "Accord fictif." "$2" "${@:3}" > "$W/c.out" 2>&1; X=$?; }
fichiers() { grep '^+++ ' "$1" | sed 's#.*/##' | paste -sd' '; }
sans() { grep -v 'tekton.dev/signature:'; }
{
c=$(git -C "$PR" rev-parse --verify 'claude/focused-fermi-ul5y20^{commit}')
git clone -q --shared --no-checkout "$PR" "$W/d" && git -C "$W/d" checkout -q --detach "$c"
g() { git -C "$W/d" -c user.name=essai -c user.email=essai@invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
n0=$(grep -c '^    - ref: ' "$W/d/$B/politique/porte/taches.yml")
echo "# correctif de la liste par parties, $(date -u +%FT%TZ), principale ${c:0:8}, $n0 références, correctif $(sha256sum < "$h/correctif-liste.py" | cut -c1-12)"
echo "## S-9 et S-10"
corriger HEAD "$W/x" construire-image:signature; attendu "signature avant la liste : refus" "$X $(grep -c '^ARRÊT : référence absente' "$W/c.out") $(test -e "$W/x" && echo écrit || echo rien)" "1 1 rien"
corriger HEAD "$W/x" construire-image:autre; attendu "partie inconnue : refus" "$X $(grep -c '^ARRÊT : partie' "$W/c.out") $(test -e "$W/x" && echo écrit || echo rien)" "1 1 rien"
corriger HEAD "$W/l.patch" construire-image:liste; sed 's/^/  /' "$W/c.out"
attendu "liste seule : code, fichiers" "$X $(fichiers "$W/l.patch")" "0 taches.yml"
g apply --index "$W/l.patch" && g commit -qm liste
attendu "liste appliquée : références, lignes retirées" "$(grep -c '^    - ref: ' "$W/d/$B/politique/porte/taches.yml") $(g diff --numstat HEAD~1 HEAD | cut -f2)" "$((n0 + 1)) 0"
corriger HEAD "$W/x" construire-image:liste; attendu "liste deux fois : refus" "$X $(grep -c '^ARRÊT : référence déjà' "$W/c.out")" "1 1"
corriger HEAD "$W/s.patch" construire-image:signature; sed 's/^/  /' "$W/c.out"
attendu "signature seule : code, fichiers" "$X $(fichiers "$W/s.patch")" "0 construire-image.signee.yaml"
echo "## S-11 : comparaison de construction.sh:168"
v=$B/politique/taches/construire-image.signee.yaml
rendre() { # image de build ; recopie de construction.sh:198-204
  local s bk; s=$(sha256sum < "$W/d/poc/bricks/04-hermetic-repro/Dockerfile" | cut -c1-64)
  bk=$(sed -n 's/^REG=\([^ ]*\).*/\1/p' "$W/d/$B/commun.sh")$(sed -n 's/^BUILDKIT=\$REG\(\/[^ ]*\).*/\1/p' "$W/d/$B/construction.sh")
  awk -v f="$W/d/poc/bricks/04-hermetic-repro/Dockerfile" '$1 == "@DOCKERFILE@" && NF == 1 { match($0, /^ */); i = substr($0, 1, RLENGTH); while ((getline l < f) > 0) print (l == "" ? "" : i l); next } { print }' \
    "$W/d/$B/politique/taches/construire-image.yaml" | sed -e "s#@BUILDKIT@#$bk#g" -e "s#@BUILDER_DIGEST@#sha256:$1#g" -e "s#@DOCKERFILE_SHA@#$s#g" > "$W/r.yaml"
  "$TKN" task sign "$W/r.yaml" -K "$W/jetable.key" -f "$W/r-signee.yaml" > /dev/null 2>&1 < /dev/null; }
TKN=$(mise -C "$PR" which tkn); openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/jetable.key" 2>/dev/null
compare() { rendre "$1"; test -s "$W/r-signee.yaml" || { echo "non signé"; return; }; cmp -s <(sans < "$W/r-signee.yaml") <(sans < "$2") && echo passe || echo arrêt; }
b0=$(sed -n 's/^BUILDER=.*@sha256:\([0-9a-f]\{64\}\).*/\1/p' "$W/d/$B/construction.sh"); b1=$(awk -F'\t' '$1 == "image_de_build" {print $2}' "$h/predits.tsv")
attendu "BUILDER de construction.sh" "${b0:0:8}" 8c11e856
attendu "BUILDER ${b0:0:8}, signature versionnée d'aujourd'hui" "$(compare "$b0" "$W/d/$v")" passe
attendu "BUILDER ${b0:0:8}, signature neuve" "$(compare "$b0" "$h/signees/construire-image.signee.yaml")" arrêt
attendu "BUILDER ${b1:0:8}, signature versionnée d'aujourd'hui" "$(compare "$b1" "$W/d/$v")" arrêt
attendu "BUILDER ${b1:0:8}, signature neuve" "$(compare "$b1" "$h/signees/construire-image.signee.yaml")" passe
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"
grep -q ' contrôles, 0 écart(s), 20' <(tail -1 "$J")
