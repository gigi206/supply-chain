#!/usr/bin/env bash
# Lecture seule. 1. Arêtes de app (module -> module) retrouvées dans go mod graph (même parent à la même version, enfant de même nom).
# 2. PURL npm du plugin yarn contre ceux de Hermeto.
set -uo pipefail
T=/home/gigi/test2
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out
export LC_ALL=C
echo "## date : $(date -u +%FT%TZ)"
norm() { sed -E 's/^pkg:golang\///; s/\?.*$//; s/#.*$//; s/%2[bB]/+/g' | tr 'A-Z' 'a-z'; }
jq -r '.dependencies[] | .ref as $r | (.dependsOn // [])[] | [$r, .] | @tsv' "$T/sbom-pipeline/out/app.cdx.json" > "$S/app-edges-raw.tsv"
paste <(cut -f1 "$S/app-edges-raw.tsv" | norm) <(cut -f2 "$S/app-edges-raw.tsv" | norm) > "$S/app-edges.tsv"
echo "arêtes app : $(wc -l < "$S/app-edges.tsv")"
# racine : le module principal, sans version dans go mod graph
R=$(jq -r '.metadata.component["bom-ref"]' "$T/sbom-pipeline/out/app.cdx.json" | norm)
echo "racine normalisée : $R"
# go mod graph : parent@ver enfant@ver -> parent@ver<TAB>enfant (nom seul)
awk '{ c=$2; sub(/@.*/, "", c); print tolower($1) "\t" tolower(c) }' "$S/go-mod-graph.txt" | sort -u > "$S/gmg-pc.tsv"
awk -F'\t' -v r="$R" '{ p=$1; if (p == r) p="github.com/traefik/traefik/v3"; c=$2; sub(/@.*/, "", c); print p "\t" c }' "$S/app-edges.tsv" | sort -u > "$S/app-pc.tsv"
echo "arêtes app (parent@ver, nom enfant) distinctes : $(wc -l < "$S/app-pc.tsv")"
echo "retrouvées dans go mod graph : $(comm -12 "$S/app-pc.tsv" "$S/gmg-pc.tsv" | wc -l) ; absentes : $(comm -23 "$S/app-pc.tsv" "$S/gmg-pc.tsv" | wc -l)"
echo "exemples absentes :"; comm -23 "$S/app-pc.tsv" "$S/gmg-pc.tsv" | head -8
echo "go mod graph, arêtes dont le parent est un module de app : $(awk -F'\t' 'NR==FNR{m[$1]=1; next} ($1 in m)' <(cut -f1 "$S/app-pc.tsv" | sort -u) "$S/gmg-pc.tsv" | wc -l)"
echo "## yarn : plugin contre Hermeto"
jq -r '.components[] | .purl // empty' "$T/sbom-pipeline/out/yarn.cdx.json" | sed -E 's/\?.*$//' | sort -u > "$S/yarn-plugin.txt"
jq -r '.components[] | .purl // empty' "$T/hermeto-yarn-output/bom.json" | sed -E 's/\?.*$//' | sort -u > "$S/yarn-hermeto.txt"
echo "plugin : $(wc -l < "$S/yarn-plugin.txt") ; hermeto : $(wc -l < "$S/yarn-hermeto.txt") ; communs : $(comm -12 "$S/yarn-plugin.txt" "$S/yarn-hermeto.txt" | wc -l)"
echo "plugin seul :"; comm -23 "$S/yarn-plugin.txt" "$S/yarn-hermeto.txt" | head -6
echo "hermeto seul :"; comm -13 "$S/yarn-plugin.txt" "$S/yarn-hermeto.txt" | head -6
echo "qualificatifs hermeto (exemples) :"; jq -r '.components[] | .purl' "$T/hermeto-yarn-output/bom.json" | grep -F '?' | head -3
