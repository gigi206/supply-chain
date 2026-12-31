#!/usr/bin/env bash
# Passage à Go 1.26.12, I8 : UN correctif pour la principale, construit et contrôlé dans un clone jetable. Rien n'est écrit sur la principale ni sous
# ~/.cache/supply-chain-poc. Cadrage : « I8 » (E-1 à E-8). Contenu : epingler.py, correctif-liste.py (publier-essai et signature de construire-image),
# completer-i8.py, document VEX signé et journal qu'il cite, VSA (énoncé, bundle, manifeste, journaux) dans 10/resultats/96f729be.
# Usage (chemin absolu) : mise -C <principale> exec -- bash <ce fichier> <correctif neuf> <JJ/MM/AAAA> '<accord, une ligne>' [--essai]
#   --essai : accepte l'absence de la VSA ; le correctif est alors INCOMPLET, à ne pas appliquer.
set -uo pipefail; export LC_ALL=C.UTF-8 PYTHONDONTWRITEBYTECODE=1; umask 022
S=${1:?correctif neuf} JOUR=${2:?JJ/MM/AAAA} ACC=${3:?accord} ESSAI=${4:-}
h=$(cd "$(dirname "$0")" && pwd) PR=/home/gigi/Documents/git/github/gigi206/supply-chain REF=${REF:-claude/focused-fermi-ul5y20}; G=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12 C=$HOME/.cache/supply-chain-poc
B=poc/bricks B8=poc/bricks/08-trust-plane V=$h/resultats/rejeu-96f729be D10=poc/bricks/10-independent-replay/resultats/96f729be CITE=poc/benchmarks/remplacant-go/go-1.26.12/resultats/vex-binaire.log
N=0 KO=0; attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; exit 1; }
[ ! -e "$S" ] || arret "existe déjà : $S"; pred() { awk -F'\t' -v k="$1" '$1 == k {print $2}' "$h/predits.tsv"; }; NI=$(pred image)
VSA=oui; for f in r5-vsa-enonce.json r5-vsa.bundle.json r5-vsa-manifeste.json; do [ -s "$V/$f" ] || VSA=; done
[ -n "$VSA" ] || [ "$ESSAI" = --essai ] || arret "VSA absente de $V (énoncé, bundle, manifeste) : étape 3 de I7 d'abord"
W=$(mktemp -d "$G/i8.XXXXXX"); trap 'cd /; rm -r -f --one-file-system -- "${W:?}"' EXIT
c=$(git -C "$PR" rev-parse --verify "$REF^{commit}") || exit 1
git clone -q --shared --no-checkout "$PR" "$W/d" && git -C "$W/d" checkout -q --detach "$c" && git clone -q --shared --no-checkout "$PR" "$W/avant" && git -C "$W/avant" checkout -q --detach "$c" || arret clone
g() { git -C "$W/d" "$@"; }; echo "# preparer-i8.sh, $(date -u +%FT%TZ), principale ${c:0:8}${ESSAI:+, essai}"
echo "## E-1, E-2 : correctifs"
jq -n --arg i "$NI" --arg b "$(pred image_de_build)" --arg x "$(pred binaire_image)" --arg a "$(pred archive)" '{version: "1.26.12", image: $i, image_essais: $i, binaire_image: $x, image_de_build: $b, archive: $a, invocation: "3e0745a8-7bf4-4ad5-9031-51ef4cb669c8"}' > "$W/valeurs.json"
python3 -I "$h/epingler.py" "$W/valeurs.json" "$c" "$W/1.patch" > "$W/o" 2>&1; r=$?; sed 's/^/     /' "$W/o"; attendu "epingler.py : code, remplacements" "$r $(grep -oE '[0-9]+ remplacements sur [0-9]+' "$W/o")" "0 24 remplacements sur 25"
python3 -I "$h/correctif-liste.py" "$h/signees" "$c" "$ACC" "$W/2.patch" publier-essai construire-image:signature > "$W/o" 2>&1; r=$?; sed 's/^/     /' "$W/o"
nr() { grep -c '^    - ref: ' "$1/$B8/politique/porte/taches.yml"; }; attendu "correctif-liste.py : code, tests de la porte" "$r $(grep -c '^ec opa test, liste' "$W/o")" "0 2"
g apply --whitespace=nowarn --index "$W/1.patch" && g apply --whitespace=nowarn --index "$W/2.patch" || arret "correctif refusé"; attendu "références de la liste, retirées" "$(($(nr "$W/d") - $(nr "$W/avant"))) $(g diff --cached --numstat -- $B8/politique/porte/taches.yml | cut -f2)" "1 0"
python3 -I "$h/completer-i8.py" "$W/d" "$JOUR" > "$W/o" 2>&1; r=$?; sed 's/^/     /' "$W/o"; attendu "completer-i8.py" "$r" 0; [ "$KO" = 0 ] || arret "$KO écart(s), rien n'est écrit"
echo "## pièces ajoutées"
install -D -m 644 "$h/vex/signes/sample-app-96f729be.json" "$W/d/$B/07a-sbom-grype/vex/sample-app-96f729be.json"; install -D -m 644 "$h/resultats/vex-binaire.log" "$W/d/$CITE"
attendu "VEX : produit, énoncés, journal cité au même chemin" "$(jq -r '[(.statements | length), ([.statements[].products[]["@id"]] | unique | length)] | join(" ")' "$W/d/$B/07a-sbom-grype/vex/sample-app-96f729be.json") $(grep -oE 'poc/benchmarks/[^" ,;)]*' "$W/d/$B/07a-sbom-grype/vex/sample-app-96f729be.json" | sort -u)" "5 1 $CITE"
attendu "VEX : digest de l'image" "$(grep -c "$NI" "$W/d/$B/07a-sbom-grype/vex/sample-app-96f729be.json" | awk '{print ($1 > 0) ? "oui" : "non"}')" oui
if [ -n "$VSA" ]; then mkdir -p "$W/d/$D10"; cp -r "$V/." "$W/d/$D10/"; chmod -R u=rwX,go=rX "$W/d/$D10"
  attendu "VSA : sujet et verdict" "$(jq -r '[.subject[0].digest.sha256, .predicate.verificationResult] | join(" ")' "$W/d/$D10/r5-vsa-enonce.json")" "$NI PASSED"; else echo "INCOMPLET : VSA absente, correctif à ne pas appliquer"; fi
g add -A
echo "## E-3 : signatures versionnées et gabarits"
TKN=$(mise -C "$PR" which tkn); openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/jetable.key" 2> /dev/null; val() { sed -n "s/^$2=\([^ ]*\).*/\1/p" "$1" | head -1; }
rendre() { # construire-image (construction.sh:198-204) ou publier-essai (politique.sh:514)
  local t=$W/d/$B8/politique/taches s bk reg bb; reg=$(val "$W/d/$B8/commun.sh" REG)
  if [ "$1" = construire-image ]; then s=$(sha256sum < "$W/d/$B/04-hermetic-repro/Dockerfile" | cut -c1-64); bk=$reg$(sed -n 's/^BUILDKIT=\$REG\(\/[^ ]*\).*/\1/p' "$W/d/$B8/construction.sh")
    awk -v f="$W/d/$B/04-hermetic-repro/Dockerfile" '$1 == "@DOCKERFILE@" && NF == 1 { match($0, /^ */); i = substr($0, 1, RLENGTH); while ((getline l < f) > 0) print (l == "" ? "" : i l); next } { print }' "$t/$1.yaml" \
      | sed -e "s#@BUILDKIT@#$bk#g" -e "s#@BUILDER_DIGEST@#$(sed -n 's/^BUILDER=.*@\(sha256:[0-9a-f]\{64\}\).*/\1/p' "$W/d/$B8/construction.sh")#g" -e "s#@DOCKERFILE_SHA@#$s#g"
  else bb=$(sed -n 's/^ *image: *//p' "$t/$1.signee.yaml" | head -1); sed -e "s#@IMAGE@#$reg/builds/essai-webhook#" -e "s#@DIGEST@#$(val "$W/d/$B8/politique.sh" APP_DIGEST)#" -e "s#@BUSYBOX@#$bb#" "$t/$1.yaml"; fi > "$W/r.yaml"
  "$TKN" task sign "$W/r.yaml" -K "$W/jetable.key" -f "$W/r-signee.yaml" > /dev/null 2>&1 < /dev/null; }
sans() { grep -v 'tekton.dev/signature:' "$1"; }; compare() { [ -s "$W/r-signee.yaml" ] || { echo "non signé"; return; }; cmp -s <(sans "$W/r-signee.yaml") <(sans "$1") && echo passe || echo arrêt; }
for t in construire-image publier-essai; do rm -f "$W/r-signee.yaml"; rendre $t; attendu "$t : signature neuve, ancienne" "$(compare "$W/d/$B8/politique/taches/$t.signee.yaml") $(compare "$W/avant/$B8/politique/taches/$t.signee.yaml")" "passe arrêt"; done
echo "## E-4, E-5 : garde des entrées du rejeu de zéro (lecture seule)"
garde() { (cd "$1" && env DISTRO=rke2 "${@:2}" bash "$1/$B8/entrees-hote.sh" 2>&1) | grep '^KO' | sed 's/^KO   \([^:(]*\).*/\1/; s/ *$//' | sort; }
OUT=$(mise -C "$PR" env -s bash | sed -n "s/^export POC_OUTILS=//p" | tr -d "'\""); OUT=${OUT:-$C/outils}; M=toolchain@v0.0.1-go1.26.12.linux-amd64
garde "$W/avant" > "$W/g0"; garde "$W/d" > "$W/g1"; echo "     avant : $(wc -l < "$W/g0") écart(s) : $(paste -sd'|' "$W/g0")"
PREVU=; [ -d "$OUT/gomodcache/golang.org/$M" ] || PREVU="chaîne Go, voie D"; [ -d "$C/w/b04-1.26.12/app-layout" ] || PREVU="$PREVU${PREVU:+|}image de sample-app"   # chaque copie déjà faite retire son écart (31/12)
attendu "écarts ajoutés sur l'hôte tel quel" "$(comm -13 "$W/g0" "$W/g1" | paste -sd'|')" "$PREVU"
mkdir -p "$W/outils/gomodcache/golang.org" "$W/outils/gomodcache/cache/download/golang.org/toolchain/@v"; find "$OUT" -mindepth 1 -maxdepth 1 ! -name gomodcache -exec ln -s {} "$W/outils/" \;
for o in "$OUT" "$G/telecharge"; do ln -sf "$o"/gomodcache/golang.org/toolchain@* "$W/outils/gomodcache/golang.org/"; ln -sf "$o"/gomodcache/cache/download/golang.org/toolchain/@v/* "$W/outils/gomodcache/cache/download/golang.org/toolchain/@v/"; done
garde "$W/d" POC_OUTILS="$W/outils" APP_LAYOUT="$G/reference/app-layout" > "$W/g2"; attendu "écarts ajoutés avec les deux copies" "$(comm -13 "$W/g0" "$W/g2" | paste -sd'|')" ""
echo "     déjà sur l'hôte : module $([ -d "$OUT/gomodcache/golang.org/$M" ] && echo oui || echo non), layout $([ -d "$C/w/b04-1.26.12/app-layout" ] && echo oui || echo non)"
echo "## E-6 : anciennes valeurs dans le code vivant (adr0004-cvss.sh écarté : mesure datée du scan de f5e6bcb0)"
(cd "$W/d/$B" && find 08-trust-plane 10-independent-replay 07a-sbom-grype 06-deb-sbuild -name '*.sh' -not -path '*/resultats/*' -not -name adr0004-cvss.sh -exec sed -n 's/[[:space:]]#.*//; /^ *#/d; /f5e6bcb0\|8c11e856\|56f3cd7d\|9849f4e0\|9539952b-07a7\|b04-1\.26\.11\|go1\.26\.11/{F;p}' {} +) > "$W/restes"
attendu "lignes de code restantes (08, 10, 07a, 06)" "$(grep -vc '\.sh$' "$W/restes" || true)" 0; sed 's/^/       /' "$W/restes" | cut -c1-200
echo "## E-8 : fichiers"; g diff --cached --stat | sed 's/^/     /'
attendu "hors de poc/ et de mise.toml, ou README de la 01" "$(g diff --cached --name-only | grep -cvE '^(poc/|mise\.toml$)' || true) $(g diff --cached --name-only | grep -c 01-forgejo || true)" "0 0"
attendu "fichiers supprimés" "$(g diff --cached --diff-filter=D --name-only | wc -l)" 0
g diff --cached --binary > "$W/i8.patch"; git -C "$W/avant" apply --whitespace=nowarn --index "$W/i8.patch"; attendu "le correctif seul redonne le même arbre" "$(git -C "$W/avant" write-tree)" "$(g write-tree)"
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"; [ "$KO" = 0 ] || exit 1; cp "$W/i8.patch" "$S"; echo "correctif : sha256 $(sha256sum < "$S" | cut -c1-16), $(wc -l < "$S") lignes${VSA:+, complet}$([ -n "$VSA" ] || echo ', INCOMPLET (sans VSA)')"
