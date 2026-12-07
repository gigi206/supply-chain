#!/usr/bin/env bash
# Mesures YP0 à YP2 (cadrage-yarn-registre.md) : yarn 2+ lit-il un .yarnrc.yml placé dans un dossier parent de sa copie jetable ?
# Un parent porte un .yarnrc.yml avec yarnPath et plugins canaris (chacun écrit un fichier en s'exécutant). La copie de Traefik
# webui est placée sous ce parent, comme closure la place sous sa sortie, avec les réglages de runYarn et le registre de banc
# en https (registre_tls.py), autorité par NODE_USE_SYSTEM_CA=1 et SSL_CERT_FILE (décision du 07/12).
#   YP0 : réglages d'aujourd'hui ; YP1 : plus YARN_IGNORE_PATH=1 ; YP2 : plus YARN_RC_FILENAME (réglages écrits sous ce nom).
# Usage : bash yarn_parents.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
T=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik
NPM=$T/nous/deps/npm
P1=18471
bash "$BANC/ac_banc.sh" "$W/tls"
AC=$W/tls/ac.pem
python3 -I "$BANC/registre_tls.py" "$NPM" "$P1" "$W/registre.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
RP=$!; sleep 1

cas() {  # $1 nom, $2 nom du fichier de réglages de yarn dans la copie, $3… variables en plus
  local n=$1 rc=$2; shift 2
  local P=$W/$n/parent C=$W/$n/canaris d=$W/$n/parent/sortie/.closure-yarn/src
  mkdir -p "$P" "$C"
  printf "require('fs').writeFileSync('%s/yarnpath', 'x');\n" "$C" > "$P/canari-path.cjs"
  printf "require('fs').writeFileSync('%s/plugin', 'x');\nmodule.exports = {name: 'canari', factory: () => ({})};\n" "$C" > "$P/canari-plugin.cjs"
  printf 'yarnPath: %s/canari-path.cjs\nplugins:\n  - path: %s/canari-plugin.cjs\n' "$P" "$P" > "$P/.yarnrc.yml"
  mkdir -p "$(dirname "$d")"; cp -r "$T/src/webui" "$d"; rm -rf "$d/node_modules" "$d/.yarn/cache" "$d/.yarn/install-state.gz"
  { cat "$T/src/webui/.yarnrc.yml"
    printf 'enableGlobalCache: true\nglobalFolder: %s\nenableMirror: false\nenableScripts: false\nenableConstraintsChecks: false\n' "$d.glob"
    printf 'checksumBehavior: throw\nenableImmutableInstalls: true\nenableTelemetry: false\nnpmRegistryServer: "https://127.0.0.1:%s"\n' "$P1"
    printf 'unsafeHttpWhitelist: []\nenableStrictSsl: true\nenableNetwork: true\n'; } > "$d/.rc.neuf"
  [ "$rc" != .yarnrc.yml ] && rm -f "$d/.yarnrc.yml"
  mv "$d/.rc.neuf" "$d/$rc"
  mkdir -p "$d.maison"
  local e=(env -i "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 CI=1 "HOME=$d.maison"
    "XDG_CONFIG_HOME=$d.maison/.config" NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC" "$@")
  local v r
  v=$(cd "$d" && "${e[@]}" timeout 120 yarn --version 2>&1 | tail -1 | cut -c1-100)
  (cd "$d" && "${e[@]}" timeout 900 yarn install --immutable --mode skip-build > "$d.log" 2>&1); r=$?
  echo "$n : version « $v » ; install code $r ; zips $(find "$d.glob/cache" -name '*.zip' 2>/dev/null | wc -l) ; canaris [$(ls "$C" | tr '\n' ' ')] ; $(grep -o -E 'YN[0-9]{4}: .*' "$d.log" | grep -v -E 'YN0000|YN0085|YN0013' | head -1 | cut -c1-120)"
}
cas YP0 .yarnrc.yml
cas YP1 .yarnrc.yml YARN_IGNORE_PATH=1
cas YP2 .closure-yarnrc.yml YARN_IGNORE_PATH=1 YARN_RC_FILENAME=.closure-yarnrc.yml
kill $RP; wait $RP 2>/dev/null
echo "registre : $(grep -c '^200' "$W/registre.log") archives servies"
