#!/usr/bin/env bash
# Brique 07d, étape 1 : relevé des index Debian à un instantané récent, sur l'hôte seul. Télécharge (accord nommé requis) :
#   - les trois clés de ftp-master de S1 (archive 12, archive 13, release 13), empreintes comparées à CLES de la 06 (s1.sh) ;
#   - à l'instantané $SNAP2 : dists/trixie/InRelease et main/binary-amd64/Packages.xz,
#     dists/trixie-backports/InRelease et main/binary-amd64/Packages.xz.
# Aucun .deb n'est téléchargé. Rien n'est écrit dans le cluster, Zot, Forgejo ni les VM. Intégrité : gpgv, puis sha256 des index
# lus dans l'InRelease vérifié. Compare ensuite le verrou en service (poc/packaging/verrou-deb.txt) aux index de $SNAP2.
# Prédictions : resultats/index-instantane-predictions.md. Un seul passage.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
SNAP2=${SNAP2:-20261126T000000Z}   # sonde du 26/11 (note de la seconde prédiction) : instantané en paramètre
CLES_DE=${CLES_DE:-}               # dossier d'un passage précédent : cles.gpg réutilisé au lieu d'être retéléchargé
INRELEASE_ATTENDU=${INRELEASE_ATTENDU:-}   # sha256 attendu de l'InRelease de trixie, s'il est donné
MIROIR=https://snapshot.debian.org/archive/debian/$SNAP2
CLES="B8B80B5B623EAB6AD8775C45B7C5D7D6350947F8 04B54C3CDCA79751B16BC6B5225629DF75B188BD 41587F7DB8C774BCCF131416762F67A0B2C39DE4"
V=poc/packaging/verrou-deb.txt
D=$HOME/.cache/supply-chain-poc/07d/index-$SNAP2
test ! -e "$D" || { echo "existe déjà : $D"; exit 1; }
mkdir -p "$D"
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
champ() { # paquet champ fichier-Packages : valeur du champ pour chaque strophe du paquet
  awk -v p="$1" -v c="$2" 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; for (i = 1; i <= NF; i++) { if ($i ~ "^Package: ") n = substr($i, 10); if (index($i, c ": ") == 1) v = substr($i, length(c) + 3) } if (n == p) print v}' "$3"
}
{
echo "# index Debian à l'instantané $SNAP2, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
echo "## clés de ftp-master"
if [ -n "$CLES_DE" ]; then cp "$CLES_DE/cles.gpg" "$D/cles.gpg"; echo "trousseau repris de $CLES_DE"; else
for n in archive-key-12 archive-key-13 release-13; do
  curl -fsS --max-time 60 -o "$D/$n.asc" "https://ftp-master.debian.org/keys/$n.asc" || echo "KO   téléchargement $n.asc"
  gpg --no-default-keyring --keyring "$D/cles.gpg" --batch --quiet --import "$D/$n.asc" 2>/dev/null
done
fi
e=$(gpg --no-default-keyring --keyring "$D/cles.gpg" --with-colons --fingerprint 2>/dev/null | awk -F: '$1 == "pub" {p = 1; next} p && $1 == "fpr" {print $10; p = 0}' | sort | paste -sd' ')
attendu "empreintes primaires des clés" "$e" "$(tr ' ' '\n' <<<"$CLES" | sort | paste -sd' ')"
for s in trixie trixie-backports; do
  echo "## $s"
  mkdir -p "$D/$s"
  curl -fsSL --max-time 60 -o "$D/$s/InRelease" "$MIROIR/dists/$s/InRelease" || echo "KO   téléchargement InRelease de $s"
  sig=$(gpgv --keyring "$D/cles.gpg" --status-fd 1 "$D/$s/InRelease" 2>/dev/null | awk '$2 == "VALIDSIG" {print $NF}' | sort | paste -sd' ')
  echo "signataires (clés primaires) : $sig"
  hors=0; for k in $sig; do grep -qw "$k" <<<"$CLES" || hors=$((hors + 1)); done
  attendu "$s : signataires valides, tous parmi CLES (nombre, hors CLES)" "$(wc -w <<<"$sig" | tr -d ' ')>0,$hors" "$(wc -w <<<"$sig" | tr -d ' ')>0,0"
  attendu "$s : au moins un signataire valide" "$([ -n "$sig" ] && echo oui || echo non)" oui
  [ "$s" != trixie ] || [ -z "$INRELEASE_ATTENDU" ] || attendu "trixie : sha256 de l'InRelease" "$(sha256sum < "$D/$s/InRelease" | cut -c1-64)" "$INRELEASE_ATTENDU"
  echo "InRelease : sha256 $(sha256sum < "$D/$s/InRelease" | cut -c1-64), version $(sed -n 's/^Version: //p' "$D/$s/InRelease"), $(sed -n 's/^Date: //p' "$D/$s/InRelease"), Valid-Until $(sed -n 's/^Valid-Until: //p' "$D/$s/InRelease")"
  l=$(awk '/^SHA256:/ {f = 1; next} /^[A-Z]/ {f = 0} f && $3 == "main/binary-amd64/Packages.xz" {print $1, $2}' "$D/$s/InRelease")
  curl -fsSL --max-time 300 -o "$D/$s/Packages.xz" "$MIROIR/dists/$s/main/binary-amd64/Packages.xz" || echo "KO   téléchargement Packages.xz de $s"
  attendu "$s : Packages.xz contrôlé par InRelease (sha256)" "$(sha256sum < "$D/$s/Packages.xz" | cut -c1-64)" "${l% *}"
  echo "Packages.xz : $(stat -c %s "$D/$s/Packages.xz") octets (InRelease : ${l#* })"
  [ "$KO" = 0 ] && xz -dc "$D/$s/Packages.xz" > "$D/$s/Packages"
done
# Critère des prédictions : I1 à I4 non tenues, rien n'est lu dans les index (pas d'exit : le sed final doit passer)
if [ "$KO" != 0 ]; then echo "ARRÊT : clés, signatures ou index non conformes ($KO écart(s)) ; index non lus"; else
P=$D/trixie/Packages; BP=$D/trixie-backports/Packages
echo "## Go dans trixie-backports"
for p in golang-1.26-go golang-1.26-src golang-1.26 golang-go golang-src golang-defaults; do
  echo "$p : version(s) $(champ "$p" Version "$BP" | paste -sd' ')"
done
attendu "golang-1.26-go 1.26.11-1~bpo13+1 présent" "$(champ golang-1.26-go Version "$BP" | grep -cx '1.26.11-1~bpo13+1')" 1
attendu "golang-1.26-src 1.26.11-1~bpo13+1 présent" "$(champ golang-1.26-src Version "$BP" | grep -cx '1.26.11-1~bpo13+1')" 1
for p in golang-1.26-go golang-1.26-src; do
  echo "$p : Filename $(champ "$p" Filename "$BP" | paste -sd' ') ; SHA256 $(champ "$p" SHA256 "$BP" | cut -c1-16 | paste -sd' ') ; Size $(champ "$p" Size "$BP" | paste -sd' ')"
  echo "$p : Depends $(champ "$p" Depends "$BP" | paste -sd' ')"
done
attendu "chemins des deux paquets sous pool/main/" "$(for p in golang-1.26-go golang-1.26-src; do champ "$p" Filename "$BP"; done | grep -c '^pool/main/g/golang-1.26/')" 2
echo "## verrou en service ($V, $(grep -v '^#' "$V" | grep -c .) lignes) face à trixie à $SNAP2"
# Clé de comparaison : chemin et sha256 (colonnes 6 et 4 du verrou ; Filename et SHA256 de Packages)
awk 'BEGIN {RS = ""; FS = "\n"} {f = ""; h = ""; for (i = 1; i <= NF; i++) { if ($i ~ /^Filename: /) f = substr($i, 11); if ($i ~ /^SHA256: /) h = substr($i, 9) } if (f != "") print f, h}' "$P" "$BP" | sort -u > "$D/index-chemins"
grep -v '^#' "$V" | grep . | awk '{print $6, $4}' | sort -u > "$D/verrou-chemins"
c=$(comm -12 "$D/verrou-chemins" "$D/index-chemins" | wc -l)
echo "lignes du verrou présentes à l'identique (chemin et sha256) : $c"
echo "dont hors Go (sans golang-1.24-go, golang-1.24-src, golang-go, golang-src, remplacées de toute façon) : $(comm -12 "$D/verrou-chemins" "$D/index-chemins" | grep -vc '^pool/main/g/golang-')"
echo "lignes absentes ou différentes :"
comm -23 "$D/verrou-chemins" "$D/index-chemins" | awk '{print "  " $1}'
fi
echo "## bilan : $N cas, $KO écart(s)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
