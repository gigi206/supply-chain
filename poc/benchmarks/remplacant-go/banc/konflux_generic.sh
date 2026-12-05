#!/usr/bin/env bash
# Banc generic par la CLI hermeto de closure, conduite par konflux-build-cli : generic_e2e et generic_e2e_maven du corpus de
# Hermeto, dont les Containerfiles lisent par chemin littéral « cp -r /tmp/hermeto-output/deps/generic/ /deps » (generic_e2e_maven :
# puis « java -cp /deps/ant.jar:/deps/ant-launcher.jar »). La sortie est montée sur /cachi2/output dans un conteneur sans réseau ;
# chaque fichier de deps/generic/ doit avoir la somme du verrou, et generic_e2e_maven doit y porter ant.jar et ant-launcher.jar.
# Usage : bash konflux_generic.sh <dossier contenant l'exécutable hermeto> <dossier de travail neuf>
set -u
H=$1; W=$2
KBC=$HOME/.cache/supply-chain-poc/outils/konflux-build-cli/bin/konflux-build-cli
mkdir -p "$W/bin"; ln -s "$H/hermeto" "$W/bin/hermeto"
for sc in generic_e2e generic_e2e_maven; do
  echo "== $sc"
  S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/generic/scenarios/$sc/in
  w=$W/$sc; mkdir -p "$w/maison"; cp -r "$S" "$w/source"
  env -i HOME="$w/maison" PATH="$W/bin:/usr/bin:/bin" KBC_LOG_LEVEL=info KBC_PD_INPUT='{"type": "generic"}' KBC_PD_SOURCE_DIR="$w/source" \
    KBC_PD_OUTPUT_DIR="$w/cachi2/output" KBC_PD_SBOM_FORMAT=spdx KBC_PD_MODE=strict KBC_PD_OUTPUT_DIR_MOUNT_POINT=/cachi2/output \
    KBC_PD_ENV_FILES="$w/cachi2/prefetch.env" KBC_PD_ENABLE_PACKAGE_REGISTRY_PROXY=false "$KBC" prefetch-dependencies > "$w/kbc.log" 2>&1
  echo "prefetch : code $?"
  cp -a "$w/cachi2" "$w/copie"
  docker run --rm --network none --user "$(id -u):$(id -g)" -v "$w/copie/output:/cachi2/output:ro" node:24 \
    sh -c 'cd /cachi2/output/deps/generic && sha256sum *' > "$w/generic.txt" 2>&1
  echo "conteneur : code $? ; $(tr '\n' ' ' < "$w/generic.txt")"
  python3 -I - "$w/source/artifacts.lock.yaml" "$w/generic.txt" "$sc" <<'PY'
import re, sys
lock = re.findall(r"checksum:\s*\"?sha256:([0-9a-f]{64})", open(sys.argv[1]).read())
lignes = [l.split() for l in open(sys.argv[2]) if l.strip()]
vus = {l[0] for l in lignes}
noms = {l[1] for l in lignes if len(l) > 1}
print("deps/generic : sommes du verrou", "toutes présentes" if set(lock) <= vus and lock else "ÉCART", f"({len(vus)} fichiers, {len(lock)} dans le verrou)")
if sys.argv[3] == "generic_e2e_maven":
    print("deps/generic : noms du Containerfile", "présents" if {"ant.jar", "ant-launcher.jar"} <= noms else f"ÉCART ({sorted(noms)})")
PY
done
