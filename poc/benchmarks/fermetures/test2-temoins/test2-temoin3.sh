#!/usr/bin/env bash
# M1-M3 : cyclonedx-gomod mod -test sur la source de Nix + .git du clone, cache proxyVendor seul, réseau coupé.
# B1 : bin sur le binaire Nix du flake de test2 (mode vendor). Z1 : .ziphash Nix contre Hermeto. I1 : test2 intact.
set -uo pipefail
T=/home/gigi/test2
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$B/sorties
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
M=$(cat "$O/pv-goModules.txt")
CDX=/nix/store/q5kc9j252n3h01rcdz66s8z9sk6fkqpk-cyclonedx-gomod-1.12.0/bin/cyclonedx-gomod
GOB=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/bin
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out
W=$B/mod-src-git
export LC_ALL=C
echo "## début : $(date -u +%FT%TZ)"
[ -d "$B/mod-gomodcache" ] && chmod -R u+w "$B/mod-gomodcache"
rm -rf "$W" "$B/mod-gomodcache" "$B/mod-gopath" "$B/mod-gocache"
mkdir -p "$B/mod-gomodcache" "$B/mod-gopath" "$B/mod-gocache"
cp -r --preserve=mode "$SRC" "$W"; chmod -R u+w "$W"; cp -a "$T/traefik/.git" "$W/.git"
echo "HEAD : $(git -C "$W" rev-parse HEAD) ; suivis modifiés : $(git -C "$W" status --porcelain --untracked-files=no | wc -l)"
echo "cache de modules neuf : $(find "$B/mod-gomodcache" -type f | wc -l) fichiers"
run() {
  env -u GOROOT -u GOFLAGS PATH="$GOB:/usr/bin:/bin" GOFLAGS=-mod=mod GOPROXY="file://$M" GOSUMDB=off GOTOOLCHAIN=local \
    GOWORK=off GOTELEMETRY=off GOMODCACHE="$B/mod-gomodcache" GOPATH="$B/mod-gopath" GOCACHE="$B/mod-gocache" \
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 unshare -rn "$@"
}
echo "## M1 : mod -test"
run "$CDX" mod -json -output "$O/pv-mod-test.cdx.json" -output-version 1.6 -test -std -licenses -assert-licenses "$W" > "$O/pv-mod-test.log" 2>&1
echo "code mod : $?"
sed 's/\x1b\[[0-9;]*m//g' "$O/pv-mod-test.log" | grep -v -i -E 'git repository|no licenses detected' | tail -6 | cut -c1-300
echo "avertissements « no licenses detected » : $(grep -c 'no licenses detected' "$O/pv-mod-test.log")"
echo "go.mod/go.sum inchangés : $(cmp -s "$W/go.mod" "$SRC/go.mod" && echo oui || echo NON) $(cmp -s "$W/go.sum" "$SRC/go.sum" && echo oui || echo NON)"
if [ -f "$O/pv-mod-test.cdx.json" ]; then
  echo "## M2, M3"
  jq -c '
    (.metadata.component["bom-ref"]) as $root
    | ((.dependencies // []) | map({key: .ref, value: (.dependsOn // [])}) | from_entries) as $g
    | {composants: (.components | length),
       avec_empreinte: ([.components[] | select((.hashes // []) | length > 0)] | length),
       avec_licence: ([.components[] | select((.licenses // []) | length > 0)] | length),
       aretes: ([.dependencies[]? | (.dependsOn // []) | length] | add),
       directes: (($g[$root] // []) | length),
       noeuds_dependencies: (.dependencies | length)}' "$O/pv-mod-test.cdx.json"
  jq -r '.components[] | select(.purl | test("type=module")) | .purl' "$O/pv-mod-test.cdx.json" \
    | sed -E 's#^pkg:golang/##; s/\?.*$//' | tr 'A-Z' 'a-z' | sed 's/+incompatible/%2bincompatible/' | sort -u > "$O/mod-test-modules.txt"
  echo "modules de mod -test : $(wc -l < "$O/mod-test-modules.txt")"
  echo "contre les 410 du cache Nix : communs $(comm -12 "$O/mod-test-modules.txt" "$O/nix-zips.txt" | wc -l) ; mod seul $(comm -23 "$O/mod-test-modules.txt" "$O/nix-zips.txt" | wc -l) ; cache seul $(comm -13 "$O/mod-test-modules.txt" "$O/nix-zips.txt" | wc -l)"
  echo "mod seul :"; comm -23 "$O/mod-test-modules.txt" "$O/nix-zips.txt" | head -5
  echo "cache seul (exemples) :"; comm -13 "$O/mod-test-modules.txt" "$O/nix-zips.txt" | head -5
  sed 's/%2bincompatible/+incompatible/' "$S/a2.txt" | sed 's/+incompatible/%2bincompatible/' | sort -u > "$O/app-modules-norm.txt"
  echo "contre les modules de app : app inclus $(comm -12 "$O/mod-test-modules.txt" "$O/app-modules-norm.txt" | wc -l) sur $(wc -l < "$O/app-modules-norm.txt")"
fi
echo "## B1 : bin sur le binaire Nix du flake de test2 (vendor)"
VB=$(readlink -f "$T/nix-build/result")/bin/traefik
sha256sum "$VB"
run "$CDX" bin -json -output "$O/vendor-bin.cdx.json" -output-version 1.6 "$VB" > "$O/vendor-bin.log" 2>&1
echo "code bin : $?"
jq -c '{composants: (.components | length), avec_empreinte: ([.components[] | select((.hashes // []) | length > 0)] | length), version_principale: .metadata.component.version}' "$O/vendor-bin.cdx.json"
echo "## Z1 : .ziphash Nix contre Hermeto"
HC=$T/hermeto-output/deps/gomod/pkg/mod/cache/download
egal=0; diff=0; absent=0
while IFS= read -r z; do
  rel=${z#"$M"/}
  if [ -f "$HC/$rel" ]; then
    if cmp -s "$z" "$HC/$rel"; then egal=$((egal + 1)); else diff=$((diff + 1)); fi
  else absent=$((absent + 1)); fi
done < <(find "$M" -name '*.ziphash')
echo "ziphash égaux : $egal ; différents : $diff ; absents chez Hermeto : $absent"
zeq=0; zdiff=0
while IFS= read -r z; do
  rel=${z#"$M"/}
  [ -f "$HC/$rel" ] || continue
  if cmp -s "$z" "$HC/$rel"; then zeq=$((zeq + 1)); else zdiff=$((zdiff + 1)); fi
done < <(find "$M" -name '*.zip')
echo "zip octet pour octet : égaux $zeq ; différents $zdiff"
echo "## I1 : fichiers de test2 modifiés depuis 2026-11-30 19:57Z"
find "$T" -xdev -newermt '2026-11-30 19:57:00 UTC' -not -path '*/.bazel-cache/*' -print 2> /dev/null | head -10
echo "total : $(find "$T" -xdev -newermt '2026-11-30 19:57:00 UTC' -not -path '*/.bazel-cache/*' -print 2> /dev/null | wc -l)"
echo "## nettoyage"
chmod -R u+w "$B/mod-gomodcache" 2> /dev/null
rm -rf "$W" "$B/mod-gomodcache" "$B/mod-gopath" "$B/mod-gocache"
du -sh "$B"/* 2> /dev/null
echo "## fin : $(date -u +%FT%TZ)"
