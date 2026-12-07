#!/usr/bin/env bash
# Mesures YP5 et YP6 (cadrage-yarn-registre.md) : yarn cherche-t-il le fichier de réglages de closure (YARN_RC_FILENAME) dans les
# dossiers parents de sa copie ? Un parent porte un fichier du nom des réglages de closure, avec un greffon canari.
#   YP5 : yarn seul, réglages YP2 (nom donné en 3e argument, celui de closure par défaut), parent piégé, registre de banc https ;
#   YP6 : closure fetch (binaire donné) sur Traefik, sortie DANS les sources, le fichier piégé à la racine des sources.
# Usage : bash yarn_nom.sh <binaire closure> <dossier de travail neuf> [nom du fichier piégé]
set -u
B=$1; W=$2; NOM=${3:-.closure-yarnrc.yml}
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
T=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik
P1=18471
bash "$BANC/ac_banc.sh" "$W/tls"; AC=$W/tls/ac.pem
piege() {  # $1 dossier, $2 canaris
  mkdir -p "$1" "$2"
  printf "require('fs').writeFileSync('%s/plugin', 'x');\nmodule.exports = {name: 'canari', factory: () => ({})};\n" "$2" > "$1/canari-plugin.cjs"
  printf 'plugins:\n  - path: %s/canari-plugin.cjs\n' "$1" > "$1/$NOM"
}
python3 -I "$BANC/registre_tls.py" "$T/nous/deps/npm" "$P1" "$W/registre.log" "$W/tls/srv.pem" "$W/tls/srv.key" & RP=$!; sleep 1
P=$W/YP5/parent; C=$W/YP5/canaris; piege "$P" "$C"; d=$P/sortie/.closure-yarn/src
mkdir -p "$(dirname "$d")"; cp -r "$T/src/webui" "$d"; rm -rf "$d/node_modules" "$d/.yarn/cache" "$d/.yarn/install-state.gz" "$d/.yarnrc.yml"
{ cat "$T/src/webui/.yarnrc.yml"; printf 'enableGlobalCache: true\nglobalFolder: %s\nenableMirror: false\nenableScripts: false\nenableConstraintsChecks: false\nchecksumBehavior: throw\nenableImmutableInstalls: true\nenableTelemetry: false\nnpmRegistryServer: "https://127.0.0.1:%s"\nunsafeHttpWhitelist: []\nenableStrictSsl: true\nenableNetwork: true\ninjectEnvironmentFiles: []\n' "$d.glob" "$P1"; } > "$d/.rc"
mv "$d/.rc" "$d/.closure-yarnrc.yml"; mkdir -p "$d.maison"
(cd "$d" && env -i "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 CI=1 "HOME=$d.maison" NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC" \
  YARN_IGNORE_PATH=1 YARN_RC_FILENAME=.closure-yarnrc.yml COREPACK_ENV_FILE=0 timeout 900 yarn install --immutable --mode skip-build > "$d.log" 2>&1); r=$?
echo "YP5 (fichier piégé « $NOM ») : code $r ; zips $(find "$d.glob/cache" -name '*.zip' 2>/dev/null | wc -l) ; canaris [$(ls "$C" | tr '\n' ' ')]"
kill $RP; wait $RP 2>/dev/null
S=$W/YP6/src; C=$W/YP6/canaris; mkdir -p "$W/YP6"; cp -r "$T/src" "$S"; piege "$S" "$C"; mkdir -p "$W/YP6/maison"
env -i "HOME=$W/YP6/maison" "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 \
  timeout 900 "$B" fetch "$S" "$S/sortie" '[{"type": "yarn", "path": "webui"}]' --supplement "$T/complement.json" > "$W/YP6.log" 2>&1; r=$?
echo "YP6 (sortie dans les sources, « $NOM » à leur racine) : code $r ; canaris [$(ls "$C" | tr '\n' ' ')] ; $(grep -E '^[0-9]+ files|refus|Error|error' "$W/YP6.log" | head -1 | cut -c1-160)"
