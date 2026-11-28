#!/usr/bin/env bash
# Jalon B29 (28/11/2026) : enchaîne les constructions de B29 (par b29-construire.sh), une par journal ; s'arrête au premier échec.
set -uo pipefail
ICI=$(cd "$(dirname "$0")" && pwd)
J=$HOME/.cache/supply-chain-poc/nix-b29-journaux
mkdir -p "$J"
for a in lexerWasm controleLexerWasm paquetsNettoyes webuiNettoyee temoinWasmNettoyee; do
  "$ICI/b29-construire.sh" "$a" > "$J/b29-$a.log" 2>&1 || { echo "$a : ÉCHEC ($(date -u +%FT%TZ))" >> "$J/b29-suite.txt"; exit 1; }
  echo "$a : OK ($(date -u +%FT%TZ))" >> "$J/b29-suite.txt"
done
