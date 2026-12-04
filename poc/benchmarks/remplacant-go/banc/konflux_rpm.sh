#!/usr/bin/env bash
# Banc rpm « à la Konflux » : verrou du buildroot de la brique 05 (222 paquets, Rocky 9.7), avec une CLI `hermeto` donnée.
#   1. konflux-build-cli prefetch-dependencies, entrée [{"type": "rpm"}] (konflux-build-cli y ajoute include_summary_in_sbom),
#      réglage de l'outil par --config-file (section closure, hôte dl.rockylinux.org), cache en lecture seule CLOSURE_CACHE ;
#   2. construction : copie de cachi2/output montée sur /cachi2/output, output/deps/rpm/x86_64/repos.d monté sur
#      /etc/yum.repos.d (ce que fait konflux-build-cli image build), dnf installe les 222 paquets hors réseau, signatures
#      contrôlées par la clé Rocky de l'image ;
#   3. content-sets.json recalculé comme konflux-build-cli (qualificatif repository_id des PURL de bom.json), puis mobster.
# Usage : bash konflux_rpm.sh <dossier contenant l'exécutable hermeto> <dossier de travail neuf> [spdx|cyclonedx]
set -u
H=$1; W=$2; FMT=${3:-spdx}
R=$(git rev-parse --show-toplevel)
O=$HOME/.cache/supply-chain-poc/outils
RC=$HOME/.cache/supply-chain-argo-l3/remplacant-go/rpm
KBC=$O/konflux-build-cli/bin/konflux-build-cli
MOB=$O/mobster/venv/bin/python
SYFT=$HOME/.local/share/mise/installs/aqua-anchore-syft/1.38.0/syft
mkdir -p "$W/maison" "$W/bin" "$W/config"
ln -s "$H/hermeto" "$W/bin/hermeto"
cp -r "$RC/src" "$W/source"
(cd "$W/source" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
  git -c user.name=bench -c user.email=bench@example.org commit -q -m rpm)
printf 'closure:\n  hosts:\n  - dl.rockylinux.org\n' > "$W/config/config.yaml"

env -i HOME="$W/maison" PATH="$W/bin:/usr/bin:/bin" CLOSURE_CACHE="$RC/cache" KBC_LOG_LEVEL=info KBC_PD_INPUT='[{"type": "rpm"}]' \
  KBC_PD_SOURCE_DIR="$W/source" KBC_PD_OUTPUT_DIR="$W/cachi2/output" KBC_PD_SBOM_FORMAT="$FMT" KBC_PD_MODE=strict \
  KBC_PD_OUTPUT_DIR_MOUNT_POINT=/cachi2/output KBC_PD_CONFIG_FILE="$W/config/config.yaml" \
  KBC_PD_ENV_FILES="$W/cachi2/cachi2.env $W/cachi2/prefetch.env $W/cachi2/prefetch-env.json" KBC_PD_ENABLE_PACKAGE_REGISTRY_PROXY=false \
  "$KBC" prefetch-dependencies > "$W/kbc.log" 2>&1
echo "prefetch : code $?"
echo "entrée reçue : $(grep -o 'fetch-deps [^ ]*' "$W/kbc.log" | head -1 | cut -c1-120)"
cat "$W/cachi2/output/deps/rpm/x86_64/repos.d/hermeto.repo"

cp -a "$W/cachi2" "$W/copie"
P=$(python3 -I -c "import json,sys; d=json.load(open(sys.argv[1])); print(' '.join(sorted({c['name'].split('/')[-1] for c in d['components']})))" "$W/copie/output/closure.bom.cdx.json")
mkdir -p "$W/r"
podman run --rm --network none -v "$W/copie/output:/cachi2/output:ro" -v "$W/copie/output/deps/rpm/x86_64/repos.d:/etc/yum.repos.d:ro" \
  -v "$W/r:/out" -e P="$P" localhost/rocky98:o2 bash -c \
  'rpm --root /tmp/r --initdb && rpm --root /tmp/r --import /etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9 && dnf -y --installroot=/tmp/r --releasever=9 --setopt=reposdir=/etc/yum.repos.d --setopt=install_weak_deps=False install $P > /out/dnf.log 2>&1 && rpm --root /tmp/r -qa --qf "%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n" | grep -v "^gpg-pubkey" | LC_ALL=C sort > /out/installes.txt'
echo "dnf : code $?"
awk '{print $1}' "$R/poc/bricks/05-rpm-mock/resultats/m4b-liste.txt" | sed -E 's#.*/##; s#\.rpm$##' | LC_ALL=C sort | diff -q - "$W/r/installes.txt" >/dev/null \
  && echo "dnf installe les $(wc -l < "$W/r/installes.txt") paquets du verrou" || echo "dnf : ÉCART"

python3 -I - "$W/cachi2/output/bom.json" <<'EOF'
import json, sys, urllib.parse
d = json.load(open(sys.argv[1]))
ps = [c.get("purl", "") for c in d.get("components", [])] if d.get("bomFormat") == "CycloneDX" else \
     [e["referenceLocator"] for p in d["packages"] for e in p.get("externalRefs", []) if e["referenceType"] == "purl"]
cs = sorted({v for p in ps for k, v in urllib.parse.parse_qsl(p.split("?", 1)[1]) if k == "repository_id"} if ps else set())
print("content-sets (repository_id) :", cs, "sur", len(ps), "PURL")
EOF
"$SYFT" scan "dir:$W/source" -o "$([ "$FMT" = spdx ] && echo spdx-json || echo cyclonedx-json)=$W/syft.json" -q 2> "$W/syft.log"
"$MOB" -m mobster.main generate --output "$W/mobster.json" oci-image --from-syft "$W/syft.json" --from-hermeto "$W/cachi2/output/bom.json" \
  --image-pullspec example.org/rpm:bench --image-digest "sha256:$(printf '%064d' 0)" --arch amd64 > "$W/mobster.log" 2>&1
echo "mobster : code $? ; $(grep -ciE 'error|warning' "$W/mobster.log") lignes error/warning"
