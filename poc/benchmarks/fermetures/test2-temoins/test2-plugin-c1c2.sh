#!/usr/bin/env bash
# C1 : plugin sur copie neuve + cache brut de la FOD Nix, sans installation. C2 : plugin sur copie du projet de Hermeto.
# Réseau coupé, HOME privé, yarn 4.19.0 hors ligne, Node 24.22.3 du store.
set -uo pipefail
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$B/sorties
PL=$B/plugin-dl/x/package/bin/cyclonedx-yarn-cli.js
C=$(cat "$O/y2-offlineCache.txt")
NODE=/nix/store/b71pp6v8i9v6cjv6d3qnhbsb29p73bcz-nodejs-24.22.3/bin
YO=/nix/store/qmvs1kxr9xsdn80qf5nxvg8jj4ya800r-yarn-berry-offline-4.19.0/bin
R=/home/gigi/test2/sbom-pipeline/out/yarn.cdx.json
export LC_ALL=C
f=$S/test2-plugin-predictions.md; h=$(date -u +%FT%TZ); sed -i "s/@HEURE3@/$h/" "$f"; grep -n '^## Erratum' "$f"
echo "## début : $(date -u +%FT%TZ)"
norm() { jq -S 'del(.serialNumber, .metadata.timestamp, .metadata.tools)' "$1"; }
st() { jq -c '(.metadata.component["bom-ref"]) as $r | ((.dependencies // []) | map({key: .ref, value: (.dependsOn // [])}) | from_entries) as $g | {composants: (.components | length), avec_licence: ([.components[] | select((.licenses // []) | length > 0)] | length), aretes: ([.dependencies[]? | (.dependsOn // []) | length] | add), directes: (($g[$r] // []) | length)}' "$1"; }
temoin() {
  nom=$1; W=$2; HM=$B/home-$nom
  rm -rf "$HM"; mkdir -p "$HM"
  run() { env -i HOME="$HM" PATH="$YO:$NODE:/usr/bin:/bin" YARN_IGNORE_PATH=1 LC_ALL=C unshare -rn "$@"; }
  ( cd "$W" || exit 1
    run yarn config set enableTelemetry false > /dev/null
    run yarn config set enableGlobalCache false > /dev/null
    echo "$nom : zips avant : $(ls .yarn/cache | wc -l) ; install-state : $( [ -f .yarn/install-state.gz ] && echo oui || echo non ) ; node_modules : $( [ -d node_modules ] && echo oui || echo non )"
    ls .yarn/cache | sort > "$O/$nom-cache-avant.txt"
    run node "$PL" --spec-version 1.6 -o "$O/yarn-$nom.cdx.json" > "$O/$nom-plugin.log" 2>&1
    echo "$nom : code plugin : $?"
    sed 's/\x1b\[[0-9;]*m//g' "$O/$nom-plugin.log" | grep -v '^    at ' | grep -E 'Error|LOG' | head -4 | cut -c1-220
    ls .yarn/cache | sort > "$O/$nom-cache-apres.txt"
    echo "$nom : fichiers ajoutés au cache : $(comm -13 "$O/$nom-cache-avant.txt" "$O/$nom-cache-apres.txt" | wc -l)"; comm -13 "$O/$nom-cache-avant.txt" "$O/$nom-cache-apres.txt" | head -4
    echo "$nom : install-state après : $( [ -f .yarn/install-state.gz ] && echo oui || echo non ) ; node_modules après : $( [ -d node_modules ] && echo oui || echo non )"
  )
  if [ -s "$O/yarn-$nom.cdx.json" ]; then
    echo "$nom : $(st "$O/yarn-$nom.cdx.json")"
    norm "$R" > "$O/$nom-ref.norm.json"; norm "$O/yarn-$nom.cdx.json" > "$O/$nom.norm.json"
    echo "$nom : lignes différentes face à la référence : $(diff "$O/$nom-ref.norm.json" "$O/$nom.norm.json" | grep -c '^[<>]')"
    diff "$O/$nom-ref.norm.json" "$O/$nom.norm.json" | head -8 | cut -c1-200
  else
    echo "$nom : aucun SBOM écrit"
  fi
}
echo "## C1"
W1=$B/c1-webui; rm -rf "$W1"
cp -r --preserve=mode /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source/webui "$W1"; chmod -R u+w "$W1"
mkdir -p "$W1/.yarn"; cp -r "$C/cache" "$W1/.yarn/cache"; chmod -R u+w "$W1/.yarn/cache"
temoin c1 "$W1"
echo "## C2"
W2=$B/c2-webui; rm -rf "$W2"; mkdir -p "$W2"
tar -C /home/gigi/test2/hermeto-src/webui --exclude=./node_modules --exclude=./static -cf - . | tar -C "$W2" -xf -
chmod -R u+w "$W2"
temoin c2 "$W2"
echo "## nettoyage"
rm -rf "$W1" "$W2" "$B/home-c1" "$B/home-c2"
echo "test2 modifié depuis 19:57Z : $(find /home/gigi/test2 -xdev -newermt '2026-11-30 19:57:00 UTC' -not -path '*/.bazel-cache/*' -print 2> /dev/null | wc -l)"
echo "## fin : $(date -u +%FT%TZ)"
