#!/usr/bin/env bash
# Lecture seule : les 42 paquets d'autres plateformes dans le SBOM yarn de référence (licence ?) ; d'où leurs manifestes ?
set -uo pipefail
T=/home/gigi/test2
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
export LC_ALL=C
echo "## date : $(date -u +%FT%TZ)"
R=$T/sbom-pipeline/out/yarn.cdx.json
# les 45 de missing-hashes, en nom@version
jq -r 'keys[]' "$B/missing-hashes.json" | sed -E 's/@npm:/@/' | sort > "$S/mh-nv.txt"
jq -r '.components[] | "\(.group // "" | if . == "" then "" else . + "/" end)\(.name)@\(.version)"' "$R" | sort > "$S/ref-nv.txt"
echo "SBOM de référence : $(wc -l < "$S/ref-nv.txt") composants ; dont dans missing-hashes : $(comm -12 "$S/ref-nv.txt" "$S/mh-nv.txt" | wc -l)"
echo "exemples :"; comm -12 "$S/ref-nv.txt" "$S/mh-nv.txt" | head -4
echo "licences de ces composants :"
comm -12 "$S/ref-nv.txt" "$S/mh-nv.txt" | head -45 | while read -r nv; do
  n=${nv%@*}; v=${nv##*@}; g=""; nm=$n
  case "$n" in @*/*) g=${n%%/*}; nm=${n#*/};; esac
  jq -r --arg g "$g" --arg n "$nm" --arg v "$v" '.components[] | select((.group // "") == $g and .name == $n and .version == $v) | [(.licenses // [] | map(.license.id // .expression // .license.name) | join(",")), (.licenses // [] | map(.license.acknowledgement // "") | join(","))] | @tsv' "$R"
done | sort | uniq -c
echo "## d'où viennent leurs manifestes dans hermeto-src/webui ?"
W=$T/hermeto-src/webui
ls -a "$W/.yarn" 2> /dev/null
for p in '@rolldown/binding-darwin-arm64' '@rolldown/binding-linux-x64-gnu' 'lightningcss-darwin-arm64'; do
  echo "$p : node_modules=$( [ -d "$W/node_modules/$p" ] && echo oui || echo non )"
done
find "$W/.yarn" -maxdepth 3 -name '*darwin*' 2> /dev/null | head -3
find "$W/.yarn" -maxdepth 2 -type d 2> /dev/null | head -10
ls "$W/.yarn/cache" 2> /dev/null | wc -l
ls "$W/.yarn/cache" 2> /dev/null | grep -c -i darwin
echo "## cache global yarn de l'utilisateur ?"
ls -d "$HOME/.yarn/berry/cache" 2> /dev/null && ls "$HOME/.yarn/berry/cache" | grep -c -i -E 'darwin|android|win32'
echo "## propriétés du SBOM de référence (outil, yarn)"
jq -c '.metadata.tools' "$R" | cut -c1-400
