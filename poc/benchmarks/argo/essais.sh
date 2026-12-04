#!/usr/bin/env bash
# Banc Argo, essais à sec : aucun cluster, aucune image tirée, aucune sortie réseau demandée.
#   essais.sh go         format, vet, tests unitaires de l'attesteur (Go 1.26.11, bibliothèque standard seule)
#   essais.sh mutations  chaque garde de evaluer.go retirée une à une doit faire échouer au moins un test
#   essais.sh cosign     énoncés, bundles et Zot local (127.0.0.1) : vérifications par cosign, cas intègre et contre-épreuves
#   essais.sh admission  règles d'admission évaluées par le CLI de Kyverno
#   essais.sh rattrapage            format, vet, tests du rattrapage (jalon 1b), contre un Forgejo et une API factices
#   essais.sh mutations-rattrapage  chaque garde du rattrapage retirée une à une doit faire échouer au moins un test
#   essais.sh admission-natives     règles natives du banc et variante de service (jalon 1c), par le CLI de Kyverno
#   essais.sh kyverno-service       manifestes et pods de service face aux politiques Kyverno du service (jalon 1c, passe B1)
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
  cmp rattrapage/testdata/workflow.json attesteur/testdata/rattrapage-workflow.json && echo "OK   attesteur/testdata/rattrapage-workflow.json = rattrapage/testdata/workflow.json"   # jalon 1b
}
installation() { # namespace-install.yaml d'Argo v4.1.6 (CRD), téléchargé s'il manque ; empreinte contrôlée par les scripts appelés
  local i=$C/argo-v4.1.6/namespace-install.yaml
  if [ ! -e "$i" ]; then
    mkdir -p "$(dirname "$i")"
    curl -fsSL --proto '=https' -o "$i" https://github.com/argoproj/argo-workflows/releases/download/v4.1.6/namespace-install.yaml
    echo "téléchargé : namespace-install.yaml d'Argo v4.1.6, $(stat -c %s "$i") octets, sha256 $(sha256sum < "$i" | cut -c1-16)" >&2
  fi
  echo "$i"
}
verifier() { # $1 = dossier du module : format, vet, bibliothèque standard seule, tests
  (cd "$1"
  "$GO" version
  f=$("$GOROOT/bin/gofmt" -l .); [ -z "$f" ] && echo "OK   gofmt" || { echo "KO   gofmt : $f"; exit 1; }
  "$GO" vet ./... && echo "OK   vet"
  t=$("$GO" list -deps -f '{{if not .Standard}}{{.ImportPath}}{{end}}' ./... | grep -v '^supply-chain.example/' || true)
  [ -z "$t" ] && echo "OK   bibliothèque standard seule" || { echo "KO   dépendances tierces : $t"; exit 1; }
  "$GO" test -count=1 -cover ./...
  "$GO" test -count=1 -v ./... | grep -c '^ *--- PASS' | sed 's/^/OK   tests et sous-tests réussis : /')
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
  rattrapage)
    date -u +%Y-%m-%dT%H:%M:%SZ
    modele
    verifier rattrapage
    "$GO" -C rattrapage test -count=1 -v -run TestSimulation ./... | grep -E 'TTL' | sed 's/^ */  /'
    date -u +%Y-%m-%dT%H:%M:%SZ ;;
  mutations-rattrapage) exec python3 -I mutations.py "$GO" rattrapage ;;
  admission-natives) # jalon 1c, passe A : témoin du mode kind de cas.py, puis règles du banc et variante de service (CLI)
    date -u +%Y-%m-%dT%H:%M:%SZ
    I=$(installation)
    X=quay.io/argoproj/argoexec@sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00
    t=$(mktemp -d "$C/cas-temoin.XXXXXX")
    git show c17490f4:poc/benchmarks/argo/admission/cas.py > "$t/cas-avant.py"
    python3 -I "$t/cas-avant.py" "$t/avant" "$X" > /dev/null
    python3 -I admission/cas.py "$t/apres" "$X" > /dev/null
    if diff -r "$t/avant" "$t/apres" > /dev/null; then echo "OK   cas.py, mode kind : sortie identique à celle de c17490f4 ($(wc -l < "$t/apres/cas.tsv") cas)"
    else echo "KO   cas.py, mode kind : sortie différente de celle de c17490f4"; fi
    rm -rf -- "${t:?}"
    c=0
    echo "######## règles du banc (kind)"
    bash essais-admission-vap.sh "$I" banc || c=1
    echo "######## variante de service"
    bash essais-admission-vap.sh "$I" service || c=1
    exit $c ;;
  kyverno-service) exec bash essais-kyverno-service.sh "$(installation)" ;;   # jalon 1c, passe B1
  cosign) exec bash essais-cosign.sh "$GO" ;;
  admission) exec bash essais-admission.sh ;;
  *) sed -n '2,12p' "$0"; exit 2 ;;
esac
