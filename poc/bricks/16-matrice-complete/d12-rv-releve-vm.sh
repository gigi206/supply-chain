#!/usr/bin/env bash
# Brique 16, Debian 12, RV, envoi 1 : corps de l'étape releve, exécuté DANS sc-replay par d12-rv-domaine.sh (ssh, bash -s),
# compte replay, SANS sudo. Arguments : URL https de l'instantané main, sha256 attendu de son InRelease, URL https de
# l'instantané de sécurité, sha256 attendu. Seule écriture : /home/replay/d12rv-releve, créé ici, effacé à la fin (et par trap).
# Requêtes : snapshot.debian.org seul, en https ; une redirection suivie au plus, vers le même hôte seulement (geste de lire()
# de d12-releve.sh) ; sqv jugé sur son code de sortie (comme S6b, lignes 284 à 287) ; témoin jugé seulement si l'original est
# accepté et si l'altération change exactement un octet.
# Écart d'accord (lecture hors de la boîte de la question) : test -e des chemins de RV (V3).
set -uo pipefail
export LC_ALL=C
HOTE=snapshot.debian.org
ko=0
nettoyer() { if [ -d /home/replay/d12rv-releve ]; then find /home/replay/d12rv-releve -delete; fi; }
echo "## V1 système"
echo "$(hostname) ; $(. /etc/os-release; echo "$PRETTY_NAME") ; $(uname -r) ; $(nproc) vCPU ; $(free -m | awk '/Mem/ {print $2}') Mi ; compte $(id -un) ($(id -u))"
echo "## V2 restes de la 06 et de la 07d (lus, non touchés)"
for f in /home/replay/s6b/trixie-amd64.tar /home/replay/s6b/trixie-amd64-go.tar; do
  if [ -f "$f" ]; then echo "$f : $(stat -c '%s octets, %y' "$f")"; else echo "$f : absent"; fi
done
echo "contenu de /home/replay/s6b : $(ls -A /home/replay/s6b 2>&1 | paste -sd' ')"
echo "## V3 chemins de RV (attendus absents ; écart d'accord : lecture hors de la boîte)"
for c in /home/replay/d12rv /home/replay/d12rv-releve /var/tmp/d12rv-r4 /var/tmp/d12rv-mm; do
  if test -e "$c"; then echo "KO   $c présent"; ko=1; else echo "OK   $c absent"; fi
done
echo "## V4 Go du domaine"
echo "/opt/go1.26.10 : $(/opt/go1.26.10/go/bin/go version 2>&1) ; /usr/local/go : $(/usr/local/go/bin/go version 2>&1)"
echo "## V5 paquets du domaine"
dpkg-query -W -f='${Package}=${Version} ${db:Status-Abbrev}\n' apt debian-archive-keyring mmdebstrap sbuild libsbuild-perl uidmap \
  dpkg-dev gpgv sqv tar curl ca-certificates 2>&1
echo "## V7 disque"
df -BM --output=target,avail,size /home/replay /var/tmp | sed 's/^/  /'
echo "## V8 clé du domaine (présence seulement, jamais lue)"
for f in /home/replay/vsa/cosign.key /home/replay/vsa/cosign.pub /home/replay/vsa/mot-de-passe; do
  if test -s "$f"; then echo "présent, non lu : $f"; else echo "ABSENT : $f"; fi
done
echo "## V9 InRelease de bookworm depuis la VM, vérifiés par sqv"
d=/home/replay/d12rv-releve
mkdir "$d" || { echo "KO   $d non créé"; exit 1; }
trap nettoyer EXIT
: > "$d/curl-err"
k=/usr/share/keyrings/debian-archive-keyring.pgp
echo "$(sqv --version 2>&1 | head -1) ; trousseau $k : sha256 $(sha256sum < "$k" | cut -c1-64)"
requetes=0
lire() { # nom URL-https-de-l-instantané suite sha256-attendu
  local n=$1 u="$2/dists/$3/InRelease" a=$4 c l lh r x r1 r3 o
  o=$d/$n
  requetes=$((requetes + 1))
  read -r c l < <(curl -sS --proto '=https' --max-time 60 -o "$o" -w '%{http_code} %{redirect_url}\n' "$u" 2>> "$d/curl-err" || echo "000 -")
  case $c in
    3??)
      lh=${l#https://}; lh=${lh%%/*}
      if [ "${l#https://}" != "$l" ] && [ "$lh" = "$HOTE" ]; then
        echo "$n : $c vers le même hôte, suivie une fois : ${l#https://"$HOTE"}"
        requetes=$((requetes + 1))
        read -r c l < <(curl -sS --proto '=https' --max-time 60 -o "$o" -w '%{http_code} %{redirect_url}\n' "$l" 2>> "$d/curl-err" || echo "000 -")
      else
        echo "KO   $n : $c vers l'hôte ${lh:-?}, non suivie"; ko=1; return
      fi ;;
  esac
  [ "$c" = 200 ] || { echo "KO   $n : code final $c"; ko=1; return; }
  x=$(sha256sum < "$o" | cut -c1-64)
  if [ "$x" = "$a" ]; then echo "OK   $n : sha256 égal à la pipeline signée (${a:0:8})"; else echo "KO   $n : sha256 $x (attendu $a)"; ko=1; fi
  r1=0; sqv --keyring "$k" --cleartext -n 1 --output "$o.message-1" "$o" > "$o.sortie-1" 2>&1 < /dev/null || r1=$?
  r3=0; sqv --keyring "$k" --cleartext -n 3 --output "$o.message-3" "$o" > "$o.sortie-3" 2>&1 < /dev/null || r3=$?
  echo "sqv -n 1 sur $n : code $r1 ; sortie :"; sed 's/^/  /' "$o.sortie-1"
  echo "sqv -n 3 sur $n : code $r3 (relevé, sans critère) ; sortie :"; sed 's/^/  /' "$o.sortie-3"
  if [ "$r1" != 0 ]; then echo "KO   $n refusé par sqv -n 1 ; témoin non jugé"; ko=1; return; fi
  echo "OK   $n accepté par sqv -n 1"
  r=0
  python3 -I - "$o" "$o.altere" <<'EOP' || r=$?
import sys
b = open(sys.argv[1], "rb").read()
i = b.index(b"\nDate: ") + 7
while not chr(b[i]).isdigit():
    i += 1
open(sys.argv[2], "wb").write(b[:i] + str((int(chr(b[i])) + 1) % 10).encode() + b[i + 1:])
EOP
  x=$(cmp -l "$o" "$o.altere" 2> /dev/null | wc -l)
  if [ "$r" != 0 ] || [ "$x" != 1 ]; then echo "KO   témoin $n non construit (python $r ; $x octet(s) changé(s))"; ko=1; return; fi
  echo "témoin $n : 1 octet changé ; $(grep -m1 '^Date:' "$o.altere")"
  r=0; sqv --keyring "$k" --cleartext -n 1 --output "$o.message-altere" "$o.altere" > /dev/null 2>&1 < /dev/null || r=$?
  if [ "$r" != 0 ]; then echo "OK   témoin $n refusé par sqv (code $r)"; else echo "KO   témoin $n accepté par sqv"; ko=1; fi
}
lire main "$1" bookworm "$2"
lire securite "$3" bookworm-security "$4"
echo "requêtes : $requetes, toutes vers $HOTE ; lignes d'erreur de curl : $(wc -l < "$d/curl-err" 2> /dev/null || echo 0)"
sed 's/^/  curl : /' "$d/curl-err" 2> /dev/null || true
trap - EXIT
if nettoyer && [ ! -e /home/replay/d12rv-releve ]; then echo "OK   /home/replay/d12rv-releve effacé"; else echo "KO   /home/replay/d12rv-releve non effacé"; ko=1; fi
exit $ko
