#!/usr/bin/env bash
# Mesures NB-PF, NB-C5 et NB-G2 (cadrage-npm-binaire.md) : node <npm>/bin/npm-cli.js, réglages de npm_binaire.sh.
#   NB-PF : registre de banc (registre_tls.py) servi avec et sans « prefixe/ » (lien prefixe -> .), --registry .../prefixe/ ;
#           (a) npm ci, (b) npm cache add des URL du verrou ; chemins demandés relevés ;
#   NB-C5 : npm-setup-node, un npm ci par triplet os, cpu, libc du verrou, vrai registre, cache partagé ;
#   NB-G2 : npm cache add <nom>@<version> pour les couples du registre de npm-cache, vrai registre.
# Usage : bash npm_prefixe.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$HOME/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm/bin/npm-cli.js
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
P1=18481
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
copie() {  # $1 cas, $2 dossier
  mkdir -p "$2"; cp "$F/$1/src/package.json" "$F/$1/src/package-lock.json" "$2/"
  python3 -I -c 'import json,sys; f=sys.argv[1]; d=json.load(open(f)); d.pop("scripts",None); open(f,"w").write(json.dumps(d,indent=2)+"\n")' "$2/package.json"
}
lancer() {  # $1 dossier, $2 cache, $3 registre, $4… arguments de npm (variables NODE_USE_SYSTEM_CA et SSL_CERT_FILE si AC posé)
  local d=$1 c=$2 reg=$3; shift 3; mkdir -p "$d.maison"; : > "$d.vide-u"; : > "$d.vide-g"
  local v=(); [ -n "${AC:-}" ] && v=(NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC")
  (cd "$d" && env -i "PATH=/usr/bin:/bin" "HOME=$d.maison" "${v[@]}" timeout 1800 "$NODE/node" "$CLI" "$@" --prefix "$d" \
    --userconfig "$d.vide-u" --globalconfig "$d.vide-g" --cache "$c" --registry "$reg" --update-notifier=false > "$d.log" 2>&1)
  echo "$?"
}
urls() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1]))["packages"]; print("\n".join(sorted({v["resolved"] for k,v in d.items() if k and v.get("resolved","").startswith("https://registry.npmjs.org/")})))' "$1"; }

echo "== NB-PF"
bash "$BANC/ac_banc.sh" "$W/tls"; AC=$W/tls/ac.pem
python3 -I -c 'import json,sys,shutil,pathlib,urllib.parse
d=json.load(open(sys.argv[1]))["packages"]; nous=pathlib.Path(sys.argv[2]); reg=pathlib.Path(sys.argv[3])
for k,v in d.items():
    r=v.get("resolved","")
    if not k or not r.startswith("https://registry.npmjs.org/"): continue
    nom=v.get("name") or k.split("node_modules/")[-1]
    c=reg/urllib.parse.unquote(urllib.parse.urlsplit(r).path).lstrip("/")
    c.parent.mkdir(parents=True,exist_ok=True); shutil.copyfile(nous/(nom.lstrip("@").replace("/","-")+"-"+v["version"]+".tgz"),c)' \
  "$F/npm-cache/src/package-lock.json" "$F/npm-cache/nous/deps/npm" "$W/reg"
ln -s . "$W/reg/prefixe"
: > "$W/p1.log"
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P1" "$W/p1.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
S1=$!; sleep 1
REG="https://127.0.0.1:$P1/prefixe/"
copie npm-cache "$W/PF-a"; r=$(lancer "$W/PF-a" "$W/PF-a.cache" "$REG" ci --ignore-scripts --no-audit --no-fund)
n=$(wc -l < "$W/p1.log"); echo "PF-a : code $r ; demandes $n, sous /prefixe/ $(grep -c ' /prefixe/' "$W/p1.log"), à la racine $(grep -v -c ' /prefixe/' "$W/p1.log")"
copie npm-cache "$W/PF-b"; mapfile -t U < <(urls "$W/PF-b/package-lock.json")
r=$(lancer "$W/PF-b" "$W/PF-b.cache" "$REG" cache add "${U[@]}")
echo "PF-b : code $r ; demandes $(( $(wc -l < "$W/p1.log") - n )), sous /prefixe/ $(sed -n "$((n + 1)),\$p" "$W/p1.log" | grep -c ' /prefixe/'), à la racine $(sed -n "$((n + 1)),\$p" "$W/p1.log" | grep -v -c ' /prefixe/')"
kill $S1; wait $S1 2>/dev/null; unset AC

echo "== NB-C5 (vrai registre)"
mapfile -t T < <(python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))["packages"]
print("\n".join(sorted({",".join(v.get("os",[]))+"|"+",".join(v.get("cpu",[]))+"|"+",".join(v.get("libc",[])) for k,v in d.items() if k and (v.get("os") or v.get("cpu") or v.get("libc"))})))' "$F/npm-setup-node/src/package-lock.json")
echo "triplets : ${#T[@]}"
for t in "${T[@]}"; do
  IFS='|' read -r o c l <<< "$t"; a=()
  [ -n "$o" ] && a+=(--os "$o"); [ -n "$c" ] && a+=(--cpu "$c"); [ -n "$l" ] && a+=(--libc "$l")
  n="C5-${o:-hote}-${c:-hote}-${l:-hote}"; copie npm-setup-node "$W/$n"
  echo "$n : code $(lancer "$W/$n" "$W/C5.cache" https://registry.npmjs.org/ ci --ignore-scripts --no-audit --no-fund "${a[@]}")"
done
python3 -I "$BANC/npm_cache_lire.py" "$W/C5.cache/_cacache" "$F/npm-setup-node/src/package-lock.json" "$F/npm-setup-node/hermeto/deps/npm" "$F/npm-setup-node/nous/deps/npm" | sed 's/^/  /'

echo "== NB-G2 (vrai registre)"
copie npm-cache "$W/G2"
mapfile -t S < <(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1]))["packages"]; print("\n".join(sorted({(v.get("name") or k.split("node_modules/")[-1])+"@"+v["version"] for k,v in d.items() if k and v.get("resolved","").startswith("https://registry.npmjs.org/")})))' "$W/G2/package-lock.json")
echo "specs : ${#S[@]}"
echo "G2 : code $(lancer "$W/G2" "$W/G2.cache" https://registry.npmjs.org/ cache add "${S[@]}")"
python3 -I "$BANC/npm_cache_lire.py" "$W/G2.cache/_cacache" "$F/npm-cache/src/package-lock.json" "$F/npm-cache/hermeto/deps/npm" "$F/npm-cache/nous/deps/npm" | sed 's/^/  /'
echo "  documents du registre demandés (journal de npm) : $(grep -h -c -E 'http fetch GET 200 https://registry.npmjs.org/[^ ]*[^z] ' "$W/G2.cache/_logs/"*.log 2>/dev/null | paste -sd+ | bc)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
