#!/usr/bin/env bash
# Mesures NB-P, NB-P2, NB-E, NB-H et NB-D (cadrage-npm-binaire.md) : node <npm>/bin/npm-cli.js, réglages de (a') sauf mention.
#   NB-P  : copie sous un parent dont le package.json a des workspaces qui la couvrent, et un .npmrc canari
#           (« @canari:registry ») ; npm config list et npm ci, sans puis avec --prefix ;
#   NB-P2 : même chose quand la sortie est dans les sources (workspaces « ** » du projet) ;
#   NB-E  : npm_config_registry et NPM_CONFIG_GIT posés dans l'environnement de npm, puis coupés par env -i ;
#   NB-H  : npm ci sur npm-setup-node, vrai registre, hôtes du journal de npm et connexions (strace) ;
#   NB-D  : redirection 302 d'une archive du registre de banc n° 1 vers le n° 2 (autre port).
# Usage : bash npm_parents.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$HOME/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm/bin/npm-cli.js
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
P1=18481; P2=18482
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
bash "$BANC/ac_banc.sh" "$W/tls"; AC=$W/tls/ac.pem
python3 -I "$BANC/npm_reg_banc.py" "$F/npm-cache/src/package-lock.json" "$F/npm-cache/nous/deps/npm" "$W/reg"
: > "$W/p1.log"; : > "$W/p2.log"
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P1" "$W/p1.log" "$W/tls/srv.pem" "$W/tls/srv.key" \
  --redirige acorn/-/acorn-8.15.0.tgz "https://127.0.0.1:$P2/acorn/-/acorn-8.15.0.tgz" &
S1=$!
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P2" "$W/p2.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
S2=$!; sleep 1

copie() {  # $1 cas, $2 dossier
  mkdir -p "$2"; cp "$F/$1/src/package.json" "$F/$1/src/package-lock.json" "$2/"
  python3 -I -c 'import json,sys; f=sys.argv[1]; d=json.load(open(f)); d.pop("scripts",None); open(f,"w").write(json.dumps(d,indent=2)+"\n")' "$2/package.json"
}
npmx() {  # $1 dossier (cwd), $2 « prefixe » ou « sans », $3 registre, $4 journal, $5… arguments ; variables en plus dans VARS
  local d=$1 p=$2 reg=$3 j=$4; shift 4; mkdir -p "$d.maison"; : > "$d.vide-u"; : > "$d.vide-g"
  local pre=(); [ "$p" = prefixe ] && pre=(--prefix "$d")
  (cd "$d" && env -i "PATH=/usr/bin:/bin" "HOME=$d.maison" NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC" "${VARS[@]}" timeout 900 \
    strace -f -qq -e trace=connect -o "$j.strace" "$NODE/node" "$CLI" "$@" "${pre[@]}" --userconfig "$d.vide-u" \
    --globalconfig "$d.vide-g" --cache "$d.cache" --registry "$reg" --update-notifier=false > "$j" 2>&1)
  echo "$?"
}
VARS=()
lu() {  # $1 journal de config list : préfixe local et fichier de projet lu
  echo "préfixe local $(grep -o -E '; npm local prefix = .*' "$1" | sed "s|$W|W|; s|; npm local prefix = ||") ; projet lu : $(grep -o -E '"project" config from .*' "$1" | sed "s|$W|W|; s|\"project\" config from ||" | tr -d '\n' ; grep -q '@canari:registry' "$1" && echo ' (canari présent)')"
}
ci() { echo "code $(npmx "$1" "$2" "https://127.0.0.1:$P1/" "$1.$2.ci" ci --ignore-scripts --no-audit --no-fund) ; $(grep -m1 -E 'npm error' "$1.$2.ci" | cut -c1-120)"; }

echo "== NB-P"
P=$W/P/parent; mkdir -p "$P"
printf '{"name": "parent", "private": true, "workspaces": ["sortie/*"]}\n' > "$P/package.json"
printf '@canari:registry=https://127.0.0.1:9/\n' > "$P/.npmrc"
copie npm-cache "$P/sortie/copie"
for m in sans prefixe; do
  npmx "$P/sortie/copie" $m "https://127.0.0.1:$P1/" "$W/P.$m.cfg" config list > /dev/null
  echo "P $m : $(lu "$W/P.$m.cfg")"
  echo "P $m, npm ci : $(ci "$P/sortie/copie" $m)"
done

echo "== NB-P2 (sortie dans les sources)"
S=$W/P2/src; mkdir -p "$S"
printf '{"name": "projet", "private": true, "workspaces": ["**"]}\n' > "$S/package.json"
printf '@canari:registry=https://127.0.0.1:9/\n' > "$S/.npmrc"
copie npm-cache "$S/sortie/.closure-npm/copie"
for m in sans prefixe; do
  npmx "$S/sortie/.closure-npm/copie" $m "https://127.0.0.1:$P1/" "$W/P2.$m.cfg" config list > /dev/null
  echo "P2 $m : $(lu "$W/P2.$m.cfg")"
done

echo "== NB-E"
copie npm-cache "$W/E"
VARS=(npm_config_registry=https://127.0.0.1:9/ NPM_CONFIG_GIT=/canari/git)
npmx "$W/E" prefixe "https://127.0.0.1:$P1/" "$W/E.dans.cfg" config list --long > /dev/null
VARS=()
npmx "$W/E" prefixe "https://127.0.0.1:$P1/" "$W/E.coupe.cfg" config list --long > /dev/null
for c in dans coupe; do
  echo "E $c : registry = $(grep -E '^registry = ' "$W/E.$c.cfg" | head -1) ; git = $(grep -E '^git = ' "$W/E.$c.cfg" | head -1) ; couche env : $(grep -c '"env" config' "$W/E.$c.cfg")"
done

echo "== NB-D (redirection du n° 1 vers le n° 2)"
copie npm-cache "$W/D"
echo "D : $(ci "$W/D" prefixe) ; n° 1 : $(grep -c '^302' "$W/p1.log") redirection(s) ; n° 2 : $(grep -c 'acorn-8.15.0' "$W/p2.log") demande(s) d'acorn"
python3 -I "$BANC/npm_cache_lire.py" "$W/D.cache/_cacache" "$F/npm-cache/src/package-lock.json" "$F/npm-cache/hermeto/deps/npm" "$F/npm-cache/nous/deps/npm" | sed -n '2p' | sed 's/^/  /'
kill $S1 $S2; wait $S1 $S2 2>/dev/null

echo "== NB-H (vrai registre)"
copie npm-setup-node "$W/H"
r=$(npmx "$W/H" prefixe https://registry.npmjs.org/ "$W/H.ci" ci --ignore-scripts --no-audit --no-fund)
echo "H : code $r ; hôtes du journal de npm : $(grep -h -o -E 'http fetch [A-Z]+ [0-9]+ https?://[^/ ]+' "$W/H.cache/_logs/"*.log | awk '{print $5}' | sort | uniq -c | tr -s ' ' | tr '\n' ';') ; connexions 443 : $(grep -c 'htons(443)' "$W/H.ci.strace") vers $(grep -o -E 'inet_addr\("[0-9.]+"\)' "$W/H.ci.strace" | sort -u | wc -l) adresse(s) IPv4 ; ports hors 443, 53 et 0 : $(grep -o -E 'htons\([0-9]+\)' "$W/H.ci.strace" | grep -v -c -E 'htons\((443|53|0)\)')"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
