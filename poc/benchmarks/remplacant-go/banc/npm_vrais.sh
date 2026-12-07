#!/usr/bin/env bash
# Mesures NB-V0, NB-V, NB-V-sl, NB-VM et NB-VW (cadrage-npm-binaire.md) : vrais cas npm-chalk, npm-fecha et npm-positif en copie
# « Archives locales » (npm_vrais_projet.py), node <npm>/bin/npm-cli.js, réglages de (a') et --legacy-peer-deps.
#   NB-V  : vrai registre, sous strace (connect, execve) ; lecture du cache par npm_vrais_lire.py ;
#   NB-V-sl : npm-chalk sans --legacy-peer-deps (passage 2) ;
#   NB-VM : npm-chalk avec --registry sur le registre de banc (préfixe /prefixe/) ;
#   NB-VW : npm-fecha, entrée git devenue https sur un second serveur de banc : sans integrity, sha256 juste, sha256 faux.
# Usage : bash npm_vrais.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$HOME/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm/bin/npm-cli.js
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/git
P1=18481; P2=18482
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
bash "$BANC/ac_banc.sh" "$W/tls"; AC=$W/tls/ac.pem

npmci() {  # $1 dossier de cas (copie sous $1/copie), $2 registre ; sortie : code
  local d=$1/copie; mkdir -p "$1/maison"; : > "$1/vu"; : > "$1/vg"
  (cd "$d" && env -i "PATH=/usr/bin:/bin" "HOME=$1/maison" NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC" timeout 900 \
    strace -f -qq -e trace=connect,execve -o "$1/strace" "$NODE/node" "$CLI" ci --ignore-scripts ${SANS_LEGACY:---legacy-peer-deps} \
    --include=dev --include=optional --include=peer \
    --no-audit --no-fund --prefix "$d" --userconfig "$1/vu" --globalconfig "$1/vg" --cache "$1/cache" --registry "$2" \
    --update-notifier=false > "$1/log" 2>&1)
  echo "$?"
}
installes() {  # $1 dossier de cas, $2 verrou d'origine : chaque entrée du verrou à son chemin, avec sa version
  python3 -I -c '
import json, pathlib, sys
d, v = pathlib.Path(sys.argv[1]), json.load(open(sys.argv[2]))["packages"]
ok, ko = 0, []
for k, e in v.items():
    if not k or e.get("link") or "resolved" not in e:
        continue
    p = d / k / "package.json"
    w = json.load(open(p)).get("version") if p.is_file() else None
    attendu = e.get("version")
    if w == attendu:
        ok += 1
    else:
        ko.append(f"{k}: {w} au lieu de {attendu}")
print(f"installés à leur version : {ok} ; écarts : {len(ko)} {ko}")' "$1/copie" "$2"
}
hotes() {  # $1 dossier de cas
  echo "hôtes du journal de npm : $(grep -h -o -E 'http fetch [A-Z]+ [0-9]+ https?://[^/ ]+' "$1/cache/_logs/"*.log 2>/dev/null | awk '{print $4" "$5}' | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
  echo "connexions : 443 $(grep -c 'htons(443)' "$1/strace") vers $(grep 'htons(443)' "$1/strace" | grep -o -E 'inet_addr\("[0-9.]+"\)' | sort -u | wc -l) adresse(s) ; $P1 $(grep -c "htons($P1)" "$1/strace") ; $P2 $(grep -c "htons($P2)" "$1/strace") ; autres ports hors 53 et 0 : $(grep -o -E 'htons\([0-9]+\)' "$1/strace" | grep -v -c -E "htons\((443|53|0|$P1|$P2)\)")"
  echo "exécutions : $(grep -E 'execve\(' "$1/strace" | grep -v -E '= -1' | grep -o -E 'execve\("[^"]*"' | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
}

echo "== NB-V0 et NB-V (vrai registre)"
for c in npm-chalk npm-fecha npm-positif; do
  echo "-- $c"
  python3 -I "$BANC/npm_vrais_projet.py" "$F/$c" "$W/V-$c" | sed 's/^/  /' || continue
  r=$(npmci "$W/V-$c" https://registry.npmjs.org/)
  echo "  npm ci : code $r ; $(grep -m1 -E 'npm error' "$W/V-$c/log" | cut -c1-160)"
  installes "$W/V-$c" "$F/$c/src/package-lock.json" | sed 's/^/  /'
  hotes "$W/V-$c" | sed 's/^/  /'
  python3 -I "$BANC/npm_vrais_lire.py" "$W/V-$c/cache/_cacache" "$F/$c/src/package-lock.json" "$F/$c/nous/deps" | sed 's/^/  /'
done

echo "== NB-V-sl (npm-chalk sans --legacy-peer-deps, vrai registre)"
python3 -I "$BANC/npm_vrais_projet.py" "$F/npm-chalk" "$W/V-sl" > /dev/null
r=$(SANS_LEGACY=" " npmci "$W/V-sl" https://registry.npmjs.org/)
echo "  npm ci : code $r ; $(grep -m1 -E 'npm error' "$W/V-sl/log" | cut -c1-160)"
installes "$W/V-sl" "$F/npm-chalk/src/package-lock.json" | sed 's/^/  /'
python3 -I "$BANC/npm_vrais_lire.py" "$W/V-sl/cache/_cacache" "$F/npm-chalk/src/package-lock.json" "$F/npm-chalk/nous/deps" | sed 's/^/  /'

echo "== NB-VM (npm-chalk, registre de banc)"
python3 -I "$BANC/npm_reg_banc.py" "$F/npm-chalk/src/package-lock.json" "$F/npm-chalk/nous/deps/npm" "$W/reg" | sed 's/^/  /'
ln -s . "$W/reg/prefixe"
: > "$W/p1.log"
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P1" "$W/p1.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
S1=$!; sleep 1
python3 -I "$BANC/npm_vrais_projet.py" "$F/npm-chalk" "$W/VM" > /dev/null
r=$(npmci "$W/VM" "https://127.0.0.1:$P1/prefixe/")
echo "  npm ci : code $r ; $(grep -m1 -E 'npm error' "$W/VM/log" | cut -c1-160)"
installes "$W/VM" "$F/npm-chalk/src/package-lock.json" | sed 's/^/  /'
hotes "$W/VM" | sed 's/^/  /'
echo "  registre de banc : $(grep -c '^200' "$W/p1.log") servies, $(grep -c '^404' "$W/p1.log") 404"
python3 -I "$BANC/npm_vrais_lire.py" "$W/VM/cache/_cacache" "$F/npm-chalk/src/package-lock.json" "$F/npm-chalk/nous/deps" | sed 's/^/  /'
kill $S1; wait $S1 2>/dev/null

echo "== NB-VW (npm-fecha, entrée https hors registre sur le second serveur)"
U="https://127.0.0.1:$P2/externe/fecha-git.tgz"
python3 -I "$BANC/npm_vrais_projet.py" "$F/npm-fecha" "$W/VW" --https-sans "$U" > /dev/null
mkdir -p "$W/ext/externe"; cp "$W/VW/externe.tgz" "$W/ext/externe/fecha-git.tgz"
SRI="sha256-$(openssl dgst -sha256 -binary "$W/ext/externe/fecha-git.tgz" | base64 -w0)"
FAUX="sha256-$(printf 'autre' | openssl dgst -sha256 -binary | base64 -w0)"
python3 -I "$BANC/npm_reg_banc.py" "$F/npm-fecha/src/package-lock.json" "$F/npm-fecha/nous/deps/npm" "$W/regf" > /dev/null
ln -s . "$W/regf/prefixe"
: > "$W/p1f.log"; : > "$W/p2.log"
python3 -I "$BANC/registre_tls.py" "$W/regf" "$P1" "$W/p1f.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
S1=$!
python3 -I "$BANC/registre_tls.py" "$W/ext" "$P2" "$W/p2.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
S2=$!; sleep 1
for v in sans sri faux; do
  case $v in
    sans) python3 -I "$BANC/npm_vrais_projet.py" "$F/npm-fecha" "$W/VW-$v" --https-sans "$U" > /dev/null ;;
    sri) python3 -I "$BANC/npm_vrais_projet.py" "$F/npm-fecha" "$W/VW-$v" --https-sans "$U" --sri "$SRI" > /dev/null ;;
    faux) python3 -I "$BANC/npm_vrais_projet.py" "$F/npm-fecha" "$W/VW-$v" --https-sans "$U" --sri "$FAUX" > /dev/null ;;
  esac
  n0=$(grep -c fecha-git "$W/p2.log")
  r=$(npmci "$W/VW-$v" "https://127.0.0.1:$P1/prefixe/")
  echo "-- VW-$v : npm ci code $r ; $(grep -m1 -E 'npm error' "$W/VW-$v/log" | cut -c1-160) ; demandes au second serveur : $(( $(grep -c fecha-git "$W/p2.log") - n0 ))"
  echo "  fecha-4.2.0 installé : $(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$W/VW-$v/copie/node_modules/fecha-4.2.0/package.json" 2>&1 | tail -1) ; integrity au node_modules/.package-lock.json : $(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["packages"]["node_modules/fecha-4.2.0"].get("integrity", "aucune")[:24])' "$W/VW-$v/copie/node_modules/.package-lock.json" 2>&1 | tail -1)"
  python3 -I "$BANC/npm_vrais_lire.py" "$W/VW-$v/cache/_cacache" "$F/npm-fecha/src/package-lock.json" "$F/npm-fecha/nous/deps" --cle "$U" | sed 's/^/  /'
done
echo "  integrity juste (sha256 de l'archive) : ${SRI:0:24}…"
kill $S1 $S2; wait $S1 $S2 2>/dev/null
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
