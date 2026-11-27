#!/usr/bin/env bash
# Jalon B25 (27/11/2026) : enchaîne les constructions qui suivent rustc, une par journal, dans le store de banc nix-b25
# (par b25-construire.sh). Les témoins négatifs réussissent si vite échoue. S'arrête au premier échec.
# Usage (racine du dépôt) : poc/benchmarks/nix/b25-suite.sh   (journaux dans ~/.cache/supply-chain-poc/nix-b25-journaux)
set -uo pipefail
ICI=$(cd "$(dirname "$0")" && pwd)
J=$HOME/.cache/supply-chain-poc/nix-b25-journaux
mkdir -p "$J"
for a in liaisonRolldown liaisonLightningcss webui temoinSansRolldown temoinSansLightningcss temoinSansWasm traefikComplet; do
  "$ICI/b25-construire.sh" "$a" > "$J/b25-$a.log" 2>&1 || { echo "$a : ÉCHEC ($(date -u +%FT%TZ))" >> "$J/b25-suite.txt"; exit 1; }
  echo "$a : OK ($(date -u +%FT%TZ))" >> "$J/b25-suite.txt"
done
"$ICI/b25-construire.sh" webui --rebuild > "$J/b25-webui-rebuild.log" 2>&1 && r=OK || r=ÉCART
echo "webui --rebuild : $r ($(date -u +%FT%TZ))" >> "$J/b25-suite.txt"
