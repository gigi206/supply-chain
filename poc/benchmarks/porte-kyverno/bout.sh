#!/usr/bin/env bash
# Jalon 3, registre jetable : aucun cluster, aucune sortie réseau, clés d'essai jetables, outils épinglés par mise (rien d'installé).
#   bout.sh sonde|sujets      ce que cosign rend (K1 à K9), et ce qu'il tait (K10 à K13)
#   bout.sh parite [motif]    vrai ec et enveloppe (vrai cosign, vrai Kyverno) sur les mêmes images signées ; motif « admis » : cas altérés admis
#   bout.sh repetition        les conteneurs du Job de pod.py, sans cluster
#   bout.sh bundles|reel      bundles à côté des attestations ; images et enveloppes réelles
set -euo pipefail
cd "$(dirname "$0")"
C=$HOME/.cache/supply-chain-argo-l3/porte
PORTE_ZOT=$(mise exec -- which zot) PORTE_COSIGN=$(mise exec -- which cosign) PORTE_ORAS=$(mise exec -- which oras)
export PORTE_ZOT PORTE_COSIGN PORTE_ORAS
ISOLE="unshare -rnmp --fork --kill-child /usr/bin/python3 -I"
case ${1:-} in
  sonde) $ISOLE sonde_cosign.py "$C" ;;
  sujets) $ISOLE sonde_sujets.py "$C" ;;
  repetition) $ISOLE repetition.py "$C" ;;
  parite) $ISOLE bout.py "$C" "${2:-}" ;;
  bundles|reel) $ISOLE bout_plus.py "$C" "$1" ;;
  *) sed -n '2,5p' "$0"; exit 2 ;;
esac
