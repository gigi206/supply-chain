#!/usr/bin/env bash
# Horodatage des verdicts, archivage, test2 intact, ajouts au store.
set -uo pipefail
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
f=$S/test2-yarn-predictions.md
h=$(date -u +%FT%TZ)
sed -i "s/@HEURE2@/$h/" "$f"
grep -n '^## Verdicts' "$f"
cp "$f" "$B/sorties/yarn-predictions-et-verdicts.md"
cp "$S"/test2-yarn-*.sh "$B/sorties/"
echo "test2 modifié depuis 19:57Z : $(find /home/gigi/test2 -xdev -newermt '2026-11-30 19:57:00 UTC' -not -path '*/.bazel-cache/*' -print 2> /dev/null | wc -l)"
du -sh "$B"/* | cut -c1-120
for p in $(cat "$B/sorties/y2-offlineCache.txt") $(cat "$B/sorties/y6-webui.txt"); do du -sh "$p" | cut -c1-120; done
