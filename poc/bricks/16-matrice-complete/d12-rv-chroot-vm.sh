#!/usr/bin/env bash
# Brique 16, Debian 12, RV, envoi 2 : corps de l'étape chroot, exécuté DANS sc-replay en root (ssh replay, sudo bash -s) par
# d12-rv-envoi2.sh. Modèle : etape_chroot de poc/bricks/06-deb-sbuild/s6b.sh (lignes 407 à 497), recette bookworm de la plateforme
# (debian12/taches/construire-builder.signee.yaml, lignes 150 à 196). Arguments : instantané main, instantané de sécurité,
# SOURCE_DATE_EPOCH, sha256 et taille du chroot de la plateforme (sans Go). La liste debian12/chroot-bookworm.txt a été copiée
# avant en /home/replay/d12rv/liste.txt. Écritures : /home/replay/d12rv (chroot, journaux, listes) ; /var/tmp/d12rv-mm et
# /home/replay/d12rv/temoin.tar effacés (chemins littéraux, trap). Réseau : apt de la VM vers l'instantané, redirections suivies
# par apt, requêtes non comptées.
set -euo pipefail
export LC_ALL=C
ko=0
D=/home/replay/d12rv
W=/var/tmp/d12rv-mm
k=/usr/share/keyrings/debian-archive-keyring.gpg
nettoyer() { rm -rf --one-file-system -- /var/tmp/d12rv-mm /home/replay/d12rv/temoin.tar; }
trap 'nettoyer; chown -R replay:replay /home/replay/d12rv' EXIT
nettoyer
[ -s "$D/liste.txt" ] || { echo "REFUS : $D/liste.txt absente"; exit 1; }
[ ! -e "$D/bookworm-amd64.tar" ] || { echo "REFUS : $D/bookworm-amd64.tar existe déjà"; exit 1; }
mkdir -p /var/tmp/d12rv-mm
echo "modes : $(stat -c '%n %a %U' /home/replay /home/replay/d12rv /var/tmp /var/tmp/d12rv-mm | paste -sd';')"
src1="deb [check-valid-until=no signed-by=$k] $1 bookworm main"
src2="deb [check-valid-until=no signed-by=$k] $2 bookworm-security main"
finale="printf '%s\n' 'deb [check-valid-until=no] $1 bookworm main' 'deb [check-valid-until=no] $2 bookworm-security main' > \"\$1/etc/apt/sources.list\""
echo "## C0 : mmdebstrap"
echo "$(mmdebstrap --version) ; $(apt-get --version | head -1) ; $(tar --version | head -1) ; SOURCE_DATE_EPOCH=$3 ; disque libre : $(df -BM --output=avail "$D" | tail -1)"
echo "sources : $src1 | $src2"
t=$(date +%s); r=0
# shellcheck disable=SC2016  # les $1 des crochets sont ceux de mmdebstrap (racine du chroot), pas ceux de ce script
SOURCE_DATE_EPOCH=$3 TMPDIR=$W mmdebstrap --mode=root --variant=buildd --format=tar \
  --customize-hook='for f in "$1"/var/cache/apt/archives/*.deb; do echo "deb-cache ${f##*/} $(sha256sum < "$f" | cut -c1-64)"; done' \
  --customize-hook='echo sbuild > "$1/etc/hostname"' \
  --customize-hook=': > "$1/etc/resolv.conf"' \
  --customize-hook="$finale" \
  bookworm "$D/bookworm-amd64.tar" "$src1" "$src2" > "$D/mm-chroot.log" 2>&1 < /dev/null || r=$?
echo "mmdebstrap : code $r en $(($(date +%s) - t)) s ; journal de mmdebstrap ($(wc -l < "$D/mm-chroot.log") lignes) :"
sed 's/^/  /' "$D/mm-chroot.log"
[ $r = 0 ] || { echo "KO   mmdebstrap : code $r"; exit 1; }
echo "hôtes des URL journalisées par mmdebstrap (relevé ; requêtes non comptées) :"
{ grep -oE 'https?://[^/ ]+' "$D/mm-chroot.log" || true; } | sort | uniq -c | sed 's/^/  /'
echo "## C1 : .deb du cache, comparés à la liste par sha256"
declare -A connu
while read -r _ _ _ h _; do connu[$h]=1; done < "$D/liste.txt"
n=0; hors=0
while read -r _ f h; do
  n=$((n + 1)); [ -n "${connu[$h]:-}" ] || { echo "KO   hors de la liste : $f $h"; hors=$((hors + 1)); }
done < <(grep '^deb-cache ' "$D/mm-chroot.log" | grep -v '\*\.deb ' || true)
if [ $n -gt 0 ] && [ $hors = 0 ]; then echo "OK   $n .deb au cache, tous dans la liste (nombre relevé, sans critère)"; else echo "KO   $n .deb, $hors hors de la liste"; ko=1; fi
echo "## C2 : archive comparée au chroot de la plateforme"
z=$(stat -c %s "$D/bookworm-amd64.tar"); c=$(sha256sum < "$D/bookworm-amd64.tar" | cut -c1-64)
echo "chroot : $z octets, sha256 $c"
if [ "$c" = "$4" ] && [ "$z" = "$5" ]; then echo "OK   identique au chroot de la plateforme"; else echo "KO   DIFFÉRENT du chroot de la plateforme ($5 octets, $4)"; ko=1; fi
echo "diagnostic : umask $(umask) ; etc/apt/sources.list du chroot bâti :"
tar -xOf "$D/bookworm-amd64.tar" ./etc/apt/sources.list | sed 's/^/  /'
tar -tf "$D/bookworm-amd64.tar" > "$D/noms.txt"
TZ=UTC tar --numeric-owner --full-time -tvf "$D/bookworm-amd64.tar" > "$D/detail.txt"
echo "listes gardées pour un diagnostic : noms $(wc -l < "$D/noms.txt") entrées (sha256 $(sha256sum < "$D/noms.txt" | cut -c1-16)…), détail sha256 $(sha256sum < "$D/detail.txt" | cut -c1-16)…"
echo "## C3 : paquets installés, comparés à la liste (contrôle T-12 de d12-t.sh)"
tar -xOf "$D/bookworm-amd64.tar" ./var/lib/dpkg/status > "$D/status"
awk 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; a = ""; st = ""
       for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10)
         if ($i ~ /^Architecture: /) a = substr($i, 15); if ($i ~ /^Status: /) st = substr($i, 9) }
       if (st == "install ok installed") print n, v, a}' "$D/status" | sort -u > "$D/installes.txt"
awk '{print $1, $2, $3}' "$D/liste.txt" | sort -u > "$D/liste-triplets.txt"
x=$(comm -3 "$D/installes.txt" "$D/liste-triplets.txt" | wc -l)
comm -3 "$D/installes.txt" "$D/liste-triplets.txt" | sed 's/^/  diff | /'
if [ "$x" = 0 ] && [ "$(wc -l < "$D/installes.txt")" = 141 ]; then echo "OK   141 paquets installés, égaux à la liste"; else echo "KO   différence symétrique $x, $(wc -l < "$D/installes.txt") installés"; ko=1; fi
echo "## C4 : témoin négatif (trousseau des clés retirées)"
m=""; for f in /usr/share/keyrings/debian-archive-removed-keys.gpg /usr/share/keyrings/debian-archive-removed-keys.pgp; do [ -s "$f" ] && { m=$f; break; }; done
[ -n "$m" ] || { m=$W/vide.gpg; : > "$m"; }
echo "trousseau du témoin : $m"
r=0; SOURCE_DATE_EPOCH=$3 TMPDIR=$W mmdebstrap --mode=root --variant=essential --format=tar \
  bookworm "$D/temoin.tar" "deb [check-valid-until=no signed-by=$m] $1 bookworm main" > "$D/mm-temoin.log" 2>&1 < /dev/null || r=$?
echo "mmdebstrap du témoin : code $r ; fin de son journal :"
tail -n 15 "$D/mm-temoin.log" | sed 's/^/  /'
if [ $r != 0 ] && grep -qiE 'NO_PUBKEY|not signed|signature|openpgp' "$D/mm-temoin.log"; then
  echo "OK   témoin refusé, sur la signature"
elif [ $r != 0 ]; then
  echo "KO   NON CONCLUANT : refus sans message de signature"; ko=1
else
  echo "KO   témoin ACCEPTÉ"; ko=1
fi
nettoyer
chmod 0644 "$D/bookworm-amd64.tar"
echo "gardés dans la VM : $(ls "$D" | paste -sd' ') ; disque libre : $(df -BM --output=avail "$D" | tail -1)"
if [ $ko = 0 ]; then echo "bilan : tout OK"; else echo "bilan : au moins un KO"; exit 1; fi
