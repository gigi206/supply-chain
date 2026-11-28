#!/usr/bin/env bash
# Jalon B32 (28/11/2026) : enchaîne rustc et cargo de 1.92 à 1.96 (par b32-construire.sh), un journal chacun ; s'arrête au
# premier échec.
set -uo pipefail
ICI=$(cd "$(dirname "$0")" && pwd)
J=$HOME/.cache/supply-chain-poc/nix-b32-journaux
mkdir -p "$J"
for a in rustc191 cargo191 rustc192 cargo192 rustc193 cargo193 rustc194 cargo194 rustc195 cargo195 rustc196 cargo196; do
  "$ICI/b32-construire.sh" "$a" > "$J/b32-$a.log" 2>&1 || { echo "$a : ÉCHEC ($(date -u +%FT%TZ))" >> "$J/b32-suite.txt"; exit 1; }
  echo "$a : OK ($(date -u +%FT%TZ))" >> "$J/b32-suite.txt"
done
