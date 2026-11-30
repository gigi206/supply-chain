#!/usr/bin/env bash
# Lecture (sans relance) : écarts par composant entre le SBOM hors réseau sur le node_modules de fetchNpmDeps et celui
# d'après npm ci en ligne (témoin npm, journal 4).
source "$(dirname "$0")/commun.sh"
O=$W/npm-fetch/sorties; A=$W/npm/sorties
par_composant() { # purl | licences | url de distribution | empreinte de la référence (16 premiers caractères)
  jq -r '[.components[], (.components[] | .components[]?)] | .[] | "\(.purl)|\([.licenses[]? | .license.id // .license.name // .expression] | join(","))|\([.externalReferences[]? | select(.type=="distribution") | .url] | join(","))|\([.externalReferences[]? | .hashes[]? | .content[0:16]] | join(","))"' "$1" | sort
}
par_composant "$O/hors.cdx.json" > "$O/hors.composants.txt"; par_composant "$A/enligne.cdx.json" > "$O/enligne.composants.txt"
h "composants identiques (purl, licences, url, empreinte) : $(comm -12 "$O/hors.composants.txt" "$O/enligne.composants.txt" | wc -l) sur $(wc -l < "$O/enligne.composants.txt")"
h "lignes propres à chaque SBOM"
comm -23 "$O/hors.composants.txt" "$O/enligne.composants.txt" | cut -c1-240 | sed 's/^/  fetchNpmDeps : /'
comm -13 "$O/hors.composants.txt" "$O/enligne.composants.txt" | cut -c1-240 | sed 's/^/  npm ci       : /'
h "écarts hors composants (métadonnées, dépendances), après retrait des composants"
diff <(jq -S 'del(.components, .serialNumber, .metadata.timestamp, .metadata.tools) | walk(if type == "array" then sort_by(tojson) else . end)' "$O/hors.cdx.json" | sed "s|$W/npm-fetch/hors|COPIE|g") \
     <(jq -S 'del(.components, .serialNumber, .metadata.timestamp, .metadata.tools) | walk(if type == "array" then sort_by(tojson) else . end)' "$A/enligne.cdx.json" | sed "s|$W/npm/enligne|COPIE|g") | head -10 | cut -c1-200 | sed 's/^/  /'
echo "  (fin)"
h "champs des composants autres que licences, url et empreinte : écarts"
diff <(jq -S '[.components[] | del(.externalReferences, .licenses, .evidence)] | sort_by(.purl)' "$O/hors.cdx.json" | sed "s|$W/npm-fetch/hors|COPIE|g") \
     <(jq -S '[.components[] | del(.externalReferences, .licenses, .evidence)] | sort_by(.purl)' "$A/enligne.cdx.json" | sed "s|$W/npm/enligne|COPIE|g") | head -12 | cut -c1-200 | sed 's/^/  /'
echo "  (fin)"
