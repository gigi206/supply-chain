#!/usr/bin/env bash
# Chantier d'auto-amorçage, O (complément d'o-lectures-4.sh) : hôte seul, aucune requête. La racine de signature de la 09 porte
# Acquire::Check-Valid-Until "false" (99mmdebstrap). Ce réglage pèse-t-il sur les dépôts signés du PoC ? Compte les champs
# Valid-Until et relève le champ Date des Release signés archivés : 09 (o4/signer) et 07d (openpgp-go-4/signer), dépôt et témoins.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/o-lectures-5.sh   (journal : o-lectures-5.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
L=$here/o-lectures-5.log
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
{
  echo "# o-lectures-5.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  for d in "$HOME/.cache/supply-chain-poc/09/o4/signer" "$HOME/.cache/supply-chain-poc/07d/openpgp-go-4/signer"; do
    n=0
    while IFS= read -r f; do
      n=$((n + 1))
      echo "  $f : Valid-Until $(grep -c '^Valid-Until:' "$f") ; $(grep -m1 '^Date:' "$f")"
    done < <(find "$d" -type f \( -name Release -o -name InRelease \) | sort)
    echo "## $d : $n fichiers Release ou InRelease"
  done
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
