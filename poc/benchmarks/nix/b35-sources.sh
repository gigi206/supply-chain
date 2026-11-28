#!/usr/bin/env bash
# Jalon B35, passage B (additif du 28/11/2026) : pour chaque source nettoyée de rustc 1.91.1 à 1.94.1, l'une après l'autre :
# la reconstruire dans nix-b25 (b34-construire.sh), la publier seule (b35-publier.sh, NOM=b35-src<v>), sortir son journal du
# dépôt (l'arbre doit rester propre pour la suivante), puis la retirer de nix-b25 par nix store delete sur son chemin nommé.
# S'arrête au premier échec. Journaux : ~/.cache/supply-chain-poc/nix-b35-journaux/. Lancé en unité, sous garde de disque.
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
J=$HOME/.cache/supply-chain-poc/nix-b35-journaux; mkdir -p "$J"
RSRC=$HOME/.cache/supply-chain-poc/nix-b25/racine
for v in 191 192 193 194; do
  echo "$v : début $(date -u +%FT%TZ) ; libre $(df --output=avail -BG "$HOME" | tail -1 | tr -dc 0-9) G" >> "$J/b35-sources.txt"
  p=$("$ICI/b34-construire.sh" "rustc$v.unwrapped.src" > "$J/b35-src$v-construire.log" 2>&1 && grep -E '^/nix/store/[a-z0-9]{32}-rustc-[0-9.]+-src\.tar$' "$J/b35-src$v-construire.log" | tail -1)
  [ -n "$p" ] || { echo "$v : ÉCHEC de construction ($(date -u +%FT%TZ))" >> "$J/b35-sources.txt"; exit 1; }
  echo "$v : construite $p ($(date -u +%FT%TZ))" >> "$J/b35-sources.txt"
  NOM=b35-src$v ATTRS_PUBLIES="rustc$v.unwrapped.src" "$ICI/b35-publier.sh" > /dev/null 2>&1
  mv -- "$ICI/resultats/b35-src$v-publier.log" "$J/"
  if grep -q '^KO' "$J/b35-src$v-publier.log" || ! grep -q '^fin : ' "$J/b35-src$v-publier.log"; then
    echo "$v : ÉCHEC de publication ($(date -u +%FT%TZ))" >> "$J/b35-sources.txt"; exit 1; fi
  echo "$v : publiée ($(date -u +%FT%TZ))" >> "$J/b35-sources.txt"
  nix store delete --store "local?root=$RSRC" "$p" >> "$J/b35-src$v-retrait.log" 2>&1 \
    && echo "$v : retirée de nix-b25 ($(date -u +%FT%TZ)) ; libre $(df --output=avail -BG "$HOME" | tail -1 | tr -dc 0-9) G" >> "$J/b35-sources.txt" \
    || { echo "$v : ÉCHEC du retrait ($(date -u +%FT%TZ))" >> "$J/b35-sources.txt"; exit 1; }
done
