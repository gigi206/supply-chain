#!/usr/bin/env bash
# Jalon B25, complément (28/11/2026) : wasm compilé en amont dans les OUTILS de la construction (yarn.js, sources de Node
# 24.22.3), en lecture seule, sur le store de banc nix-b25. Rien n'est exécuté ; dossier d'extraction effacé à la fin.
# Usage (racine du dépôt) : poc/benchmarks/nix/b25-wasm-outils.sh > resultats/b25-journaux/b25-wasm-outils.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
cd "$ICI" || exit 1
R=$HOME/.cache/supply-chain-poc/nix-b25/racine
T=$HOME/.cache/supply-chain-poc/nix-b25-node
echo "début : $(date -u +%FT%TZ) ; b25-wasm-outils.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)…"
Y=$R$(nix eval --raw ./b25#yarnJs.outPath)
echo "## yarn.js 4.18.0 ($(stat -c %s "$Y") octets)"
echo "     AGFzbQ : $(grep -o AGFzbQ "$Y" | wc -l) ; data:application/octet-stream;base64 : $(grep -o 'data:application/octet-stream;base64' "$Y" | wc -l) ; appels : $(grep -o 'WebAssembly\.[a-zA-Z]*' "$Y" | sort | uniq -c | tr -s ' ' | paste -sd',' -)"
echo "     indice emscripten : $(grep -o 'Build with -s ASSERTIONS=1' "$Y" | wc -l) ; libzip cité : $(grep -o -i 'libzip' "$Y" | wc -l)"
S=$(nix eval --raw ./b24#legacyPackages.x86_64-linux.pkgs.nodejs-slim_24.src)
echo "## sources de Node : $S"
[ -f "$R$S" ] || { echo "KO   source absente du store de banc"; exit 1; }
rm -rf -- "$T"; mkdir -p "$T"; tar -xf "$R$S" -C "$T"; D=$(find "$T" -mindepth 1 -maxdepth 1 -type d)
echo "     .wasm : $(find "$D" -name '*.wasm' | wc -l), dont hors test/ : $(find "$D" -name '*.wasm' -not -path '*/test/*' | wc -l)"
find "$D" -name '*.wasm' -not -path '*/test/*' | sed "s|$D/||" | sed 's/^/       /'
echo "     JS avec AGFzbQ, hors test/ :"
grep -rl --include='*.js' --include='*.cjs' --include='*.mjs' AGFzbQ "$D" | grep -v '/test/' | sed "s|$D/||" | sed 's/^/       /'
echo "     node.gyp : $(grep -o "'node_use_amaro%': '[a-z]*'" "$D/node.gyp") ; deps/amaro/dist/index.js : $(stat -c %s "$D/deps/amaro/dist/index.js") octets ; deps/undici/undici.js : $(stat -c %s "$D/deps/undici/undici.js") octets"
echo "     amaro embarqué dans les modules intégrés (node.gyp) : $(grep -c 'deps/amaro/dist/index.js' "$D/node.gyp") ; undici : $(grep -c 'deps/undici/undici.js' "$D/node.gyp")"
rm -rf -- "$T"
echo "fin : $(date -u +%FT%TZ)"
