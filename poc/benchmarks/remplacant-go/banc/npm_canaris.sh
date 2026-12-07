#!/usr/bin/env bash
# Mesures NB-S, NB-S2, NB-S3 et NB-S4 (cadrage-npm-binaire.md) : paquets de banc à canaris (touch dans $W/canaris),
# servis par registre_tls.py (https, autorité de ac_banc.sh) ; verrous v3 écrits par npm_canaris_projet.py ;
# node <npm>/bin/npm-cli.js, réglages de (a') ; exécutions relevées par strace (execve).
# Usage : bash npm_canaris.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/canaris"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$HOME/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm/bin/npm-cli.js
P1=18481
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
bash "$BANC/ac_banc.sh" "$W/tls"; AC=$W/tls/ac.pem
python3 -I "$BANC/npm_canaris_projet.py" "$W" || exit 1
: > "$W/p1.log"
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P1" "$W/p1.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
S1=$!; sleep 1
cas() {  # $1 nom, $2 projet modèle, $3 « retire » ou « garde », $4… options de npm
  local n=$1 m=$2 s=$3; shift 3; local d=$W/$n
  rm -rf "$W/canaris"; mkdir -p "$W/canaris"
  cp -r "$W/modeles/$m" "$d"
  [ "$s" = retire ] && python3 -I -c 'import json,sys,pathlib
for f in pathlib.Path(sys.argv[1]).rglob("package.json"):
    d=json.loads(f.read_text()); d.pop("scripts",None); f.write_text(json.dumps(d,indent=2)+"\n")' "$d"
  mkdir -p "$d.maison"; : > "$d.vu"; : > "$d.vg"
  (cd "$d" && env -i "PATH=/usr/bin:/bin" "HOME=$d.maison" NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC" timeout 600 \
    strace -f -qq -e trace=execve -o "$d.strace" "$NODE/node" "$CLI" ci "$@" --no-audit --no-fund --prefix "$d" \
    --userconfig "$d.vu" --globalconfig "$d.vg" --cache "$d.cache" --registry "https://127.0.0.1:$P1/" --update-notifier=false > "$d.log" 2>&1)
  local r=$?
  echo "$n : code $r ; canaris [$(ls "$W/canaris" | tr '\n' ' ')] ; exécutions : $(grep -E 'execve\(' "$d.strace" | grep -v -E '= -1' | grep -o -E 'execve\("[^"]*"' | sed 's/execve("//; s/"$//' | xargs -r -n1 basename | sort | uniq -c | tr -s ' ' | tr '\n' ';') ; node-gyp : $(grep -c 'node-gyp' "$d.strace") ; $(grep -m1 -E 'npm error code' "$d.log")"
}
cas S-closure scripts retire --ignore-scripts
cas S3-garde scripts garde --ignore-scripts
cas S-temoin scripts garde
cas S4 gyp retire --ignore-scripts
cas S4-temoin gyp retire
cas S2 git retire --ignore-scripts
kill $S1; wait $S1 2>/dev/null
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
