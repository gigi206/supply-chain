#!/usr/bin/env bash
# Horodatage, archivage, nettoyage de la copie de travail, test2 intact, inventaire.
set -uo pipefail
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
f=$S/test2-plugin-predictions.md
h=$(date -u +%FT%TZ); sed -i "s/@HEURE2@/$h/" "$f"; grep -n '^## Verdicts' "$f"
cp "$f" "$B/sorties/plugin-predictions-et-verdicts.md"
cp "$S"/test2-plugin-*.sh "$B/sorties/"
du -sh "$B/yarn-sbom" "$B/yarn-home" 2> /dev/null
chmod -R u+w "$B/yarn-sbom" "$B/yarn-home" 2> /dev/null
rm -rf "$B/yarn-sbom" "$B/yarn-home"
echo "test2 modifié depuis 19:57Z : $(find /home/gigi/test2 -xdev -newermt '2026-11-30 19:57:00 UTC' -not -path '*/.bazel-cache/*' -print 2> /dev/null | wc -l)"
echo "## reste"
du -sh "$B"/* | cut -c1-120
