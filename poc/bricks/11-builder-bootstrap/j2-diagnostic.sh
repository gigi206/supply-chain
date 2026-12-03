#!/usr/bin/env bash
# Brique 11, J2, diagnostic local après le passage 2 : la version du module principal (v0.29.9+dirty dans l'officiel, construit en
# go1.27.1) est-elle inscrite par un Go 1.27 en mode vendor, là où go1.26.10 inscrit une pseudo-version (bancs 1 à 3) ?
# Construit le même arbre (étiquette locale v0.29.9, fichier non suivi) avec go1.27.3, toolchain déjà locale (mise), hors réseau.
# Ce binaire n'est PAS la comparaison de J2 (Go différent de l'officiel) ; il n'est pas gardé. Journal : resultats/j2-diagnostic.log
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
T=$HOME/.cache/supply-chain-poc/11/j2
G=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64
{
  echo "# j2-diagnostic.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "étiquettes du clone : $(git -C "$T/src" tag | tr '\n' ' ') ; non suivis : $(git -C "$T/src" status --porcelain | tr '\n' ' ')"
  unshare --map-root-user --net env -i HOME="$T" PATH="$G/bin:/usr/bin:/bin" GOROOT="$G" GOTOOLCHAIN=local GOFLAGS=-mod=vendor \
    GOPROXY=off GOSUMDB=off GOENV=off GOTELEMETRY=off GOCACHE="$T/gocache-diag" GOPATH="$T/gopath" GOTMPDIR="$T" \
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 GOAMD64=v1 \
    bash -c 'cd "$1" && go version && go build -trimpath -buildvcs=true -o "$2" ./cmd/controller' _ "$T/src" "$T/diag-go1273" \
    && echo "OK   construit hors réseau" || echo "KO   construction"
  "$G/bin/go" version -m "$T/diag-go1273" | grep -P '^\S|\tmod\t|\tbuild\t(DefaultGODEBUG|vcs\.modified)'
  find "$HOME/.cache/supply-chain-poc/11/j2/diag-go1273" -delete
} 2>&1 | sed "s#$HOME#~#g" | tee "$here/resultats/j2-diagnostic.log"
