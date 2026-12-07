#!/usr/bin/env bash
# Mesures NB-RH, NB-U, NB-L et NB-I (cadrage-npm-binaire.md) : node <npm>/bin/npm-cli.js, réglages de (a').
#   RH : acorn résolu sur registry.yarnpkg.com, --registry https://127.0.0.1:<n° 1>/prefixe/, sans puis avec replace-registry-host=always ;
#   U  : acorn résolu sur https://127.0.0.1:<n° 2>/autre/acorn-8.15.0.tgz (hors registre), sans puis avec always ;
#   L  : verrou écrit avec --legacy-peer-deps (react 17 et react-dom 18), npm ci sans puis avec la clé (vrai registre) ;
#   I  : NODE_ENV=production, sans puis avec --include=dev --include=optional --include=peer (banc n° 1).
# Usage : bash npm_reglages.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$HOME/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm/bin/npm-cli.js
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/npm-cache
P1=18481; P2=18482
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
bash "$BANC/ac_banc.sh" "$W/tls"; AC=$W/tls/ac.pem
python3 -I "$BANC/npm_reg_banc.py" "$F/src/package-lock.json" "$F/nous/deps/npm" "$W/reg"
ln -s . "$W/reg/prefixe"; mkdir -p "$W/reg/autre"; cp "$W/reg/acorn/-/acorn-8.15.0.tgz" "$W/reg/autre/"
: > "$W/p1.log"; : > "$W/p2.log"
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P1" "$W/p1.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
S1=$!
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P2" "$W/p2.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
S2=$!; sleep 1
verrou() {  # $1 sortie, $2 nouvelle URL d'acorn
  python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); d["packages"]["node_modules/acorn"]["resolved"]=sys.argv[3]; open(sys.argv[2],"w").write(json.dumps(d,indent=2)+"\n")' "$F/src/package-lock.json" "$1" "$2"
}
cas() {  # $1 nom, $2 verrou, $3 registre, $4… options de npm ; variables en plus dans VARS
  local n=$1 v=$2 reg=$3; shift 3; local d=$W/$n
  mkdir -p "$d" "$d.maison"; cp "$F/src/package.json" "$d/"; cp "$v" "$d/package-lock.json"; : > "$d.vu"; : > "$d.vg"
  python3 -I -c 'import json,sys; f=sys.argv[1]; d=json.load(open(f)); d.pop("scripts",None); open(f,"w").write(json.dumps(d,indent=2)+"\n")' "$d/package.json"
  local a1 a2; a1=$(wc -l < "$W/p1.log"); a2=$(wc -l < "$W/p2.log")
  (cd "$d" && env -i "PATH=/usr/bin:/bin" "HOME=$d.maison" NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC" "${VARS[@]}" timeout 900 \
    strace -f -qq -e trace=connect -o "$d.strace" "$NODE/node" "$CLI" ci --ignore-scripts --no-audit --no-fund "$@" --prefix "$d" \
    --userconfig "$d.vu" --globalconfig "$d.vg" --cache "$d.cache" --registry "$reg" --update-notifier=false > "$d.log" 2>&1)
  local r=$?
  local q1; q1=$(sed -n "$((a1 + 1)),\$p" "$W/p1.log")
  echo "$n : code $r ; n° 1 : $(printf '%s' "$q1" | grep -c .) demandes, $(printf '%s' "$q1" | grep -c ' /prefixe/') sous /prefixe/, $(printf '%s' "$q1" | grep -c '^404') en 404 ; n° 2 : $(( $(wc -l < "$W/p2.log") - a2 )) ; hors boucle : $(grep 'htons(443)' "$d.strace" | grep -v -c '127.0.0.1') ; acorn : $(grep -h -o -E 'http fetch GET [0-9]+ [^ ]*acorn-8.15.0.tgz' "$d.cache/_logs/"*.log | sed "s|127.0.0.1:$P1|N1|; s|127.0.0.1:$P2|N2|" | sort -u | tr '\n' ' ') ; archives au cache : $(find "$d.cache/_cacache/content-v2" -type f 2>/dev/null | wc -l) ; $(grep -m1 -E 'npm error code' "$d.log")"
}
VARS=()
R1="https://127.0.0.1:$P1/prefixe/"
verrou "$W/v-yarnpkg.json" https://registry.yarnpkg.com/acorn/-/acorn-8.15.0.tgz
verrou "$W/v-autre.json" "https://127.0.0.1:$P2/autre/acorn-8.15.0.tgz"
cas RH0 "$W/v-yarnpkg.json" "$R1"
cas RH "$W/v-yarnpkg.json" "$R1" --replace-registry-host=always
cas U0 "$W/v-autre.json" "$R1"
cas U "$W/v-autre.json" "$R1" --replace-registry-host=always
VARS=(NODE_ENV=production)
cas I "$F/src/package-lock.json" "$R1"
cas I2 "$F/src/package-lock.json" "$R1" --include=dev --include=optional --include=peer
VARS=()
kill $S1 $S2; wait $S1 $S2 2>/dev/null

echo "== NB-L (vrai registre)"
L=$W/L; mkdir -p "$L/gen" "$L/gen.maison"; : > "$L/vu"; : > "$L/vg"
printf '{"name": "pairs", "version": "1.0.0", "private": true, "dependencies": {"react": "17.0.2", "react-dom": "18.2.0"}}\n' > "$L/gen/package.json"
(cd "$L/gen" && env -i PATH=/usr/bin:/bin "HOME=$L/gen.maison" "$NODE/node" "$CLI" install --package-lock-only --legacy-peer-deps --ignore-scripts \
  --no-audit --no-fund --prefix "$L/gen" --userconfig "$L/vu" --globalconfig "$L/vg" --cache "$L/gen.cache" --update-notifier=false > "$L/gen.log" 2>&1)
echo "verrou écrit : code $? ; entrées $(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["packages"])-1)' "$L/gen/package-lock.json" 2>&1)"
for m in sans avec; do
  d=$L/$m; mkdir -p "$d" "$d.maison"; cp "$L/gen/package.json" "$L/gen/package-lock.json" "$d/"
  o=(); [ $m = avec ] && o=(--legacy-peer-deps)
  (cd "$d" && env -i PATH=/usr/bin:/bin "HOME=$d.maison" "$NODE/node" "$CLI" ci --ignore-scripts --no-audit --no-fund "${o[@]}" --prefix "$d" \
    --userconfig "$L/vu" --globalconfig "$L/vg" --cache "$d.cache" --registry https://registry.npmjs.org/ --update-notifier=false > "$d.log" 2>&1)
  echo "L $m : code $? ; $(grep -m1 -E 'npm error code' "$d.log") ; archives au cache : $(find "$d.cache/_cacache/content-v2" -type f 2>/dev/null | wc -l)"
done
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
