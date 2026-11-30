#!/usr/bin/env bash
# Témoin bundix (BX1 à BX5) : conversion de Gemfile.lock en gemset.nix par bundix 2.5.2 de nixpkgs, sur une copie du
# scénario bundler_e2e_ruby33, sans construire bundlerEnv. Sources de bundix lues dans le store, extraits au journal.
source "$(dirname "$0")/commun.sh"
T=$W/bundix; O=$T/sorties
mkdir -p "$O"
h "début du témoin bundix"
assembler bundler bundler_e2e_ruby33 "$T/src"
B=$(nix build --impure --no-link --print-out-paths --expr "(import $D/outils-restes.nix { src = \"$T/src\"; }).bundix" 2> "$O/outil.log")
NIXBIN=$(dirname "$(command -v nix)")
echo "  bundix : $B ; nix : $NIXBIN"
h "BX2 : sources de bundix, lecture du Gemfile, des plateformes et des empreintes"
L=$(find -L "$B" -path '*bundix*' -name '*.rb' 2> /dev/null | sort)
for f in $L; do
  grep -n -E 'Definition|gemfile|Gemfile|lockfile|LockfileParser|platform|checksum|nix-prefetch|sha256|fetch_' "$f" | head -14 | cut -c1-200 | sed "s|^|  ${f#$B/}:|"
done
h "BX1, BX4 : conversion (réseau ouvert, HOME privé)"
c=$T/travail; chmod -R u+w "$c" "$c.home" 2> /dev/null; rm -rf "$c" "$c.home"; cp -r "$T/src" "$c"; mkdir -p "$c.home"
avant=$(sha256sum < "$c/Gemfile.lock")
(cd "$c" && env -i HOME="$c.home" PATH="$B/bin:$NIXBIN:/usr/bin:/bin" LC_ALL=C.UTF-8 bundix --gemset=gemset.nix > "$O/bundix.log" 2>&1)
echo "  code $? ; gemset.nix : $([ -s "$c/gemset.nix" ] && echo oui || echo non) ; dernières lignes :"; tail -4 "$O/bundix.log" | cut -c1-220 | sed 's/^/    /'
echo "  BX5 : verrou inchangé : $([ "$(sha256sum < "$c/Gemfile.lock")" = "$avant" ] && echo oui || echo NON) ; fichiers nouveaux dans la copie : $(cd "$c" && find . -newer "$T/src/Gemfile.lock" -type f | grep -v '^./gemset.nix$' | head -5 | tr '\n' ' ')"
[ -s "$c/gemset.nix" ] || exit 0
cp "$c/gemset.nix" "$O/gemset.nix"
nix eval --json --file "$c/gemset.nix" > "$O/gemset.json" 2> "$O/gemset-eval.log"
h "contenu de gemset.nix"
echo "  entrées : $(jq 'length' "$O/gemset.json") ; types de source : $(jq -r '[.[] | .source.type] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$O/gemset.json")"
echo "  BX3, plateformes : $(jq -r '[.[] | .platforms // [] | length] | add' "$O/gemset.json") entrées de plateformes ; nokogiri : $(jq -c '.nokogiri | {version, source: .source.type, platforms: (.platforms // [] | length)}' "$O/gemset.json")"
echo "  gem git : $(jq -c '.["json-schema"].source' "$O/gemset.json")"
echo "  gems locaux : $(jq -c '[to_entries[] | select(.value.source.type == "path") | {(.key): .value.source.path}] | add' "$O/gemset.json")"
h "BX1 : sha256 de gemset.nix contre le bloc CHECKSUMS du verrou"
awk '/^CHECKSUMS$/{s=1; next} /^$/{s=0} s{gsub(/[()]/,""); split($3,a,"="); if (a[2] != "") print $1, $2, a[2]}' "$c/Gemfile.lock" | sort -u > "$O/checksums.txt"
jq -r 'to_entries[] | select(.value.source.type == "gem") | "\(.key) \(.value.version) \(.value.source.sha256)"' "$O/gemset.json" | while read -r n v s; do
  echo "$n $v $(nix hash convert --hash-algo sha256 --to base16 "$s" 2> /dev/null || nix hash to-base16 --type sha256 "$s")"
done | sort -u > "$O/gemset-hex.txt"
echo "  gemset (gems du registre) : $(wc -l < "$O/gemset-hex.txt") ; verrou : $(wc -l < "$O/checksums.txt") ; égales (nom, version, empreinte) : $(comm -12 "$O/gemset-hex.txt" "$O/checksums.txt" | wc -l)"
comm -23 "$O/gemset-hex.txt" "$O/checksums.txt" | cut -c1-90 | sed 's/^/    gemset sans égal au verrou : /'
h "face à Hermeto : noms et versions de gemset.nix"
jq -r 'to_entries[] | "\(.key)@\(.value.version)"' "$O/gemset.json" | sort -u > "$O/gemset-noms.txt"
purls "$I/bundler/scenarios/bundler_e2e_ruby33/out/bom.json" > "$O/hermeto-noms.txt"
echo "  gemset $(wc -l < "$O/gemset-noms.txt") | Hermeto $(wc -l < "$O/hermeto-noms.txt") | communs $(comm -12 "$O/gemset-noms.txt" "$O/hermeto-noms.txt" | wc -l)"
echo "  seulement Hermeto : $(comm -13 "$O/gemset-noms.txt" "$O/hermeto-noms.txt" | tr '\n' ' ')"
echo "  seulement gemset : $(comm -23 "$O/gemset-noms.txt" "$O/hermeto-noms.txt" | tr '\n' ' ')"
