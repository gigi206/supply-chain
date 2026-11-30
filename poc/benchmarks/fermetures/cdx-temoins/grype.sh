#!/usr/bin/env bash
# Témoin Grype (GR1 à GR4) : Grype 0.104.1 du service (mise), base téléchargée dans un dossier privé puis figée, sur les
# SBOM gardés des témoins, les SBOM attendus de Hermeto et le SBOM fusionné du propriétaire (lu sur place, ~/test2).
# Chaque jugement tourne sous unshare -rn, HOME et XDG vides, sans mise à jour de la base.
source "$(dirname "$0")/commun.sh"
T=$W/grype; O=$T/sorties
mkdir -p "$O" "$T/home"
G=$(cd "$F/../../.." && mise which grype 2> /dev/null); echo "  grype : $G ; $("$G" version 2> /dev/null | grep -E '^(Version|BuildDate)' | tr '\n' ' ')"
DB=$T/db
if [ ! -d "$DB" ] || [ -z "$(ls -A "$DB" 2> /dev/null)" ]; then
  h "base : téléchargement (réseau ouvert, dossier privé)"
  env -i PATH=/usr/bin:/bin HOME="$T/home" GRYPE_DB_CACHE_DIR="$DB" GRYPE_CHECK_FOR_APP_UPDATE=false "$G" db update > "$O/db-update.log" 2>&1
  echo "  code $? ; $(tail -1 "$O/db-update.log" | cut -c1-160) ; taille $(du -sh "$DB" | cut -f1)"
fi
hors() { unshare -rn env -i PATH=/usr/bin:/bin HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_CACHE_HOME="$T/home/.cache" \
  GRYPE_DB_CACHE_DIR="$DB" GRYPE_DB_AUTO_UPDATE=false GRYPE_DB_VALIDATE_AGE=false GRYPE_CHECK_FOR_APP_UPDATE=false "$G" "$@" < /dev/null; }
h "base figée"; hors db status 2>&1 | grep -E '^(Built|Schema|Status|Checksum)' | sed 's/^/  /'

h "témoin positif : SBOM écrit à la main, cinq PURL connus vulnérables"
cat > "$T/positif.cdx.json" << 'FIN'
{"bomFormat":"CycloneDX","specVersion":"1.6","version":1,"components":[
 {"type":"library","bom-ref":"a","name":"lodash","version":"4.17.20","purl":"pkg:npm/lodash@4.17.20"},
 {"type":"library","bom-ref":"b","group":"org.apache.logging.log4j","name":"log4j-core","version":"2.14.1","purl":"pkg:maven/org.apache.logging.log4j/log4j-core@2.14.1"},
 {"type":"library","bom-ref":"c","name":"django","version":"3.2.0","purl":"pkg:pypi/django@3.2.0"},
 {"type":"library","bom-ref":"d","name":"smallvec","version":"1.6.0","purl":"pkg:cargo/smallvec@1.6.0"},
 {"type":"library","bom-ref":"e","name":"nokogiri","version":"1.13.0","purl":"pkg:gem/nokogiri@1.13.0"}]}
FIN
juge() { # nom fichier : correspondances, paquets touchés, types de correspondance
  hors sbom:"$2" -o json > "$O/$1.json" 2> "$O/$1.err"; local r=$?
  if jq -e .matches "$O/$1.json" > /dev/null 2>&1; then
    echo "  $1 : code $r | correspondances $(jq '.matches | length' "$O/$1.json") | vulnérabilités $(jq '[.matches[].vulnerability.id] | unique | length' "$O/$1.json") | paquets touchés $(jq '[.matches[] | "\(.artifact.name)@\(.artifact.version)"] | unique | length' "$O/$1.json") | écosystèmes $(jq -r '[.matches[].artifact.type] | unique | join(",")' "$O/$1.json") | par $(jq -r '[.matches[].matchDetails[0].type] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$O/$1.json")"
  else echo "  $1 : code $r | sortie illisible : $(head -c 200 "$O/$1.err" | tr '\n' ' ')"; fi
}
juge positif "$T/positif.cdx.json"
echo "    paquets touchés : $(jq -r '[.matches[] | "\(.artifact.name)@\(.artifact.version)"] | unique | join(" ")' "$O/positif.json")"

h "GR1 : formes des générateurs (pnpm 1.7, bundler XML 1.1 et JSON minimal, npm imbriqué)"
juge pnpm-store "$W/pnpm/sorties/hors-store.cdx.json"
juge bundler-xml "$W/bundler/sorties/enligne.cdx.xml"
juge bundler-json "$W/bundler/sorties/enligne.cdx.json"
juge npm-enligne "$W/npm/sorties/enligne.cdx.json"
h "GR2, GR3 : SBOM des générateurs, puis SBOM attendus de Hermeto"
for s in "cargo $W/cargo/sorties/hors-all.cdx/rustic.cdx.json cargo/scenarios/cargo_e2e" \
         "npm $W/npm/sorties/enligne.cdx.json npm/scenarios/npm_smoketest_lockfile3" \
         "pnpm $W/pnpm/sorties/hors-store.cdx.json pnpm/scenarios/pnpm_e2e_v11" \
         "bundler $W/bundler/sorties/enligne.cdx.xml bundler/scenarios/bundler_e2e_ruby33" \
         "pip $W/pipenv/sorties/hors.cdx.json pip/scenarios/pip_e2e_wheels" \
         "maven $W/maven/sorties/nix-agg/bom.json maven/scenarios/maven_e2e" \
         "yarn1 $W/yarn1/sorties/hors.cdx.json yarn_classic/scenarios/yarn_classic_e2e" \
         "uv $W/uv/sorties/uv-frozen-hors.cdx.json uv/scenarios/uv_e2e"; do
  set -- $s
  juge "gen-$1" "$2"; juge "hermeto-$1" "$I/$3/out/bom.json"
  a=$(jq -r '[.matches[] | "\(.artifact.name)@\(.artifact.version) \(.vulnerability.id)"] | unique | .[]' "$O/gen-$1.json" 2> /dev/null | sort)
  b=$(jq -r '[.matches[] | "\(.artifact.name)@\(.artifact.version) \(.vulnerability.id)"] | unique | .[]' "$O/hermeto-$1.json" 2> /dev/null | sort)
  echo "    couples (paquet, vulnérabilité) : générateur $(echo -n "$a" | grep -c .) | Hermeto $(echo -n "$b" | grep -c .) | communs $(comm -12 <(echo "$a") <(echo "$b") | grep -c .)"
  comm -23 <(echo "$a") <(echo "$b") | grep . | head -4 | sed 's/^/      seulement générateur : /'
  comm -13 <(echo "$a") <(echo "$b") | grep . | head -4 | sed 's/^/      seulement Hermeto : /'
done
h "GR4 : SBOM fusionné du propriétaire (lu sur place)"
R=$HOME/test2/sbom-pipeline/out/release.cdx.json
echo "  $(sha256sum "$R" | cut -c1-16) ; composants de premier niveau $(jq '.components | length' "$R") ; imbriqués $(jq '[.components[] | .. | objects | select(has("purl"))] | length' "$R")"
juge proprietaire-release "$R"
echo "    écosystèmes des paquets touchés : $(jq -r '[.matches[] | .artifact.purl | capture("^pkg:(?<t>[a-z]+)/").t] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$O/proprietaire-release.json" 2> /dev/null)"
for f in app.cdx.json yarn.cdx.json; do juge "proprietaire-${f%%.*}" "$HOME/test2/sbom-pipeline/out/$f"; done
echo "  ~/test2 : entrées modifiées hors .bazel-cache depuis 19:57:00 UTC : $(find "$HOME/test2" -xdev -newermt '2026-11-30 19:57:00 UTC' -not -path '*/.bazel-cache/*' -print 2> /dev/null | wc -l)"
