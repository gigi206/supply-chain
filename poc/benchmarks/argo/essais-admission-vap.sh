#!/usr/bin/env bash
# Banc Argo, PR5 : les règles natives telles quelles, par le CLI de Kyverno 1.19.2 (trois cas attendus « acceptés »).
set -euo pipefail
cd "$(dirname "$0")"
X=quay.io/argoproj/argoexec@sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00
T=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/vap.XXXXXX")
trap 'rm -rf -- "${T:?}"' EXIT
date -u +%Y-%m-%dT%H:%M:%SZ
python3 -I admission/cas.py "$T" "$X"
sed "s|@EXECUTEUR@|$X|; s|@DEPLOYEUR@|kubernetes-admin|" admission/regles.yaml > "$T/regles.yaml"
for c in wf-integre tr-integre po-integre; do
  echo "== $c (attendu : accepté)"
  kyverno apply "$T/regles.yaml" --resource "$T/$c.json" --userinfo "$T/$c.user.json" 2>&1 | tail -9 || true
done
date -u +%Y-%m-%dT%H:%M:%SZ
