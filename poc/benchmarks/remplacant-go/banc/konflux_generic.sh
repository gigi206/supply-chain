#!/usr/bin/env bash
# Banc generic par la CLI hermeto de closure, conduite par konflux-build-cli : generic_e2e du corpus de Hermeto, dont le
# Containerfile lit par chemin littéral « cp -r /tmp/hermeto-output/deps/generic/ /deps ». La sortie est montée sur
# /cachi2/output dans un conteneur sans réseau ; chaque fichier de deps/generic/ doit avoir la somme du verrou.
# Usage : bash konflux_generic.sh <dossier contenant l'exécutable hermeto> <dossier de travail neuf>
set -u
H=$1; W=$2
KBC=$HOME/.cache/supply-chain-poc/outils/konflux-build-cli/bin/konflux-build-cli
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/generic/scenarios/generic_e2e/in
mkdir -p "$W/maison" "$W/bin"; ln -s "$H/hermeto" "$W/bin/hermeto"; cp -r "$S" "$W/source"
env -i HOME="$W/maison" PATH="$W/bin:/usr/bin:/bin" KBC_LOG_LEVEL=info KBC_PD_INPUT='{"type": "generic"}' KBC_PD_SOURCE_DIR="$W/source" \
  KBC_PD_OUTPUT_DIR="$W/cachi2/output" KBC_PD_SBOM_FORMAT=spdx KBC_PD_MODE=strict KBC_PD_OUTPUT_DIR_MOUNT_POINT=/cachi2/output \
  KBC_PD_ENV_FILES="$W/cachi2/prefetch.env" KBC_PD_ENABLE_PACKAGE_REGISTRY_PROXY=false "$KBC" prefetch-dependencies > "$W/kbc.log" 2>&1
echo "prefetch : code $?"
cp -a "$W/cachi2" "$W/copie"
docker run --rm --network none --user "$(id -u):$(id -g)" -v "$W/copie/output:/cachi2/output:ro" node:24 \
  sh -c 'cd /cachi2/output/deps/generic && sha256sum *' > "$W/generic.txt" 2>&1
echo "conteneur : code $? ; $(cat "$W/generic.txt")"
python3 -I - "$W/source/artifacts.lock.yaml" "$W/generic.txt" <<'EOF'
import re, sys
lock = re.findall(r"checksum:\s*\"?sha256:([0-9a-f]{64})", open(sys.argv[1]).read())
vus = {l.split()[0] for l in open(sys.argv[2]) if l.strip()}
print("deps/generic : sommes du verrou", "toutes présentes" if set(lock) <= vus and lock else "ÉCART", f"({len(vus)} fichiers, {len(lock)} dans le verrou)")
EOF
