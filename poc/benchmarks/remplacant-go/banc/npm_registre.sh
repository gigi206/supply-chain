#!/usr/bin/env bash
# Mesures NB-A, NB-B et NB-M (cadrage-npm-binaire.md) : node <npm>/bin/npm-cli.js, réglages de npm_binaire.sh, registres de
# banc en https (registre_tls.py, autorité de ac_banc.sh) sur les archives de fermetures/reel/npm-cache/nous recopiées dans la
# forme du registre. N° 1 : tout tel quel. N° 2 : acorn-8.15.0.tgz remplacé par acorn-jsx-5.3.2.tgz, pour tous les clients.
# Usage : bash npm_registre.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$HOME/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm/bin/npm-cli.js
R=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/npm-cache
P1=18481; P2=18482
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
bash "$BANC/ac_banc.sh" "$W/tls"; AC=$W/tls/ac.pem
python3 -I -c 'import json,sys,shutil,pathlib,urllib.parse
d=json.load(open(sys.argv[1]))["packages"]; nous=pathlib.Path(sys.argv[2]); reg=pathlib.Path(sys.argv[3])
for k,v in d.items():
    r=v.get("resolved","")
    if not k or not r.startswith("https://registry.npmjs.org/"): continue
    nom=v.get("name") or k.split("node_modules/")[-1]
    plat=nom.lstrip("@").replace("/","-")+"-"+v["version"]+".tgz"
    c=reg/urllib.parse.unquote(urllib.parse.urlsplit(r).path).lstrip("/")
    c.parent.mkdir(parents=True,exist_ok=True); shutil.copyfile(nous/plat,c)
print(sum(1 for _ in reg.rglob("*.tgz")),"archives au registre de banc")' "$R/src/package-lock.json" "$R/nous/deps/npm" "$W/reg"
: > "$W/p1.log"; : > "$W/p2.log"
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P1" "$W/p1.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
S1=$!
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P2" "$W/p2.log" "$W/tls/srv.pem" "$W/tls/srv.key" --remplace acorn/-/acorn-8.15.0.tgz "$W/reg/acorn-jsx/-/acorn-jsx-5.3.2.tgz" &
S2=$!; sleep 1

copie() {  # $1 dossier, $2 verrou
  mkdir -p "$1"; cp "$R/src/package.json" "$1/"; cp "$2" "$1/package-lock.json"
  python3 -I -c 'import json,sys; f=sys.argv[1]; d=json.load(open(f)); d.pop("scripts",None); open(f,"w").write(json.dumps(d,indent=2)+"\n")' "$1/package.json"
}
cas() {  # $1 nom, $2 port du registre, $3 verrou, $4 « ci » ou « add », $5… variables ou options (« --cafile=… »)
  local n=$1 port=$2 v=$3 cmd=$4; shift 4; local d=$W/$n vars=() opts=()
  for x in "$@"; do case $x in --*) opts+=("$x");; *) vars+=("$x");; esac; done
  copie "$d" "$v"; mkdir -p "$d.maison"; : > "$d.vide-u"; : > "$d.vide-g"
  local a1 a2; a1=$(wc -l < "$W/p1.log"); a2=$(wc -l < "$W/p2.log")
  local args=(ci --ignore-scripts --no-audit --no-fund)
  if [ "$cmd" = add ]; then
    mapfile -t U < <(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1]))["packages"]; print("\n".join(sorted({v["resolved"] for k,v in d.items() if k and v.get("resolved","").startswith("https://")})))' "$d/package-lock.json")
    args=(cache add "${U[@]}")
  fi
  (cd "$d" && env -i "PATH=/usr/bin:/bin" "HOME=$d.maison" "${vars[@]}" timeout 900 strace -f -qq -e trace=connect -o "$d.strace" \
    "$NODE/node" "$CLI" "${args[@]}" "${opts[@]}" --prefix "$d" --userconfig "$d.vide-u" --globalconfig "$d.vide-g" --cache "$d.cache" \
    --registry "https://127.0.0.1:$port/" --update-notifier=false > "$d.log" 2>&1)
  local r=$? b1 b2; b1=$(wc -l < "$W/p1.log"); b2=$(wc -l < "$W/p2.log")
  echo "$n : code $r ; banc 1 : $((b1 - a1)) demandes ($(sed -n "$((a1 + 1)),\$p" "$W/p1.log" | grep -c '^200')) en 200), banc 2 : $((b2 - a2)) ($(sed -n "$((a2 + 1)),\$p" "$W/p2.log" | grep -c '^200 (remplacé)') remplacée) ; connexions 443 hors boucle : $(grep 'htons(443)' "$d.strace" | grep -v -c '127.0.0.1') ; $(grep -m1 -o -E 'npm error code [A-Z_0-9]+|EINTEGRITY|SELF_SIGNED[A-Z_]*|UNABLE_TO[A-Z_]*|unable to [a-z ]+' "$d.log")"
  [ -d "$d.cache/_cacache" ] && python3 -I "$BANC/npm_cache_lire.py" "$d.cache/_cacache" "$R/src/package-lock.json" "$R/hermeto/deps/npm" "$R/nous/deps/npm" | sed -n '2,3p' | sed 's/^/  /'
}
L=$R/src/package-lock.json
python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); p=d["packages"]["node_modules/acorn"]; assert p["resolved"].startswith("https://registry.npmjs.org/"); p["resolved"]=p["resolved"].replace("registry.npmjs.org","registry.yarnpkg.com"); open(sys.argv[2],"w").write(json.dumps(d,indent=2)+"\n")' "$L" "$W/verrou-yarnpkg.json"
cas A0 $P1 "$L" ci
cas A1 $P1 "$L" ci "--cafile=$AC"
cas A2 $P1 "$L" ci NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC"
cas B-a $P2 "$L" ci NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC"
cas M0-b $P1 "$L" add NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC"
cas B-b $P2 "$L" add NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC"
cas M-a $P1 "$W/verrou-yarnpkg.json" ci NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC"
cas M-b $P1 "$W/verrou-yarnpkg.json" add NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC"
kill $S1 $S2; wait $S1 $S2 2>/dev/null
echo "User-Agent vus : $(grep -h -o '\[.*\]' "$W/p1.log" "$W/p2.log" | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
echo "acorn au banc pour M-a et M-b : $(grep -c 'acorn/-/acorn-8.15.0' "$W/p1.log") demandes au total dans le journal du n° 1"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
