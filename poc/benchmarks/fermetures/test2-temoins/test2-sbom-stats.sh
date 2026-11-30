#!/usr/bin/env bash
# Lecture seule : statistiques des SBOM de /home/gigi/test2 (composants, purls, empreintes, licences, arêtes).
set -uo pipefail
T=/home/gigi/test2
echo "## date : $(date -u +%FT%TZ)"
stat1() {
  f="$1"
  echo "### $f"
  jq -c '{
    spec: .specVersion,
    composants_haut: (.components // [] | length),
    composants_tous: ([.. | objects | select(has("bom-ref") and has("name") and has("type"))] | length),
    purl_types: ([.. | objects | select(has("purl")) | .purl | capture("^pkg:(?<t>[^/]+)/").t] | group_by(.) | map({(.[0]): length}) | add),
    avec_empreinte: ([.. | objects | select(has("purl")) | select((.hashes // []) | length > 0)] | length),
    avec_licence: ([.. | objects | select(has("purl")) | select((.licenses // []) | length > 0)] | length),
    deps_noeuds: (.dependencies // [] | length),
    deps_aretes: ([.dependencies // [] | .[] | (.dependsOn // []) | length] | add),
    deps_aretes_imbriquees: ([.. | objects | select(has("dependencies") and (.dependencies|type)=="array") | .dependencies[]? | objects | (.dependsOn // []) | length] | add)
  }' "$f"
}
for f in hermeto-output/bom.json hermeto-yarn-output/bom.json hermeto-spdx/bom.json \
         sbom-pipeline/out/app.cdx.json sbom-pipeline/out/bin.cdx.json sbom-pipeline/out/yarn.cdx.json \
         sbom-pipeline/out/nix-buildtime.cdx.json sbom-pipeline/out/release.cdx.json; do
  if jq -e '.bomFormat' "$T/$f" > /dev/null 2>&1; then stat1 "$T/$f"; else echo "### $T/$f : pas CycloneDX"; jq -c '{spdx: .spdxVersion, paquets: (.packages|length), relations: (.relationships|length)}' "$T/$f" 2> /dev/null; fi
done
echo "## release.cdx.json : structure du haut"
jq -c '.components[] | {name, type, bomref: .["bom-ref"], enfants: (.components // [] | length)}' "$T/sbom-pipeline/out/release.cdx.json"
echo "## nix-buildtime : un composant go-modules"
jq -c '[.components[] | select(.name | test("go-modules|traefik-webui|yarn"))] | .[0:3][] | {name, version, purl, hashes, props: (.properties // [] | map(.name) )}' "$T/sbom-pipeline/out/nix-buildtime.cdx.json"
echo "## yarn.cdx.json : un composant"
jq -c '.components[1] | {name, version, purl, hashes, licenses}' "$T/sbom-pipeline/out/yarn.cdx.json" | cut -c1-500
echo "## hermeto bom.json : un composant gomod et les propriétés"
jq -c '.components[1] | {name, version, purl, hashes, licenses, properties}' "$T/hermeto-output/bom.json" | cut -c1-500
