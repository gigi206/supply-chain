#!/usr/bin/env bash
# Mesures complémentaires du chapitre « yarn 2+ par le vrai registre » (cadrage-yarn-registre.md, YR-A4 à YR-A8 et YR-C2) :
# quelle voie d'autorité ajoute aux racines de node et laquelle les remplace, quelle variable fait le travail de A3, et si
# l'en-tête Authorization (npmAuthIdent de banc, valeur jamais journalisée) suit une redirection vers une autre origine.
# Mêmes réglages que yarn_registre.sh (yarn 4.18.0 seul, réglages de runYarn sauf le registre, copie de Traefik webui).
# Usage : bash yarn_autorite.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
T=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik
NPM=$T/nous/deps/npm
P1=18471; P2=18472
REEL=https://registry.yarnpkg.com
bash "$BANC/ac_banc.sh" "$W/tls"
AC=$W/tls/ac.pem
copie() {  # $1 dossier, $2 registre, $3 lignes ajoutées au .yarnrc.yml
  cp -r "$T/src/webui" "$1"; rm -rf "$1/node_modules" "$1/.yarn/cache" "$1/.yarn/install-state.gz"
  { cat "$T/src/webui/.yarnrc.yml"
    printf 'enableGlobalCache: true\nglobalFolder: %s\nenableMirror: false\nenableScripts: false\nenableConstraintsChecks: false\n' "$1.glob"
    printf 'checksumBehavior: throw\nenableImmutableInstalls: true\nenableTelemetry: false\nnpmRegistryServer: "%s"\n' "$2"
    printf 'unsafeHttpWhitelist: []\nenableStrictSsl: true\nenableNetwork: true\n%b' "$3"; } > "$1/.yarnrc.yml.neuf"
  mv "$1/.yarnrc.yml.neuf" "$1/.yarnrc.yml"
}
lancer() {  # $1 dossier, $2… variables en plus
  local d=$1; shift; mkdir -p "$d.maison"
  (cd "$d" && env -i "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 CI=1 "HOME=$d.maison" \
    "XDG_CONFIG_HOME=$d.maison/.config" "$@" timeout 900 strace -f -qq -s 300 -e trace=connect,sendto,sendmmsg,execve -o "$d.strace" \
    yarn install --immutable --mode skip-build > "$d.log" 2>&1)
}
zips() { find "$1.glob/cache" -name '*.zip' 2>/dev/null | wc -l; }
erreur() { grep -o -E 'YN[0-9]{4}: .*' "$1.log" | grep -v -E 'YN0000|YN0085|YN0013' | head -1 | cut -c1-150; }
registre() {  # $1 port, $2 journal, $3… options
  local p=$1 j=$2; shift 2
  python3 -I "$BANC/registre_tls.py" "$NPM" "$p" "$j" "$W/tls/srv.pem" "$W/tls/srv.key" "$@" &
  sleep 1
}
cas() {  # $1 nom, $2 registre, $3 lignes .yarnrc.yml, $4… variables
  local n=$1 reg=$2 rc=$3; shift 3
  copie "$W/$n" "$reg" "$rc"; lancer "$W/$n" "$@"; local r=$?
  echo "$n : code $r ; zips $(zips "$W/$n") ; $(erreur "$W/$n")"
}
echo "== autorité face au vrai registre"
cas A4-reel-httpsCaFilePath "$REEL" "httpsCaFilePath: \"$AC\"\n"
cas A5-reel-NODE_EXTRA_CA_CERTS "$REEL" "" "NODE_EXTRA_CA_CERTS=$AC"
cas A6-reel-SYSTEM_CA-et-SSL_CERT_FILE "$REEL" "" NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC"
echo "== autorité face au registre de banc, une variable à la fois"
registre $P1 "$W/a.registre.log"; RP=$!
cas A7-banc-SSL_CERT_FILE-seul "https://127.0.0.1:$P1" "" "SSL_CERT_FILE=$AC"
cas A8-banc-SYSTEM_CA-seul "https://127.0.0.1:$P1" "" NODE_USE_SYSTEM_CA=1
kill $RP; wait $RP 2>/dev/null
echo "== C2 : identifiant et redirection vers une autre origine (port $P2)"
R=react-icons/-/react-icons-5.7.0.tgz
registre $P1 "$W/c1.registre.log" --redirige "$R" "https://127.0.0.1:$P2/$R"; R1=$!
registre $P2 "$W/c2.registre.log"; R2=$!
cas C2 "https://127.0.0.1:$P1" "httpsCaFilePath: \"$AC\"\nnpmAlwaysAuth: true\nnpmAuthIdent: \"banc:banc\"\n"
kill $R1 $R2; wait $R1 $R2 2>/dev/null
echo "   premier registre : $(grep -c '^200 (Authorization)' "$W/c1.registre.log") archives avec Authorization, $(grep -c -E '^200( yarn)? /' "$W/c1.registre.log") sans ; 302 : $(grep '^302' "$W/c1.registre.log" | cut -c1-40)"
echo "   second registre : $(cat "$W/c2.registre.log" | tr '\n' ' ')"
