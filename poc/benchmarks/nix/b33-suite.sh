#!/usr/bin/env bash
# Jalon B33 (28/11/2026) : construit les liaisons par la chaîne 1.96, l'interface, traefik complet et son image (par
# b33-construire.sh), un journal chacun ; s'arrête au premier échec.
set -uo pipefail
ICI=$(cd "$(dirname "$0")" && pwd)
J=$HOME/.cache/supply-chain-poc/nix-b33-journaux
mkdir -p "$J"
for a in liaisonRolldownFinale liaisonLightningcssFinale webuiFinale traefikFinal imageFinale; do
  "$ICI/b33-construire.sh" "$a" >> "$J/b33-$a.log" 2>&1 || { echo "$a : ÉCHEC ($(date -u +%FT%TZ))" >> "$J/b33-suite.txt"; exit 1; }
  echo "$a : OK ($(date -u +%FT%TZ))" >> "$J/b33-suite.txt"
done
