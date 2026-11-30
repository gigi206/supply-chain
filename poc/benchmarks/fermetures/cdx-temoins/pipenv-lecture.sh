#!/usr/bin/env bash
# Lecture (sans relance) : nature des écarts entre les SBOM environment hors réseau et en ligne.
source "$(dirname "$0")/commun.sh"
O=$W/pipenv/sorties
h "écarts bruts (20 premières lignes)"
diff <(normaliser "$O/hors.cdx.json") <(normaliser "$O/enligne.cdx.json") | head -20 | cut -c1-200 | sed 's/^/  /'
h "même comparaison, bom-ref remplacés par nom@version"
r() { jq -S '(reduce (.components[] | {(."bom-ref"): "\(.name)@\(.version)"}) as $m ({}; . + $m)) as $map
  | del(.serialNumber, .metadata.timestamp, .metadata.tools)
  | .components |= map(."bom-ref" = $map[."bom-ref"])
  | .dependencies |= map(.ref = ($map[.ref] // .ref) | .dependsOn = ((.dependsOn // []) | map($map[.] // .) | sort))
  | walk(if type == "array" then sort_by(tojson) else . end)' "$1"; }
if diff <(r "$O/hors.cdx.json") <(r "$O/enligne.cdx.json") > /dev/null; then echo "  identiques"; else diff <(r "$O/hors.cdx.json") <(r "$O/enligne.cdx.json") | head -10 | sed 's/^/  /'; fi
h "forme des bom-ref"
jq -r '.components[0:3][] | ."bom-ref"' "$O/hors.cdx.json" | sed 's/^/  hors : /'
jq -r '.components[0:3][] | ."bom-ref"' "$O/enligne.cdx.json" | sed 's/^/  en ligne : /'
