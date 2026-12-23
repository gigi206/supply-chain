#!/usr/bin/env bash
# TA-8 à TA-10 : une archive npm piégée passe par closure, registre de banc sur 127.0.0.1. Les archives viennent de pax.cjs.
# Usage : bash piege.sh <dossier neuf> <dossier des archives de pax.cjs> <closure>
set -u
W=$1 A=$2 C=$3; BANC=$(cd "$(dirname "$0")/.." && pwd); PORT=18491
[ -e "$W" ] && { echo "ARRÊT : $W existe déjà"; exit 1; }
. ~/.cache/supply-chain-argo-l3/remplacant-go/image-prefetch/chemins.env
CLI=$(ls -d /nix/store/*-nodejs-slim-22.24.0-npm)/lib/node_modules/npm/bin/npm-cli.js
mkdir -p "$W/sain/package"; echo '{"name":"sain","version":"1.0.0"}' > "$W/sain/package/package.json"; tar -C "$W/sain" -czf "$W/sain.tgz" package
bash "$BANC/ac_banc.sh" "$W/tls"
sri() { echo "sha512-$(openssl dgst -sha512 -binary "$1" | base64 -w0)"; }
cas() {  # $1 nom, $2 archive, $3 limite de mémoire ou ""
  local d=$W/$1 r p lim=(); mkdir -p "$d/reg/essai/-" "$d/reg/sain/-" "$d/src" "$d/home"
  cp "$A/$2.tgz" "$d/reg/essai/-/essai-1.0.0.tgz"; cp "$W/sain.tgz" "$d/reg/sain/-/sain-1.0.0.tgz"
  echo '{"name":"p","version":"1.0.0","dependencies":{"essai":"1.0.0","sain":"1.0.0"}}' > "$d/src/package.json"
  jq -n --arg e "$(sri "$d/reg/essai/-/essai-1.0.0.tgz")" --arg s "$(sri "$W/sain.tgz")" '{name:"p",version:"1.0.0",lockfileVersion:3,requires:true,packages:{"":{name:"p",version:"1.0.0",dependencies:{essai:"1.0.0",sain:"1.0.0"}},
    "node_modules/essai":{version:"1.0.0",resolved:"https://registry.npmjs.org/essai/-/essai-1.0.0.tgz",integrity:$e},"node_modules/sain":{version:"1.0.0",resolved:"https://registry.npmjs.org/sain/-/sain-1.0.0.tgz",integrity:$s}}}' > "$d/src/package-lock.json"
  git -C "$d/src" init -q; git -C "$d/src" add -A; git -C "$d/src" -c user.name=banc -c user.email=banc@example.invalid commit -qm p; git -C "$d/src" remote add origin https://example.invalid/p.git
  python3 -I "$BANC/registre_tls.py" "$d/reg" $PORT "$d/reg.log" "$W/tls/srv.pem" "$W/tls/srv.key" > /dev/null 2>&1 & p=$!; sleep 1
  [ -n "$3" ] && lim=(systemd-run --user --scope -q -p "MemoryMax=$3" -p MemorySwapMax=0)
  "${lim[@]}" timeout 100 env PATH="$no/bin:/usr/bin" HOME="$d/home" SOURCE_DATE_EPOCH=0 CLOSURE_NPM_CLI="$CLI" SSL_CERT_FILE="$W/tls/ac.pem" HERMETO_NPM__PROXY_URL="https://127.0.0.1:$PORT/" \
    "$C" fetch "$d/src" "$d/out" '[{"type":"npm"}]' --hermeto-proxies > "$d/sortie.txt" 2>&1; r=$?
  kill $p; wait $p 2>/dev/null
  echo "$1 : code $r ; closure.json $([ -e "$d/out/closure.json" ] && echo présent || echo absent) ; demandes servies $(grep -c '^200' "$d/reg.log")"
  echo "    $(tail -c 330 "$d/sortie.txt" | tr '\n' ' ')"
  for n in essai sain; do f=$(find "$d/out" -type f -name "*$n*.tgz" 2>/dev/null | head -1); [ -n "$f" ] && { cmp -s "$f" "$d/reg/$n/-/$n-1.0.0.tgz" && echo "    $n : archive égale à celle du registre" || echo "    $n : archive DIFFÉRENTE"; }; done
}
date -u +%FT%TZ; sha256sum "$C" | cut -c1-16
cas temoin temoin ""; cas ancetre ancetre ""; cas profond profond ""; cas temoin-512M temoin 512M; cas profond-512M profond 512M
date -u +%FT%TZ
