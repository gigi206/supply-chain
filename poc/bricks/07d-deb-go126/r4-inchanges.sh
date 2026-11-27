#!/usr/bin/env bash
# Brique 07d, révision 1.0.0-4 (27/11/2026), pas R4 : la fermeture deb e47f8719 et la tâche construire-deb 07d fc29f221 servent telles
# quelles à la 1.0.0-4 ; mesuré, pas supposé. Lecture seule : git, caches de deb-go.sh et deb-go-4.sh, Zot en anonyme (digests relus).
#   fermeture : seule entrée, le verrou de packaging/ (fermeture-go.sh, rendre) ; inchangé depuis bf5ad049 ; égal au verrou du
#               packaging publié d4b7f14c (tiré par digest) ; e47f8719 toujours servi par Zot
#   tâche     : rendu de construire-deb de deb-go-4.sh égal à celui de deb-go.sh (gabarit de la 06 et image 627a3614 seuls) ;
#               signature versionnée inchangée depuis fa27fbdb ; tag :07d de tekton/tasks/construire-deb = fc29f221
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
h=poc/bricks/07d-deb-go126
here=$PWD/poc/bricks/08-trust-plane   # attendu par commun.sh
. "$here/commun.sh"   # REG_HOTE, P
FERMGO=sha256:e47f8719bf358ce1288539a5f8947d35f6809123f48006f38334e9a5e77768c7
CDGO=sha256:fc29f22135579b10b6f725118106dde69d0d10a0624d97784e60c68de49bfbcb
PKG4=sha256:d4b7f14ce56bd01f8ad9c198646e449b9383fa4f99e561a4de03613e2bdfe5d3
X=$HOME/.cache/supply-chain-poc/07d/r4-inchanges
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else KO=$((KO + 1)); echo "KO   $1 : $2 (attendu $3)"; fi; }
anon() { SSL_CERT_FILE=$P/ca-poc.crt "$@" < /dev/null; }
{
echo "# R4 : fermeture et construire-deb inchangées, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
[ ! -e ~/.cache/supply-chain-poc/07d/r4-inchanges ] || find ~/.cache/supply-chain-poc/07d/r4-inchanges -delete
mkdir -p "$X/tire"
attendu "verrou de packaging/ inchangé depuis bf5ad049" "$(git diff --quiet bf5ad049 HEAD -- $h/packaging/verrou-deb.txt && echo inchangé || echo changé)" inchangé
attendu "fermeture-go.sh : seule entrée du dépôt lue, le verrou de packaging/" "$(grep -o 'PKGV/[a-z/.-]*' $h/fermeture-go.sh | sort -u | paste -sd' ')" '$PKGV/verrou-deb.txt'
(cd "$X/tire" && anon oras pull --ca-file "$P/ca-poc.crt" --no-tty "$REG_HOTE/entrees/sample-app/packaging-deb@$PKG4" > /dev/null 2>&1)
attendu "verrou du packaging publié d4b7f14c égal à celui de packaging/" "$(cmp -s "$X/tire/verrou-deb.txt" $h/packaging/verrou-deb.txt && echo égal || echo différent)" égal
attendu "fermeture e47f8719 servie par Zot (digest relu)" "$(anon crane digest "$REG_HOTE/builds/fermetures/sample-app-deb@$FERMGO" 2>&1)" "$FERMGO"
attendu "rendu de construire-deb : deb-go-4.sh égal à deb-go.sh" \
  "$(cmp -s ~/.cache/supply-chain-poc/07d/deb-go-4/construire-deb.yaml ~/.cache/supply-chain-poc/07d/deb-go/construire-deb.yaml && echo égal || echo différent)" égal
attendu "signature versionnée de construire-deb inchangée depuis fa27fbdb" "$(git diff --quiet fa27fbdb HEAD -- $h/deb/construire-deb.signee.yaml && echo inchangée || echo changée)" inchangée
attendu "tag :07d de tekton/tasks/construire-deb (digest relu)" "$(anon crane digest "$REG_HOTE/tekton/tasks/construire-deb:07d" 2>&1)" "$CDGO"
attendu "construire-deb : aucune référence au packaging dans le rendu" "$(grep -c 'packaging-deb' ~/.cache/supply-chain-poc/07d/deb-go-4/construire-deb.yaml)" 0
find ~/.cache/supply-chain-poc/07d/r4-inchanges -delete
echo "## bilan : $N cas, $KO écart(s)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
