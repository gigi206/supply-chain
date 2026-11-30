#!/usr/bin/env bash
# Q1-Q5 : installation hors ligne depuis le cache yarn de Nix, puis plugin CycloneDX (cas A, cas B), réseau coupé.
set -uo pipefail
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$B/sorties
W=$B/yarn-sbom
HM=$B/yarn-home
PL=$B/plugin-dl/x/package/bin/cyclonedx-yarn-cli.js
C=$(cat "$O/y2-offlineCache.txt")
NODE=/nix/store/b71pp6v8i9v6cjv6d3qnhbsb29p73bcz-nodejs-24.22.3/bin
YO=/nix/store/qmvs1kxr9xsdn80qf5nxvg8jj4ya800r-yarn-berry-offline-4.19.0/bin
R=/home/gigi/test2/sbom-pipeline/out/yarn.cdx.json
export LC_ALL=C
echo "## début : $(date -u +%FT%TZ)"
rm -rf "$W" "$HM"; mkdir -p "$HM"
cp -r --preserve=mode /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source/webui "$W"; chmod -R u+w "$W"
run() { env -i HOME="$HM" PATH="$YO:$NODE:/usr/bin:/bin" YARN_IGNORE_PATH=1 LC_ALL=C unshare -rn "$@"; }
cd "$W" || exit 1
echo "yarn : $(run yarn --version) ; node : $(run node --version)"
run yarn config set enableTelemetry false > /dev/null
run yarn config set enableGlobalCache false > /dev/null
mkdir -p .yarn; cp -r "$C/cache" .yarn/cache; chmod -R u+w .yarn/cache
echo "## Q1 : installation hors ligne"
run yarn install --mode=skip-build > "$O/q1-install.log" 2>&1
echo "code install : $?"; sed 's/\x1b\[[0-9;]*m//g; s/\x1b\]8;;[^\x1b]*\x1b\\//g' "$O/q1-install.log" | grep -E 'YN0013|Done|YN0001|Error' | head -5
ls .yarn/cache | sort > "$O/q-cache-apres-install.txt"; echo "zips après installation : $(wc -l < "$O/q-cache-apres-install.txt")"
echo "## Q2 : cas A"
run node "$PL" --spec-version 1.6 -o "$O/yarn-nix-A.cdx.json" > "$O/q2-plugin-A.log" 2>&1
echo "code plugin A : $?"; sed 's/\x1b\[[0-9;]*m//g' "$O/q2-plugin-A.log" | tail -6 | cut -c1-250
ls .yarn/cache | sort > "$O/q-cache-apres-A.txt"; echo "cache modifié par le plugin A : $(diff -q "$O/q-cache-apres-install.txt" "$O/q-cache-apres-A.txt" > /dev/null && echo non || echo OUI)"
echo "## Q3 : cas B (les 661 zips de Nix remis)"
cp -rn "$C/cache/." .yarn/cache/; chmod -R u+w .yarn/cache
ls .yarn/cache | sort > "$O/q-cache-avant-B.txt"; echo "zips avant B : $(wc -l < "$O/q-cache-avant-B.txt")"
run node "$PL" --spec-version 1.6 -o "$O/yarn-nix-B.cdx.json" > "$O/q3-plugin-B.log" 2>&1
echo "code plugin B : $?"; sed 's/\x1b\[[0-9;]*m//g' "$O/q3-plugin-B.log" | tail -6 | cut -c1-250
ls .yarn/cache | sort > "$O/q-cache-apres-B.txt"; echo "cache modifié par le plugin B : $(diff -q "$O/q-cache-avant-B.txt" "$O/q-cache-apres-B.txt" > /dev/null && echo non || echo OUI)"
echo "## comparaison à la référence"
st() { jq -c '(.metadata.component["bom-ref"]) as $r | ((.dependencies // []) | map({key: .ref, value: (.dependsOn // [])}) | from_entries) as $g | {composants: (.components | length), avec_licence: ([.components[] | select((.licenses // []) | length > 0)] | length), avec_empreinte: ([.components[] | select((.hashes // []) | length > 0)] | length), aretes: ([.dependencies[]? | (.dependsOn // []) | length] | add), directes: (($g[$r] // []) | length)}' "$1"; }
norm() { jq -S 'del(.serialNumber, .metadata.timestamp, .metadata.tools)' "$1"; }
echo "référence : $(st "$R")"
for c in A B; do
  f=$O/yarn-nix-$c.cdx.json
  if [ -s "$f" ]; then
    echo "cas $c : $(st "$f")"
    norm "$R" > "$O/q-ref.norm.json"; norm "$f" > "$O/q-$c.norm.json"
    n=$(diff "$O/q-ref.norm.json" "$O/q-$c.norm.json" | grep -c '^[<>]')
    echo "cas $c : lignes différentes (document entier, champs retirés) : $n"
    diff "$O/q-ref.norm.json" "$O/q-$c.norm.json" | head -12 | cut -c1-200
    echo "cas $c, outils :"; jq -c '[.metadata.tools.components[]? | {name, version}]' "$f"
  else
    echo "cas $c : aucun SBOM écrit"
  fi
done
echo "référence, outils :"; jq -c '[.metadata.tools.components[]? | {name, version}]' "$R"
echo "## fin : $(date -u +%FT%TZ)"
