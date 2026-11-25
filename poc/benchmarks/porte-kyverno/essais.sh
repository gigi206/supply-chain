#!/usr/bin/env bash
# Banc de la porte Kyverno : aucun cluster, aucune image tirée, aucune sortie réseau.
#   essais.sh go                      enveloppe (porte/) : format, vet, tests, binaire dans le cache
#   essais.sh parite scan|image       parité avec l'oracle, en 1.20.0 et 1.19.2
#   essais.sh souplesse [image]       réglages : enveloppe face à ec validate input (include, exclude, volatileConfig)
#   essais.sh mutations [go|scan|image]  règles et enveloppe : chaque garde retirée doit être vue
# Lecture seule du cache de Go de la plateforme ; tout le reste sous ~/.cache/supply-chain-argo-l3.
set -euo pipefail
cd "$(dirname "$0")"
R=$PWD C=$HOME/.cache/supply-chain-argo-l3/porte
export GOROOT=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64
export GOTOOLCHAIN=local GOPROXY=off GOFLAGS=-mod=readonly GOCACHE=$HOME/.cache/supply-chain-argo-l3/go-build GOPATH=$HOME/.cache/supply-chain-argo-l3/go CGO_ENABLED=0
GO=$GOROOT/bin/go PY=isole
# Espace réseau vide ; boucle locale seule (faux registre des tests Go)
isole() { unshare -rn sh -c 'ip link set lo up && exec /usr/bin/python3 -I "$@"' sh "$@"; }
case ${1:-} in
  go)
    date -u +%Y-%m-%dT%H:%M:%SZ
    cd porte
    f=$("$GOROOT/bin/gofmt" -l .); [ -z "$f" ] && echo "OK   gofmt" || { echo "KO   gofmt : $f"; exit 1; }
    "$GO" vet ./... && echo "OK   vet"
    t=$("$GO" list -deps -f '{{if not .Standard}}{{.ImportPath}}{{end}}' ./... | grep -v '^supply-chain.example/' || true)
    [ -z "$t" ] && echo "OK   bibliothèque standard seule" || { echo "KO   dépendances tierces : $t"; exit 1; }
    "$GO" test -count=1 -cover ./...
    "$GO" build -trimpath -o "$C/bin/porte" . && echo "OK   binaire $(sha256sum < "$C/bin/porte" | cut -c1-16)" ;;
  parite)
    for v in 1.20.0 1.19.2; do if [ "$2" = image ]; then $PY parite_image.py "$C" $v; else $PY parite.py "$2" "$C" $v; fi; done ;;
  souplesse) if [ "${2:-}" = image ]; then $PY souplesse_image.py "$C"; else $PY souplesse.py "$C"; fi ;;
  mutations) if [ "${2:-}" = image ]; then $PY mutations_image.py "$C"; else $PY mutations.py "$C" "$GO" ${2:-}; fi ;;
  *) sed -n '2,8p' "$R/essais.sh"; exit 2 ;;
esac
