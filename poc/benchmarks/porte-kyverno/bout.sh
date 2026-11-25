#!/usr/bin/env bash
# Jalon 3, registre jetable : aucun cluster, aucune sortie réseau, clés d'essai jetables, outils épinglés par mise (rien d'installé).
#   bout.sh sonde             ce que cosign rend (K1 à K9)
#   bout.sh parite [motif]    vrai ec et enveloppe (vrai cosign, vrai Kyverno) sur les mêmes images signées
set -euo pipefail
cd "$(dirname "$0")"
C=$HOME/.cache/supply-chain-argo-l3/porte
PORTE_ZOT=$(mise exec -- which zot) PORTE_COSIGN=$(mise exec -- which cosign)
export PORTE_ZOT PORTE_COSIGN
ISOLE="unshare -rnmp --fork --kill-child /usr/bin/python3 -I"
case ${1:-} in
  sonde) $ISOLE sonde_cosign.py "$C" ;;
  parite) $ISOLE bout.py "$C" "${2:-}" ;;
  *) sed -n '2,4p' "$0"; exit 2 ;;
esac
