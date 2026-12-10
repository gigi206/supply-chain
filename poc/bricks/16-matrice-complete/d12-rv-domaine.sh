#!/usr/bin/env bash
# Brique 16, Debian 12, RV (rejeu de ca044da7 dans sc-replay et VSA), envoi 1 : demarrer puis releve.
# Accord du propriétaire : « Lancer l'envoi 1 (Reco.) », question 2026-12-10T16:07:10Z, réponse 16:07:18Z.
# Dessin et prédictions RV-1 à RV-8 : resultats/d12-rv-dessin.md (c6546f11).
# Modèle : poc/bricks/07d-deb-go126/rejeu-go-releve.sh (demarrer, releve), et la forme V4b et l'étape sqv de
# poc/bricks/06-deb-sbuild/s6b.sh (lignes 236 à 300). Les fichiers de la 07d et de la 06 ne sont pas touchés.
#   demarrer  virsh sur l'hôte : net-info, domstate, list --name, domid des VM sc-*, net-list --name ; net-start du réseau
#             supply-chain-replay s'il est inactif ; start de sc-replay si elle est arrêtée ; dominfo (autostart). Attente du ssh
#             (clé et known_hosts du domaine de la 10, StrictHostKeyChecking=yes), 180 s au plus. La VM reste démarrée.
#   releve    un ssh en compte replay, SANS sudo. Lit : système, disque, paquets, Go, présence de la clé de VSA (test -s, jamais
#             lue), contenu de ~/s6b, absence des chemins de RV. Depuis la VM : InRelease de bookworm (main) et de
#             bookworm-security, lus sur snapshot.debian.org (curl, http et https seulement, 5 redirections au plus), sha256
#             comparés à la pipeline signée, vérifiés par sqv avec le trousseau de la VM ; témoin : copie altérée refusée.
#             Seule écriture : /home/replay/d12rv-releve, créé puis effacé (find -delete, chemin littéral).
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/d12-rv-domaine.sh <demarrer|releve>
#   journal : resultats/d12-rv-<étape>.log, refusé s'il existe. Adresses masquées dans le journal.
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
R=$h/resultats
P=$h/debian12/pipelines/builder-sbuild.signee.yaml
VM=sc-replay NET=supply-chain-replay
VM_IP=$(sed -n 's/^VM_IP=//p' "$h/../10-independent-replay/replay.sh")
[[ $VM_IP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "REFUS : VM_IP illisible dans replay.sh de la 10" >&2; exit 1; }
SSH_DIR=$HOME/.cache/supply-chain-poc/10/ssh
SSH_OPTS=(-i "$SSH_DIR/id_ed25519" -o IdentitiesOnly=yes -o UserKnownHostsFile="$SSH_DIR/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=5)
v() { virsh -c qemu:///system "$@"; }
sur() { ssh "${SSH_OPTS[@]}" "replay@$VM_IP" "$@"; }
param() { awk -v n="$1" '$0 ~ "- name: " n "$" {getline; sub(/.*value: /, ""); print; exit}' "$P"; }

etat() {
  echo "## $1 : réseau $NET $(v net-info "$NET" | awk '/^Active/ {print $2}') ; VM $VM $(v domstate "$VM") ; autostart $(v dominfo "$VM" | awk '/^Autostart/ {print $2}')"
  echo "## VM du PoC $1 : $(v list --name | grep -E '^sc-' | while read -r n; do printf '%s=%s ' "$n" "$(v domid "$n")"; done)"
}

etape_demarrer() {
  etat avant
  # grep sans -q : il lit toute la sortie de virsh (pas de SIGPIPE pris pour « absent » sous pipefail)
  v net-list --name | grep -x "$NET" > /dev/null || v net-start "$NET"
  v list --name | grep -x "$VM" > /dev/null || v start "$VM"
  local debut=$SECONDS
  for _ in $(seq 90); do sur true 2> /dev/null && break; sleep 2; done
  sur true && echo "OK   ssh de $VM joignable avec la clé d'hôte attendue, $((SECONDS - debut)) s après le démarrage" \
    || { echo "KO   ssh de $VM injoignable"; exit 1; }
  etat après
}

etape_releve() {
  local im is sm ss
  im=$(param instantane-chroot) sm=$(param inrelease-chroot) is=$(param instantane-securite) ss=$(param inrelease-securite)
  [[ $im == http://snapshot.debian.org/archive/debian/* && $is == http://snapshot.debian.org/archive/debian-security/* ]] \
    || { echo "REFUS : instantanés illisibles dans $P"; exit 1; }
  [[ $sm =~ ^[0-9a-f]{64}$ && $ss =~ ^[0-9a-f]{64}$ ]] || { echo "REFUS : sha256 des InRelease illisibles dans $P"; exit 1; }
  echo "attendus (pipeline signée) : main $im ${sm:0:8} ; sécurité $is ${ss:0:8}"
  sur bash -s "$im" "$sm" "$is" "$ss" <<'EOS'
set -uo pipefail
export LC_ALL=C
ko=0
echo "## V1 système"
echo "$(hostname) ; $(. /etc/os-release; echo "$PRETTY_NAME") ; $(uname -r) ; $(nproc) vCPU ; $(free -m | awk '/Mem/ {print $2}') Mi ; compte $(id -un) ($(id -u))"
echo "## V2 restes de la 06 et de la 07d (lus, non touchés)"
for f in /home/replay/s6b/trixie-amd64.tar /home/replay/s6b/trixie-amd64-go.tar; do
  if [ -f "$f" ]; then echo "$f : $(stat -c '%s octets' "$f"), sha256 $(sha256sum < "$f" | cut -c1-64)"; else echo "$f : absent"; fi
done
echo "contenu de /home/replay/s6b : $(ls -A /home/replay/s6b 2>&1 | paste -sd' ')"
echo "## V3 chemins de RV (attendus absents)"
for d in /home/replay/d12rv /home/replay/d12rv-releve /var/tmp/d12rv-r4 /var/tmp/d12rv-mm; do
  if test -e "$d"; then echo "KO   $d présent"; ko=1; else echo "OK   $d absent"; fi
done
echo "## V4 Go du domaine"
echo "/opt/go1.26.10 : $(/opt/go1.26.10/go/bin/go version 2>&1) ; /usr/local/go : $(/usr/local/go/bin/go version 2>&1)"
echo "## V5 paquets du domaine"
dpkg-query -W -f='${Package}=${Version} ${db:Status-Abbrev}\n' apt debian-archive-keyring mmdebstrap sbuild libsbuild-perl uidmap dpkg-dev gpgv sqv tar curl 2>&1
echo "cosign : $(cosign version 2>&1 | awk '/GitVersion/ {print $2}')"
echo "## V6 espace de noms sans privilège"
echo "unshare -r : uid $(unshare -r id -u 2>&1) ; unshare -rn : $(unshare -rn sh -c 'ip -o link 2>/dev/null | wc -l' 2>&1) interface(s)"
echo "## V7 disque"
df -BM --output=target,avail,size /home/replay /var/tmp | sed 's/^/  /'
echo "## V8 clé du domaine (présence seulement, jamais lue)"
for f in /home/replay/vsa/cosign.key /home/replay/vsa/cosign.pub /home/replay/vsa/mot-de-passe; do test -s "$f" && echo "présent, non lu : $f" || echo "ABSENT : $f"; done
echo "## V9 InRelease de bookworm depuis la VM (forme V4b de S6b), vérifiés par sqv"
d=/home/replay/d12rv-releve
mkdir "$d" || { echo "KO   $d non créé"; exit 1; }
k=/usr/share/keyrings/debian-archive-keyring.pgp
echo "$(sqv --version 2>&1) ; trousseau $k : sha256 $(sha256sum < "$k" | cut -c1-64)"
lire() { # nom URL-de-l-instantané suite sha256-attendu
  local n=$1 u=$2 s=$3 a=$4 r x
  r=0; curl -fsSL --proto-redir =http,https --max-redirs 5 --max-time 60 -w "$n : HTTP %{http_code} ; %{num_redirects} redirection(s) ; URL finale %{url_effective}\n" \
    -o "$d/$n" "$u/dists/$s/InRelease" || r=$?
  echo "curl $n : code $r"
  [ $r = 0 ] || { echo "KO   $n non lu"; ko=1; return; }
  x=$(sha256sum < "$d/$n" | cut -c1-64)
  [ "$x" = "$a" ] && echo "OK   $n : sha256 égal à la pipeline signée (${a:0:8})" || { echo "KO   $n : sha256 $x (attendu $a)"; ko=1; }
  for m in 1 3; do
    r=0; sqv --keyring "$k" --cleartext -n "$m" --output "$d/$n.message-$m" "$d/$n" > "$d/$n.sortie-$m" 2>&1 < /dev/null || r=$?
    echo "sqv -n $m sur $n : code $r ; sortie :"; sed 's/^/  /' "$d/$n.sortie-$m"
  done
  python3 -I - "$d/$n" "$d/$n.altere" <<'EOP'
import sys
b = open(sys.argv[1], "rb").read()
i = b.index(b"\nDate: ") + 7
while not chr(b[i]).isdigit():
    i += 1
open(sys.argv[2], "wb").write(b[:i] + str((int(chr(b[i])) + 1) % 10).encode() + b[i + 1:])
EOP
  echo "témoin $n : $(cmp -l "$d/$n" "$d/$n.altere" | wc -l) octet(s) changé(s) ; $(grep -m1 '^Date:' "$d/$n.altere")"
  r=0; sqv --keyring "$k" --cleartext -n 1 --output "$d/$n.message-altere" "$d/$n.altere" > /dev/null 2>&1 < /dev/null || r=$?
  [ $r != 0 ] && echo "OK   témoin $n refusé par sqv (code $r)" || { echo "KO   témoin $n accepté par sqv"; ko=1; }
}
lire main "$1" bookworm "$2"
lire securite "$3" bookworm-security "$4"
grep -q . "$d/main.message-1" 2> /dev/null && echo "OK   main accepté par sqv -n 1" || { echo "KO   main refusé par sqv -n 1"; ko=1; }
grep -q . "$d/securite.message-1" 2> /dev/null && echo "OK   sécurité accepté par sqv -n 1" || { echo "KO   sécurité refusé par sqv -n 1"; ko=1; }
find /home/replay/d12rv-releve -delete && echo "OK   /home/replay/d12rv-releve effacé" || { echo "KO   /home/replay/d12rv-releve non effacé"; ko=1; }
exit $ko
EOS
}

e=${1:-}
case $e in demarrer|releve) ;; *) echo "usage : $0 <demarrer|releve>" >&2; exit 2 ;; esac
L=$R/d12-rv-$e.log
[ ! -e "$L" ] || { echo "REFUS : $L existe (renommer en -passageN avant de relancer)" >&2; exit 1; }
IP_RE=$(sed 's/\./\\./g' <<< "$VM_IP")
{
  echo "# d12-rv-domaine.sh $e, $(date -u '+%Y-%m-%dT%H:%M:%SZ'), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  # pas de « || » autour du sous-shell : set -e y resterait sans effet
  set +e
  ( set -e; "etape_$e" ) 2>&1
  rc=$?
  set -e
  echo "# fin $(date -u '+%Y-%m-%dT%H:%M:%SZ'), code $rc"
  exit $rc
} | sed -u -e "s#$IP_RE#[IP de sc-replay]#g" -e "s#$HOME#~#g" -e 's#[A-Za-z0-9._%+-]\+@[A-Za-z0-9.-]\+\.[A-Za-z]\{2,\}#[adresse masquée]#g' | tee "$L"
exit "${PIPESTATUS[0]}"
