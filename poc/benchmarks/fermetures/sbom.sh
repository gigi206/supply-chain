#!/usr/bin/env bash
# SBOM signé publié, forme A, à sec (sbom_publie.py) : aucun cluster, aucune sortie réseau, Zot et clés jetables, outils épinglés par mise.
#   sbom.sh rendre | passage <n> | tout <n> | pod2 <n>   (pod2 : répétition du second pod d'essai rendu par tache.sh pod_publier)
set -euo pipefail
cd "$(dirname "$0")"
SBOM_ZOT=$(mise exec -- which zot) SBOM_COSIGN=$(mise exec -- which cosign) SBOM_ORAS=$(mise exec -- which oras)
export SBOM_ZOT SBOM_COSIGN SBOM_ORAS
case ${1:-} in
  rendre) /usr/bin/python3 -I sbom_publie.py rendre ;;
  passage) /usr/bin/unshare -rnmpf --kill-child /usr/bin/python3 -I sbom_publie.py passage "${2:?numéro}" ;;
  tout) /usr/bin/unshare -rnmpf --kill-child /usr/bin/python3 -I sbom_publie.py tout "${2:?numéro}" ;;
  pod2) /usr/bin/unshare -rnmpf --kill-child /usr/bin/python3 -I sbom_publie.py pod2 "${2:?numéro}" ;;
  *) sed -n '2,3p' "$0"; exit 2 ;;
esac
