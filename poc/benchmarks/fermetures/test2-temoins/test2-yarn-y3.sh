#!/usr/bin/env bash
# Y3, Y4 par contenu : sha512 des zips de Nix contre ceux de Hermeto, les checksums du verrou et missing-hashes.
set -uo pipefail
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$B/sorties
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out
C=$(cat "$O/y2-offlineCache.txt")
L=/home/gigi/test2/traefik/webui/yarn.lock
export LC_ALL=C
echo "## date : $(date -u +%FT%TZ)"
: > "$S/nix-yarn-sha512.tsv"
for z in "$C"/cache/*.zip; do printf '%s\t%s\n' "$(sha512sum "$z" | cut -d' ' -f1)" "$(basename "$z")" >> "$S/nix-yarn-sha512.tsv"; done
cut -f1 "$S/nix-yarn-sha512.tsv" | sort > "$S/nix-sums-all.txt"
sort -u "$S/nix-sums-all.txt" > "$S/nix-sums.txt"
jq -r '.[]' "$B/missing-hashes.json" | sort -u > "$S/mh-sums.txt"
sort -u "$S/lock-checksums.txt" "$S/mh-sums.txt" > "$S/attendus.txt"
echo "zips Nix : $(wc -l < "$S/nix-sums-all.txt") ; sha512 distincts : $(wc -l < "$S/nix-sums.txt")"
echo "attendus (verrou 619 + missing 45, distincts) : $(wc -l < "$S/attendus.txt") ; checksums du verrou dupliqués dans le verrou : $(grep -E '^  checksum: 10c0/' "$L" | sort | uniq -d | wc -l)"
echo "Nix ∩ attendus : $(comm -12 "$S/nix-sums.txt" "$S/attendus.txt" | wc -l) ; Nix hors attendus : $(comm -23 "$S/nix-sums.txt" "$S/attendus.txt" | wc -l) ; attendus sans zip Nix : $(comm -13 "$S/nix-sums.txt" "$S/attendus.txt" | wc -l)"
comm -13 "$S/nix-sums.txt" "$S/attendus.txt" | while read -r h; do
  awk -v h="$h" 'BEGIN{RS=""} index($0, h) {print}' "$L" | grep -E '^  resolution:'
  jq -r --arg h "$h" 'to_entries[] | select(.value == $h) | .key' "$B/missing-hashes.json"
done | head -6
echo "## face à Hermeto (contenu)"
echo "Hermeto 622 sha512 distincts : $(wc -l < "$S/hermeto-zip-sums.txt")"
echo "Hermeto ∩ Nix : $(comm -12 "$S/hermeto-zip-sums.txt" "$S/nix-sums.txt" | wc -l) ; Hermeto seul : $(comm -23 "$S/hermeto-zip-sums.txt" "$S/nix-sums.txt" | wc -l) ; Nix seul : $(comm -13 "$S/hermeto-zip-sums.txt" "$S/nix-sums.txt" | wc -l)"
echo "Nix seul = paquets d'autres plateformes ? (dans missing-hashes) : $(comm -13 "$S/hermeto-zip-sums.txt" "$S/nix-sums.txt" | comm -12 - "$S/mh-sums.txt" | wc -l)"
echo "taille Nix : $(du -sh "$C/cache" | cut -f1) ; Hermeto : $(du -sh /home/gigi/test2/hermeto-yarn-output/deps/yarn/cache | cut -f1)"
