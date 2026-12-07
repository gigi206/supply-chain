#!/usr/bin/env bash
# Mesures YF0, YP3, YE0-YE1, YC0-YC1 et YS (cadrage-yarn-registre.md, seconde relecture avant le code) : ce que yarn et corepack
# lisent hors des portes (dossiers parents, .env.yarn, .corepack.env), et la façade validée sous un parent piégé.
# yarn seul : copie de Traefik webui sous un parent, réglages YP2 (YARN_IGNORE_PATH=1, YARN_RC_FILENAME), registre de banc en
# https (registre_tls.py) sur le deps/npm vérifié de fermetures/reel/yarn-traefik/nous, autorité par NODE_USE_SYSTEM_CA=1 et
# SSL_CERT_FILE. Façade : le binaire hermeto d'un rejeu passé (argument), vrai réseau pour ses propres téléchargements.
# Usage : bash yarn_projet.sh <exécutable hermeto de la façade validée> <dossier de travail neuf>
set -u
HB=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
T=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik
NPM=$T/nous/deps/npm
P1=18471; P2=18472
bash "$BANC/ac_banc.sh" "$W/tls"
AC=$W/tls/ac.pem
RC=.closure-yarnrc.yml

piege() {  # $1 dossier parent, $2 dossier des canaris : .yarnrc.yml à yarnPath et plugins canaris
  mkdir -p "$1" "$2"
  printf "require('fs').writeFileSync('%s/yarnpath', 'x');\n" "$2" > "$1/canari-path.cjs"
  printf "require('fs').writeFileSync('%s/plugin', 'x');\nmodule.exports = {name: 'canari', factory: () => ({})};\n" "$2" > "$1/canari-plugin.cjs"
  printf 'yarnPath: %s/canari-path.cjs\nplugins:\n  - path: %s/canari-plugin.cjs\n' "$1" "$1" > "$1/.yarnrc.yml"
}

echo "== YF0 : façade validée ($(sha256sum "$HB" | cut -c1-8)), sortie sous un parent piégé"
P=$W/YF0/parent; C=$W/YF0/canaris; piege "$P" "$C"
cp -r "$T/src/webui" "$W/YF0/source"; cp "$T/complement.json" "$W/YF0/source/closure-supplement.json"
mkdir -p "$W/YF0/maison"
env -i "HOME=$W/YF0/maison" "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 \
  timeout 900 "$HB" fetch-deps '{"type": "yarn"}' --source "$W/YF0/source" --output "$P/sortie" > "$W/YF0.log" 2>&1
r=$?
echo "YF0 : code $r ; canaris [$(ls "$C" | tr '\n' ' ')] ; bom.json : $([ -e "$P/sortie/bom.json" ] && echo oui || echo non) ; $(grep -m1 -oE '(ERROR|Error:) .*' "$W/YF0.log" | cut -c1-140)"

python3 -I "$BANC/registre_tls.py" "$NPM" "$P1" "$W/p1.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
R1=$!
python3 -I "$BANC/registre_tls.py" "$NPM" "$P2" "$W/p2.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
R2=$!; sleep 1

cas() {  # $1 nom, $2 lignes ajoutées aux réglages, $3 « parent-projet » ou « », $4 contenu de .env.yarn ou « », $5 contenu de .corepack.env ou « », $6… variables (remplacent celles par défaut si --sans-home-corepack)
  local n=$1 rc=$2 pp=$3 envy=$4 cenv=$5; shift 5
  local P=$W/$n/parent C=$W/$n/canaris d=$W/$n/parent/sortie/.closure-yarn/src
  piege "$P" "$C"
  if [ "$pp" = parent-projet ]; then
    printf '{"name": "parent", "private": true, "packageManager": "yarn@4.18.0", "workspaces": ["sortie/**"]}\n' > "$P/package.json"
    printf '__metadata:\n  version: 8\n  cacheKey: 10c0\n' > "$P/yarn.lock"
  fi
  mkdir -p "$(dirname "$d")"; cp -r "$T/src/webui" "$d"; rm -rf "$d/node_modules" "$d/.yarn/cache" "$d/.yarn/install-state.gz" "$d/.yarnrc.yml"
  { cat "$T/src/webui/.yarnrc.yml"
    printf 'enableGlobalCache: true\nglobalFolder: %s\nenableMirror: false\nenableScripts: false\nenableConstraintsChecks: false\n' "$d.glob"
    printf 'checksumBehavior: throw\nenableImmutableInstalls: true\nenableTelemetry: false\nnpmRegistryServer: "https://127.0.0.1:%s"\n' "$P1"
    printf 'unsafeHttpWhitelist: []\nenableStrictSsl: true\nenableNetwork: true\n%b' "$rc"; } > "$d/$RC"
  [ -n "$envy" ] && printf '%b' "$envy" > "$d/.env.yarn"
  [ -n "$cenv" ] && printf '%b' "$cenv" > "$d/.corepack.env"
  mkdir -p "$d.maison"
  local base=("PATH=$CP/bin:$NODE:/usr/bin:/bin" CI=1 "HOME=$d.maison" "XDG_CONFIG_HOME=$d.maison/.config" NODE_USE_SYSTEM_CA=1
    "SSL_CERT_FILE=$AC" YARN_IGNORE_PATH=1 "YARN_RC_FILENAME=$RC" COREPACK_ENABLE_NETWORK=0)
  local a1 a2; a1=$(grep -c . "$W/p1.log" 2>/dev/null || echo 0); a2=$(grep -c . "$W/p2.log" 2>/dev/null || echo 0)
  (cd "$d" && env -i "${base[@]}" "$@" timeout 900 yarn install --immutable --mode skip-build > "$d.log" 2>&1); local r=$?
  local b1 b2; b1=$(grep -c . "$W/p1.log"); b2=$(grep -c . "$W/p2.log")
  echo "$n : code $r ; zips $(find "$d.glob/cache" -name '*.zip' 2>/dev/null | wc -l) ; demandes registre 1 : $((b1 - a1)), registre 2 : $((b2 - a2)) ; canaris [$(ls "$C" | tr '\n' ' ')] ; $(grep -o -E 'YN[0-9]{4}: .*|Usage Error.*|Error: .*' "$d.log" | grep -v -E 'YN0000|YN0085|YN0013' | head -1 | cut -c1-120)"
}
cas YP3 "" parent-projet "" "" "COREPACK_HOME=$CP"
cas YE0 "" "" "YARN_NPM_REGISTRY_SERVER=https://127.0.0.1:$P2\n" "" "COREPACK_HOME=$CP"
cas YE1 "injectEnvironmentFiles: []\n" "" "YARN_NPM_REGISTRY_SERVER=https://127.0.0.1:$P2\n" "" "COREPACK_HOME=$CP"
cas YC0 "injectEnvironmentFiles: []\n" "" "" "COREPACK_HOME=$CP\n"
cas YC1 "injectEnvironmentFiles: []\n" "" "" "COREPACK_HOME=$CP\n" COREPACK_ENV_FILE=0
kill $R1 $R2; wait $R1 $R2 2>/dev/null
echo "YS : demandes à portée (exemples) : $(grep -h '/@' "$W/p1.log" "$W/p2.log" | head -3 | tr '\n' ' ')"
