#!/usr/bin/env bash
# Lecture des SBOM gardés du témoin cargo (sans relance) : composants sans licence, sans empreinte, et forme des PURL.
source "$(dirname "$0")/commun.sh"
O=$W/cargo/sorties
h "composants sans licence, toutes cibles"
jq -r '.components[] | select((.licenses // []) | length == 0) | .purl' "$O"/hors-all.cdx/*.cdx.json | sort -u | sed 's/^/  /'
h "composants sans empreinte sur le composant, toutes cibles"
jq -r '.components[] | select((.hashes // []) | length == 0) | .purl' "$O"/hors-all.cdx/*.cdx.json | sort -u | sed 's/^/  /'
h "empreintes : égales aux checksums du verrou ?"
jq -r '.components[] | select(.hashes) | "\(.name) \(.version) \(.hashes[0].content)"' "$O"/hors-all.cdx/*.cdx.json | sort -u > "$O/empreintes-sbom.txt"
awk '/^\[\[package\]\]/{n="";v=""} /^name =/{gsub(/"/,"",$3); n=$3} /^version =/{gsub(/"/,"",$3); v=$3} /^checksum =/{gsub(/"/,"",$3); print n, v, $3}' "$W/cargo/src/Cargo.lock" | sort -u > "$O/empreintes-verrou.txt"
echo "  SBOM $(wc -l < "$O/empreintes-sbom.txt") | verrou $(wc -l < "$O/empreintes-verrou.txt") | communes $(comm -12 "$O/empreintes-sbom.txt" "$O/empreintes-verrou.txt" | wc -l) | du SBOM absentes du verrou $(comm -23 "$O/empreintes-sbom.txt" "$O/empreintes-verrou.txt" | wc -l)"
h "exemples de PURL : registre, git, local"
jq -r '.components[].purl' "$O"/hors-all.cdx/rustic.cdx.json | grep -E 'rand@0.8.4|heck|bombadil|clap@' | sort -u | head -5 | sed 's/^/  /'
h "exemples de PURL de Hermeto pour les mêmes"
jq -r '.components[].purl' "$I/cargo/scenarios/cargo_e2e/out/bom.json" | grep -E 'rand@0.8.4|heck|bombadil|clap@' | head -5 | sed 's/^/  /'
