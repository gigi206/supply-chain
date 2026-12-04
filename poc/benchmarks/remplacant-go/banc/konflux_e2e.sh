#!/usr/bin/env bash
# Banc de bout en bout « à la Konflux » pour sample-app (gomod + npm), avec une CLI `hermeto` donnée (la vraie, ou closure
# appelé hermeto) :
#   1. konflux-build-cli prefetch-dependencies (5cc0980d), avec les variables de la tâche 0.10.1 (sortie cachi2/output, montage
#      /cachi2/output, fichiers cachi2.env, prefetch.env, prefetch-env.json, mandataire coupé : pas de configuration de cluster) ;
#   2. construction hors réseau dans un conteneur node:24 (--network none), copie de cachi2/output montée sur /cachi2/output,
#      prefetch.env sourcé, npm ci puis go build (Go 1.24.7 de mise monté), empreintes face à la référence de sample-app ;
#   3. syft sur la source (SPDX), puis mobster generate oci-image --from-syft --from-hermeto bom.json (SPDX et CycloneDX).
# Source : copie de poc/sample-app en dépôt git d'un commit (date fixe), origine = dépôt nu local (Hermeto lit l'origine).
# Usage : bash konflux_e2e.sh <dossier contenant l'exécutable hermeto> <dossier de travail neuf> [spdx|cyclonedx]
set -u
H=$1; W=$2; FMT=${3:-spdx}
R=$(git rev-parse --show-toplevel)
O=$HOME/.cache/supply-chain-poc/outils
KBC=$O/konflux-build-cli/bin/konflux-build-cli
MOB=$O/mobster/venv/bin/python
SYFT=$HOME/.local/share/mise/installs/aqua-anchore-syft/1.38.0/syft
GO=$HOME/.local/share/mise/installs/go/1.24.7
mkdir -p "$W/maison" "$W/bin"
ln -s "$H/hermeto" "$W/bin/hermeto"
rsync -a --exclude node_modules --exclude dist --exclude /sample-app "$R/poc/sample-app/" "$W/source/"
(cd "$W/source" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
  git -c user.name=bench -c user.email=bench@example.org commit -q -m sample-app && git clone -q --bare . "$W/origin.git" \
  && git remote add origin "file://$W/origin.git")
echo "source : commit $(git -C "$W/source" rev-parse --short HEAD)"

# 1. prefetch
env -i HOME="$W/maison" PATH="$W/bin:$GO/bin:$HOME/.local/share/mise/installs/node/22.22.0/bin:/usr/bin:/bin" KBC_LOG_LEVEL=info \
  KBC_PD_INPUT='[{"type": "gomod"}, {"type": "npm", "path": "web"}]' KBC_PD_SOURCE_DIR="$W/source" KBC_PD_OUTPUT_DIR="$W/cachi2/output" \
  KBC_PD_SBOM_FORMAT="$FMT" KBC_PD_MODE=strict KBC_PD_OUTPUT_DIR_MOUNT_POINT=/cachi2/output \
  KBC_PD_ENV_FILES="$W/cachi2/cachi2.env $W/cachi2/prefetch.env $W/cachi2/prefetch-env.json" KBC_PD_ENABLE_PACKAGE_REGISTRY_PROXY=false \
  "$KBC" prefetch-dependencies > "$W/kbc.log" 2>&1
echo "prefetch : code $? ; $(grep -o 'hermeto \[stdout\] [^"]*' "$W/kbc.log" | head -1)"
python3 -I -c "import json,sys; json.load(open(sys.argv[1])); print('prefetch-env.json : JSON lisible,', len(json.load(open(sys.argv[1]))), 'variables')" "$W/cachi2/prefetch-env.json"
echo "sources modifiées par inject-files : $(git -C "$W/source" status --short | tr '\n' ' ')"

# 2. construction : copie de cachi2 (comme konflux-build-cli image build), sortie montée sur /cachi2/output
cp -a "$W/cachi2" "$W/copie"; cp -a "$W/source" "$W/build-src"
docker run --rm --network none --user "$(id -u):$(id -g)" -e HOME=/tmp/maison -e npm_config_update_notifier=false \
  -v "$W/copie/output:/cachi2/output" -v "$W/copie/prefetch.env:/tmp/.prefetch.env:ro" -v "$W/build-src:/src" -v "$GO:/opt/go:ro" -w /src node:24 \
  sh -c '. /tmp/.prefetch.env && export PATH=/opt/go/bin:$PATH CGO_ENABLED=0 GOTOOLCHAIN=local && mkdir -p /tmp/maison && cd web && npm ci --no-audit --no-fund --ignore-scripts > /tmp/npm.log 2>&1 || { tail -5 /tmp/npm.log; exit 1; } && npm run -s build && cd /src && go build -trimpath -buildvcs=false -ldflags "-s -w -buildid= -X main.Version=1.0.0" -o sample-app .' > "$W/build.log" 2>&1
echo "construction : code $? ; $(tail -1 "$W/build.log" | cut -c1-160)"
(cd "$W/build-src" && sha256sum sample-app web/dist/index.html web/dist/marked.umd.js 2>/dev/null) | tee "$W/empreintes.txt"

# 3. syft puis mobster
"$SYFT" scan "dir:$W/source" -o "$([ "$FMT" = spdx ] && echo spdx-json || echo cyclonedx-json)=$W/syft.json" -q 2> "$W/syft.log"
echo "syft : code $?"
"$MOB" -m mobster.main generate --output "$W/mobster.json" oci-image --from-syft "$W/syft.json" --from-hermeto "$W/cachi2/output/bom.json" \
  --image-pullspec example.org/sample-app:bench --image-digest "sha256:$(printf '%064d' 0)" --arch amd64 > "$W/mobster.log" 2>&1
echo "mobster : code $? ; $(grep -ciE 'error|warning' "$W/mobster.log") lignes error/warning"
