#!/usr/bin/env bash
# Mesures NB-LOC et NB-LP (cadrage-npm-binaire.md) : entrées git et https en archives locales file:// (npm_local_projet.py),
# registre de banc pour canari-dep ; puis npm ci --legacy-peer-deps sur npm-setup-node (vrai registre).
# Usage : bash npm_local.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/canaris"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$HOME/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm/bin/npm-cli.js
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
P1=18481
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
bash "$BANC/ac_banc.sh" "$W/tls"; AC=$W/tls/ac.pem
python3 -I "$BANC/npm_canaris_projet.py" "$W" > /dev/null || exit 1
python3 -I "$BANC/npm_local_projet.py" "$W" || exit 1
: > "$W/p1.log"
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P1" "$W/p1.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
S1=$!; sleep 1
cas() {  # $1 nom, $2… options de npm
  local n=$1; shift; local d=$W/$n
  rm -rf "$W/canaris"; mkdir -p "$W/canaris"; cp -r "$W/modeles/local" "$d"; mkdir -p "$d.maison"; : > "$d.vu"; : > "$d.vg"
  (cd "$d" && env -i "PATH=/usr/bin:/bin" "HOME=$d.maison" NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC" timeout 600 \
    strace -f -qq -e trace=execve -o "$d.strace" "$NODE/node" "$CLI" ci "$@" --no-audit --no-fund --prefix "$d" \
    --userconfig "$d.vu" --globalconfig "$d.vg" --cache "$d.cache" --registry "https://127.0.0.1:$P1/prefixe/" --update-notifier=false > "$d.log" 2>&1)
  echo "$n : code $? ; canaris [$(ls "$W/canaris" | tr '\n' ' ')] ; git exécuté : $(grep -E 'execve\("[^"]*/git"' "$d.strace" | grep -v -c '= -1') ; installés : $(ls "$d/node_modules" 2>/dev/null | tr '\n' ' ') ; $(grep -m1 -E 'npm error code' "$d.log")"
}
ln -s . "$W/reg/prefixe"
cas LOC --ignore-scripts
cas LOC-always --ignore-scripts --replace-registry-host=always
cas LOC-temoin
kill $S1; wait $S1 2>/dev/null
echo "== NB-LP (vrai registre)"
d=$W/LP; mkdir -p "$d" "$d.maison"; : > "$d.vu"; : > "$d.vg"; cp "$F/npm-setup-node/src/package.json" "$F/npm-setup-node/src/package-lock.json" "$d/"
python3 -I -c 'import json,sys; f=sys.argv[1]; d=json.load(open(f)); d.pop("scripts",None); open(f,"w").write(json.dumps(d,indent=2)+"\n")' "$d/package.json"
(cd "$d" && env -i PATH=/usr/bin:/bin "HOME=$d.maison" "$NODE/node" "$CLI" ci --ignore-scripts --legacy-peer-deps --no-audit --no-fund --prefix "$d" \
  --userconfig "$d.vu" --globalconfig "$d.vg" --cache "$d.cache" --registry https://registry.npmjs.org/ --update-notifier=false > "$d.log" 2>&1)
echo "LP : code $? ; node_modules : $(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["packages"]))' "$d/node_modules/.package-lock.json" 2>&1) entrées"
python3 -I "$BANC/npm_cache_lire.py" "$d.cache/_cacache" "$F/npm-setup-node/src/package-lock.json" "$F/npm-setup-node/hermeto/deps/npm" "$F/npm-setup-node/nous/deps/npm" | sed -n '1,3p' | sed 's/^/  /'
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
