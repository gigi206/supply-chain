#!/usr/bin/env bash
# Brique 15, jalon K4 : disque brut de l'OSD de Rook ajouté à la VM sc-stockage. Demande du propriétaire : « ajoute toi le disque »,
# 04/12/2026 (20:08:29Z), en réponse à « Ajoutes-tu le disque brut à sc-stockage (K4) ? ». Prédictions : resultats/k4-predictions.md.
#   avant    domblklist de sc-stockage, volumes et place du pool supply-chain-poc (lecture)
#   creer    volume sc-stockage-rook-osd.qcow2 de 10 Gio (qcow2) dans le pool supply-chain-poc ; s'arrête si le volume existe
#   attacher attach-device --live --config avec rook/disque-osd.xml (virtio, vdb, série rook-osd-1) ; s'arrête si vdb existe
#   relire   domblklist et vol-info côté hôte ; par ssh sur sc-stockage, sans sudo : lsblk, /dev/disk/by-id, df de /
# virsh sur qemu:///system, sans sudo (compte dans le groupe libvirt). Retrait (J7) : detach-device --live --config, vol-delete.
#
# Usage (racine du dépôt) : poc/bricks/15-archive-worm/k4-disque.sh avant creer attacher relire
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
O=$HOME/.cache/supply-chain-poc/08
VM=sc-stockage
POOL=supply-chain-poc
VOL=sc-stockage-rook-osd.qcow2
v() { virsh -c qemu:///system "$@" </dev/null; }
SSH_OPTS=(-i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
sur_stockage() { ssh "${SSH_OPTS[@]}" poc@192.168.161.13 "$@" </dev/null; }
mkdir -p "$R"
ko=0

etape_avant() {
  echo "## disques de $VM"; v domblklist "$VM" --details | sed 's/^/  /'
  echo "## pool $POOL"; v pool-info "$POOL" | grep -E 'Capacit|Allocation|Disponible|Capacity|Available' | sed 's/^/  /'
  echo "  volume $VOL : $(v vol-info --pool "$POOL" "$VOL" >/dev/null 2>&1 && echo présent || echo absent)"
}

etape_creer() {
  if v vol-info --pool "$POOL" "$VOL" >/dev/null 2>&1; then echo "KO   volume $VOL déjà présent : arrêt"; ko=1; return; fi
  v vol-create-as "$POOL" "$VOL" 10G --format qcow2 2>&1 | sed 's/^/  /'
  v vol-info --pool "$POOL" "$VOL" --bytes | sed 's/^/  /'
}

etape_attacher() {
  if v domblklist "$VM" | awk '{print $1}' | grep -qx vdb; then echo "KO   vdb déjà présent sur $VM : arrêt"; ko=1; return; fi
  v attach-device "$VM" "$here/rook/disque-osd.xml" --live --config 2>&1 | sed 's/^/  /'
  echo "  code de virsh : ${PIPESTATUS[0]}"
}

etape_relire() {
  echo "## hôte"; v domblklist "$VM" --details | sed 's/^/  /'
  v vol-info --pool "$POOL" "$VOL" --bytes | sed 's/^/  /'
  echo "  série dans la configuration persistante : $(v dumpxml --inactive "$VM" | grep -c '<serial>rook-osd-1</serial>')"
  echo "## $VM, par ssh sans sudo"
  sur_stockage 'lsblk -o NAME,SIZE,TYPE,FSTYPE,SERIAL | sed "s/^/  /"
    echo "  /dev/disk/by-id :"; ls -l /dev/disk/by-id/ | grep -i virtio | sed "s/.* \(virtio[^ ]*\) -> /    \1 -> /"
    df -B1 --output=target,size,avail / | sed "s/^/  /"'
}

for e in "$@"; do
  echo "# k4-disque.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/k4-$e.log"
  ko=0
  "etape_$e" > "$R/.k4-sortie" 2>&1
  sed "s#$HOME#~#g" "$R/.k4-sortie" | tee -a "$R/k4-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), contrôles en échec : $ko" | tee -a "$R/k4-$e.log"
  [ "$ko" = 0 ] || break
done
find "$R" -maxdepth 1 -name .k4-sortie -delete
