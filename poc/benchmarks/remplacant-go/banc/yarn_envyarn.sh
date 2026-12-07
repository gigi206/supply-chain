#!/usr/bin/env bash
# Sonde YE2 (cadrage-yarn-registre.md) : yarn 4.18.0 charge-t-il .env.yarn ? Les réglages de closure (sous YARN_RC_FILENAME)
# interpolent ${PORTVAR}, que seul .env.yarn définit ; .env.yarn pose aussi YARN_NPM_REGISTRY_SERVER. Lu par « yarn config get »,
# sans réseau, puis avec injectEnvironmentFiles: [].
# Usage : bash yarn_envyarn.sh <dossier de travail neuf>
set -u
W=$1; [ -e "$W" ] && { echo "ARRÊT : $W existe déjà"; exit 1; }
mkdir -p "$W/p" "$W/m"
CP=$HOME/.cache/supply-chain-poc/outils/corepack; NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
printf '{"name": "p", "packageManager": "yarn@4.18.0"}\n' > "$W/p/package.json"; : > "$W/p/yarn.lock"
printf 'npmRegistryServer: "https://127.0.0.1:${PORTVAR:-1}"\n' > "$W/p/.closure-yarnrc.yml"
printf 'PORTVAR=18472\nYARN_NPM_REGISTRY_SERVER=https://example.invalid\n' > "$W/p/.env.yarn"
for x in "" "injectEnvironmentFiles: []"; do
  [ -n "$x" ] && echo "$x" >> "$W/p/.closure-yarnrc.yml"
  v=$(cd "$W/p" && env -i "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 "HOME=$W/m" YARN_IGNORE_PATH=1 \
    YARN_RC_FILENAME=.closure-yarnrc.yml COREPACK_ENV_FILE=0 yarn config get npmRegistryServer 2>&1 | tail -1)
  echo "YE2 ${x:-défaut} : npmRegistryServer = $v"
done
