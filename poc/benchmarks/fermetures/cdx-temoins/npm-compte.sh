#!/usr/bin/env bash
# Compte des empreintes de référence npm, composants imbriqués compris (relecture du conseiller), et liste des composants
# identiques en tout entre les SBOM de Nix et celui d'après npm ci. Lecture seule des SBOM gardés.
source "$(dirname "$0")/commun.sh"
tous() { jq -c '[.components[], (.components[] | .components[]?)] | .[]' "$1"; }
compte() { tous "$1" | jq -s '[length, (map(select(([.externalReferences[]? | (.hashes // []) | length] | add // 0) > 0)) | length)] | "composants \(.[0]) | avec empreinte de référence \(.[1])"' -r; }
lignes() { tous "$1" | jq -r '"\(.purl)|\([.licenses[]? | .license.id // .license.name // .expression] | join(","))|\([.externalReferences[]? | select(.type=="distribution") | .url] | join(","))|\([.externalReferences[]? | .hashes[]? | .content[0:16]] | join(","))"' | sort; }
for f in npm/sorties/enligne npm/sorties/verrou-hors npm/sorties/hors-ignorer npm-fetch/sorties/hors; do echo "  $f : $(compte "$W/$f.cdx.json")"; done
for p in "npm-fetch/sorties/hors" "npm/sorties/hors-ignorer"; do
  a=$(mktemp); b=$(mktemp); lignes "$W/$p.cdx.json" > "$a"; lignes "$W/npm/sorties/enligne.cdx.json" > "$b"
  echo "  $p contre npm ci : identiques en tout $(comm -12 "$a" "$b" | wc -l) sur $(wc -l < "$b") :"
  comm -12 "$a" "$b" | cut -d'|' -f1 | sed -E 's/[?#].*//' | tr '\n' ' ' | sed 's/^/    /'; echo
  rm -f "$a" "$b"
done
