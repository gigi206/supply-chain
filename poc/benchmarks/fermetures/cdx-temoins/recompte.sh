#!/usr/bin/env bash
# Recompte, avec la fonction stats corrigée, de tous les SBOM gardés des témoins (sans relance) : la colonne
# « empreintes sur références » des journaux antérieurs comptait les composants ayant une référence externe.
source "$(dirname "$0")/commun.sh"
for f in "$W"/cargo/sorties/hors-all.cdx/*.cdx.json "$W"/npm/sorties/{enligne,verrou-hors,hors-ignorer}.cdx.json \
         "$W"/npm-fetch/sorties/hors.cdx.json "$W"/pnpm/sorties/{hors,hors-store,enligne,verrou-hors}.cdx.json \
         "$W"/bundler/sorties/enligne.cdx.json "$W"/pip/sorties/hors.cdx.json "$W"/maven/sorties/nix-agg/bom.json; do
  [ -s "$f" ] && echo "  ${f#$W/} : $(stats "$f") ; avec une référence externe : $(jq '[.components[]? | select((.externalReferences // []) | length > 0)] | length' "$f")"
done
