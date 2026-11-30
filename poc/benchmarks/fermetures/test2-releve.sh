#!/usr/bin/env bash
# Relevé en lecture seule des essais du propriétaire (~/test2 : Traefik, CycloneDX + Nix + sbomnix) et des témoins
# du 30/11/2026 (sorties gardées dans ~/.cache/supply-chain-argo-l3/test2-temoin). Aucun réseau, aucune construction,
# aucune écriture dans ~/test2 ni dans le store ; seule une copie de go.mod/go.sum est faite dans un dossier temporaire
# sur disque (~/.cache), effacé à la fin. Les chemins du store cités n'ont pas de racine de ramasse-miettes.
set -uo pipefail
export LC_ALL=C
T=$HOME/test2
K=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$K/sorties
GO=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/bin/go
NIXGO=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
NIXYARN=/nix/store/na1cpkz1j1n50yd57vb34yhx10likcib-offline
WEBUI_REF=/nix/store/5y4fk35m1z2m6xbin5wdx5v7f3yb8mqv-traefik-webui-3.0.0
WEBUI_NIX=/nix/store/qhkv8q58xakzacywa1spvvwxafi4b4li-traefik-webui-3.0.0-yarn-nix
BIN_PV=/nix/store/9zi1lbxv296d44jb2pv3br47acnv7x2m-traefik-3.0.0-nix-proxyvendor/bin/traefik
BIN_PV_YARN=/nix/store/x6fpg8fncccpxakxwaxx9igwkp85279z-traefik-3.0.0-nix-proxyvendor/bin/traefik
HGO=$T/hermeto-output/deps/gomod/pkg/mod/cache/download
HYARN=$T/hermeto-yarn-output/deps/yarn/cache
P=$T/sbom-pipeline/out
TMP=$(mktemp -d "$K/releve.XXXXXX")
trap 'chmod -R u+w "$TMP" 2> /dev/null; rm -rf "$TMP"' EXIT
gox() { env -u GOROOT -u GOFLAGS GOTELEMETRY=off "$GO" "$@"; }
sbomstat() {
  # (journal 1 : les SBOM de Hermeto n'ont pas de metadata.component, d'où l'accès protégé ci-dessous)
  jq -c '
    (.metadata.component? // {} | .["bom-ref"]? // "") as $r
    | ((.dependencies // []) | map({key: .ref, value: (.dependsOn // [])}) | from_entries) as $g
    | {spec: .specVersion,
       composants: (.components // [] | length),
       avec_empreinte: ([.components[]? | select((.hashes // []) | length > 0)] | length),
       avec_licence: ([.components[]? | select((.licenses // []) | length > 0)] | length),
       aretes: ([.dependencies[]? | (.dependsOn // []) | length] | add),
       directes: (($g[$r] // []) | length),
       purl: ([.. | objects | select(has("purl")) | .purl | capture("^pkg:(?<t>[^/]+)/").t] | group_by(.) | map({(.[0]): length}) | add)}' "$1"
}
norm() { jq -S 'del(.serialNumber, .metadata.timestamp, .metadata.tools)' "$1"; }
modset() { jq -r '.components[] | select(.purl | test("type=module")) | .purl | sub("^pkg:golang/"; "") | sub("\\?.*$"; "") | ascii_downcase | gsub("%2b"; "+")' "$1" | sort -u; }

echo "## 0. Fichiers lus (sha256)"
for f in sbom-pipeline/run.sh sbom-pipeline/check.js nix-build/flake.nix nix-build/flake.lock traefik/go.mod traefik/go.sum \
         traefik/webui/yarn.lock traefik/webui/package.json traefik/webui/.yarnrc.yml \
         hermeto-output/bom.json hermeto-yarn-output/bom.json sbom-pipeline/out/app.cdx.json sbom-pipeline/out/bin.cdx.json \
         sbom-pipeline/out/yarn.cdx.json sbom-pipeline/out/nix-buildtime.cdx.json sbom-pipeline/out/release.cdx.json; do
  printf '%s  %s\n' "$(sha256sum "$T/$f" | cut -c1-16)" "$f"
done
echo "run.sh l. 51-52 :"; sed -n '51,52p' "$T/sbom-pipeline/run.sh"
echo "run.sh l. 243 et 259 :"; sed -n '243p;259p' "$T/sbom-pipeline/run.sh"
echo "check.js l. 247-248 :"; sed -n '247,248p' "$T/sbom-pipeline/check.js"

echo "## 1. SBOM des essais du propriétaire"
for f in hermeto-output/bom.json hermeto-yarn-output/bom.json sbom-pipeline/out/app.cdx.json sbom-pipeline/out/bin.cdx.json \
         sbom-pipeline/out/yarn.cdx.json sbom-pipeline/out/nix-buildtime.cdx.json sbom-pipeline/out/release.cdx.json; do
  echo "$f : $(sbomstat "$T/$f")"
done
echo "release.cdx.json, composants imbriqués (bom-ref) : $(jq '[.. | objects | select(has("bom-ref") and has("name") and has("type"))] | length' "$P/release.cdx.json")"
echo "app : composants sans licence :"; jq -r '.components[] | select((.licenses // []) | length == 0) | "  \(.name)@\(.version)"' "$P/app.cdx.json"
echo "app : forme des licences : $(jq -c '[.components[] | (.licenses // [])[] | (if .license.acknowledgement then .license.acknowledgement else "sans acknowledgement" end)] | group_by(.) | map({(.[0]): length}) | add' "$P/app.cdx.json")"
echo "yarn (plugin) : forme des licences : $(jq -c '[.components[] | (.licenses // [])[] | (.license.acknowledgement // .acknowledgement // "sans")] | group_by(.) | map({(.[0]): length}) | add' "$P/yarn.cdx.json")"
echo "nix-buildtime : composant des modules Go : $(jq -c '[.components[] | select(.name | test("go-modules")) | {name, version, purl, hashes}]' "$P/nix-buildtime.cdx.json")"
echo "manifeste du pipeline : binaire et interface : $(jq -c '{binary, webui: .inputs.webuiDirectory}' "$P/manifest.json")"

echo "## 2. Arbre de app face à go.mod"
awk '/^require \(/{b=1;next} b&&/^\)/{b=0} b{print}' "$T/traefik/go.mod" > "$TMP/req.txt"
echo "go.mod : require $(grep -c . "$TMP/req.txt") ; // indirect $(grep -c '// indirect' "$TMP/req.txt") ; directs $(grep -v -c '// indirect' "$TMP/req.txt")"
grep -v '// indirect' "$TMP/req.txt" | awk '{print tolower($1)}' | sort -u > "$TMP/directs-gomod.txt"
jq -r '(.metadata.component["bom-ref"]) as $r | .dependencies[] | select(.ref == $r) | .dependsOn[]' "$P/app.cdx.json" | sed 's/^pkg:golang\///; s/@.*//' | tr 'A-Z' 'a-z' | sort -u > "$TMP/directs-app.txt"
echo "directs : go.mod $(wc -l < "$TMP/directs-gomod.txt") ; racine de app $(wc -l < "$TMP/directs-app.txt") ; communs $(comm -12 "$TMP/directs-gomod.txt" "$TMP/directs-app.txt" | wc -l)"
echo "go.mod seul :"; comm -23 "$TMP/directs-gomod.txt" "$TMP/directs-app.txt" | sed 's/^/  /'
echo "app seul :"; comm -13 "$TMP/directs-gomod.txt" "$TMP/directs-app.txt" | sed 's/^/  /'
echo "remplacements de go.mod :"; grep -E '^replace|=>' "$T/traefik/go.mod" | sed 's/^/  /' | head -5
echo "atteignables depuis la racine (app, yarn) : $(for f in app yarn; do jq -r '(.metadata.component["bom-ref"]) as $root | ((.dependencies // []) | map({key: .ref, value: (.dependsOn // [])}) | from_entries) as $g | {seen: {}, todo: [$root]} | until(.todo | length == 0; (.todo[0]) as $n | if .seen[$n] then .todo |= .[1:] else .seen[$n] = true | .todo = (.todo[1:] + ($g[$n] // [])) end) | .seen | length' "$P/$f.cdx.json"; done | tr '\n' ' ')"

echo "## 3. Empreintes « SHA-256 » de app = h1 de go.sum ?"
egal=0; diff=0; absent=0
while IFS=$'\t' read -r n v h; do
  l=$(grep -F "$n $v h1:" "$T/traefik/go.sum" | head -1)
  if [ -z "$l" ]; then absent=$((absent + 1)); continue; fi
  hx=$(printf '%s' "${l##*h1:}" | base64 -d | od -An -tx1 | tr -d ' \n')
  if [ "$hx" = "$h" ]; then egal=$((egal + 1)); else diff=$((diff + 1)); fi
done < <(jq -r '.components[] | select(.hashes != null) | [.name, .version, (.hashes[] | select(.alg == "SHA-256") | .content)] | @tsv' "$P/app.cdx.json")
echo "égales au h1 : $egal ; différentes : $diff ; absentes de go.sum : $absent"

echo "## 4. Portée : Hermeto, app, liste de construction de Go"
modset "$T/hermeto-output/bom.json" > "$TMP/h.txt"
modset "$P/app.cdx.json" > "$TMP/a.txt"
echo "Hermeto type=module $(wc -l < "$TMP/h.txt") ; app $(wc -l < "$TMP/a.txt") ; communs $(comm -12 "$TMP/h.txt" "$TMP/a.txt" | wc -l) ; Hermeto seul $(comm -23 "$TMP/h.txt" "$TMP/a.txt" | wc -l) ; app seul $(comm -13 "$TMP/h.txt" "$TMP/a.txt" | wc -l)"
echo "app seul :"; comm -13 "$TMP/h.txt" "$TMP/a.txt" | sed 's/^/  /'
echo "Hermeto seul (8 premiers) :"; comm -23 "$TMP/h.txt" "$TMP/a.txt" | head -8 | sed 's/^/  /'
# (journal 3) Hermeto seul, séparé entre modules téléchargés (un .zip dans le cache de Nix) et autres entrées
find "$NIXGO" -name '*.zip' | sed -E "s#^$NIXGO/##; s#/@v/#@#; s#\.zip\$##" | perl -pe 's/!([a-z])/uc($1)/ge' | tr 'A-Z' 'a-z' | sort -u > "$TMP/nz.txt"
comm -23 "$TMP/h.txt" "$TMP/a.txt" > "$TMP/hseul.txt"
echo "Hermeto seul : avec un .zip téléchargé $(comm -12 "$TMP/hseul.txt" "$TMP/nz.txt" | wc -l) ; sans .zip $(comm -23 "$TMP/hseul.txt" "$TMP/nz.txt" | wc -l)"
comm -23 "$TMP/hseul.txt" "$TMP/nz.txt" | sed 's/^/  sans .zip : /'
echo "Hermeto : entrées avec un .zip téléchargé $(comm -12 "$TMP/h.txt" "$TMP/nz.txt" | wc -l) sur $(wc -l < "$TMP/h.txt")"
mkdir -p "$TMP/gomod/pkg/config/dynamic/ext" "$TMP/gocache"
cp "$T/traefik/go.mod" "$T/traefik/go.sum" "$TMP/gomod/"
cp "$T/traefik/pkg/config/dynamic/ext/go.mod" "$TMP/gomod/pkg/config/dynamic/ext/"
goc() { (cd "$TMP/gomod" && env -u GOROOT -u GOFLAGS GOFLAGS=-mod=mod GOPROXY=off GOSUMDB=off GOTOOLCHAIN=local GOWORK=off \
  GOMODCACHE="$T/hermeto-output/deps/gomod/pkg/mod" GOCACHE="$TMP/gocache" GOTELEMETRY=off "$GO" "$@"); }
goc list -m -e -f '{{.Path}}@{{.Version}}{{if .Error}} ERREUR{{end}}' all > "$TMP/golist.txt" 2> /dev/null
echo "go list -m -e all (hors réseau, cache de Hermeto) : lignes $(wc -l < "$TMP/golist.txt") ; en erreur $(grep -c ERREUR "$TMP/golist.txt")"
goc mod graph > "$TMP/graph.txt" 2> /dev/null; echo "go mod graph : code $? ; arêtes $(wc -l < "$TMP/graph.txt")"
cmp -s "$TMP/gomod/go.mod" "$T/traefik/go.mod" && cmp -s "$TMP/gomod/go.sum" "$T/traefik/go.sum" && echo "copie de go.mod/go.sum inchangée"
R=$(jq -r '.metadata.component["bom-ref"]' "$P/app.cdx.json" | sed -E 's#^pkg:golang/##; s/\?.*$//; s/#.*$//' | tr 'A-Z' 'a-z')
awk '{ c=$2; sub(/@.*/, "", c); print tolower($1) "\t" tolower(c) }' "$TMP/graph.txt" | sort -u > "$TMP/gmg.tsv"
jq -r '.dependencies[] | .ref as $r | (.dependsOn // [])[] | [$r, .] | @tsv' "$P/app.cdx.json" \
  | sed -E 's#pkg:golang/##g; s/\?[^\t]*//g; s/#[^\t]*//g; s/%2[bB]/+/g' | tr 'A-Z' 'a-z' \
  | awk -F'\t' -v r="$R" '{ p=$1; if (p == r) p="github.com/traefik/traefik/v3"; c=$2; sub(/@.*/, "", c); print p "\t" c }' | sort -u > "$TMP/app-pc.tsv"
echo "arêtes de app (parent@version, nom de l'enfant) : $(wc -l < "$TMP/app-pc.tsv") ; retrouvées dans go mod graph : $(comm -12 "$TMP/app-pc.tsv" "$TMP/gmg.tsv" | wc -l)"
echo "absentes :"; comm -23 "$TMP/app-pc.tsv" "$TMP/gmg.tsv" | sed 's/^/  /'

echo "## 5. Binaires : informations de construction"
for b in "$P/traefik-clean" "$(readlink -f "$T/nix-build/result")/bin/traefik" "$BIN_PV" "$BIN_PV_YARN"; do
  gox version -m "$b" > "$TMP/vm.txt" 2>&1
  echo "$(sha256sum "$b" | cut -c1-16) $(stat -c %s "$b") o : dep $(grep -c -P '^\tdep\t' "$TMP/vm.txt") ; dep avec h1 $(grep -P '^\tdep\t' "$TMP/vm.txt" | grep -c 'h1:') ; lignes vcs $(grep -c 'vcs' "$TMP/vm.txt") ; $b"
done

echo "## 6. Cache Go de Nix (proxyVendor) face au cache de Hermeto"
for ext in zip ziphash mod info; do
  e=0; d=0; a=0
  while IFS= read -r z; do
    rel=${z#"$NIXGO"/}
    if [ -f "$HGO/$rel" ]; then if cmp -s "$z" "$HGO/$rel"; then e=$((e + 1)); else d=$((d + 1)); fi; else a=$((a + 1)); fi
  done < <(find "$NIXGO" -name "*.$ext")
  echo ".$ext : Nix $(find "$NIXGO" -name "*.$ext" | wc -l) ; Hermeto $(find "$HGO" -name "*.$ext" | wc -l) ; identiques $e ; différents $d ; absents chez Hermeto $a"
done

echo "## 7. Témoins Go (sorties gardées)"
echo "vendorHash proxyVendor : $(cat "$O/pv-vendorHash.txt")"
echo "app sur source vendor de Nix : $(grep -c . "$O/app-vendor-nix.log") lignes de journal ; erreur : $(sed 's/\x1b\[[0-9;]*m//g' "$O/app-vendor-nix.log" | grep -o 'failed to apply module graph[^"]*' | head -1)"
echo "mod -test : $(sed 's/\x1b\[[0-9;]*m//g' "$O/pv-mod-test.log" | grep -o 'failed to collect modules[^"]*' | head -1)"
for f in pv-app.cdx.json pv-bin.cdx.json vendor-bin.cdx.json; do echo "$f ($(sha256sum "$O/$f" | cut -c1-16)) : $(sbomstat "$O/$f")"; done
norm "$P/app.cdx.json" > "$TMP/n1"; norm "$O/pv-app.cdx.json" > "$TMP/n2"
echo "pv-app face à app de test2 (document trié, sans serial/timestamp/tools) : lignes différentes $(diff "$TMP/n1" "$TMP/n2" | grep -c '^[<>]')"
jq -r '.components[] | select(.purl | test("type=module")) | "\(.name)@\(.version)\t\((.hashes // []) | map(.content) | join(","))"' "$O/pv-bin.cdx.json" | sort > "$TMP/b1"
jq -r '.components[] | select(.purl | test("type=module")) | "\(.name)@\(.version)\t\((.hashes // []) | map(.content) | join(","))"' "$O/pv-app.cdx.json" | sort > "$TMP/b2"
jq -r '.components[] | select(.purl | test("type=module")) | "\(.name)@\(.version)\t\((.hashes // []) | map(.content) | join(","))"' "$P/bin.cdx.json" | sort > "$TMP/b3"
echo "bin du binaire Nix face à app : identiques $(comm -12 "$TMP/b1" "$TMP/b2" | wc -l) ; différents $(comm -3 "$TMP/b1" "$TMP/b2" | wc -l) ; face au bin de test2 : identiques $(comm -12 "$TMP/b1" "$TMP/b3" | wc -l) ; différents $(comm -3 "$TMP/b1" "$TMP/b3" | wc -l)"
echo "version principale du bin Nix : $(jq -c '.metadata.component.version' "$O/pv-bin.cdx.json")"

echo "## 8. yarn : verrou, cache de Hermeto, cache de Nix"
L=$T/traefik/webui/yarn.lock
echo "verrou : entrées $(grep -c -E '^  resolution:' "$L") ; checksums $(grep -c '^  checksum:' "$L") ; npm sans checksum $(awk 'BEGIN{RS=""} !/checksum:/ && /languageName: node/ {n++} END{print n}' "$L") (dont avec conditions $(awk 'BEGIN{RS=""} !/checksum:/ && /languageName: node/ && /conditions:/ {n++} END{print n}' "$L"))"
grep -E '^  checksum: 10c0/' "$L" | sed 's#.*10c0/##' | sort -u > "$TMP/lock.txt"
for z in "$HYARN"/*.zip; do sha512sum "$z" | cut -d' ' -f1; done | sort -u > "$TMP/hy.txt"
for z in "$NIXYARN"/cache/*.zip; do sha512sum "$z" | cut -d' ' -f1; done | sort -u > "$TMP/ny.txt"
jq -r '.[]' "$NIXYARN/missing-hashes.json" | sort -u > "$TMP/mh.txt"
echo "Hermeto : zips $(ls "$HYARN" | wc -l) ; sha512 dans le verrou $(comm -12 "$TMP/hy.txt" "$TMP/lock.txt" | wc -l) ; hors verrou $(comm -23 "$TMP/hy.txt" "$TMP/lock.txt" | wc -l)"
echo "Hermeto hors verrou :"
for z in "$HYARN"/*.zip; do s=$(sha512sum "$z" | cut -d' ' -f1); grep -q -F "$s" "$TMP/lock.txt" || echo "  $(basename "$z")"; done
diff -rq "$HYARN" "$T/nix-inputs/yarn-cache" > /dev/null && echo "nix-inputs/yarn-cache du flake de test2 = cache de Hermeto (diff -rq vide)"
echo "missing-hashes.json : entrées $(jq length "$NIXYARN/missing-hashes.json") ; égal à celui de ~/.cache : $(cmp -s "$NIXYARN/missing-hashes.json" "$K/missing-hashes.json" && echo oui || echo non)"
echo "Nix : zips $(ls "$NIXYARN/cache" | wc -l) ; taille $(du -sh "$NIXYARN/cache" | cut -f1) ; sha512 attendus (verrou ou missing) $(sort -u "$TMP/lock.txt" "$TMP/mh.txt" | comm -12 "$TMP/ny.txt" - | wc -l) ; inattendus $(sort -u "$TMP/lock.txt" "$TMP/mh.txt" | comm -23 "$TMP/ny.txt" - | wc -l)"
echo "Hermeto ∩ Nix $(comm -12 "$TMP/hy.txt" "$TMP/ny.txt" | wc -l) ; Hermeto seul $(comm -23 "$TMP/hy.txt" "$TMP/ny.txt" | wc -l) ; Nix seul $(comm -13 "$TMP/hy.txt" "$TMP/ny.txt" | wc -l) (dont dans missing-hashes $(comm -13 "$TMP/hy.txt" "$TMP/ny.txt" | comm -12 - "$TMP/mh.txt" | wc -l))"
echo "checksums du verrou sans zip Nix :"; comm -13 "$TMP/ny.txt" "$TMP/lock.txt" | while read -r h; do awk -v h="$h" 'BEGIN{RS=""} index($0, h) {print}' "$L" | grep -E '^  resolution:' | sed 's/^/ /'; done
echo "interface web Nix face à celle du flake de test2 : fichiers $(find "$WEBUI_NIX" -type f | wc -l) / $(find "$WEBUI_REF" -type f | wc -l) ; diff -r : $(diff -rq "$WEBUI_NIX" "$WEBUI_REF" > /dev/null && echo vide || echo DIFFÉRENT)"
echo "journal de l'interface Nix : $(sed 's/\x1b\[[0-9;]*m//g' "$O/y6-webui-build.log" | grep -c 'build scripts have been disabled') avertissements YN0004 ; version $(sed -n '/^4\.[0-9]*\.[0-9]*$/p' "$O/y6-webui-build.log" | head -1)"

echo "## 9. Plugin SBOM yarn"
echo "plugin.tgz sha512 = integrity relevée le 30/11 : $( [ "sha512-$(openssl dgst -sha512 -binary "$K/plugin-dl/plugin.tgz" | base64 -w0)" = "$(cat "$O/plugin-integrity.txt")" ] && echo oui || echo NON)"
echo "référence ($P/yarn.cdx.json) : $(sbomstat "$P/yarn.cdx.json")"
for f in yarn-c1.cdx.json yarn-nix-B.cdx.json; do
  norm "$P/yarn.cdx.json" > "$TMP/r"; norm "$O/$f" > "$TMP/x"
  echo "$f ($(sha256sum "$O/$f" | cut -c1-16)) : $(sbomstat "$O/$f") ; lignes différentes face à la référence $(diff "$TMP/r" "$TMP/x" | grep -c '^[<>]') ; outils $(jq -c '[.metadata.tools.components[]? | "\(.name)@\(.version)"]' "$O/$f")"
done
echo "outils de la référence : $(jq -c '[.metadata.tools.components[]? | "\(.name)@\(.version)"]' "$P/yarn.cdx.json")"
for f in q2-plugin-A.log c2-plugin.log; do echo "$f : $(sed 's/\x1b\[[0-9;]*m//g' "$O/$f" | grep -o 'Missing sources for [^ ]*' | head -1)"; done
jq -r 'keys[]' "$NIXYARN/missing-hashes.json" | sed 's/@npm:/@/' | sort > "$TMP/mhk"
echo "référence : licences des 45 paquets de missing-hashes : $(jq -r '.components[] | "\(.group // "" | if . == "" then "" else . + "/" end)\(.name)@\(.version)\t\((.licenses // []) | map(.license.id // .expression) | join(","))"' "$P/yarn.cdx.json" | sort | join -t$'\t' "$TMP/mhk" - | cut -f2 | sort | uniq -c | tr '\n' ' ')"
echo "projet de Hermeto : zips darwin dans .yarn/cache $(ls "$T/hermeto-src/webui/.yarn/cache" | grep -c -i darwin) ; ~/.yarn/berry/cache $( [ -d "$HOME/.yarn/berry/cache" ] && echo présent || echo absent)"

echo "## 11. Extraits des sources lues (ajout du journal 3)"
YBF=/nix/store/rynr75c3pbfk66pchy7xmw5qjc39qk04-source
HOOK=/nix/store/lr3ghyhhhqnv1hgbh66l3jjn6anl9nan-yarn-berry-config-hook/nix-support/setup-hook
CDXG=/nix/store/q5kc9j252n3h01rcdz66s8z9sk6fkqpk-cyclonedx-gomod-1.12.0/bin/cyclonedx-gomod
echo "### yarn-berry-fetcher 1.3.2, src/cache/fetch.rs : filtre, missing-hashes, refus"
grep -n -E 'is_real_source|missing_hashes.is_empty|OUTDATED_MISSING_HASHES_ERR\}|actual_integrity != integrity|got wrong hash' "$YBF/src/cache/fetch.rs"
echo "### src/main.rs : entrées exclues et adresse npm"
grep -n -E '"workspace", "patch", "link"|registry.npmjs.org' "$YBF/src/main.rs"
echo "### src/missing_hashes.rs : entrées visées et calcul"
grep -n -E 'integrity_sha512\(\)\.is_none|fetch_to_tempfile|Sha512::new' "$YBF/src/missing_hashes.rs"
echo "### crochet yarnBerryConfigHook (nixpkgs 9de57ddb) : les deux installations"
grep -n -E 'install --mode=skip-build|YARN_ENABLE_SCRIPTS|install --inline-builds' "$HOOK"
echo "### cyclonedx-gomod 1.12.0 : aide de app et de mod"
"$CDXG" app -h 2>&1 | grep -n -E 'evidence|assert|confidence|git' | head -8
"$CDXG" mod -h 2>&1 | grep -n -E '^  -test'
echo "### rapport du propriétaire : version de Hermeto annoncée (non vérifiée ici)"
grep -n -E 'Hermeto 0\.[0-9]+\.[0-9]+' "$T/RAPPORT-nix-traefik.md" | head -3

echo "## 10. ~/test2 non modifié depuis 2026-11-30T19:57:00Z"
echo "fichiers plus récents (hors .bazel-cache) : $(find "$T" -xdev -newermt '2026-11-30 19:57:00 UTC' -not -path '*/.bazel-cache/*' -print 2> /dev/null | wc -l)"
