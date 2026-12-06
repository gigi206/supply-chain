#!/usr/bin/env bash
# Chantier d'auto-amorçage : place sur le disque de sc-stockage, lecture par ssh (prédictions S1 à S4 : disque-predictions.md,
# commitées avant la question ; accord « ssh en lecture », 2026-12-06T17:30:20Z). Lectures seules, tailles et noms de dossiers
# ou d'images seulement : df de /, du (sudo -n) sur six dossiers et sur /var/lib à profondeur 1, crictl images (sudo -n).
# Aucun fichier lu, rien sous /etc/rancher, aucune écriture, aucun redémarrage.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/disque-ssh.sh   (journal : disque-ssh.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../../08-trust-plane
. "$here/commun.sh"   # sur, SSH_OPTS, IP
j=$h/disque-ssh.log
[ ! -e "$j" ] || { echo "journal présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
# Commande distante unique, en lecture seule ; les dossiers absents sont signalés, pas créés
DISTANT=$(cat <<'R'
set -u
echo "## df de /"; df -B1 --output=target,size,used,avail /
echo "## du par dossier (octets, -x : même système de fichiers)"
for d in /var/lib/loki /var/lib/prometheus /var/lib/zot /var/lib/rancher/rke2/agent/containerd /var/lib/rook /var/log; do
  if sudo -n test -d "$d"; then sudo -n du -x -s -B1 "$d" 2> /dev/null | tail -1; else echo "absent $d"; fi
done
echo "## du de /var/lib à profondeur 1 (octets, dix plus gros et le total)"
sudo -n du -x -d 1 -B1 /var/lib 2> /dev/null | sort -n -r | head -11
echo "## images de containerd sur le nœud (référence, étiquette, taille)"
sudo -n env CRI_CONFIG_FILE=/var/lib/rancher/rke2/agent/etc/crictl.yaml /var/lib/rancher/rke2/bin/crictl images 2> /dev/null | awk '{print $1, $2, $NF}'
R
)
releve() {
  echo "# disque-ssh.sh, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD)"
  sur sc-stockage "$DISTANT" < /dev/null
  echo "# fin : $(date -u +%FT%TZ)"
}
releve 2>&1 | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed "s#$HOME#~#g" | tee "$j"
