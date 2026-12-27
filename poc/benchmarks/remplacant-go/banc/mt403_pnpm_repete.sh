#!/usr/bin/env bash
# MT-403 pnpm seul, répété : même extraction que mt403_client_repete.sh, pour le cas pnpm de mandataires_temoins.sh. Mesure la
# variation du nombre de demandes servies avant et après le 403 d'un binaire (cadrage-dix-sept-defauts.md, rejeu 47).
# Usage : bash mt403_pnpm_repete.sh <dossier contenant hermeto> <dossier de travail neuf> <répétitions>
set -u
ICI=$(cd "$(dirname "$0")" && pwd); S=$ICI/mandataires_temoins.sh; H=$1; T=$2; N=$3
[ ! -e "$T" ] || { echo "ARRÊT : $T existe déjà"; exit 1; }
tete=$(($(grep -n '^for t in \$TYPES; do' "$S" | head -1 | cut -d: -f1) - 1))
a=$(($(grep -n '^echo "MT-403 client' "$S" | cut -d: -f1) + 1)); z=$(grep -n '^echo "MT-403 pnpm' "$S" | cut -d: -f1)
d=$(sed -n "${a},${z}p" "$S" | grep -oE '^d=\$W/[a-z0-9-]+' | head -1 | cut -c4-)
[ -n "$d" ] || { echo "ARRÊT : dossier du cas introuvable"; exit 1; }
{ sed -n "1,${tete}p" "$S" | sed "s#^BANC=.*#BANC=$ICI#"; echo "CAPX=\$CAP; for i in \$(seq $N); do"
  sed -n "${a},${z}p" "$S" | sed "s#$(printf '%s' "$d" | sed 's/\$/\\$/')#&-\$i#g"; echo done; } > "$T.sh"
bash "$T.sh" "$H" "$T" 2>&1 | grep -E '^(MT-403 pnpm|ARRÊT)'
