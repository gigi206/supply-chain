#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, RV, session A : chroot noble rebâti dans sc-replay, puis Go et Node amont ajoutés. Dessin :
# resultats/u24-rv-dessin.md. Modèle : d12-rv-envoi2.sh (Debian 12). Étapes :
#   chroot  SUDO DANS LA VM, réseau de la VM vers snapshot.ubuntu.com. Crée /home/replay/u24rv (refus s'il existe), y copie
#           ubuntu2404/chroot-noble.txt et le paquet ubuntu-keyring (son sha256 est dans cette liste), puis exécute
#           u24-rv-chroot-vm.sh en root (sudo bash -s).
#   racine  VM, compte replay, SANS sudo ; refusée si le journal de chroot ne finit pas par le code 0. Transporte les archives de
#           Go et de Node avec leurs signatures et les clés publiques, puis exécute u24-rv-racine-vm.sh.
# Valeurs attendues lues dans les fichiers, jamais recopiées : resultats/u24-r13-b-build.log, pipeline signée, rejeu de la 07d.
# Usage (racine du dépôt) : ACCORD='…' bash poc/bricks/16-matrice-complete/u24-rv-racine.sh <chroot|racine>
#   journal : resultats/u24-rv-<étape>.log, refusé s'il existe ; adresses masquées.
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
R=$h/resultats
O=$HOME/.cache/supply-chain-poc
P=$h/ubuntu2404/racine-debian13/pipelines/builder-sbuild.signee.yaml
B=$R/u24-r13-b-build.log
LISTE=$h/ubuntu2404/chroot-noble.txt
G4=$h/../07d-deb-go126/rejeu-go-4.sh
KEYRING_DEB=$O/16/u24-be1/miroir/$(awk '$1 == "ubuntu-keyring" {print $6}' "$LISTE")
KEYRING_SHA=$(awk '$1 == "ubuntu-keyring" {print $4}' "$LISTE")
NODE=node-v26.15.0-linux-x64.tar.xz
EMPREINTE_NODE=5BE8A3F6C8A5C01D106C0AD820B1A390B168D356   # signataire de SHASUMS256.txt.asc de v26.15.0 (N1 et N3)
VM_IP=$(sed -n 's/^VM_IP=//p' "$h/../10-independent-replay/replay.sh")
[[ $VM_IP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "REFUS : VM_IP illisible dans replay.sh de la 10" >&2; exit 1; }
SSH_DIR=$O/10/ssh
SSH_OPTS=(-i "$SSH_DIR/id_ed25519" -o IdentitiesOnly=yes -o UserKnownHostsFile="$SSH_DIR/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=5)
sur() { ssh "${SSH_OPTS[@]}" "replay@$VM_IP" "$@"; }
unique() { # paramètre de la pipeline signée : une seule valeur admise, quel que soit le nombre d'occurrences
  local x; x=$(awk -v n="$1" '$0 ~ "- name: " n "$" {getline; sub(/.*value: /, ""); gsub(/"/, ""); print}' "$P" | sort -u)
  [ "$(grep -c . <<< "$x")" = 1 ] || { echo "REFUS : $1 absent ou à plusieurs valeurs dans la pipeline signée" >&2; exit 1; }
  echo "$x"
}
vider() { # chemin littéral sous ~/.cache/supply-chain-poc/16/u24-rv seulement
  case $1 in "$HOME"/.cache/supply-chain-poc/16/u24-rv/?*) find "$1" -delete 2> /dev/null || true ;; *) echo "REFUS : vider $1" >&2; exit 1 ;; esac
}
lu() { sed -n "s/.*$1 : sha256 \([0-9a-f]\{64\}\), \([0-9]*\) octets.*/\\$2/p" "$B"; }   # libellé, champ (1 : sha256, 2 : taille)
SANS=$(lu "chroot sans Go amont" 1) SANS_TAILLE=$(lu "chroot sans Go amont" 2)
AVEC_GO=$(lu "chroot avec Go amont" 1) AVEC_NODE=$(lu "chroot avec Go et Node amont" 1)
COUCHE=$(sed -n 's/.*couche du chroot sha256:\([0-9a-f]\{64\}\).*/\1/p' "$B")
GO_AMONT=$(sed -n 's/^GO_AMONT=\([^ ]*\).*/\1/p' "$G4")
GO_SHA=$(unique go-sha256) NODE_SHA=$(unique node-sha256) NODE_BIN_SHA=$(unique node-bin-sha256)
EMPREINTES=$(sed -n 's/^EMPREINTES_GOOGLE="\([0-9A-F ]*\)".*/\1/p' "$G4")
for x in SANS AVEC_GO AVEC_NODE COUCHE GO_SHA NODE_SHA NODE_BIN_SHA KEYRING_SHA; do
  [[ ${!x} =~ ^[0-9a-f]{64}$ ]] || { echo "REFUS : $x illisible (une seule valeur de 64 caractères attendue)" >&2; exit 1; }
done
[[ $SANS_TAILLE =~ ^[0-9]+$ && $GO_AMONT == go1.26.11.linux-amd64.tar.gz && $EMPREINTES =~ ^[0-9A-F]{40}\ [0-9A-F]{40}$ ]] \
  || { echo "REFUS : taille, archive Go ou empreintes illisibles" >&2; exit 1; }

etape_chroot() {
  local i s sde l
  i=$(unique instantane-chroot) s=$(unique instantane-securite) sde=$(unique sde-chroot)
  [[ $i == https://snapshot.ubuntu.com/ubuntu/* && $s == "$i" && $sde =~ ^[0-9]+$ ]] || { echo "REFUS : instantané ou sde-chroot illisibles"; exit 1; }
  l=$(sha256sum < "$LISTE" | cut -c1-64)
  [ "$(sha256sum < "$KEYRING_DEB" | cut -c1-64)" = "$KEYRING_SHA" ] && echo "OK   ubuntu-keyring sur l'hôte : sha256 de la liste (${KEYRING_SHA:0:8})" \
    || { echo "KO   ubuntu-keyring de l'hôte absent ou différent de la liste"; exit 1; }
  echo "attendus : chroot sans Go ${SANS:0:8} ($SANS_TAILLE octets) ; liste $(wc -l < "$LISTE") lignes, sha256 ${l:0:8} ; sde-chroot $sde ; instantané $i"
  sur 'test ! -e /home/replay/u24rv && mkdir -m 0755 /home/replay/u24rv' || { echo "REFUS : /home/replay/u24rv existe ou n'a pas été créé"; exit 1; }
  scp -q "${SSH_OPTS[@]}" "$LISTE" "replay@$VM_IP:/home/replay/u24rv/liste.txt" < /dev/null
  scp -q "${SSH_OPTS[@]}" "$KEYRING_DEB" "replay@$VM_IP:/home/replay/u24rv/ubuntu-keyring.deb" < /dev/null
  [ "$(sur 'sha256sum < /home/replay/u24rv/liste.txt' | cut -c1-64)" = "$l" ] && echo "OK   liste copiée dans la VM, sha256 égal" \
    || { echo "KO   liste copiée : sha256 différent"; exit 1; }
  sur sudo bash -s "$i" "$sde" "$SANS" "$SANS_TAILLE" "$KEYRING_SHA" < "$h/u24-rv-chroot-vm.sh"
}

etape_racine() {
  local x=$O/16/u24-rv/racine
  grep -q ', code 0$' <<< "$(tail -1 "$R/u24-rv-chroot.log" 2> /dev/null)" || { echo "REFUS : le journal de chroot ne finit pas par le code 0"; exit 1; }
  [ "$(sha256sum < "$O/10/telechargements/$GO_AMONT" | cut -c1-64)" = "$GO_SHA" ] && echo "OK   $GO_AMONT sur l'hôte : ${GO_SHA:0:8}" || { echo "KO   $GO_AMONT"; exit 1; }
  [ "$(sha256sum < "$O/16/u24-node-n3/$NODE" | cut -c1-64)" = "$NODE_SHA" ] && echo "OK   $NODE sur l'hôte : ${NODE_SHA:0:8}" || { echo "KO   $NODE"; exit 1; }
  echo "attendus : sans Go ${SANS:0:8} ; avec Go ${AVEC_GO:0:8} ; avec Go et Node ${AVEC_NODE:0:8} ; couche ${COUCHE:0:8}"
  vider ~/.cache/supply-chain-poc/16/u24-rv/racine && mkdir -p "$x" && chmod 0700 "$x"
  cp "$O/10/telechargements/$GO_AMONT" "$O/07d/asc/$GO_AMONT.asc" "$O/16/u24-node-n3/$NODE" "$O/16/u24-node/v26.15.0/SHASUMS256.txt.asc" "$x/"
  cp "$O/07d/asc-cle/google.asc" "$x/google.asc" && cp "$O/16/u24-node/cles/${EMPREINTE_NODE:24}.asc" "$x/node.asc"
  ( cd "$x" && sha256sum "$GO_AMONT.asc" SHASUMS256.txt.asc google.asc node.asc \
      && tar -cf racine.tar "$GO_AMONT" "$GO_AMONT.asc" google.asc "$NODE" SHASUMS256.txt.asc node.asc )
  sur 'test ! -e /home/replay/u24rv/racine && mkdir -m 0700 /home/replay/u24rv/racine' || { echo "REFUS : /home/replay/u24rv/racine existe"; exit 1; }
  scp -q "${SSH_OPTS[@]}" "$x/racine.tar" "replay@$VM_IP:/home/replay/u24rv/racine/" < /dev/null
  vider ~/.cache/supply-chain-poc/16/u24-rv/racine
  if [ ! -e "$x" ]; then echo "OK   dossier de l'hôte effacé"; else echo "KO   dossier de l'hôte non effacé"; exit 1; fi
  sur bash -s "$GO_AMONT" "$GO_SHA" "${EMPREINTES// /,}" "$NODE" "$NODE_SHA" "$NODE_BIN_SHA" "$EMPREINTE_NODE" \
    "$SANS" "$AVEC_GO" "$AVEC_NODE" "sha256:$COUCHE" < "$h/u24-rv-racine-vm.sh"
}

e=${1:-}
case $e in chroot|racine) ;; *) echo "usage : $0 <chroot|racine>" >&2; exit 2 ;; esac
: "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"
L=$R/u24-rv-$e.log
[ ! -e "$L" ] || { echo "REFUS : $L existe (renommer en -passageN avant de relancer)" >&2; exit 1; }
IP_RE=$(sed 's/\./\\./g' <<< "$VM_IP")
{
  echo "# u24-rv-racine.sh $e, $(date -u '+%Y-%m-%dT%H:%M:%SZ'), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16), corps $(sha256sum < "$h/u24-rv-$e-vm.sh" | cut -c1-16)"
  echo "accord du propriétaire, recopié : « $ACCORD »"
  # pas de « || » autour du sous-shell : set -e y resterait sans effet
  set +e
  ( set -e; "etape_$e" ) 2>&1
  rc=$?
  set -e
  echo "# fin $(date -u '+%Y-%m-%dT%H:%M:%SZ'), code $rc"
  exit $rc
} | sed -u -e "s#$IP_RE#[IP de sc-replay]#g" -e "s#$HOME#~#g" -e 's#[A-Za-z0-9._%+-]\+@[A-Za-z0-9.-]\+\.[A-Za-z]\{2,\}#[adresse masquée]#g' | tee "$L"
exit "${PIPESTATUS[0]}"
