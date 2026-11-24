#!/usr/bin/env bash
# Banc Argo : construit les deux images locales (étapes, attesteur), reproductibles, en layouts OCI sous le cache du banc.
#   construire-images.sh           affiche les digests
#   construire-images.sh epingler  inscrit celui des étapes dans les modèles et dans testdata/
set -euo pipefail
cd "$(dirname "$0")"
C=$HOME/.cache/supply-chain-argo-l3
export GOROOT=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64
export GOTOOLCHAIN=local GOPROXY=off GOCACHE=$C/go-build GOPATH=$C/go CGO_ENABLED=0
for x in etape attesteur; do
  rm -rf -- "${C:?}/$x"; mkdir -p "$C/$x"
  (cd "$x" && [ -z "$("$GOROOT/bin/gofmt" -l .)" ] && "$GOROOT/bin/go" vet . && "$GOROOT/bin/go" build -trimpath -ldflags='-s -w -buildid=' -o "$C/$x/$x" .)
  python3 -I etape/image.py "$C/$x/$x" "$x" "$C/$x/layout" > "$C/$x/digest"
  echo "$x $(cat "$C/$x/digest")"
done
if [ "${1:-}" = epingler ]; then
  sed -i "s|outils/etape@sha256:[0-9a-f]*|outils/etape@$(cat "$C/etape/digest")|" modeles/banc-v1.yaml modeles/banc-v1s.yaml
  yq -o json modeles/banc-v1.yaml | jq -S . > attesteur/testdata/banc-v1.json
fi
