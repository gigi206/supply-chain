#!/usr/bin/env bash
# Jalon B34 (28/11/2026) : construit les liaisons par la chaîne 1.96, l'interface, traefik complet et son image (par
# b34-construire.sh), un journal chacun ; s'arrête au premier échec.
set -uo pipefail
ICI=$(cd "$(dirname "$0")" && pwd)
J=$HOME/.cache/supply-chain-poc/nix-b34-journaux
mkdir -p "$J"
for a in liaisonRolldownFinale liaisonLightningcssFinale webuiFinale traefikFinal imageFinale; do
  "$ICI/b34-construire.sh" "$a" >> "$J/b34-$a.log" 2>&1 || { echo "$a : ÉCHEC ($(date -u +%FT%TZ))" >> "$J/b34-suite.txt"; exit 1; }
  echo "$a : OK ($(date -u +%FT%TZ))" >> "$J/b34-suite.txt"
done
