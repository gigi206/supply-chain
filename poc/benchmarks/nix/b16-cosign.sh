#!/usr/bin/env bash
# Jalon B16 (27/11/2026) : vérification INDÉPENDANTE de la provenance (resultats/b16-provenance.dsse.json) par cosign 3.1.4
# (mise.toml, déjà installé), qui ne partage aucun code avec b16-attester.py. Clé publique supply-chain-attestation-1
# convertie en PEM (SubjectPublicKeyInfo Ed25519). Pas de journal de transparence : --insecure-ignore-tlog=true.
# cosign 3 refuse une enveloppe reconstruite en bundle sigstore v0.3 (« Found: 0, Expected 1 », non expliqué) ; l'option
# --signature (dépréciée, enveloppe DSSE nue) est utilisée.
# Usage (racine du dépôt) : poc/benchmarks/nix/b16-cosign.sh > poc/benchmarks/nix/resultats/b16-cosign.log 2>&1
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
W=$HOME/.cache/supply-chain-poc/nix-b16/cosign; rm -rf -- "$W"; mkdir -p "$W"
R15=$HOME/.cache/supply-chain-poc/nix-b15/racine
IMG=$R15/nix/store/pm32a70mmsr9h1kim28glrq9yh5275jl-sample-app.tar.gz
BIN=$R15/nix/store/aiwn8favhsp14xs1brxhy732jy0cm6gc-sample-app-1.0.0/bin/sample-app
E=resultats/b16-provenance.dsse.json
pem() { { printf '302a300506032b6570032100' | xxd -r -p; cut -d: -f2 "$1" | base64 -d; } | openssl pkey -pubin -inform DER -out "$2"; }
v() { cosign verify-blob-attestation --key "$1" --signature "$2" --type slsaprovenance1 --insecure-ignore-tlog=true "$3" 2>&1 | grep -v -E 'deprecated|WARNING' | tail -1; }
echo "début : $(date -u +%FT%TZ) ; b16-cosign.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)… ; $(cosign version 2>&1 | grep GitVersion | tr -s ' ')"
pem cache/cle-publique-attestation.txt "$W/attestation.pem"; pem cache/cle-publique-openbao.txt "$W/cache.pem"
echo "enveloppe sha256 $(sha256sum < "$E" | cut -c1-16)…"
echo "V1 archive de l'image, clé attestation : $(v "$W/attestation.pem" "$E" "$IMG")"
echo "V2 binaire, clé attestation : $(v "$W/attestation.pem" "$E" "$BIN")"
echo hors-sujet > "$W/autre.txt"
echo "T1 fichier hors sujet : $(v "$W/attestation.pem" "$E" "$W/autre.txt")"
jq '.payload |= (@base64d | sub("2026-11-27T08:33:19Z"; "2026-11-27T08:33:18Z") | @base64)' "$E" > "$W/altere.json"
echo "T2 enveloppe altérée (startedOn moins 1 s) : $(v "$W/attestation.pem" "$W/altere.json" "$IMG")"
echo "T3 clé du cache (supply-chain-nix-1) : $(v "$W/cache.pem" "$E" "$IMG")"
echo "fin : $(date -u +%FT%TZ)"
