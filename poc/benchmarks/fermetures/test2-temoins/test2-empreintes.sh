#!/usr/bin/env bash
# Lecture seule dans /home/gigi/test2 : origine des empreintes SHA-256 du SBOM Go (h1 de go.sum ?),
# et informations de construction des deux binaires (pipeline et Nix).
set -uo pipefail
T=/home/gigi/test2
echo "## date : $(date -u +%FT%TZ)"
M='github.com/klauspost/compress v1.20.4 h1:'
L=$(grep -F "$M" "$T/traefik/go.sum")
echo "go.sum : $L"
H=${L##*h1:}
printf 'h1 en hexa : '
printf '%s' "$H" | base64 -d | od -An -tx1 | tr -d ' \n'
echo
echo "## binaire du pipeline (traefik-clean) : ligne klauspost, vcs, ldflags"
go version -m "$T/sbom-pipeline/out/traefik-clean" | grep -E 'klauspost/compress|vcs|ldflags|^.*go1' | head
echo "## binaire Nix (result) : ligne klauspost, vcs, ldflags"
ls -la "$T/nix-build/result/bin/" 2> /dev/null
go version -m "$T/nix-build/result/bin/traefik" | grep -E 'klauspost/compress|vcs|ldflags|^.*go1|-mod' | head
sha256sum "$T/nix-build/result/bin/traefik" "$T/sbom-pipeline/out/traefik-clean"
