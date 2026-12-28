#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, RV : corps de l'étape chroot, exécuté DANS sc-replay en root (ssh replay, sudo bash -s) par
# u24-rv-racine.sh. Modèle : d12-rv-chroot-vm.sh ; recette noble de la plateforme (ubuntu2404/racine-debian13/taches/
# construire-builder.signee.yaml). Arguments : instantané, SOURCE_DATE_EPOCH du chroot, sha256 et taille attendus du chroot sans Go,
# sha256 du paquet ubuntu-keyring. Écritures : /home/replay/u24rv ; /var/tmp/u24rv-mm et temoin.tar effacés (chemins littéraux, trap).
# Écarts voulus avec la plateforme : https vers l'instantané au lieu d'un miroir file:// (donc ni file-mirror-automount ni rmdir), et
# un crochet de plus, qui lit le cache d'apt.
set -euo pipefail
export LC_ALL=C
umask 022
ko=0
D=/home/replay/u24rv
W=/var/tmp/u24rv-mm
nettoyer() { rm -rf --one-file-system -- /var/tmp/u24rv-mm /home/replay/u24rv/temoin.tar; }
trap 'nettoyer; chown -R replay:replay /home/replay/u24rv' EXIT
nettoyer
[ -s "$D/liste.txt" ] || { echo "REFUS : $D/liste.txt absente"; exit 1; }
[ ! -e "$D/noble-amd64.tar" ] || { echo "REFUS : $D/noble-amd64.tar existe déjà"; exit 1; }
mkdir -p /var/tmp/u24rv-mm
echo "## trousseau d'Ubuntu : paquet ubuntu-keyring, sha256 fixé par la liste versionnée"
[ "$(sha256sum < "$D/ubuntu-keyring.deb" | cut -c1-64)" = "$5" ] && echo "OK   ubuntu-keyring.deb : ${5:0:8}" || { echo "KO   ubuntu-keyring.deb différent de la liste"; exit 1; }
dpkg-deb -x "$D/ubuntu-keyring.deb" "$W/trousseau"
K=$W/trousseau/etc/apt/trusted.gpg.d
echo "trousseau : $(cd "$K" && sha256sum -- *.gpg | awk '{print $2, substr($1, 1, 16)}' | paste -sd';')"
src1="deb [check-valid-until=no] $1 noble main universe"
src2="deb [check-valid-until=no] $1 noble-security main universe"
finale="printf '%s\n' '$src1' '$src2' > \"\$1/etc/apt/sources.list\""
echo "## C0 : mmdebstrap"
echo "$(mmdebstrap --version) ; $(apt-get --version | head -1) ; $(tar --version | head -1) ; SOURCE_DATE_EPOCH=$2 ; disque libre : $(df -BM --output=avail "$D" | tail -1)"
t=$(date +%s); r=0
# shellcheck disable=SC2016  # les $1 des crochets sont ceux de mmdebstrap (racine du chroot), pas ceux de ce script
SOURCE_DATE_EPOCH=$2 TMPDIR=$W mmdebstrap --mode=root --variant=buildd --format=tar --skip=output/dev --keyring="$K" \
  --customize-hook='for f in "$1"/var/cache/apt/archives/*.deb; do echo "deb-cache ${f##*/} $(sha256sum < "$f" | cut -c1-64)"; done' \
  --customize-hook='echo sbuild > "$1/etc/hostname"' \
  --customize-hook=': > "$1/etc/resolv.conf"' \
  --customize-hook="$finale" \
  noble "$D/noble-amd64.tar" "$src1" "$src2" > "$D/mm-chroot.log" 2>&1 < /dev/null || r=$?
echo "mmdebstrap : code $r en $(($(date +%s) - t)) s ; journal de mmdebstrap ($(wc -l < "$D/mm-chroot.log") lignes, 200 dernières) :"
tail -n 200 "$D/mm-chroot.log" | sed 's/^/  /'
[ $r = 0 ] || { echo "KO   mmdebstrap : code $r"; exit 1; }
echo "hôtes des URL journalisées par mmdebstrap (relevé ; requêtes non comptées) :"
{ grep -oE 'https?://[^/ ]+' "$D/mm-chroot.log" || true; } | sort | uniq -c | sed 's/^/  /'
echo "## C1 : .deb du cache, comparés à la liste par sha256"
declare -A connu
while read -r _ _ _ x _; do connu[$x]=1; done < "$D/liste.txt"
n=0; hors=0
while read -r _ f x; do
  n=$((n + 1)); [ -n "${connu[$x]:-}" ] || { echo "KO   hors de la liste : $f $x"; hors=$((hors + 1)); }
done < <(grep '^deb-cache ' "$D/mm-chroot.log" | grep -v '\*\.deb ' || true)
if [ $n -gt 0 ] && [ $hors = 0 ]; then echo "OK   $n .deb au cache, tous dans la liste (nombre relevé, sans critère)"; else echo "KO   $n .deb, $hors hors de la liste"; ko=1; fi
echo "## C2 : archive comparée au chroot de la plateforme"
z=$(stat -c %s "$D/noble-amd64.tar"); c=$(sha256sum < "$D/noble-amd64.tar" | cut -c1-64)
echo "chroot : $z octets, sha256 $c"
if [ "$c" = "$3" ] && [ "$z" = "$4" ]; then echo "OK   identique au chroot de la plateforme"; else echo "KO   DIFFÉRENT du chroot de la plateforme ($4 octets, $3)"; ko=1; fi
echo "diagnostic : etc/apt/sources.list du chroot bâti :"
tar -xOf "$D/noble-amd64.tar" ./etc/apt/sources.list | sed 's/^/  /'
tar -tf "$D/noble-amd64.tar" > "$D/noms.txt"
TZ=UTC tar --numeric-owner --full-time -tvf "$D/noble-amd64.tar" > "$D/detail.txt"
echo "listes gardées pour un diagnostic : noms $(wc -l < "$D/noms.txt") entrées (sha256 $(sha256sum < "$D/noms.txt" | cut -c1-16)…), détail sha256 $(sha256sum < "$D/detail.txt" | cut -c1-16)…"
echo "## C3 : paquets installés, comparés à la liste"
tar -xOf "$D/noble-amd64.tar" ./var/lib/dpkg/status > "$D/status"
awk 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; a = ""; st = ""
       for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10)
         if ($i ~ /^Architecture: /) a = substr($i, 15); if ($i ~ /^Status: /) st = substr($i, 9) }
       if (st == "install ok installed") print n, v, a}' "$D/status" | sort -u > "$D/installes.txt"
awk '{print $1, $2, $3}' "$D/liste.txt" | sort -u > "$D/liste-triplets.txt"
x=$(comm -3 "$D/installes.txt" "$D/liste-triplets.txt" | wc -l)
comm -3 "$D/installes.txt" "$D/liste-triplets.txt" | sed 's/^/  diff | /'
i=$(wc -l < "$D/installes.txt")
if [ "$x" = 0 ] && [ "$i" = "$(wc -l < "$D/liste.txt")" ]; then echo "OK   $i paquets installés, égaux à la liste"; else echo "KO   différence symétrique $x, $i installés"; ko=1; fi
echo "## C4 : ./dev vide"
dv=$(tar -tf "$D/noble-amd64.tar" | awk '$0 == "./dev" || $0 == "./dev/" {d++} /^\.\/dev\/./ {s++} END {print d + 0, s + 0}')
if [ "$dv" = "1 0" ]; then echo "OK   ./dev : dossier présent, 0 entrée dessous"; else echo "KO   ./dev : $dv (attendu : 1 0)"; ko=1; fi
echo "## C5 : témoin négatif (trousseau Debian de la VM)"
r=0; SOURCE_DATE_EPOCH=$2 TMPDIR=$W mmdebstrap --mode=root --variant=essential --format=tar --keyring=/usr/share/keyrings/debian-archive-keyring.gpg \
  noble "$D/temoin.tar" "$src1" > "$D/mm-temoin.log" 2>&1 < /dev/null || r=$?
echo "mmdebstrap du témoin : code $r ; fin de son journal :"
tail -n 15 "$D/mm-temoin.log" | sed 's/^/  /'
if [ $r != 0 ] && grep -qiE 'NO_PUBKEY|Missing key|not signed' "$D/mm-temoin.log"; then echo "OK   témoin refusé, sur la clé"
elif [ $r != 0 ]; then echo "KO   NON CONCLUANT : refus sans message de clé"; ko=1
else echo "KO   témoin ACCEPTÉ"; ko=1; fi
nettoyer
chmod 0644 "$D/noble-amd64.tar"
echo "gardés dans la VM : $(ls "$D" | paste -sd' ') ; disque libre : $(df -BM --output=avail "$D" | tail -1)"
if [ $ko = 0 ]; then echo "bilan : tout OK"; else echo "bilan : au moins un KO"; exit 1; fi
