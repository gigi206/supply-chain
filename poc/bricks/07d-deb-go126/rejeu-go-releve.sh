#!/usr/bin/env bash
# Brique 07d, étape 9 (rejeu de la 10 sur le deb 1.0.0-4 17cc214b) : état du domaine de rejeu avant d'écrire la copie de s6b.sh.
# Choix du propriétaire du 30/11/2026 (« Je valide les trois », 21:34:54Z) : invocation c8945ca4 ; go1.26.10 installé à part dans
# la VM (plus tard, accord nommé) ; relevé de la VM en lecture. Prédictions : resultats/e9-predictions.md, commitées avant.
#   demarrer  ACCORD NOMMÉ (action sur l'hôte et la VM) : réseau libvirt supply-chain-replay démarré s'il est inactif, VM sc-replay
#             démarrée si elle est arrêtée (commandes de etape_vm de replay.sh, sans rien définir ni réécrire) ; attente du ssh
#             avec la clé d'hôte versionnée dans le dossier du domaine (known_hosts inchangé).
#   arreter   ACCORD NOMMÉ (« Arrête-les », 30/11/2026 à 22:57:28Z, après la clôture de la 07d) : arrêt propre de sc-replay
#             (virsh shutdown, attente 120 s au plus, SANS destroy de repli : KO si elle tourne encore), puis net-destroy du réseau
#             supply-chain-replay si la VM est arrêtée ; rien défini ni effacé, disque de la VM inchangé (go1.26.10 reste sous /opt).
#   releve    ACCORD (validé le 30/11) : ssh en compte replay, SANS sudo, rien écrit dans la VM ; un seul ssh, sortie journalisée.
#             Clé du domaine : présence seulement (test -s), jamais lue.
# Usage (racine du dépôt) : bash poc/bricks/07d-deb-go126/rejeu-go-releve.sh <demarrer|releve|arreter>  (journal : resultats/e9-<étape>.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
VM=sc-replay NET=supply-chain-replay VM_IP=192.168.162.14
SSH_DIR=$HOME/.cache/supply-chain-poc/10/ssh
SSH_OPTS=(-i "$SSH_DIR/id_ed25519" -o IdentitiesOnly=yes -o UserKnownHostsFile="$SSH_DIR/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=5)
v() { virsh -c qemu:///system "$@"; }
sur() { ssh "${SSH_OPTS[@]}" "replay@$VM_IP" "$@"; }

etape_demarrer() {
  echo "## avant : réseau $NET $(v net-info "$NET" | awk '/^Active/ {print $2}') ; VM $VM $(v domstate "$VM")"
  echo "## VM du PoC avant : $(v list --name | grep -E '^sc-' | while read -r n; do printf '%s=%s ' "$n" "$(v domid "$n")"; done)"
  v net-list --name | grep -qx "$NET" || v net-start "$NET"
  v list --name | grep -qx "$VM" || v start "$VM"
  local debut=$SECONDS
  for _ in $(seq 90); do sur true 2> /dev/null && break; sleep 2; done
  sur true && echo "OK   ssh de $VM ($VM_IP) joignable avec la clé d'hôte attendue, $((SECONDS - debut)) s après le démarrage" \
    || { echo "KO   ssh de $VM injoignable"; exit 1; }
  echo "## après : réseau $NET $(v net-info "$NET" | awk '/^Active/ {print $2}') ; VM $VM $(v domstate "$VM") ; autostart $(v dominfo "$VM" | awk '/^Autostart/ {print $2}')"
  echo "## VM du PoC après : $(v list --name | grep -E '^sc-' | while read -r n; do printf '%s=%s ' "$n" "$(v domid "$n")"; done)"
}

etape_arreter() {
  echo "## avant : réseau $NET $(v net-info "$NET" | awk '/^Active/ {print $2}') ; VM $VM $(v domstate "$VM") ; autostart $(v dominfo "$VM" | awk '/^Autostart/ {print $2}')"
  echo "## VM du PoC avant : $(v list --name | grep -E '^sc-' | while read -r n; do printf '%s=%s ' "$n" "$(v domid "$n")"; done)"
  v list --name | grep -qx "$VM" && v shutdown "$VM"
  local debut=$SECONDS
  for _ in $(seq 60); do v list --name | grep -qx "$VM" || break; sleep 2; done
  if v list --name | grep -qx "$VM"; then echo "KO   $VM tourne encore après $((SECONDS - debut)) s : réseau laissé actif, rien forcé"; exit 1; fi
  echo "OK   $VM arrêtée $((SECONDS - debut)) s après la demande"
  v net-list --name | grep -qx "$NET" && v net-destroy "$NET"
  echo "## après : réseau $NET $(v net-info "$NET" | awk '/^Active/ {print $2}') ; VM $VM $(v domstate "$VM") ; autostart $(v dominfo "$VM" | awk '/^Autostart/ {print $2}')"
  echo "## VM du PoC après : $(v list --name | grep -E '^sc-' | while read -r n; do printf '%s=%s ' "$n" "$(v domid "$n")"; done)"
}

etape_releve() {
  sur bash -s <<'EOS'
set -uo pipefail
export LC_ALL=C
echo "## V1 système"
echo "$(hostname) ; $(. /etc/os-release; echo "$PRETTY_NAME") ; $(uname -r) ; $(nproc) vCPU ; $(free -m | awk '/Mem/ {print $2}') Mi ; compte $(id -un) ($(id -u))"
echo "## V2 chroot de la 06 dans le domaine"
for f in /home/replay/s6b/trixie-amd64.tar /home/replay/s6b/trixie-amd64-go.tar; do
  if [ -f "$f" ]; then echo "$f : $(stat -c '%s octets, %a %U, %y' "$f"), sha256 $(sha256sum < "$f" | cut -c1-64)"; else echo "$f : absent"; fi
done
echo "contenu de /home/replay/s6b : $(ls -A /home/replay/s6b 2>&1 | paste -sd' ')"
echo "dossiers de travail : $(for d in /home/replay/s6b/r3 /home/replay/s6b/r4 /home/replay/s6b/r5 /var/tmp/s6b-r4 /var/tmp/s6b-mm; do printf '%s=%s ' "$d" "$(test -e "$d" && echo présent || echo absent)"; done)"
echo "## V3 outils de la racine"
echo "$(tar --version | head -1) ; $(gzip --version | head -1) ; $(gpgv --version 2>&1 | head -1) ; $(python3 --version 2>&1)"
echo "## V4 Go du domaine"
echo "/usr/local/go/VERSION : $(head -1 /usr/local/go/VERSION 2>&1) ; $(/usr/local/go/bin/go version 2>&1)"
echo "/opt : $(ls -A /opt 2>&1 | paste -sd' ') ; go1.26.10 ailleurs : $(ls -d /usr/local/go1.26.10 /opt/go1.26.10 2>/dev/null | paste -sd' ' || true)"
echo "## V5 paquets du domaine"
dpkg-query -W -f='${Package}=${Version} ${db:Status-Abbrev}\n' mmdebstrap sbuild libsbuild-perl uidmap dpkg-dev gpgv tar 2>&1
echo "cosign : $(cosign version 2>&1 | awk '/GitVersion/ {print $2}') ; $(oras version 2>&1 | head -1)"
echo "## V6 espace de noms sans privilège"
echo "unshare -r : uid $(unshare -r id -u 2>&1) ; unshare -rn : $(unshare -rn sh -c 'ip -o link 2>/dev/null | wc -l' 2>&1) interface(s)"
echo "subuid : $(grep -c '^replay:' /etc/subuid) ligne(s) ; subgid : $(grep -c '^replay:' /etc/subgid) ligne(s)"
echo "## V7 disque"
df -BM --output=target,avail,size /home/replay /var/tmp | sed 's/^/  /'
echo "## V8 clé du domaine (présence seulement, jamais lue)"
for f in /home/replay/vsa/cosign.key /home/replay/vsa/cosign.pub /home/replay/vsa/mot-de-passe; do test -s "$f" && echo "présent, non lu : $f" || echo "ABSENT : $f"; done
echo "## V9 réseau de la VM"
for i in /sys/class/net/*; do [ "${i##*/}" = lo ] || echo "${i##*/} porteuse=$(cat "$i/carrier" 2>/dev/null)"; done
EOS
}

case "${1:-}:$#" in demarrer:1|releve:1|arreter:1) ;; *) echo "usage : $0 demarrer|releve|arreter" >&2; exit 2 ;; esac
J=$h/resultats/e9-$1.log
[ ! -e "$J" ] || { echo "existe déjà : $J" >&2; exit 1; }
{ echo "# ${0##*/} $1, $(date -u +%FT%TZ), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"; "etape_$1"; echo "# fin $(date -u +%FT%TZ)"; } 2>&1 \
  | sed -u "s#$HOME#~#g" | tee "$J"
