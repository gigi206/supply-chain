#!/usr/bin/env bash
# Jalon B20 (27/11/2026) : b20-resigner.sh rejoué sur un OpenBao 2.7.2 JETABLE avant le cluster (prédictions dans
# resultats/b20-predictions.md). Le banc reproduit l'état du cluster après B16 : transit/ (chains, lien, scanner, tsa, vex),
# nix-transit/ avec audit_non_hmac_request_keys=input, clés cache et attestation ed25519, politiques nix-signature et
# nix-attestation, audit fichier. Publication sur une COPIE de cache-openbao (narinfo copiés, NAR par liens physiques).
# Usage : poc/benchmarks/nix/b20-resigner-banc.sh > poc/benchmarks/nix/resultats/b20-resigner-banc.log 2>&1
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
BAO=$HOME/.cache/supply-chain-poc/07a/bao-2.7.2/bao
BAO_SHA256=9c5f36287c673f386e1533e9c044169a248e4ee50dd54810fa766e95bd41b788
export BANC=$HOME/.cache/supply-chain-poc/nix-b20-resigner-banc
export BANC_ADDR=https://127.0.0.1:18206
echo "début : $(date -u +%FT%TZ) ; b20-resigner-banc.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)…"
[ "$(sha256sum < "$BAO" | cut -c1-64)" = "$BAO_SHA256" ] || { echo "KO   sha256 de bao"; exit 1; }
[ -d "$BANC/travail" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-b20-resigner-banc/travail"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b20-resigner-banc"
mkdir -p "$BANC/tls" "$BANC/bin" "$BANC/home"; (umask 077 && mkdir -p "$BANC/secrets/bao-home")
ln -s "$BAO" "$BANC/bin/bao"
printf 'audit "file" "banc" {\n  options {\n    file_path = "%s"\n  }\n}\n' "$BANC/audit.log" > "$BANC/audit.hcl"
HOME=$BANC/secrets/bao-home "$BAO" server -dev -dev-tls -dev-tls-cert-dir="$BANC/tls" -dev-listen-address=127.0.0.1:18206 \
  -config="$BANC/audit.hcl" > "$BANC/secrets/bao.out" 2>&1 & bp=$!
trap 'kill $bp 2>/dev/null; wait $bp 2>/dev/null' EXIT
for _ in $(seq 80); do [ -s "$BANC/tls/vault-ca.pem" ] && [ -s "$BANC/secrets/bao-home/.vault-token" ] && break; sleep 0.25; done
cp "$BANC/secrets/bao-home/.vault-token" "$BANC/secrets/racine.token"; chmod 600 "$BANC/secrets/racine.token"
rb() { HOME=$BANC/secrets/bao-home BAO_ADDR=$BANC_ADDR BAO_CACERT=$BANC/tls/vault-ca.pem "$BAO" "$@"; }
for _ in $(seq 40); do rb status > /dev/null 2>&1 && break; sleep 0.25; done
rb secrets enable transit > /dev/null
for k in chains lien scanner tsa vex; do rb write -f "transit/keys/$k" type=ecdsa-p256 exportable=false allow_plaintext_backup=false > /dev/null; done
rb secrets enable -path=nix-transit transit > /dev/null
rb secrets tune -audit-non-hmac-request-keys=input nix-transit/ > /dev/null
rb write -f nix-transit/keys/cache type=ed25519 exportable=false allow_plaintext_backup=false > /dev/null
rb policy write nix-signature b11/nix-signature.hcl > /dev/null
rb write -f nix-transit/keys/attestation type=ed25519 exportable=false allow_plaintext_backup=false > /dev/null
rb policy write nix-attestation b16/nix-attestation.hcl > /dev/null
echo "supply-chain-attestation-1:$(rb read -format=json nix-transit/keys/attestation | jq -r '.data.keys["1"].public_key')" > "$BANC/cle-publique-attestation.txt"
echo "banc-nix-1:$(rb read -format=json nix-transit/keys/cache | jq -r '.data.keys["1"].public_key')" > "$BANC/cle-publique-cache.txt"
echo "banc prêt : audit $(rb audit list -format=json | jq -r 'keys | join(",")') ; transit/keys $(rb list -format=json transit/keys | jq -c .) ; nix-transit/keys $(rb list -format=json nix-transit/keys | jq -c .)"
# Copie de cache-openbao : narinfo copiés, NAR et reste par liens physiques (jamais réécrits par b16-signer.sh, qui n'ajoute que des fichiers).
C=$HOME/.cache/supply-chain-poc/nix-cache/cache-openbao; mkdir -p "$BANC/cache-openbao"
cp -al "$C/nar" "$BANC/cache-openbao/nar"; cp "$C/nix-cache-info" "$BANC/cache-openbao/"; cp "$C"/*.narinfo "$BANC/cache-openbao/"
echo "copie du cache : $(ls "$BANC/cache-openbao"/*.narinfo | wc -l) narinfo"
cp -a "$C/attestations" "$BANC/cache-openbao/"
echo "=== re-signer (BANC)"
./b20-resigner.sh; echo "code $?"
echo "=== cache réel inchangé"
echo "     cache-openbao : $(ls "$C"/*.narinfo | wc -l) narinfo ; attestations/ : $(ls "$C/attestations" | wc -l) fichier(s)"
echo "fin : $(date -u +%FT%TZ)"
