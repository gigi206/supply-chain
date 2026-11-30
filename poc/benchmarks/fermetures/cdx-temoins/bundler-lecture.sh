#!/usr/bin/env bash
# Lecture des SBOM gardés du témoin bundler (sans relance) : gems git, plateformes de nokogiri, empreintes contre CHECKSUMS.
source "$(dirname "$0")/commun.sh"
T=$W/bundler; O=$T/sorties; L=$T/src/Gemfile.lock
h "sections GIT et PATH du verrou, et seconde source GEM"
awk '/^(GIT|PATH|GEM)$/{s=$0; n=0} s && /^  remote:/{print "  " s " " $2} s=="GIT" && /^    [a-z]/{print "    spec : " $0} s=="PATH" && /^    [a-z]/{print "    spec : " $0} /^$/{s=""}' "$L"
h "json-schema, mygem et nokogiri dans le SBOM en ligne"
jq -r '.components[] | select(.name=="json-schema" or .name=="mygem" or .name=="nokogiri") | "  \(.name) \(.version) | \(.purl) | \(.hashes[0].content[0:16] // "-") | \([.licenses[]?.license | .id // .name] | join(","))"' "$O/enligne.cdx.json"
h "empreintes du SBOM contre le bloc CHECKSUMS du verrou (nom, version, sha256)"
awk '/^CHECKSUMS$/{s=1; next} /^$/{s=0} s{gsub(/[()]/,""); split($3,a,"="); print $1, $2, a[2]}' "$L" | sort -u > "$O/checksums-verrou.txt"
jq -r '.components[] | "\(.name) \(.version) \(.hashes[0].content // "-")"' "$O/enligne.cdx.json" | sort -u > "$O/empreintes-sbom.txt"
echo "  verrou : $(wc -l < "$O/checksums-verrou.txt") lignes ; SBOM : $(wc -l < "$O/empreintes-sbom.txt") ; communes (nom, version, empreinte) : $(comm -12 "$O/checksums-verrou.txt" "$O/empreintes-sbom.txt" | wc -l)"
echo "  du SBOM sans égal au verrou :"; comm -13 "$O/checksums-verrou.txt" "$O/empreintes-sbom.txt" | cut -c1-60 | sed 's/^/    /'
echo "  nokogiri au verrou :"; grep -E '^nokogiri ' "$O/checksums-verrou.txt" | cut -c1-80 | sed 's/^/    /'
h "hors réseau : sortie complète du journal de l'outil"
sed 's/^/  /' "$O/hors.log" | head -10
h "(journal 7) plateforme des empreintes différentes : entrées de rubygems.org pour la même version (API publique)"
for g in date:3.3.4 nio4r:2.7.3 racc:1.8.1 websocket-driver:0.7.6; do
  n=${g%%:*}; v=${g#*:}
  echo "  $n $v : verrou $(grep -E "^$n $v " "$O/checksums-verrou.txt" | cut -d' ' -f3 | cut -c1-16) ; SBOM $(grep -E "^$n $v " "$O/empreintes-sbom.txt" | cut -d' ' -f3 | cut -c1-16) ; registre : $(curl -s --max-time 20 "https://rubygems.org/api/v1/versions/$n.json" | jq -r --arg v "$v" '[.[] | select(.number==$v) | "\(.platform) \(.sha[0:16])"] | join(" ; ")')"
done
h "composant json-schema chez Hermeto"
jq -r '.components[] | select(.name=="json-schema" or .name=="mygem") | "  \(.purl)"' "$I/bundler/scenarios/bundler_e2e_ruby33/out/bom.json"
