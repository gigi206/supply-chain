#!/usr/bin/env bash
# Banc pnpm par la CLI hermeto de closure, conduite par konflux-build-cli : antfu/ni (pnpm-lock.yaml, registre npm seul), sortie
# écrite dans cachi2/output puis déplacée vers le point de montage annoncé (un autre dossier de l'hôte). Installation hors réseau
# par pnpm 12.26.0 avec prefetch.env seul : magasin de pnpm, hors ligne, gelé, trustLockfile et bascule coupée, écrits par closure
# (cadrage-pnpm-binaire.md ; plus d'aide du banc). Le chemin Konflux n'a pas de closure env pour recontrôler le magasin : témoins,
# le fichier du magasin qui porte le package.json de tinyexec altéré (a) avec une date neuve : pnpm refuse (PB-E d) ; (b) avec sa
# date remise : pnpm l'installe (prix accepté, PB-E c).
# Usage : bash konflux_pnpm.sh <dossier contenant l'exécutable hermeto> <dossier de travail neuf>
set -u
H=$1; W=$2
KBC=$HOME/.cache/supply-chain-poc/outils/konflux-build-cli/bin/konflux-build-cli
PN=$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
mkdir -p "$W/maison" "$W/bin" "$W/monte"; ln -s "$H/hermeto" "$W/bin/hermeto"
cp -r "$HOME/.cache/supply-chain-argo-l3/fermetures/reel/pnpm-ni/src" "$W/source"
M=$W/monte/output
env -i HOME="$W/maison" PATH="$W/bin:$PN:/usr/bin:/bin" KBC_LOG_LEVEL=info KBC_PD_INPUT='{"type": "pnpm"}' KBC_PD_SOURCE_DIR="$W/source" \
  KBC_PD_OUTPUT_DIR="$W/cachi2/output" KBC_PD_SBOM_FORMAT=spdx KBC_PD_MODE=strict KBC_PD_OUTPUT_DIR_MOUNT_POINT="$M" \
  KBC_PD_ENV_FILES="$W/cachi2/prefetch.env $W/cachi2/prefetch-env.json" KBC_PD_ENABLE_PACKAGE_REGISTRY_PROXY=false \
  "$KBC" prefetch-dependencies > "$W/kbc.log" 2>&1
echo "prefetch : code $? ; variables pnpm dans prefetch.env : $(grep -oiE '^export [a-z_]*pnpm[a-z_]*' "$W/cachi2/prefetch.env" | sed 's/^export //' | tr '\n' ' ')"
mv "$W/cachi2/output" "$M"
echo "chemin d'écriture dans les fichiers lus à la construction : $(grep -rlF "$W/cachi2/output" "$M" "$W/cachi2/prefetch.env" | grep -v '\.build-config\.json$' | wc -l)"
cp -a "$M/deps/pnpm/store" "$W/magasin-sain"
construit() {  # $1 cas
  rm -rf "$W/source/node_modules"; local X=$W/x-$1
  timeout 900 unshare -rn bash -c ". $W/cachi2/prefetch.env; export HOME=$W/maison XDG_DATA_HOME=$X/data XDG_CACHE_HOME=$X/cache XDG_STATE_HOME=$X/state XDG_CONFIG_HOME=$X/config CI=1 PATH=$PN:$NODE:/usr/bin:/bin pnpm_config_fetch_retries=0; cd $W/source && pnpm install --frozen-lockfile --ignore-scripts > $W/install-$1.log 2>&1"
}
construit sain; r=$?
echo "pnpm : code $r ; $(grep -o 'Packages: +[0-9]*' "$W/install-sain.log")"
pj=$(find "$W/source/node_modules/.pnpm" -path '*/node_modules/tinyexec/package.json' | head -1)
h=$(sha512sum "$pj" | cut -d' ' -f1)
altere() {  # $1 neuve|remise : altère le fichier du magasin de sha512 $h, sur un magasin remis à l'état sain
  chmod -R u+w "$M/deps/pnpm/store"; rm -rf "$M/deps/pnpm/store"; cp -a "$W/magasin-sain" "$M/deps/pnpm/store"
  local f; f=$(ls "$M/deps/pnpm/store/v11/files/${h:0:2}/${h:2}"* | head -1)
  chmod u+w "$(dirname "$f")" "$f"; cp -p "$f" "$W/date-ref"; printf '\n' >> "$f"
  if [ "$1" = remise ]; then touch -r "$W/date-ref" "$f"; else touch "$f"; fi
}
for cas in neuve remise; do
  altere $cas; construit "temoin-$cas"; r=$?
  p=$(find "$W/source/node_modules/.pnpm" -path '*/node_modules/tinyexec/package.json' 2>/dev/null | head -1)
  etat=absent; [ -n "$p" ] && { [ "$(sha512sum "$p" | cut -d' ' -f1)" = "$h" ] && etat=intact || etat=ALTÉRÉ; }
  echo "pnpm témoin date $cas : code $r ; package.json de tinyexec installé : $etat ; fin : $(grep -v '^\s*$' "$W/install-temoin-$cas.log" | tail -1 | cut -c1-160)"
done
