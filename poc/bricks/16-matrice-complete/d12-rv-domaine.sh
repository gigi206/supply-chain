#!/usr/bin/env bash
# Brique 16, Debian 12, RV (rejeu de ca044da7 dans sc-replay et VSA), envoi 1 : demarrer puis releve.
# Accord du propriétaire : « Lancer l'envoi 1 (Reco.) », question 2026-12-10T16:07:10Z, réponse 16:07:18Z.
# Dessin et prédictions RV-1 à RV-8 : resultats/d12-rv-dessin.md (c6546f11).
# Modèle : poc/bricks/07d-deb-go126/rejeu-go-releve.sh (demarrer, releve), et la forme V4b et l'étape sqv de
# poc/bricks/06-deb-sbuild/s6b.sh (lignes 236 à 300). Les fichiers de la 07d et de la 06 ne sont pas touchés.
#   demarrer  virsh sur l'hôte : net-info, domstate, list --name, domid des VM sc-*, net-list --name ; net-start du réseau
#             supply-chain-replay s'il est inactif ; start de sc-replay si elle est arrêtée ; dominfo (autostart). Attente du ssh
#             (clé et known_hosts du domaine de la 10, StrictHostKeyChecking=yes), essais arrêtés après 180 s (chaque essai dure 5 s au
#             plus). La VM reste démarrée.
#   releve    un ssh en compte replay, SANS sudo, qui exécute d12-rv-releve-vm.sh (voir son en-tête) : système, disque,
#             paquets, Go, présence de la clé de VSA (test -s, jamais lue), contenu de ~/s6b ; InRelease de bookworm et de
#             bookworm-security sur snapshot.debian.org en https (une redirection au plus, même hôte), sha256 comparés à la
#             pipeline signée, sqv jugé sur son code, témoin altéré. Seule écriture : /home/replay/d12rv-releve, effacé.
# Corrigé après la relecture du conseiller (après 041678d5) : corps de la VM à part, sqv jugé sur le code, témoin conditionné,
# redirection non suivie par curl, sondes unshare et sha256 des tars et cosign retirés, attente du ssh bornée à 180 s.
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
  until sur true 2> /dev/null; do [ $((SECONDS - debut)) -lt 180 ] || break; sleep 2; done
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
  # corps exécuté dans la VM : fichier à part, contrôlé par shellcheck ; URL passées en https (geste de d12-releve.sh)
  sur bash -s "${im/#http:/https:}" "$sm" "${is/#http:/https:}" "$ss" < "$h/d12-rv-releve-vm.sh"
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
