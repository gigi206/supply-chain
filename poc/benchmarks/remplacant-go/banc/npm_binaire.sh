#!/usr/bin/env bash
# Mesures NB-C, NB-G et NB-R du chapitre « npm par le vrai npm » (cadrage-npm-binaire.md), vrai registre, sans mandataire.
# npm 10.9.4 de node 22.22.0 (mise, pas le shim), env -i, HOME neuf, --prefix sur la copie, userconfig et globalconfig vides,
# cache neuf, registre fixé, --update-notifier=false ; copie jetable : package.json (sans scripts) et package-lock.json seuls.
#   C : npm ci --ignore-scripts --no-audit --no-fund, sur npm-cache (C1) et npm-setup-node (C2), sous strace (connect, execve) ;
#   G : npm cache add <URL du verrou> pour chaque couple du registre, sur npm-cache (G1) ;
#   R : octets du cache face à hermeto/deps/npm et nous/deps/npm (npm_cache_lire.py), pour C1, C2 et G1.
# Usage : bash npm_binaire.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
R=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
echo "npm $(env -i "PATH=$NODE:/usr/bin:/bin" "HOME=$W" npm --version) ; node $("$NODE/node" --version) ; début $(date -u +%Y-%m-%dT%H:%M:%SZ)"

copie() {  # $1 cas, $2 dossier
  mkdir -p "$2"; cp "$R/$1/src/package.json" "$R/$1/src/package-lock.json" "$2/"
  python3 -I -c 'import json,sys; f=sys.argv[1]; d=json.load(open(f)); d.pop("scripts",None); open(f,"w").write(json.dumps(d,indent=2)+"\n")' "$2/package.json"
}
lancer() {  # $1 dossier, $2… arguments de npm
  local d=$1; shift; mkdir -p "$d.maison"; : > "$d.vide-u"; : > "$d.vide-g"
  local t0; t0=$(date -u +%H:%M:%SZ)
  (cd "$d" && env -i "PATH=$NODE:/usr/bin:/bin" "HOME=$d.maison" timeout 1800 strace -f -qq -s 300 -e trace=connect,execve -o "$d.strace" \
    npm "$@" --prefix "$d" --userconfig "$d.vide-u" --globalconfig "$d.vide-g" --cache "$d.cache" \
    --registry https://registry.npmjs.org/ --update-notifier=false > "$d.log" 2>&1)
  local r=$?
  echo "$(basename "$d") : code $r ($t0 à $(date -u +%H:%M:%SZ)) ; node_modules : $(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["packages"]))' "$d/node_modules/.package-lock.json" 2>/dev/null || echo absent) entrées ; $(grep -m1 -E 'npm (error|ERR)' "$d.log" | cut -c1-140)"
  echo "  exécutions : $(grep -E 'execve\(' "$d.strace" | grep -v -E '= -1' | grep -o -E 'execve\("[^"]*"' | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
  echo "  connexions 443 : $(grep -c 'htons(443)' "$d.strace") ; 53 : $(grep -c 'htons(53)' "$d.strace") ; autres ports : $(grep -o -E 'htons\([0-9]+\)' "$d.strace" | grep -v -E 'htons\((443|53)\)' | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
  echo "  _logs sous HOME : $(find "$d.maison" -path '*_logs*' -type f 2>/dev/null | wc -l) ; sous le cache : $(find "$d.cache/_logs" -type f 2>/dev/null | wc -l)"
}
lire() {  # $1 dossier, $2 cas
  python3 -I "$BANC/npm_cache_lire.py" "$1.cache/_cacache" "$R/$2/src/package-lock.json" "$R/$2/hermeto/deps/npm" "$R/$2/nous/deps/npm" | sed 's/^/  /'
}

echo "== NB-C : npm ci --ignore-scripts"
copie npm-cache "$W/C1"; lancer "$W/C1" ci --ignore-scripts --no-audit --no-fund; lire "$W/C1" npm-cache
copie npm-setup-node "$W/C2"; lancer "$W/C2" ci --ignore-scripts --no-audit --no-fund; lire "$W/C2" npm-setup-node

echo "== NB-G : npm cache add par URL du verrou"
copie npm-cache "$W/G1"
mapfile -t U < <(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1]))["packages"]; print("\n".join(sorted({v["resolved"] for k,v in d.items() if k and v.get("resolved","").startswith("https://registry.npmjs.org/")})))' "$W/G1/package-lock.json")
echo "  URL distinctes : ${#U[@]}"
lancer "$W/G1" cache add "${U[@]}"; lire "$W/G1" npm-cache
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
