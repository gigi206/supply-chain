#!/usr/bin/env bash
# Banc Argo, essais à sec : aucun cluster, aucune image tirée, aucune sortie réseau demandée.
#   essais.sh go         format, vet, tests unitaires de l'attesteur (Go 1.26.11, bibliothèque standard seule)
#   essais.sh mutations  chaque garde de evaluer.go retirée une à une doit faire échouer au moins un test
#   essais.sh cosign     énoncés, bundles et Zot local (127.0.0.1) : vérifications par cosign, cas intègre et contre-épreuves
#   essais.sh admission  règles d'admission évaluées par le CLI de Kyverno
# Lecture seule du cache de Go de la plateforme (chaîne 1.26.11) ; tout le reste sous ~/.cache/supply-chain-argo-l3.
set -euo pipefail
cd "$(dirname "$0")"
C=$HOME/.cache/supply-chain-argo-l3
export GOROOT=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64
export GOTOOLCHAIN=local GOPROXY=off GOFLAGS=-mod=readonly GOCACHE=$C/go-build GOPATH=$C/go CGO_ENABLED=0
GO=$GOROOT/bin/go
mkdir -p "$C"
modele() { # le JSON des tests est bien celui du modèle relu par un humain
  yq -o json modeles/banc-v1.yaml | jq -S . > "$C/banc-v1.json"
  cmp "$C/banc-v1.json" attesteur/testdata/banc-v1.json && echo "OK   testdata/banc-v1.json = modeles/banc-v1.yaml"
  yq -o json modeles/sample-app-v1.yaml | jq -S . > "$C/sample-app-v1.json"   # jalon 1a, passe B
  cmp "$C/sample-app-v1.json" attesteur/testdata/sample-app-v1.json && echo "OK   testdata/sample-app-v1.json = modeles/sample-app-v1.yaml"
  for p in a b; do for f in workflow modele pods; do cmp "resultats/captures-$p/$f.json" "attesteur/testdata/captures-$p/$f.json"; done; done && echo "OK   testdata/captures-* = resultats/captures-*"
}
case ${1:-} in
  go)
    date -u +%Y-%m-%dT%H:%M:%SZ
    modele
    cd attesteur
    "$GO" version
    f=$("$GOROOT/bin/gofmt" -l .); [ -z "$f" ] && echo "OK   gofmt" || { echo "KO   gofmt : $f"; exit 1; }
    "$GO" vet ./... && echo "OK   vet"
    t=$("$GO" list -deps -f '{{if not .Standard}}{{.ImportPath}}{{end}}' ./... | grep -v '^supply-chain.example/' || true)
    [ -z "$t" ] && echo "OK   bibliothèque standard seule" || { echo "KO   dépendances tierces : $t"; exit 1; }
    "$GO" test -count=1 -cover ./...
    "$GO" test -count=1 -v ./... | grep -c '^ *--- PASS' | sed 's/^/OK   tests et sous-tests réussis : /'
    date -u +%Y-%m-%dT%H:%M:%SZ ;;
  mutations) exec python3 -I mutations.py "$GO" ;;
  cosign) exec bash essais-cosign.sh "$GO" ;;
  admission) exec bash essais-admission.sh ;;
  *) sed -n '2,8p' "$0"; exit 2 ;;
esac
