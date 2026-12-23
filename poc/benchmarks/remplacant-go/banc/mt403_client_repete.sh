#!/usr/bin/env bash
# MT-403, porteur pip seul, répété : préparation, fonctions et cas de mandataires_temoins.sh repris tels quels par extraction (seul le
# dossier du cas change). Mesure la variation des demandes et des refus « après le 403 » d'un binaire (cadrage-image-prefetch.md, IP-2).
# Usage : bash mt403_client_repete.sh <dossier contenant hermeto> <dossier de travail neuf> <répétitions>
set -u
ICI=$(cd "$(dirname "$0")" && pwd); S=$ICI/mandataires_temoins.sh; H=$1; T=$2; N=$3
[ ! -e "$T" ] || { echo "ARRÊT : $T existe déjà"; exit 1; }
tete=$(($(grep -n '^for t in \$TYPES; do' "$S" | head -1 | cut -d: -f1) - 1))
a=$(grep -n '^d=\$W/interdit-client' "$S" | cut -d: -f1); z=$(grep -n '^echo "MT-403 client' "$S" | cut -d: -f1)
{ sed -n "1,${tete}p" "$S" | sed "s#^BANC=.*#BANC=$ICI#"; echo "CAPX=\$CAP; for i in \$(seq $N); do"
  sed -n "${a},${z}p" "$S" | sed 's#\$W/interdit-client#$W/interdit-client-$i#'; echo done; } > "$T.sh"
bash "$T.sh" "$H" "$T" 2>&1 | grep -E '^(MT-403 client|ARRÊT)'
