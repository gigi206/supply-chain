#!/usr/bin/env bash
# Témoin 1 : cyclonedx-gomod app sur la source et le vendor fournis par Nix (flake de test2), hors réseau,
# cache de modules VIDE (rien de Hermeto). Dossier de travail sur disque ; test2 n'est pas modifié.
set -uo pipefail
echo "## début : $(date -u +%FT%TZ)"
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
VEN=/nix/store/jappyvkwgy1zm4p2g65bdjf3xfpyhd1x-traefik-3.0.0-nix-go-modules
CDX=/nix/store/q5kc9j252n3h01rcdz66s8z9sk6fkqpk-cyclonedx-gomod-1.12.0/bin/cyclonedx-gomod
GOB=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/bin
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
W=$B/vendor-src
O=$B/sorties
rm -rf "$W" "$B/gomodcache-vide" "$B/gocache"
mkdir -p "$O" "$B/gomodcache-vide" "$B/gocache"
cp -r --no-preserve=mode "$SRC" "$W"
ln -s "$VEN" "$W/vendor"
echo "source copiée : $(du -sh "$W" | cut -f1) ; vendor -> $(readlink "$W/vendor")"
echo "outil : sha256 $(sha256sum "$CDX" | cut -d' ' -f1)"
echo "outil de test2 (metadata.tools de app.cdx.json) : sha256 $(jq -r '.metadata.tools[0].hashes[] | select(.alg == "SHA-256") | .content' /home/gigi/test2/sbom-pipeline/out/app.cdx.json)"
export PATH="$GOB:/usr/bin:/bin"
unset GOROOT GOFLAGS
export GOFLAGS=-mod=vendor GOPROXY=off GOSUMDB=off GOTOOLCHAIN=local GOWORK=off GOTELEMETRY=off
export GOMODCACHE="$B/gomodcache-vide" GOPATH="$B/gopath" GOCACHE="$B/gocache"
export CGO_ENABLED=0 GOOS=linux GOARCH=amd64
"$CDX" app -json -output "$O/app-vendor-nix.cdx.json" -output-version 1.6 -main cmd/traefik \
  -packages -std -licenses -assert-licenses "$W" > "$O/app-vendor-nix.log" 2>&1
echo "code app : $?"
tail -15 "$O/app-vendor-nix.log"
echo "cache de modules après passage : $(find "$B/gomodcache-vide" -type f | wc -l) fichiers"
echo "## fin : $(date -u +%FT%TZ)"
