#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon T : mesure locale de la cause probable de la coupure du banc (passage 1, 18/12) : debconf
# attend-il une réponse pour tzdata quand l'entrée de apt-get install est un tube jamais fermé ? Hors réseau (unshare -n), hors
# cluster ; racines neuves de la couche 245c91b0 (cache 16/u24-i), .deb de l'amorce de L1 revérifiés (cache 16/u24-l1/paquets).
#   A : commande de la copie (apt-get install -y --no-install-recommends), sans DEBIAN_FRONTEND, entrée = tube tenu ouvert, 90 s
#   B : même entrée, DEBIAN_FRONTEND=noninteractive en préfixe de la seule commande, 180 s
# Lecture écrite d'avance : A = 124 et B = 0 → mécanisme et remède mesurés (reste non mesuré : l'entrée d'un exec sans -i sous
# Kata) ; A = 0 → hypothèse tombée, cause propre à l'invité.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/u24-t-debconf.sh   (journal : resultats/u24-t-debconf.log)
set -uo pipefail
export LC_ALL=C
R=$(cd "$(dirname "$0")" && pwd)
C16=$HOME/.cache/supply-chain-poc/16
W=$C16/u24-t/debconf
COUCHE_ID=245c91b0e5fdf53496508e0512203aedfb2d8e88a84e17c78745832cfec9fa71
COUCHE=$C16/u24-i/oci/blobs/sha256/$COUCHE_ID
P=$C16/u24-l1/paquets
LAM=$R/ubuntu2404/amorce-noble.txt
J=$R/resultats/u24-t-debconf.log
KO=0
attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)"; KO=$((KO + 1)); }; }

essai() { # nom délai préfixe…
  local n=$1 d=$2 rac; shift 2
  rac=$W/racine-$n
  mkdir "$rac"
  unshare --map-auto --map-root-user tar -xf "$COUCHE" -C "$rac" --exclude='./dev/*' --exclude='dev/*' || { echo "KO   extraction $n"; KO=$((KO + 1)); return; }
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'r=$1; p=$2; d=$3; shift 3
    mkdir -p "$r/dev" "$r/proc" "$r/paquets"
    mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    mount --bind "$p" "$r/paquets"; mount -o remount,bind,ro "$r/paquets"
    echo "interfaces de l espace : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
    mkfifo /tmp/entree-$$; exec 3<> /tmp/entree-$$
    t=$(date +%s)
    timeout "$d" chroot "$r" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root TMPDIR=/tmp "$@" <&3
    rc=$?
    echo "code de la commande : $rc en $(($(date +%s) - t)) s ; entrée : tube tenu ouvert"
    exit $rc' _ "$rac" "$P" "$d" "$@" "${FICHIERS[@]}" > "$W/$n.out" 2>&1
  echo "## essai $n ($*) :"
  grep -E '^interfaces|^code de la commande|newly installed|frontend|Geographic area|Please select|Configuring tzdata' "$W/$n.out" | head -n 20 | sed 's/^/  | /'
  echo "  tzdata dans status : $(awk 'BEGIN {RS = ""} /\nPackage: tzdata\n|^Package: tzdata\n/ {match($0, /Status: [^\n]*/); print substr($0, RSTART + 8, RLENGTH - 8)}' "$rac/var/lib/dpkg/status")"
  echo "  /etc/timezone : $(cat "$rac/etc/timezone" 2> /dev/null || echo absent) ; /etc/localtime -> $(readlink "$rac/etc/localtime" 2> /dev/null || echo absent)"
  CODE=$(sed -n 's/^code de la commande : \([0-9]*\) .*/\1/p' "$W/$n.out")
}

{
  echo "# u24-t-debconf.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$R" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  [ ! -e "$W" ] || { echo "existe déjà : $W"; exit 1; }
  mkdir -p "$W"
  attendu "couche : sha256 égal à son nom" "$(sha256sum < "$COUCHE" | cut -c1-64)" "$COUCHE_ID"
  FICHIERS=(); ok=0
  while read -r _ _ _ h _ c; do
    f=$P/${c##*/}
    [ "$(sha256sum < "$f" | cut -c1-64)" = "$h" ] && ok=$((ok + 1))
    FICHIERS+=("/paquets/${c##*/}")
  done < "$LAM"
  attendu ".deb de l'amorce revérifiés" "$ok" "$(wc -l < "$LAM")"
  [ "$KO" = 0 ] || { echo "arrêt : entrées non conformes"; exit 1; }
  essai a 90 apt-get install -y --no-install-recommends; ca=$CODE
  essai b 180 env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends; cb=$CODE
  echo "## lecture"
  if [ "$ca" = 124 ] && [ "$cb" = 0 ]; then echo "A = 124 et B = 0 : attente de debconf sur entrée ouverte et remède mesurés"
  elif [ "$ca" = 0 ]; then echo "A = 0 : hypothèse tombée (entrée ouverte sans effet) ; cause propre à l'invité"
  else echo "autre issue : A = $ca, B = $cb"; fi
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$J"
