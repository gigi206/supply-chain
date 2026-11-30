#!/usr/bin/env bash
# Y1 : missing-hashes (hors dérivation, réseau) sur le yarn.lock de la source Nix ; comparaison aux 3 zips linux-x64 de Hermeto.
set -uo pipefail
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$B/sorties
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out
F=$(cat "$S/ybf-bin.txt")/bin/yarn-berry-fetcher
L=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source/webui/yarn.lock
export LC_ALL=C
echo "## début : $(date -u +%FT%TZ)"
cmp -s "$L" /home/gigi/test2/traefik/webui/yarn.lock && echo "yarn.lock de la source Nix = celui du clone" || echo "yarn.lock DIFFÉRENT"
"$F" missing-hashes "$L" > "$B/missing-hashes.json" 2> "$O/y1-missing-hashes.err"
echo "code : $?"
grep -c '^Success' "$O/y1-missing-hashes.err"; grep -v '^Success' "$O/y1-missing-hashes.err" | head -5
echo "entrées : $(jq 'length' "$B/missing-hashes.json")"
cp "$B/missing-hashes.json" "$O/y1-missing-hashes.json"
for p in '@rolldown/binding-linux-x64-gnu@npm:1.2.15' '@unrs/resolver-binding-linux-x64-gnu@npm:1.11.1' 'lightningcss-linux-x64-gnu@npm:1.33.0'; do
  h=$(jq -r --arg k "$p" '.[$k] // "absent"' "$B/missing-hashes.json")
  if grep -q -F "$h" "$S/hermeto-zip-sha512.tsv"; then r="égal au zip de Hermeto $(grep -F "$h" "$S/hermeto-zip-sha512.tsv" | cut -f2)"; else r="DIFFÉRENT ou absent ($h)"; fi
  echo "$p : $r"
done
echo "## fin : $(date -u +%FT%TZ)"
