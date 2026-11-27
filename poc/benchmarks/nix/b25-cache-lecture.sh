#!/usr/bin/env bash
# Jalon B25 (27/11/2026) : lecture de la FOD cacheYarn (R4, R5) dans le store de banc nix-b25, en lecture seule. Chaque zip
# est extrait dans un dossier neuf ; rien n'y est exécuté. Dossier effacé à la fin.
# Usage (racine du dépôt) : poc/benchmarks/nix/b25-cache-lecture.sh > resultats/b25-cache-lecture.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
cd "$ICI" || exit 1
R=$HOME/.cache/supply-chain-poc/nix-b25/racine
T=$HOME/.cache/supply-chain-poc/nix-b25-lecture
GIT=$HOME/.cache/supply-chain-poc/nix-b21/racine$(nix eval --raw ./b21#traefik.src.outPath)
C=$R$(nix eval --raw ./b25#cacheYarn.outPath)
echo "début : $(date -u +%FT%TZ) ; b25-cache-lecture.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)… ; cache $C"
[ -d "$C" ] || { echo "KO   cache absent"; exit 1; }
[ -e "$T" ] && { echo "KO   $T existe déjà"; exit 1; }
mkdir -p "$T/x"
echo "     NarHash : $(nix path-info --store "local?root=$R" --json --json-format 1 "${C#"$R"}" | jq -r '.[].narHash') ; entrées : $(find "$C" -mindepth 1 | wc -l) ; zip : $(find "$C" -name '*.zip' | wc -l) ; autres : $(find "$C" -type f ! -name '*.zip' | wc -l)"
echo "     liens symboliques : $(find "$C" -type l | wc -l) ; chemins /nix/store dans les noms : $(find "$C" | grep -c /nix/store/ | awk '{print $1-0}')"
echo "## R4 : noms conditionnels du verrou"
awk '/^"/{e=$0} /conditions:/{print e}' "$GIT/webui/yarn.lock" | sed 's/^"//; s/@npm:.*//; s/@patch:.*//' | sort -u > "$T/conditionnels.txt"
echo "     noms conditionnels au verrou : $(wc -l < "$T/conditionnels.txt")"
n=0; while read -r nm; do z=$(printf '%s' "$nm" | sed 's|^@||; s|/|-|'); ls "$C" | grep -q -- "^@\?${z}-npm-" && { n=$((n+1)); echo "       présent : $nm"; }; done < "$T/conditionnels.txt"
echo "     présents dans le cache : $n"
echo "## R4 : octets magiques dans les zips extraits"
for z in "$C"/*.zip; do d="$T/x/$(basename "$z" .zip)"; mkdir -p "$d"; unzip -q -o "$z" -d "$d" 2>/dev/null; done
echo "     fichiers extraits : $(find "$T/x" -type f | wc -l)"
while IFS= read -r -d '' f; do
  m=$(head -c 4 "$f" | od -An -tx1 | tr -d ' \n')
  case "$m" in 7f454c46|4d5a*|feedface|feedfacf|cefaedfe|cffaedfe|0061736d) echo "       $m ${f#"$T/x"/}";; esac
done < <(find "$T/x" -type f -print0) > "$T/magiques.txt"
echo "     ELF, MZ, Mach-O ou wasm : $(wc -l < "$T/magiques.txt")"
cut -c1-200 "$T/magiques.txt" | head -20
echo "     fichiers .node : $(find "$T/x" -name '*.node' | wc -l) ; .wasm : $(find "$T/x" -name '*.wasm' | wc -l)"
find "$T/x" \( -name '*.node' -o -name '*.wasm' \) | sed "s|$T/x/||" | head -20 | sed 's/^/       /'
echo "## R5 : en-tête wasm en base64 (AGFzbQ) dans le JS"
grep -rl --include='*.js' --include='*.cjs' --include='*.mjs' 'AGFzbQ' "$T/x" | sed "s|$T/x/||" | sort > "$T/agfzbq.txt"
echo "     fichiers : $(wc -l < "$T/agfzbq.txt") ; paquets : $(cut -d/ -f1 "$T/agfzbq.txt" | sort -u | wc -l)"
cut -c1-200 "$T/agfzbq.txt" | sed 's/^/       /'
rm -rf -- "$T"
echo "fin : $(date -u +%FT%TZ)"
