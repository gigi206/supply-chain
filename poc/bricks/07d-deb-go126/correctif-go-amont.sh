#!/usr/bin/env bash
# Brique 07d, révision 1.0.0-4 (2026-11-27), pas R1 : régénère correctif-go-amont.patch comme le diff entre poc/packaging de HEAD
# (debian/ et verrou-deb.txt, par git archive) et packaging/ de la 07d, puis rejoue seul le contrôle P2 de deb-go.sh (patch
# --dry-run, puis application à une copie : 0 .orig ni .rej, diff -r égal à packaging/). deb-go.sh n'est pas lancé : son PKGGO est
# épinglé au digest de la 1.0.0-3. Copies dans le dossier de travail ci-dessous, effacé avant et après (find à racine littérale).
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
PKGV=poc/bricks/07d-deb-go126/packaging
P=poc/bricks/07d-deb-go126/correctif-go-amont.patch
W=$HOME/.cache/supply-chain-poc/07d/correctif-go-amont
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else KO=$((KO + 1)); echo "KO   $1 : $2 (attendu $3)"; fi; }
{
echo "# correctif-go-amont.patch régénéré, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
[ ! -e ~/.cache/supply-chain-poc/07d/correctif-go-amont ] || find ~/.cache/supply-chain-poc/07d/correctif-go-amont -delete
mkdir -p "$W/a" "$W/b" "$W/c"
git archive HEAD poc/packaging/debian poc/packaging/verrou-deb.txt | tar -x -C "$W/a" --strip-components=2
cp -a "$W/a/." "$W/c/"
cp -a "$PKGV/." "$W/b/"
attendu "packaging/ sans modification hors commit" "$(git status --porcelain -- "$PKGV" | wc -l)" 0
cp "$P" "$W/ancien.patch"
(cd "$W" && diff -ruN a b > nouveau.patch; echo "code de diff : $?")
echo "fichiers du nouveau correctif : $(grep '^diff ' "$W/nouveau.patch" | awk '{print $NF}' | paste -sd' ')"
echo "fichiers de l'ancien correctif : $(grep '^diff ' "$W/ancien.patch" | awk '{print $NF}' | paste -sd' ')"
(cd "$W/c" && patch -p1 --dry-run -s < ../nouveau.patch && patch -p1 -s --no-backup-if-mismatch < ../nouveau.patch; echo "code de patch : $?")
attendu "restes du correctif (.orig, .rej)" "$(find "$W/c" -name '*.orig' -o -name '*.rej' | wc -l)" 0
attendu "copie de HEAD corrigée égale à packaging/ (diff -r)" "$(diff -r "$W/c" "$PKGV" > /dev/null && echo égal || echo différent)" égal
echo "## différences entre l'ancien et le nouveau correctif, lignes d'en-tête (--- et +++) exclues"
diff <(grep -v '^--- \|^+++ ' "$W/ancien.patch") <(grep -v '^--- \|^+++ ' "$W/nouveau.patch") | grep '^[<>]' | cut -c1-110 | awk '{print "  " $0}' | head -400
echo "lignes changées : $(diff <(grep -v '^--- \|^+++ ' "$W/ancien.patch") <(grep -v '^--- \|^+++ ' "$W/nouveau.patch") | grep -c '^[<>]')"
cp "$W/nouveau.patch" "$P"
attendu "correctif du dépôt égal au nouveau (cmp)" "$(cmp -s "$P" "$W/nouveau.patch" && echo égal || echo différent)" égal
echo "correctif : $(wc -l < "$P") lignes, sha256 $(sha256sum "$P" | cut -c1-16)"
find ~/.cache/supply-chain-poc/07d/correctif-go-amont -delete
echo "## bilan : $N cas, $KO écart(s)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
