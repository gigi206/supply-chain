#!/usr/bin/env bash
# Témoin 2, SBOM : app sur la source de Nix + cache proxyVendor (GOPROXY=file://, sans réseau, cache de modules neuf),
# bin sur le binaire construit par Nix avec proxyVendor ; comparaison avec les SBOM de test2.
set -uo pipefail
T=/home/gigi/test2
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$B/sorties
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
M=$(cat "$O/pv-goModules.txt")
P=$(cat "$O/pv-binaire.txt")
CDX=/nix/store/q5kc9j252n3h01rcdz66s8z9sk6fkqpk-cyclonedx-gomod-1.12.0/bin/cyclonedx-gomod
GOB=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/bin
W=$B/pv-src
export LC_ALL=C
echo "## début : $(date -u +%FT%TZ)"
rm -rf "$W" "$B/pv-gomodcache" "$B/pv-gopath"
mkdir -p "$B/pv-gomodcache" "$B/pv-gopath"
cp -r --no-preserve=mode "$SRC" "$W"
echo "## X4, X5 : informations de construction du binaire Nix proxyVendor"
env -u GOROOT "$GOB/go" version -m "$P/bin/traefik" > "$O/pv-version-m.txt"
echo "lignes dep : $(grep -c -P '^\tdep\t' "$O/pv-version-m.txt") ; dont avec h1 : $(grep -P '^\tdep\t' "$O/pv-version-m.txt" | grep -c 'h1:') ; lignes vcs : $(grep -c 'vcs' "$O/pv-version-m.txt")"
grep -P '^\tbuild\t' "$O/pv-version-m.txt"
grep -F 'klauspost/compress' "$O/pv-version-m.txt"
run() {
  env -u GOROOT -u GOFLAGS PATH="$GOB:/usr/bin:/bin" GOFLAGS=-mod=mod GOPROXY="file://$M" GOSUMDB=off GOTOOLCHAIN=local \
    GOWORK=off GOTELEMETRY=off GOMODCACHE="$B/pv-gomodcache" GOPATH="$B/pv-gopath" GOCACHE="$B/gocache" \
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 "$@"
}
RESEAU=""
if unshare -rn true 2> /dev/null; then RESEAU="unshare -rn"; echo "réseau coupé par unshare -rn"; else echo "unshare -rn indisponible : réseau non coupé (GOPROXY=file:// seul)"; fi
echo "## X3 : app"
run $RESEAU "$CDX" app -json -output "$O/pv-app.cdx.json" -output-version 1.6 -main cmd/traefik \
  -packages -std -licenses -assert-licenses "$W" > "$O/pv-app.log" 2>&1
echo "code app : $?"; grep -v -i 'git repository' "$O/pv-app.log" | tail -5
echo "go.mod et go.sum de la copie inchangés ? $(cmp -s "$W/go.mod" "$SRC/go.mod" && echo go.mod-oui || echo go.mod-NON) $(cmp -s "$W/go.sum" "$SRC/go.sum" && echo go.sum-oui || echo go.sum-NON)"
echo "cache de modules extrait : $(du -sh "$B/pv-gomodcache" | cut -f1)"
echo "## X6 : bin sur le binaire Nix"
run $RESEAU "$CDX" bin -json -output "$O/pv-bin.cdx.json" -output-version 1.6 -licenses "$P/bin/traefik" > "$O/pv-bin.log" 2>&1
echo "code bin : $?"; tail -3 "$O/pv-bin.log"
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
if [ -f "$O/pv-app.cdx.json" ]; then
  cle "$T/sbom-pipeline/out/app.cdx.json" > "$O/cmp-test2-app.tsv"
  cle "$O/pv-app.cdx.json" > "$O/cmp-pv-app.tsv"
  echo "app : lignes nom@version+empreinte+licence identiques : $(comm -12 "$O/cmp-test2-app.tsv" "$O/cmp-pv-app.tsv" | wc -l) sur $(wc -l < "$O/cmp-test2-app.tsv") (test2) et $(wc -l < "$O/cmp-pv-app.tsv") (Nix)"
  echo "différences (test2 <, Nix >) :"; diff "$O/cmp-test2-app.tsv" "$O/cmp-pv-app.tsv" | head -12
  jq -r '.dependencies[] | .ref as $r | (.dependsOn // [])[] | "\($r) \(.)"' "$T/sbom-pipeline/out/app.cdx.json" | sed -E 's/\?[^ ]*//g' | sort > "$O/cmp-test2-aretes.txt"
  jq -r '.dependencies[] | .ref as $r | (.dependsOn // [])[] | "\($r) \(.)"' "$O/pv-app.cdx.json" | sed -E 's/\?[^ ]*//g' | sort > "$O/cmp-pv-aretes.txt"
  echo "arêtes identiques : $(comm -12 "$O/cmp-test2-aretes.txt" "$O/cmp-pv-aretes.txt" | wc -l) ; test2 seul : $(comm -23 "$O/cmp-test2-aretes.txt" "$O/cmp-pv-aretes.txt" | wc -l) ; Nix seul : $(comm -13 "$O/cmp-test2-aretes.txt" "$O/cmp-pv-aretes.txt" | wc -l)"
  comm -3 "$O/cmp-test2-aretes.txt" "$O/cmp-pv-aretes.txt" | head -6
fi
if [ -f "$O/pv-bin.cdx.json" ] && [ -f "$O/pv-app.cdx.json" ]; then
  jq -r '.components[] | select(.purl | test("type=module")) | "\(.name)@\(.version)\t\((.hashes // []) | map(.content) | join(","))"' "$O/pv-bin.cdx.json" | sort > "$O/cmp-pv-bin.tsv"
  jq -r '.components[] | select(.purl | test("type=module")) | "\(.name)@\(.version)\t\((.hashes // []) | map(.content) | join(","))"' "$O/pv-app.cdx.json" | sort > "$O/cmp-pv-app-h.tsv"
  echo "bin Nix contre app Nix : modules+empreinte identiques $(comm -12 "$O/cmp-pv-bin.tsv" "$O/cmp-pv-app-h.tsv" | wc -l) ; bin seul $(comm -23 "$O/cmp-pv-bin.tsv" "$O/cmp-pv-app-h.tsv" | wc -l) ; app seul $(comm -13 "$O/cmp-pv-bin.tsv" "$O/cmp-pv-app-h.tsv" | wc -l)"
  comm -3 "$O/cmp-pv-bin.tsv" "$O/cmp-pv-app-h.tsv" | head -6
  jq -c '.metadata.component | {name, version, props: ([.properties[]? | select(.name | test("vcs|hash"))] )}' "$O/pv-bin.cdx.json" | cut -c1-400
fi
echo "## fin : $(date -u +%FT%TZ)"
