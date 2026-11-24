#!/usr/bin/env bash
# Banc Argo, T4 à sec (PR5) : les règles natives (ValidatingAdmissionPolicy et liaison) telles quelles, une par fichier, par
# `kyverno apply` 1.19.2 avec --crd-paths. Sans cette option, le CLI échoue sur les CRD d'Argo (« failed to map gvk to gvr »).
# Usage : essais-admission-vap.sh <namespace-install.yaml d'Argo v4.1.6> ; l'empreinte est contrôlée.
# Ce que cela ne prouve pas : la sémantique de l'API server, les modifications (oldObject) et les entrées (CONNECT) : kind.
set -euo pipefail
cd "$(dirname "$0")"
X=quay.io/argoproj/argoexec@sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00
SHA=acf23714e633a9c9808e9e72550e1ce13e8cb4ea20398a4d9b540022c6469164   # relevée le 24/11/2026 sur l'asset de la release ; pas de signature
[ "$(sha256sum < "$1" | cut -c1-64)" = "$SHA" ] || { echo "KO   empreinte de $1" >&2; exit 1; }
KY=$(mise which kyverno)
T=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/vap.XXXXXX")
trap 'rm -rf -- "${T:?}"' EXIT
date -u +%Y-%m-%dT%H:%M:%SZ
"$KY" version | head -1
python3 -I admission/cas.py "$T" "$X"
yq 'select(.kind == "CustomResourceDefinition")' "$1" > "$T/crds.yaml"
sed "s|@EXECUTEUR@|$X|; s|@DEPLOYEUR@|kubernetes-admin|" admission/regles.yaml > "$T/regles.yaml"
for r in $(yq -N 'select(.kind == "ValidatingAdmissionPolicy") | .metadata.name' "$T/regles.yaml"); do
  yq "select(.metadata.name == \"$r\")" "$T/regles.yaml" > "$T/r-$r.yaml"
done
cat > "$T/valeurs.yaml" <<'FIN'
apiVersion: cli.kyverno.io/v1alpha1
kind: Values
metadata:
  name: v
namespaceSelector:
- name: builds
  labels:
    kubernetes.io/metadata.name: builds
FIN
ok=0 ko=0
while IFS=$'\t' read -r cas attendu regle desc; do
  "$KY" apply "$T/r-$regle.yaml" --crd-paths "$T/crds.yaml" --resource "$T/$cas.json" --userinfo "$T/$cas.user.json" -f "$T/valeurs.yaml" \
    > "$T/sortie" 2>&1 < /dev/null || true
  r=$(sed -n 's/^pass: \([0-9]*\), fail: \([0-9]*\), warn: [0-9]*, error: \([0-9]*\), skip: \([0-9]*\).*/\1 \2 \3 \4/p' "$T/sortie")
  case $r in "1 0 0 0") v=pass ;; "0 1 0 0") v=fail ;; *) v="autre (${r:-$(tail -1 "$T/sortie" | cut -c1-120)})" ;; esac
  m=$(sed -n "s/^1 - $regle //p" "$T/sortie" | head -1)
  if [ "$v" = "$attendu" ]; then ok=$((ok + 1)); e=OK; else ko=$((ko + 1)); e=KO; fi
  printf '%-4s %-22s %-5s %s%s\n' "$e" "$cas" "$v" "$desc" "${m:+ → $m}"
done < "$T/cas.tsv"
echo "## témoin : une règle d'Argo face à un objet que ses critères n'incluent pas (attendu : sans verdict)"
"$KY" apply "$T/r-argo-workflows.yaml" --crd-paths "$T/crds.yaml" --resource "$T/po-integre.json" --userinfo "$T/po-integre.user.json" 2>&1 | tail -1 || true
date -u +%Y-%m-%dT%H:%M:%SZ
echo "cas conformes : $ok ; écarts : $ko"
[ "$ko" = 0 ]
