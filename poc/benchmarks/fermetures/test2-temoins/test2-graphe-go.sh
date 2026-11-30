#!/usr/bin/env bash
# Graphe de modules selon Go lui-même, hors réseau, sur une copie de go.mod/go.sum dans le scratchpad
# (le cache de modules de Hermeto est lu, jamais écrit : GOPROXY=off, GOFLAGS=-mod=mod sur la copie).
# Compare : go list -m all (liste de construction), Hermeto (412 modules), app (366 modules + std + local).
set -uo pipefail
T=/home/gigi/test2
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out
W=$S/copie-gomod
G=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/bin/go
echo "## date : $(date -u +%FT%TZ)"
rm -rf "$W"; mkdir -p "$W/pkg/config/dynamic/ext" "$S/gocache"
cp "$T/traefik/go.mod" "$T/traefik/go.sum" "$W/"
cp "$T/traefik/pkg/config/dynamic/ext/go.mod" "$W/pkg/config/dynamic/ext/"
[ -f "$T/traefik/pkg/config/dynamic/ext/go.sum" ] && cp "$T/traefik/pkg/config/dynamic/ext/go.sum" "$W/pkg/config/dynamic/ext/"
export LC_ALL=C
run() { (cd "$W" && env -u GOROOT -u GOFLAGS GOFLAGS=-mod=mod GOPROXY=off GOSUMDB=off GOTOOLCHAIN=local GOWORK=off \
  GOMODCACHE="$T/hermeto-output/deps/gomod/pkg/mod" GOCACHE="$S/gocache" GOTELEMETRY=off "$G" "$@"); }
run list -m all > "$S/go-list-m-all.txt" 2> "$S/go-list-m-all.err"; echo "go list -m all : code $? ; lignes $(wc -l < "$S/go-list-m-all.txt")"; head -3 "$S/go-list-m-all.err"
tail -n +2 "$S/go-list-m-all.txt" | awk '{ if ($3 == "=>") print $1"@"$2; else print $1"@"$2 }' | tr 'A-Z' 'a-z' | sed 's/+incompatible/%2bincompatible/' | sort -u > "$S/golist.txt"
echo "liste de construction (sans le module principal) : $(wc -l < "$S/golist.txt")"
sed 's/+incompatible/%2bincompatible/' "$S/a.txt" | sort -u > "$S/a2.txt"
echo "hermeto ∩ go list : $(comm -12 "$S/h.txt" "$S/golist.txt" | wc -l) ; hermeto seul : $(comm -23 "$S/h.txt" "$S/golist.txt" | wc -l) ; go list seul : $(comm -13 "$S/h.txt" "$S/golist.txt" | wc -l)"
echo "exemples go list seul :"; comm -13 "$S/h.txt" "$S/golist.txt" | head -5
echo "app ∩ go list : $(comm -12 "$S/a2.txt" "$S/golist.txt" | wc -l) ; app seul : $(comm -23 "$S/a2.txt" "$S/golist.txt" | wc -l)"
comm -23 "$S/a2.txt" "$S/golist.txt"
run mod graph > "$S/go-mod-graph.txt" 2> "$S/go-mod-graph.err"; echo "go mod graph : code $? ; arêtes $(wc -l < "$S/go-mod-graph.txt")"; head -3 "$S/go-mod-graph.err"
echo "## directs : go.mod contre racine de app"
awk '/^require \(/{b=1;next} b&&/^\)/{b=0} b&&!/\/\/ indirect/{print $1}' "$T/traefik/go.mod" | tr 'A-Z' 'a-z' | sort -u > "$S/directs-gomod.txt"
jq -r '(.metadata.component["bom-ref"]) as $r | .dependencies[] | select(.ref == $r) | .dependsOn[]' "$T/sbom-pipeline/out/app.cdx.json" | sed 's/^pkg:golang\///; s/@.*//' | tr 'A-Z' 'a-z' | sort -u > "$S/directs-app.txt"
echo "go.mod directs : $(wc -l < "$S/directs-gomod.txt") ; racine de app : $(wc -l < "$S/directs-app.txt") ; communs : $(comm -12 "$S/directs-gomod.txt" "$S/directs-app.txt" | wc -l)"
echo "go.mod seul :"; comm -23 "$S/directs-gomod.txt" "$S/directs-app.txt"
echo "app seul :"; comm -13 "$S/directs-gomod.txt" "$S/directs-app.txt"
echo "## racine de app : licence de la racine elle-même"
jq -c '.metadata.component | {name, licenses}' "$T/sbom-pipeline/out/app.cdx.json" | cut -c1-200
