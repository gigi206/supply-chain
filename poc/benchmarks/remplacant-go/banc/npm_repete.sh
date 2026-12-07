#!/usr/bin/env bash
# Mesures NB-C3 et NB-C4 (cadrage-npm-binaire.md) : node <npm>/bin/npm-cli.js lancé directement, réglages de npm_binaire.sh.
#   NB-C3 : npm ci --ignore-scripts sur npm-cache, trois passages à cache neuf ; ensemble des archives du cache comparé ;
#   NB-C4 : un npm ci --os/--cpu par couple os et cpu des entrées de plateforme du verrou, cache partagé ; union comptée.
# Usage : bash npm_repete.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$HOME/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm/bin/npm-cli.js
R=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
L=$R/npm-cache/src/package-lock.json
echo "npm $("$NODE/node" "$CLI" --version) ; début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
copie() {
  mkdir -p "$1"; cp "$R/npm-cache/src/package.json" "$L" "$1/"
  python3 -I -c 'import json,sys; f=sys.argv[1]; d=json.load(open(f)); d.pop("scripts",None); open(f,"w").write(json.dumps(d,indent=2)+"\n")' "$1/package.json"
}
lancer() {  # $1 dossier, $2 cache, $3… arguments de npm
  local d=$1 c=$2; shift 2; mkdir -p "$d.maison"; : > "$d.vide-u"; : > "$d.vide-g"
  (cd "$d" && env -i "PATH=/usr/bin:/bin" "HOME=$d.maison" timeout 1800 strace -f -qq -e trace=execve -o "$d.strace" \
    "$NODE/node" "$CLI" "$@" --prefix "$d" --userconfig "$d.vide-u" --globalconfig "$d.vide-g" --cache "$c" \
    --registry https://registry.npmjs.org/ --update-notifier=false > "$d.log" 2>&1)
  echo "$?"
}
ensemble() {  # $1 cache : nombre de fichiers de content-v2 et empreinte de leur liste triée
  find "$1/_cacache/content-v2" -type f -printf '%P\n' | LC_ALL=C sort > "$1.liste"
  echo "$(wc -l < "$1.liste") archives, liste $(sha256sum < "$1.liste" | cut -c1-12)"
}
echo "== NB-C3"
for i in 1 2 3; do
  copie "$W/C3-$i"; r=$(lancer "$W/C3-$i" "$W/C3-$i.cache" ci --ignore-scripts --no-audit --no-fund)
  echo "C3-$i : code $r ; $(ensemble "$W/C3-$i.cache") ; exécutions : $(grep -E 'execve\(' "$W/C3-$i.strace" | grep -v -E '= -1' | grep -o -E 'execve\("[^"]*"' | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
done
echo "== NB-C4"
mapfile -t P < <(python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))["packages"]
print("\n".join(sorted({",".join(v.get("os",[]))+" "+",".join(v.get("cpu",[])) for k,v in d.items() if k and (v.get("os") or v.get("cpu"))})))' "$L")
echo "couples : ${#P[@]}"
for p in "${P[@]}"; do
  o=${p% *}; c=${p#* }; a=()
  [ -n "$o" ] && a+=(--os "$o"); [ -n "$c" ] && a+=(--cpu "$c")
  n="C4-${o:-hote}-${c:-hote}"; copie "$W/$n"
  r=$(lancer "$W/$n" "$W/C4.cache" ci --ignore-scripts --no-audit --no-fund "${a[@]}")
  echo "$n : code $r ; liants dans node_modules : $(ls "$W/$n/node_modules/@unrs" 2>/dev/null | tr '\n' ' ')$(ls -d "$W/$n/node_modules/fsevents" 2>/dev/null | wc -l | sed 's/^/fsevents /')"
done
echo "union C4 : $(ensemble "$W/C4.cache")"
python3 -I "$BANC/npm_cache_lire.py" "$W/C4.cache/_cacache" "$L" "$R/npm-cache/hermeto/deps/npm" "$R/npm-cache/nous/deps/npm" | sed 's/^/  /'
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
