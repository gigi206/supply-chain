#!/usr/bin/env bash
# Chapitre yarn 2+ workspaces, essai ponctuel (hors rejeu) après seconde relecture du conseiller : autres écritures de
# dependenciesMeta.msw.built que true sous l'option workspaces, par la façade (Traefik webui, espace racine focalisé), et canari
# des contraintes (yarn.config.cjs) sous l'option.
#   B1, B2 : "built": 1 et "built": "1" dans package.json, verrou non réécrit ;
#   B3, B4 : les mêmes, verrou réécrit d'abord par yarn 4.18.0 (update-lockfile, registre du banc) ;
#   K      : yarn.config.cjs qui écrit un canari, sous l'option.
# Pour chacun : code, postinstall de dépendances exécutés sous strace, exécutions de yarn, première erreur.
# Usage : bash yw_built_formes.sh <binaire closure> <deps/npm d'une fermeture Traefik> <dossier neuf>
set -u
B=$1; NPM=$2; W=$3
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
BANC=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$W/bin" "$W/canaris"; ln -s "$B" "$W/bin/hermeto"
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
T=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik
RACINE=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["name"])' "$T/src/webui/package.json")
postinstalls() { grep -oE 'napi-postinstall", "unrs-resolver|config/scripts/postinstall' "$1" 2>/dev/null | sort -u | wc -l; }
meta() {  # $1 dossier, $2 valeur JSON de built
  python3 -I -c 'import json, sys; f = sys.argv[1] + "/package.json"; p = json.load(open(f)); p["dependenciesMeta"] = {"msw": {"built": json.loads(sys.argv[2])}}; open(f, "w").write(json.dumps(p, indent=2) + "\n")' "$1" "$2"
}
relock() {  # $1 dossier : verrou réécrit par yarn avec le registre du banc
  mkdir -p "$1.maison0"
  timeout 600 unshare -rn bash -c "ip link set lo up; python3 -I $BANC/registre_banc.py $NPM 4873 $1.registre0.log & sleep 1; \
    env -i HOME=$1.maison0 PATH=$CP/bin:$NODE:/usr/bin:/bin COREPACK_HOME=$CP COREPACK_ENABLE_NETWORK=0 CI=1 YARN_ENABLE_GLOBAL_CACHE=false \
    YARN_CACHE_FOLDER=$1.cache0 YARN_NPM_REGISTRY_SERVER=http://127.0.0.1:4873 YARN_UNSAFE_HTTP_WHITELIST=127.0.0.1 YARN_ENABLE_SCRIPTS=false \
    bash -c 'cd $1 && yarn install --mode update-lockfile' > $1.lock.log 2>&1; r=\$?; kill %1; exit \$r"
  echo "   verrou réécrit : code $? ; $(grep -A2 'dependenciesMeta:' "$1/yarn.lock" | tr -s ' \n' ' ')"
  rm -rf "$1/node_modules" "$1/.yarn/install-state.gz" "$1.cache0"
}
facade() {  # $1 nom, $2 source
  local d=$W/$1; mkdir -p "$d.maison"
  env -i HOME="$d.maison" PATH="$CP/bin:$NODE:/usr/bin:/bin" COREPACK_HOME="$CP" COREPACK_ENABLE_NETWORK=0 CI=1 timeout 900 \
    strace -f -qq -s 300 -e trace=execve -o "$d.strace" "$W/bin/hermeto" fetch-deps "{\"type\": \"yarn\", \"workspaces\": [\"$RACINE\"]}" \
    --source "$2" --output "$d.out" > "$d.log" 2>&1
  echo "$1 : code $? ; postinstall de dépendances exécutés : $(postinstalls "$d.strace") sur 2 ; exécutions de yarn : $(grep -c 'execve("[^"]*/yarn"' "$d.strace") ; $(grep -m1 ERROR "$d.log" | sed 's/^[0-9: -]*ERROR //' | cut -c1-200)"
}
for c in "B1 1 0" "B2 \"1\" 0" "B3 1 1" "B4 \"1\" 1"; do
  set -- $c
  s=$W/$1-src; cp -r "$T/src/webui" "$s"; cp "$T/complement.json" "$s/closure-supplement.json"
  meta "$s" "$2"; [ "$3" = 1 ] && relock "$s"
  echo "== $1 : built $2, verrou réécrit $3"
  facade "$1" "$s"
done
echo "== K : yarn.config.cjs canari sous l'option"
s=$W/K-src; cp -r "$T/src/webui" "$s"; cp "$T/complement.json" "$s/closure-supplement.json"
printf "require('fs').writeFileSync('%s/contraintes', 'x');\nmodule.exports = {};\n" "$W/canaris" > "$s/yarn.config.cjs"
facade K "$s"
echo "   canaris : [$(ls "$W/canaris" | tr '\n' ' ')]"
