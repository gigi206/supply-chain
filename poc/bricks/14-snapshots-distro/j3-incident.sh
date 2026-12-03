#!/usr/bin/env bash
# Brique 14, J3 : relevé hors ligne de l'incident du 03/12/2026 (deux passages du banc de j3-reposync-reseau.sh, lancés à 09:20:39Z
# et 09:21:20Z, dont le témoin « réseau coupé » a joint dl.rockylinux.org sans accord : « $( … && echo -n ) » n'imprimait rien).
# Liste ce que chaque passage a laissé (copie et cache de dnf), avec les tailles, et les lignes d'erreur de son reposync.out.
# Les journaux de ces deux passages ont été écrasés par le passage suivant ; ce relevé les remplace.
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j3-incident.sh > poc/bricks/14-snapshots-distro/resultats/j3-incident.log 2>&1
set -euo pipefail
export LC_ALL=C
J=$HOME/.cache/supply-chain-poc/14/j3
echo "# j3-incident.sh, début $(date -u +%FT%TZ)"
for p in reseau-banc-20261203T092039Z reseau-banc-20261203T092120Z; do
  d=$J/$p/coupe
  echo "## $p (témoin « réseau coupé », vault 9.7 extras)"
  for z in copie cache; do
    if [ -d "$d/$z" ]; then
      echo "  $z : $(find "$d/$z" -type f | wc -l) fichiers, $(find "$d/$z" -type f -printf '%s\n' | awk '{t += $1} END {print t + 0}') octets"
      find "$d/$z" -type f -printf '    %s %P\n' | sort -k2
    else echo "  $z : absent"; fi
  done
  echo "  lignes d'erreur de reposync.out :"
  grep -i -E 'error|erreur|fail|curl' "$d/reposync.out" | sed 's/^/    /' || echo "    aucune"
done
echo "# fin $(date -u +%FT%TZ)"
