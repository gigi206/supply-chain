#!/usr/bin/env bash
# Chantier d'auto-amorçage, V (complément demandé par le conseiller après 18672c69) : hôte seul, aucune requête. Revérifie les
# journaux de mmdebstrap rapatriés de essai-aa-v (cache de l'hôte, hors git) contre la taille et le sha256 consignés dans
# v-banc-banc.log, puis compte, dans chacun, la ligne du chemin gpg joué et celle de son absence.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/v-verif-gpg.sh   (journal : v-verif-gpg.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
L=$here/v-verif-gpg.log
X=$HOME/.cache/supply-chain-poc/16/auto-amorcage/v/essai-aa-v
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
{
  echo "# v-verif-gpg.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ) ; dossier $X"
  for f in mm-racine.log mm-chroot.log; do
    c=$(sed -n "s#^OK   transfert de /w/$f : \([0-9]*\) \([0-9a-f]\{64\}\)\$#\1 \2#p" "$here/v-banc-banc.log")
    m="$(stat -c %s "$X/$f") $(sha256sum < "$X/$f" | cut -c1-64)"
    [ -n "$c" ] && [ "$c" = "$m" ] && echo "OK   $f : $m (égal à v-banc-banc.log)" || echo "KO   $f : $m (consigné : ${c:-absent})"
    echo "     « finding correct signed-by value » : $(grep -c 'finding correct signed-by value' "$X/$f") ; « gpg --version failed » : $(grep -c 'gpg --version failed' "$X/$f") ; lignes E: $(grep -c '^E:' "$X/$f")"
  done
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
