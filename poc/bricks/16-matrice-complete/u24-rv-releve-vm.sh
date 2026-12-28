#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, RV : corps de l'étape releve, exécuté DANS sc-replay par u24-rv-domaine.sh (ssh, bash -s), compte replay,
# SANS sudo. Arguments : instantané d'Ubuntu (https), sha256 attendus des InRelease de noble et de noble-security.
# Seule écriture : /home/replay/u24rv-releve, créé ici, effacé à la fin (et par trap). Requêtes : snapshot.ubuntu.com seul, en
# https, sans suivi de redirection. Témoin : le trousseau Debian de la VM doit refuser les deux InRelease.
set -uo pipefail
export LC_ALL=C
ko=0
nettoyer() { if [ -d /home/replay/u24rv-releve ]; then find /home/replay/u24rv-releve -delete; fi; }
juge() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; ko=1; fi; }
echo "## V1 système"
echo "$(hostname) ; $(. /etc/os-release; echo "$PRETTY_NAME") ; $(uname -r) ; $(nproc) vCPU ; $(free -m | awk '/Mem/ {print $2}') Mi ; compte $(id -un) ($(id -u)) ; $(date -u +%FT%TZ)"
echo "## V2 restes des rejeux précédents (tailles seulement)"
du -sm /home/replay/s6b /home/replay/d12rv 2> /dev/null | sed 's/^/  /'
echo "## V3 chemins de RV"
for c in /home/replay/u24rv /home/replay/u24rv-releve /var/tmp/u24rv-r4 /var/tmp/u24rv-mm; do
  if test -e "$c"; then echo "KO   $c présent"; ko=1; else echo "OK   $c absent"; fi
done
echo "## V4 Go du domaine"
juge "/opt/go1.26.10" "$(/opt/go1.26.10/go/bin/go version 2>&1)" "go version go1.26.10 linux/amd64"
echo "## V5 paquets du domaine"
dpkg-query -W -f='${Package}=${Version} ${db:Status-Abbrev}\n' apt debian-archive-keyring ubuntu-keyring ubuntu-archive-keyring mmdebstrap \
  sbuild libsbuild-perl uidmap dpkg-dev sqv tar xz-utils curl ca-certificates 2>&1
juge "mmdebstrap" "$(mmdebstrap --version 2>&1)" "mmdebstrap 1.5.7"
for c in xz dpkg-deb unshare oras cosign sqv; do command -v "$c" > /dev/null && echo "OK   $c présent" || { echo "KO   $c absent"; ko=1; }; done
echo "## V6 disque"
df -BM --output=target,avail,size /home/replay /var/tmp | sed 's/^/  /'
l=$(df -BM --output=avail /home/replay | tail -1 | tr -dc 0-9)
if [ "$l" -ge 6000 ]; then echo "OK   place libre : $l Mo (6 000 au moins)"; else echo "KO   place libre : $l Mo (6 000 au moins)"; ko=1; fi
echo "## V7 clé du domaine (présence seulement, jamais lue)"
for f in /home/replay/vsa/cosign.key /home/replay/vsa/cosign.pub /home/replay/vsa/mot-de-passe; do
  if test -s "$f"; then echo "OK   présent, non lu : $f"; else echo "KO   absent : $f"; ko=1; fi
done
echo "## V8 InRelease d'Ubuntu lus depuis la VM"
d=/home/replay/u24rv-releve
mkdir "$d" || { echo "KO   $d non créé"; exit 1; }
trap nettoyer EXIT
k=/usr/share/keyrings/debian-archive-keyring.pgp
lire() { # suite sha256
  local c r=0
  c=$(curl -q -sS --proto '=https' --max-time 60 -o "$d/$1" -w '%{http_code}' "$i/dists/$1/InRelease" 2> "$d/err") || c="000 $(head -c 160 "$d/err" | tr '\n' ' ')"
  juge "$1 : code" "$c" 200
  juge "$1 : sha256" "$(sha256sum < "$d/$1" 2> /dev/null | cut -c1-64)" "$2"
  sqv --keyring "$k" --cleartext --output "$d/$1.message" "$d/$1" > "$d/$1.sortie" 2>&1 < /dev/null || r=$?
  if [ "$r" != 0 ] && grep -q '^Missing key' "$d/$1.sortie"; then echo "OK   témoin : $1 refusé par le trousseau Debian (clé absente)"
  else echo "KO   témoin : $1, sqv en code $r : $(head -c 160 "$d/$1.sortie" | tr '\n' ' ')"; ko=1; fi
}
i=$1
lire noble "$2"
lire noble-security "$3"
trap - EXIT
if nettoyer && [ ! -e /home/replay/u24rv-releve ]; then echo "OK   /home/replay/u24rv-releve effacé"; else echo "KO   /home/replay/u24rv-releve non effacé"; ko=1; fi
if [ $ko = 0 ]; then echo "bilan : tout OK"; else echo "bilan : au moins un KO"; fi
exit $ko
