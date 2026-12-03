#!/usr/bin/env bash
# Brique 14, J3 : bornes du transfert du banc réseau de reposync (P5), relues hors ligne dans les dossiers de sortie : la copie, les
# métadonnées téléchargées par dnf dans son cache (repodata), et les fichiers .solv que dnf calcule sur place (non transférés).
# Borne basse : la copie seule (fichiers du cache recopiés sans nouveau transfert) ; borne haute : copie plus repodata du cache.
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j3-transfert.sh > poc/bricks/14-snapshots-distro/resultats/j3-transfert.log 2>&1
set -euo pipefail
export LC_ALL=C
J=$HOME/.cache/supply-chain-poc/14/j3
E=$(find "$J" -maxdepth 1 -type d -name 'reseau-extras-*' | sort | tail -1)
M=$(find "$J" -maxdepth 1 -type d -name 'reseau-meta-*' | sort | tail -1)
somme() { find "$@" -printf '%s\n' 2>/dev/null | awk '{s += $1} END {print s + 0}'; }
echo "# j3-transfert.sh, début $(date -u +%FT%TZ)"
tb=0; th=0
for d in "$E" "$M/appstream" "$M/crb"; do
  c=$(somme "$d/copie" -type f); r=$(somme "$d/cache" -type f -path '*/repodata/*'); g=$(somme "$d/cache" -type f \( -name '*.solv' -o -name '*.solvx' \))
  echo "${d#"$J"/} : copie $c octets ; repodata du cache $r octets ; .solv calculés $g octets"
  tb=$((tb + c)); th=$((th + c + r))
done
echo "transfert : entre $tb et $th octets"
echo "# fin $(date -u +%FT%TZ)"
