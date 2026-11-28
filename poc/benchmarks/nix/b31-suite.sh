#!/usr/bin/env bash
# Jalon B31 (28/11/2026) : construit rustc 1.91.1 puis cargo 1.91.1 (par b31-construire.sh), un journal chacun.
set -uo pipefail
ICI=$(cd "$(dirname "$0")" && pwd)
J=$HOME/.cache/supply-chain-poc/nix-b31-journaux
mkdir -p "$J"
for a in rustc191 cargo191; do
  "$ICI/b31-construire.sh" "$a" > "$J/b31-$a.log" 2>&1 || { echo "$a : ÉCHEC ($(date -u +%FT%TZ))" >> "$J/b31-suite.txt"; exit 1; }
  echo "$a : OK ($(date -u +%FT%TZ))" >> "$J/b31-suite.txt"
done
