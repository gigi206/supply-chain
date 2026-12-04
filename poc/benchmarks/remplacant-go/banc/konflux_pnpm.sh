#!/usr/bin/env bash
# Banc pnpm par la CLI hermeto de closure, conduite par konflux-build-cli : antfu/ni (pnpm-lock.yaml, registre npm seul), sortie
# écrite dans cachi2/output puis déplacée vers le point de montage annoncé (un autre dossier de l'hôte). Installation hors réseau
# par pnpm 12.26.0 avec prefetch.env (registre file: et trustLockfile écrits par closure) ; aide du banc nommée :
# pnpm_config_manage_package_manager_versions=false (le projet épingle pnpm 11.20.0). Puis témoin : typescript-6.0.3 changé.
# Usage : bash konflux_pnpm.sh <dossier contenant l'exécutable hermeto> <dossier de travail neuf>
set -u
H=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
KBC=$HOME/.cache/supply-chain-poc/outils/konflux-build-cli/bin/konflux-build-cli
PN=$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
mkdir -p "$W/maison" "$W/bin" "$W/monte"; ln -s "$H/hermeto" "$W/bin/hermeto"
cp -r "$HOME/.cache/supply-chain-argo-l3/fermetures/reel/pnpm-ni/src" "$W/source"
M=$W/monte/output
env -i HOME="$W/maison" PATH="$W/bin:/usr/bin:/bin" KBC_LOG_LEVEL=info KBC_PD_INPUT='{"type": "pnpm"}' KBC_PD_SOURCE_DIR="$W/source" \
  KBC_PD_OUTPUT_DIR="$W/cachi2/output" KBC_PD_SBOM_FORMAT=spdx KBC_PD_MODE=strict KBC_PD_OUTPUT_DIR_MOUNT_POINT="$M" \
  KBC_PD_ENV_FILES="$W/cachi2/prefetch.env $W/cachi2/prefetch-env.json" KBC_PD_ENABLE_PACKAGE_REGISTRY_PROXY=false \
  "$KBC" prefetch-dependencies > "$W/kbc.log" 2>&1
echo "prefetch : code $? ; $(grep -c pnpm "$W/cachi2/prefetch.env") variables pnpm dans prefetch.env"
mv "$W/cachi2/output" "$M"
echo "chemin d'écriture dans les fichiers lus à la construction : $(grep -rlF "$W/cachi2/output" "$M" "$W/cachi2/prefetch.env" | grep -v '\.build-config\.json$' | wc -l)"
for cas in sain temoin; do
  rm -rf "$W/source/node_modules" "$W/x-$cas"
  [ $cas = temoin ] && echo "200 /typescript/-/typescript-6.0.3.tgz" > "$W/servi.log" && python3 -I "$BANC/changer_npm.py" "$W/servi.log" "$M/deps/npm" >/dev/null
  X=$W/x-$cas
  timeout 900 unshare -rn bash -c ". $W/cachi2/prefetch.env; export HOME=$W/maison XDG_DATA_HOME=$X/data XDG_CACHE_HOME=$X/cache XDG_STATE_HOME=$X/state XDG_CONFIG_HOME=$X/config CI=1 PATH=$PN:$NODE:/usr/bin:/bin pnpm_config_manage_package_manager_versions=false pnpm_config_fetch_retries=0; cd $W/source && pnpm install --frozen-lockfile --ignore-scripts > $W/install-$cas.log 2>&1"
  r=$?
  if [ $cas = sain ]; then echo "pnpm : code $r ; $(grep -o 'Packages: +[0-9]*' "$W/install-$cas.log")"
  else grep -q ERR_PNPM_TARBALL_INTEGRITY "$W/install-$cas.log" && [ $r != 0 ] && echo "pnpm témoin : refus (ERR_PNPM_TARBALL_INTEGRITY), fichiers altérés installés : $(grep -rl '"x-altered"' "$W/source/node_modules" 2>/dev/null | wc -l)" || echo "pnpm témoin : NON VU"; fi
done
