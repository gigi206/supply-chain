#!/usr/bin/env bash
# Témoin X3' : app sur la source de Nix + .git du clone de test2 (version du module principal),
# cache proxyVendor de Nix seule source de modules, cache de modules neuf, réseau coupé. Puis comparaisons.
set -uo pipefail
T=/home/gigi/test2
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$B/sorties
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
M=$(cat "$O/pv-goModules.txt")
CDX=/nix/store/q5kc9j252n3h01rcdz66s8z9sk6fkqpk-cyclonedx-gomod-1.12.0/bin/cyclonedx-gomod
GOB=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/bin
W=$B/pv-src-git
export LC_ALL=C
echo "## début : $(date -u +%FT%TZ)"
rm -rf "$W" "$B/pv-gomodcache" "$B/pv-gopath"
mkdir -p "$B/pv-gomodcache" "$B/pv-gopath"
cp -r --preserve=mode "$SRC" "$W"
chmod -R u+w "$W"
cp -a "$T/traefik/.git" "$W/.git"
echo "HEAD de la copie : $(git -C "$W" rev-parse HEAD)"
echo "fichiers suivis modifiés : $(git -C "$W" status --porcelain --untracked-files=no | wc -l)"
git -C "$W" status --porcelain --untracked-files=no | head -5
echo "fichiers non suivis : $(git -C "$W" status --porcelain | grep -c '^??')"
run() {
  env -u GOROOT -u GOFLAGS PATH="$GOB:/usr/bin:/bin" GOFLAGS=-mod=mod GOPROXY="file://$M" GOSUMDB=off GOTOOLCHAIN=local \
    GOWORK=off GOTELEMETRY=off GOMODCACHE="$B/pv-gomodcache" GOPATH="$B/pv-gopath" GOCACHE="$B/gocache" \
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 unshare -rn "$@"
}
run "$CDX" app -json -output "$O/pv-app.cdx.json" -output-version 1.6 -main cmd/traefik \
  -packages -std -licenses -assert-licenses "$W" > "$O/pv-app.log" 2>&1
echo "code app : $?"; sed 's/\x1b\[[0-9;]*m//g' "$O/pv-app.log" | grep -v -i 'git repository' | tail -5 | cut -c1-300
echo "go.mod et go.sum de la copie inchangés ? $(cmp -s "$W/go.mod" "$SRC/go.mod" && echo go.mod-oui || echo go.mod-NON) $(cmp -s "$W/go.sum" "$SRC/go.sum" && echo go.sum-oui || echo go.sum-NON)"
echo "## comparaison"
stat2() {
  jq -c '
    (.metadata.component["bom-ref"]) as $root
    | ((.dependencies // []) | map({key: .ref, value: (.dependsOn // [])}) | from_entries) as $g
    | {composants: (.components | length),
       avec_empreinte: ([.components[] | select((.hashes // []) | length > 0)] | length),
       avec_licence: ([.components[] | select((.licenses // []) | length > 0)] | length),
       aretes: ([.dependencies[]? | (.dependsOn // []) | length] | add),
       directes: (($g[$root] // []) | length)}' "$1"
}
for f in "$T/sbom-pipeline/out/app.cdx.json" "$O/pv-app.cdx.json" "$T/sbom-pipeline/out/bin.cdx.json" "$O/pv-bin.cdx.json"; do
  [ -f "$f" ] && echo "$(basename "$(dirname "$f")")/$(basename "$f") : $(stat2 "$f")"
done
cle() { jq -r '.components[] | "\(.name)@\(.version)\t\((.hashes // []) | map(.content) | join(","))\t\((.licenses // []) | map(.license.id // .license.name // .expression) | join(","))"' "$1" | sort; }
cle "$T/sbom-pipeline/out/app.cdx.json" > "$O/cmp-test2-app.tsv"
cle "$O/pv-app.cdx.json" > "$O/cmp-pv-app.tsv"
echo "app : composants identiques (nom@version, empreinte, licence) : $(comm -12 "$O/cmp-test2-app.tsv" "$O/cmp-pv-app.tsv" | wc -l) sur $(wc -l < "$O/cmp-test2-app.tsv") (test2) et $(wc -l < "$O/cmp-pv-app.tsv") (Nix)"
echo "différences (test2 <, Nix >) :"; diff "$O/cmp-test2-app.tsv" "$O/cmp-pv-app.tsv" | head -12
jq -r '.dependencies[] | .ref as $r | (.dependsOn // [])[] | "\($r) \(.)"' "$T/sbom-pipeline/out/app.cdx.json" | sed -E 's/\?[^ ]*//g' | sort > "$O/cmp-test2-aretes.txt"
jq -r '.dependencies[] | .ref as $r | (.dependsOn // [])[] | "\($r) \(.)"' "$O/pv-app.cdx.json" | sed -E 's/\?[^ ]*//g' | sort > "$O/cmp-pv-aretes.txt"
echo "arêtes identiques : $(comm -12 "$O/cmp-test2-aretes.txt" "$O/cmp-pv-aretes.txt" | wc -l) ; test2 seul : $(comm -23 "$O/cmp-test2-aretes.txt" "$O/cmp-pv-aretes.txt" | wc -l) ; Nix seul : $(comm -13 "$O/cmp-test2-aretes.txt" "$O/cmp-pv-aretes.txt" | wc -l)"
comm -3 "$O/cmp-test2-aretes.txt" "$O/cmp-pv-aretes.txt" | head -6
echo "## X3'd et X6 : bin du binaire Nix contre app Nix, puis contre bin de test2"
mods() { jq -r '.components[] | select(.purl | test("type=module")) | "\(.name)@\(.version)\t\((.hashes // []) | map(.content) | join(","))"' "$1" | sort; }
mods "$O/pv-bin.cdx.json" > "$O/cmp-pv-bin.tsv"
mods "$O/pv-app.cdx.json" > "$O/cmp-pv-app-h.tsv"
mods "$T/sbom-pipeline/out/bin.cdx.json" > "$O/cmp-test2-bin.tsv"
echo "bin Nix contre app Nix : identiques $(comm -12 "$O/cmp-pv-bin.tsv" "$O/cmp-pv-app-h.tsv" | wc -l) ; bin seul $(comm -23 "$O/cmp-pv-bin.tsv" "$O/cmp-pv-app-h.tsv" | wc -l) ; app seul $(comm -13 "$O/cmp-pv-bin.tsv" "$O/cmp-pv-app-h.tsv" | wc -l)"
comm -3 "$O/cmp-pv-bin.tsv" "$O/cmp-pv-app-h.tsv" | head -6
echo "bin Nix contre bin test2 : identiques $(comm -12 "$O/cmp-pv-bin.tsv" "$O/cmp-test2-bin.tsv" | wc -l) ; différents $(comm -3 "$O/cmp-pv-bin.tsv" "$O/cmp-test2-bin.tsv" | wc -l)"
echo "bin Nix, composant principal :"
jq -c '.metadata.component | {name, version, purl}' "$O/pv-bin.cdx.json" | cut -c1-300
jq -r '.metadata.component.properties[]? | "\(.name)=\(.value)"' "$O/pv-bin.cdx.json" | grep -E 'vcs|hash|build' | cut -c1-160
echo "## fin : $(date -u +%FT%TZ)"
