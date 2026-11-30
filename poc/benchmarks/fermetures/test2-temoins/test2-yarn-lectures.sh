#!/usr/bin/env bash
# Lectures avant prédictions (yarn par Nix) : zips de Hermeto sans checksum du verrou ; patch hors ligne de nixpkgs ;
# ce que nix construirait ou copierait (dry-run, rien n'est construit).
set -uo pipefail
T=/home/gigi/test2
NP=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out
export LC_ALL=C
echo "## date : $(date -u +%FT%TZ)"
echo "## 1. zips de Hermeto contre checksums du verrou"
# sha512 de chaque zip de Hermeto, comparé aux checksums 10c0/<sha512> du verrou
grep -E '^  checksum: 10c0/' "$T/traefik/webui/yarn.lock" | sed 's#.*10c0/##' | sort -u > "$S/lock-checksums.txt"
echo "checksums distincts du verrou : $(wc -l < "$S/lock-checksums.txt")"
: > "$S/hermeto-zip-sha512.tsv"
for z in "$T"/hermeto-yarn-output/deps/yarn/cache/*.zip; do
  printf '%s\t%s\n' "$(sha512sum "$z" | cut -d' ' -f1)" "$(basename "$z")" >> "$S/hermeto-zip-sha512.tsv"
done
cut -f1 "$S/hermeto-zip-sha512.tsv" | sort -u > "$S/hermeto-zip-sums.txt"
echo "zips Hermeto : $(wc -l < "$S/hermeto-zip-sha512.tsv") ; sha512 présents dans le verrou : $(comm -12 "$S/hermeto-zip-sums.txt" "$S/lock-checksums.txt" | wc -l) ; absents du verrou : $(comm -23 "$S/hermeto-zip-sums.txt" "$S/lock-checksums.txt" | wc -l) ; checksums du verrou sans zip : $(comm -13 "$S/hermeto-zip-sums.txt" "$S/lock-checksums.txt" | wc -l)"
echo "zips Hermeto dont le sha512 n'est pas dans le verrou :"
comm -23 "$S/hermeto-zip-sums.txt" "$S/lock-checksums.txt" | while read -r h; do grep -F "$h" "$S/hermeto-zip-sha512.tsv" | cut -f2; done
echo "checksums du verrou sans zip chez Hermeto (résolutions) :"
comm -13 "$S/hermeto-zip-sums.txt" "$S/lock-checksums.txt" | while read -r h; do awk -v h="$h" 'BEGIN{RS=""} index($0, h) {print}' "$T/traefik/webui/yarn.lock" | grep -E '^  resolution:'; done | head -10
echo "nix-inputs/yarn-cache identique à celui de Hermeto (noms et octets) ?"
diff -rq "$T/hermeto-yarn-output/deps/yarn/cache" "$T/nix-inputs/yarn-cache" > /dev/null && echo "oui" || diff -rq "$T/hermeto-yarn-output/deps/yarn/cache" "$T/nix-inputs/yarn-cache" | head -5
echo "## 2. berry-4-offline.patch"
wc -l "$NP/pkgs/by-name/ya/yarn-berry/fetcher/berry-4-offline.patch"
cat "$NP/pkgs/by-name/ya/yarn-berry/fetcher/berry-4-offline.patch"
echo "## 3. dry-run des outils"
R=github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888
nix build --dry-run --no-link "$R#yarn-berry_4.yarn-berry-fetcher" "$R#yarn-berry_4.yarnBerryConfigHook" 2>&1 | head -30
