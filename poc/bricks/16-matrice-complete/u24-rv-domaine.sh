#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, RV (rejeu de 9a39e898 dans sc-replay et VSA) : VM et relevé. Dessin : resultats/u24-rv-dessin.md.
# Modèles : d12-rv-domaine.sh et d12-rv-arreter.sh (Debian 12), seuils() et mem_vm() de u24-s-vm.sh. Étapes :
#   demarrer-a  réseaux supply-chain-replay et supply-chain-poc, VM sc-replay et sc-stockage SEULES (Zot et Forgejo y sont des
#               services systemd ; le serveur RKE2 est sur sc-confiance, qui reste éteinte : aucun cluster, OpenBao non requis) ;
#               attente du ssh de sc-replay, de Zot et de Forgejo (lectures anonymes)
#   releve      un ssh en compte replay, SANS sudo : u24-rv-releve-vm.sh
#   demarrer-b  réseau supply-chain-replay et sc-replay seule (les trois VM du cluster : u24-rv-vm.sh)
#   arreter-a, arreter-b   arrêt ACPI des seules VM démarrées par l'étape demarrer de la même session, jamais de destroy ; puis les
#               réseaux que cette étape a démarrés
# Usage (racine du dépôt) : ACCORD='…' bash poc/bricks/16-matrice-complete/u24-rv-domaine.sh <étape>
#   journal : resultats/u24-rv-<étape>.log, refusé s'il existe ; adresses masquées.
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
R=$h/resultats
P=$h/ubuntu2404/racine-debian13/pipelines/builder-sbuild.signee.yaml
TV=$HOME/.cache/supply-chain-poc/16/u24-rv-vm      # marqueurs : VM et réseaux démarrés, par session
CA=$HOME/.cache/supply-chain-poc/10/ca-poc.crt
MEM_AUTRES=5500 MEM_MIN=3000 DISQUE_SEUIL=15360    # Mo : autres charges, marge, /home (u24-s-vm.sh)
ZOT=$(sed -n 's/^REG_HOTE=\([0-9.]*:[0-9]*\).*/\1/p' "$h/../08-trust-plane/commun.sh")
VM_IP=$(sed -n 's/^VM_IP=//p' "$h/../10-independent-replay/replay.sh")
[[ $ZOT =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+:[0-9]+$ && $VM_IP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] \
  || { echo "REFUS : REG_HOTE (commun.sh de la 08) ou VM_IP (replay.sh de la 10) illisibles" >&2; exit 1; }
# deb noble, lu dans le journal de D : sa lecture anonyme sert de sonde à Zot (geste déjà joué par rejeu-d12.sh)
DEB=$(sed -n 's/^ *publiée : [^ ]*builds\/sample-app-ubuntu2404@\(sha256:[0-9a-f]\{64\}\) .*/\1/p' "$R/u24-d2-build.log")
[[ $DEB =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "REFUS : deb noble illisible dans u24-d2-build.log" >&2; exit 1; }
SSH_DIR=$HOME/.cache/supply-chain-poc/10/ssh
SSH_OPTS=(-i "$SSH_DIR/id_ed25519" -o IdentitiesOnly=yes -o UserKnownHostsFile="$SSH_DIR/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=5)
sur() { ssh "${SSH_OPTS[@]}" "replay@$VM_IP" "$@"; }
v() { virsh -c qemu:///system "$@" < /dev/null; }
echec() { echo "KO   $*"; exit 1; }
# lecture de virsh en échec : arrêt, jamais « éteinte » ; grep lit toute la sortie (pas de SIGPIPE)
active() { local l; l=$(v list --name) || echec "virsh list illisible"; grep -xF "$1" <<< "$l" > /dev/null; }
net_actif() { local l; l=$(v net-list --name) || echec "virsh net-list illisible"; grep -xF "$1" <<< "$l" > /dev/null; }
unique() { # paramètre de la pipeline signée : une seule valeur admise, quel que soit le nombre d'occurrences
  local x; x=$(awk -v n="$1" '$0 ~ "- name: " n "$" {getline; sub(/.*value: /, ""); gsub(/"/, ""); print}' "$P" | sort -u)
  [ "$(grep -c . <<< "$x")" = 1 ] || { echo "REFUS : $1 absent ou à plusieurs valeurs dans la pipeline signée" >&2; exit 1; }
  echo "$x"
}
etat() {
  local x
  printf '## %s : ' "$1"
  for x in sc-stockage sc-confiance sc-build sc-replay; do printf '%s %s ; ' "$x" "$(active "$x" && echo allumée || echo éteinte)"; done
  for x in supply-chain-poc supply-chain-replay; do printf 'réseau %s %s ; ' "$x" "$(net_actif "$x" && echo actif || echo inactif)"; done
  echo "mémoire disponible $(awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo) Mo"
}
mem_vm() { # Mo que les VM en marche peuvent encore prendre (u24-s-vm.sh)
  local p a u t=0
  for p in $(pgrep -f '^/usr/bin/qemu-system'); do
    a=$(tr '\0' ' ' < "/proc/$p/cmdline" | sed -nE 's/.* -m size=([0-9]+)k .*/\1/p'); u=$(awk '/^VmRSS:/ {print $2}' "/proc/$p/status")
    [ -n "$a" ] && [ -n "$u" ] || { echo illisible; return; }
    [ "$a" -gt "$u" ] && t=$((t + (a - u) / 1024))
  done
  echo "$t"
}
seuils() { # Mo des VM à démarrer
  local g s m d
  g=$(mem_vm); [[ $g =~ ^[0-9]+$ ]] || echec "mémoire des VM en marche illisible"
  s=$(($1 + g + MEM_AUTRES + MEM_MIN)); m=$(awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo)
  d=$(stat -f -c '%a %S' /home | awk '{print int($1 * $2 / 1048576)}')
  echo "mémoire : $m Mo disponibles, seuil $s (VM $1 + croissance $g + autres $MEM_AUTRES + marge $MEM_MIN) ; /home : $d Mo libres, seuil $DISQUE_SEUIL"
  [ "$m" -ge "$s" ] && [ "$d" -ge "$DISQUE_SEUIL" ] || echec "sous le seuil : rien n'est touché"
  echo "OK   seuils de l'hôte"
}
code() { curl -q -sS -o /dev/null --max-time 5 --cacert "$CA" -H 'Accept: application/vnd.oci.image.manifest.v1+json' -w '%{http_code}' "$1" 2> /dev/null || true; }

demarrer() { # session, réseaux, VM
  local s=$1 nets=$2 vms=$3 x m t=0 d r=""
  [ ! -e "$TV/$s" ] || echec "marqueur 16/u24-rv-vm/$s présent : session déjà ouverte (une reprise est une nouvelle question)"
  etat avant
  for x in $vms; do
    ! active "$x" || echec "$x déjà allumée, pas par ce script : rien n'est touché"
    m=$(v dominfo "$x" | awk '/^Max memory:/ {print int($3 / 1024)}'); [[ $m =~ ^[0-9]+$ ]] || echec "mémoire de $x illisible"
    echo "  $x : $m Mo ; autostart $(v dominfo "$x" | awk '/^Autostart/ {print $2}')"; t=$((t + m))
  done
  seuils "$t"
  mkdir -p "$TV/$s"; : > "$TV/$s/vm"; : > "$TV/$s/reseaux"
  for x in $nets; do net_actif "$x" || { echo "$x" >> "$TV/$s/reseaux"; v net-start "$x" > /dev/null; echo "réseau $x démarré à $(date -u +%FT%TZ)"; }; done
  d=$SECONDS
  for x in $vms; do echo "$x" >> "$TV/$s/vm"; v start "$x" > /dev/null || echec "virsh start $x"; echo "$x : démarrée à $(date -u +%FT%TZ)"; done
  while [ $((SECONDS - d)) -lt 240 ]; do
    r=""
    sur true 2> /dev/null || r="ssh-de-sc-replay"
    if [ "$s" = a ]; then
      [ "$(code "https://$ZOT/v2/builds/sample-app-ubuntu2404/manifests/$DEB")" = 200 ] || r="$r Zot"
      [ "$(code "https://${ZOT%:*}:3000/api/healthz")" = 200 ] || r="$r Forgejo"
    fi
    [ -n "$r" ] || break
    sleep 3
  done
  [ -z "$r" ] || echec "après $((SECONDS - d)) s, ne répond pas : $r (étape arreter-$s à jouer)"
  echo "OK   ssh de sc-replay (clé d'hôte attendue)$([ "$s" = a ] && echo ', Zot et Forgejo') : $((SECONDS - d)) s"
  etat après
}
arreter() { # session
  local s=$1 x d ko=0
  [ -s "$TV/$s/vm" ] || echec "16/u24-rv-vm/$s/vm absent ou vide : aucune VM démarrée par cette session"
  etat avant
  d=$SECONDS
  while read -r x; do
    if active "$x"; then v shutdown "$x" --mode acpi > /dev/null && echo "$x : arrêt demandé à $(date -u +%FT%TZ)"; else echo "ÉCART $x déjà éteinte"; fi
  done < "$TV/$s/vm"
  while read -r x; do
    while active "$x" && [ $((SECONDS - d)) -lt 300 ]; do sleep 2; done
    if active "$x"; then echo "KO   $x encore allumée après $((SECONDS - d)) s, rien forcé"; ko=1; else echo "OK   $x éteinte, $((SECONDS - d)) s, sans destroy"; fi
  done < "$TV/$s/vm"
  [ $ko = 0 ] || { etat après; echec "réseaux laissés actifs"; }
  while read -r x; do
    # le réseau du cluster n'est coupé que si aucune des trois VM du cluster ne tourne
    if [ "$x" = supply-chain-poc ] && { active sc-stockage || active sc-confiance || active sc-build; }; then echo "réseau $x laissé actif : une VM du cluster tourne"; continue; fi
    if net_actif "$x"; then v net-destroy "$x" > /dev/null; echo "réseau $x arrêté (définition gardée)"; fi
  done < "$TV/$s/reseaux"
  etat après
  mv "$TV/$s" "$TV/$s-arretee-$(date -u +%Y%m%dT%H%M%SZ)"
}
etape_demarrer_a() { demarrer a "supply-chain-replay supply-chain-poc" "sc-stockage sc-replay"; }
etape_demarrer_b() { demarrer b "supply-chain-replay" "sc-replay"; }
etape_arreter_a() { arreter a; }
etape_arreter_b() { arreter b; }
etape_releve() {
  local i ir s sr
  i=$(unique instantane-chroot) ir=$(unique inrelease-chroot) s=$(unique instantane-securite) sr=$(unique inrelease-securite)
  [[ $i == https://snapshot.ubuntu.com/ubuntu/* && $s == "$i" && $ir =~ ^[0-9a-f]{64}$ && $sr =~ ^[0-9a-f]{64}$ ]] || echec "instantané ou InRelease illisibles"
  echo "attendus (pipeline signée) : $i ; noble ${ir:0:8} ; noble-security ${sr:0:8}"
  sur bash -s "$i" "$ir" "$sr" < "$h/u24-rv-releve-vm.sh"
}

e=${1:-}
[ $# = 1 ] || { echo "usage : $0 demarrer-a|releve|arreter-a|demarrer-b|arreter-b" >&2; exit 2; }
case $e in demarrer-a|releve|arreter-a|demarrer-b|arreter-b) ;; *) echo "étape inconnue : $e" >&2; exit 2 ;; esac
: "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"
L=$R/u24-rv-$e.log
[ ! -e "$L" ] || { echo "REFUS : $L existe (renommer en -passageN avant de relancer)" >&2; exit 1; }
IP_VM=$(sed 's/\./\\./g' <<< "$VM_IP") IP_ZOT=$(sed 's/\./\\./g' <<< "${ZOT%:*}")
{
  echo "# u24-rv-domaine.sh $e, $(date -u '+%Y-%m-%dT%H:%M:%SZ'), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  echo "accord du propriétaire, recopié : « $ACCORD »"
  # pas de « || » autour du sous-shell : set -e y resterait sans effet
  set +e
  ( set -e; "etape_${e//-/_}" ) 2>&1
  rc=$?
  set -e
  echo "# fin $(date -u '+%Y-%m-%dT%H:%M:%SZ'), code $rc"
  exit $rc
} | sed -u -e "s#$IP_VM#[IP de sc-replay]#g" -e "s#$IP_ZOT#[adresse du registre]#g" -e "s#$HOME#~#g" -e 's#[A-Za-z0-9._%+-]\+@[A-Za-z0-9.-]\+\.[A-Za-z]\{2,\}#[adresse masquée]#g' | tee "$L"
exit "${PIPESTATUS[0]}"
