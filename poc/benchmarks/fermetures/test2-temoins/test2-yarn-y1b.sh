#!/usr/bin/env bash
# Quelle entrée sans checksum n'est pas dans missing-hashes.json ?
set -uo pipefail
export LC_ALL=C
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out
L=/home/gigi/test2/traefik/webui/yarn.lock
awk 'BEGIN{RS=""} !/checksum:/ && /languageName: node/' "$L" | grep -E '^  resolution:' | sed -E 's/^  resolution: "(.*)"$/\1/' | sort > "$S/sans-checksum.txt"
jq -r 'keys[]' "$HOME/.cache/supply-chain-argo-l3/test2-temoin/missing-hashes.json" | sort > "$S/mh-keys.txt"
echo "sans checksum : $(wc -l < "$S/sans-checksum.txt") ; clés : $(wc -l < "$S/mh-keys.txt")"
comm -3 "$S/sans-checksum.txt" "$S/mh-keys.txt"
x=$(comm -23 "$S/sans-checksum.txt" "$S/mh-keys.txt" | head -1)
[ -n "$x" ] && awk -v r="$x" 'BEGIN{RS=""} index($0, "resolution: \"" r "\"") {print}' "$L"
