#!/usr/bin/env bash
# Brique 16, Debian 12, RV (rejeu de ca044da7 dans sc-replay et VSA), envoi 2 : chroot puis racine.
# Accord du propriétaire : « Lancer l'envoi 2 (Reco.) », question 2026-12-10T16:23:03Z, réponse 16:23:46Z.
# Prédictions RV-9 à RV-18 : resultats/d12-rv-dessin.md (66690e60).
#   chroot  SUDO DANS LA VM, réseau de la VM vers snapshot.debian.org. Crée /home/replay/d12rv (compte replay, refus s'il
#           existe), y copie debian12/chroot-bookworm.txt (scp, sha256 revérifié), puis exécute d12-rv-chroot-vm.sh en root
#           (ssh replay, sudo bash -s) : mmdebstrap buildd bookworm, C1 à C4.
#   racine  VM, compte replay, SANS sudo ; refusée si le journal de chroot ne finit pas par le code 0. Sur l'hôte : archive
#           go1.26.11, .asc et google.asc copiés dans ~/.cache/supply-chain-poc/16/rv/racine, mis en un tar, scp vers
#           /home/replay/d12rv/racine, dossier de l'hôte effacé (garde à chemin littéral) ; puis d12-rv-racine-vm.sh.
# Valeurs attendues lues dans les fichiers, jamais recopiées : chroot et couche dans resultats/d12-b-build.log ; instantanés et
# SOURCE_DATE_EPOCH dans la pipeline signée ; archive Go et empreintes de Google dans rejeu-go-4.sh de la 07d.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/d12-rv-envoi2.sh <chroot|racine>
#   journal : resultats/d12-rv-<étape>.log, refusé s'il existe. Adresses masquées dans le journal.
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
R=$h/resultats
P=$h/debian12/pipelines/builder-sbuild.signee.yaml
B=$R/d12-b-build.log
LISTE=$h/debian12/chroot-bookworm.txt
G4=$h/../07d-deb-go126/rejeu-go-4.sh
TELE=$HOME/.cache/supply-chain-poc/10/telechargements
VM_IP=$(sed -n 's/^VM_IP=//p' "$h/../10-independent-replay/replay.sh")
[[ $VM_IP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "REFUS : VM_IP illisible dans replay.sh de la 10" >&2; exit 1; }
SSH_DIR=$HOME/.cache/supply-chain-poc/10/ssh
SSH_OPTS=(-i "$SSH_DIR/id_ed25519" -o IdentitiesOnly=yes -o UserKnownHostsFile="$SSH_DIR/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=5)
sur() { ssh "${SSH_OPTS[@]}" "replay@$VM_IP" "$@"; }
param() { awk -v n="$1" '$0 ~ "- name: " n "$" {getline; sub(/.*value: /, ""); gsub(/"/, ""); print; exit}' "$P"; }
vider() { # chemin littéral sous ~/.cache/supply-chain-poc/16/rv seulement
  case $1 in "$HOME"/.cache/supply-chain-poc/16/rv/?*) find "$1" -delete 2> /dev/null || true ;; *) echo "REFUS : vider $1" >&2; exit 1 ;; esac
}
SANS_GO=$(sed -n 's/.*chroot sans Go amont : sha256 \([0-9a-f]\{64\}\), \([0-9]*\) octets.*/\1/p' "$B")
SANS_GO_TAILLE=$(sed -n 's/.*chroot sans Go amont : sha256 \([0-9a-f]\{64\}\), \([0-9]*\) octets.*/\2/p' "$B")
AVEC_GO=$(sed -n 's/.*chroot avec Go amont : sha256 \([0-9a-f]\{64\}\),.*/\1/p' "$B")
COUCHE=$(sed -n 's/.*couche du chroot sha256:\([0-9a-f]\{64\}\).*/\1/p' "$B")
GO_AMONT=$(sed -n 's/^GO_AMONT=\([^ ]*\).*/\1/p' "$G4")
GO_AMONT_SHA=$(sed -n 's/^GO_AMONT_SHA=\([0-9a-f]\{64\}\).*/\1/p' "$G4")
EMPREINTES=$(sed -n 's/^EMPREINTES_GOOGLE="\([0-9A-F ]*\)".*/\1/p' "$G4")
ASC=$HOME/.cache/supply-chain-poc/07d/asc/$GO_AMONT.asc
CLE_GOOGLE_ASC=$HOME/.cache/supply-chain-poc/07d/asc-cle/google.asc
for x in SANS_GO AVEC_GO COUCHE GO_AMONT_SHA; do
  [[ ${!x} =~ ^[0-9a-f]{64}$ ]] || { echo "REFUS : $x illisible (une seule valeur de 64 caractères attendue)" >&2; exit 1; }
done
[[ $SANS_GO_TAILLE =~ ^[0-9]+$ && $GO_AMONT == go1.26.11.linux-amd64.tar.gz && $EMPREINTES =~ ^[0-9A-F]{40}\ [0-9A-F]{40}$ ]] \
  || { echo "REFUS : taille, archive Go ou empreintes illisibles" >&2; exit 1; }

etape_chroot() {
  local im is sde l
  im=$(param instantane-chroot) is=$(param instantane-securite) sde=$(param sde)
  [[ $im == http://snapshot.debian.org/archive/debian/* && $is == http://snapshot.debian.org/archive/debian-security/* && $sde =~ ^[0-9]+$ ]] \
    || { echo "REFUS : instantanés ou sde illisibles dans $P"; exit 1; }
  l=$(sha256sum < "$LISTE" | cut -c1-64)
  echo "attendus : chroot sans Go ${SANS_GO:0:8} ($SANS_GO_TAILLE octets) ; liste $(wc -l < "$LISTE") lignes, sha256 ${l:0:8} ; sde $sde"
  echo "instantanés : $im ; $is"
  sur 'test ! -e /home/replay/d12rv && mkdir -m 0755 /home/replay/d12rv' || { echo "REFUS : /home/replay/d12rv existe ou n'a pas été créé"; exit 1; }
  scp -q "${SSH_OPTS[@]}" "$LISTE" "replay@$VM_IP:/home/replay/d12rv/liste.txt" < /dev/null
  [ "$(sur 'sha256sum < /home/replay/d12rv/liste.txt' | cut -c1-64)" = "$l" ] && echo "OK   liste copiée dans la VM, sha256 égal" \
    || { echo "KO   liste copiée : sha256 différent"; exit 1; }
  sur sudo bash -s "$im" "$is" "$sde" "$SANS_GO" "$SANS_GO_TAILLE" < "$h/d12-rv-chroot-vm.sh"
}

etape_racine() {
  local x=$HOME/.cache/supply-chain-poc/16/rv/racine
  grep -q ', code 0$' <<< "$(tail -1 "$R/d12-rv-chroot.log" 2> /dev/null)" || { echo "REFUS : le journal de chroot ne finit pas par le code 0"; exit 1; }
  [ "$(sha256sum < "$TELE/$GO_AMONT" | cut -c1-64)" = "$GO_AMONT_SHA" ] && echo "OK   $GO_AMONT sur l'hôte : sha256 ${GO_AMONT_SHA:0:8}" \
    || { echo "KO   $GO_AMONT sur l'hôte : sha256 différent"; exit 1; }
  echo "attendus : sans Go ${SANS_GO:0:8} ; avec Go ${AVEC_GO:0:8} ; couche ${COUCHE:0:8}"
  vider ~/.cache/supply-chain-poc/16/rv/racine && mkdir -p "$x" && chmod 0700 "$x"
  cp "$TELE/$GO_AMONT" "$ASC" "$x/" && cp "$CLE_GOOGLE_ASC" "$x/google.asc"
  ( cd "$x" && sha256sum "$GO_AMONT.asc" google.asc && tar -cf racine.tar "$GO_AMONT" "$GO_AMONT.asc" google.asc )
  sur 'test ! -e /home/replay/d12rv/racine && mkdir -m 0700 /home/replay/d12rv/racine' || { echo "REFUS : /home/replay/d12rv/racine existe"; exit 1; }
  scp -q "${SSH_OPTS[@]}" "$x/racine.tar" "replay@$VM_IP:/home/replay/d12rv/racine/" < /dev/null
  vider ~/.cache/supply-chain-poc/16/rv/racine
  if [ ! -e "$x" ]; then echo "OK   dossier de l'hôte effacé"; else echo "KO   dossier de l'hôte non effacé : ${x/#$HOME/~}"; exit 1; fi
  sur bash -s "$GO_AMONT" "$GO_AMONT_SHA" "${EMPREINTES// /,}" "$SANS_GO" "$AVEC_GO" "sha256:$COUCHE" < "$h/d12-rv-racine-vm.sh"
}

e=${1:-}
case $e in chroot|racine) ;; *) echo "usage : $0 <chroot|racine>" >&2; exit 2 ;; esac
L=$R/d12-rv-$e.log
[ ! -e "$L" ] || { echo "REFUS : $L existe (renommer en -passageN avant de relancer)" >&2; exit 1; }
IP_RE=$(sed 's/\./\\./g' <<< "$VM_IP")
{
  echo "# d12-rv-envoi2.sh $e, $(date -u '+%Y-%m-%dT%H:%M:%SZ'), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  # pas de « || » autour du sous-shell : set -e y resterait sans effet
  set +e
  ( set -e; "etape_$e" ) 2>&1
  rc=$?
  set -e
  echo "# fin $(date -u '+%Y-%m-%dT%H:%M:%SZ'), code $rc"
  exit $rc
} | sed -u -e "s#$IP_RE#[IP de sc-replay]#g" -e "s#$HOME#~#g" -e 's#[A-Za-z0-9._%+-]\+@[A-Za-z0-9.-]\+\.[A-Za-z]\{2,\}#[adresse masquée]#g' | tee "$L"
exit "${PIPESTATUS[0]}"
