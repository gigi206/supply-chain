#!/usr/bin/env bash
# Jalon B16 (27/11/2026) : b16-openbao.sh puis b16-signer.sh rejoués sur un OpenBao 2.7.2 JETABLE avant le cluster
# (prédictions dans resultats/b16-predictions.md). Le banc reproduit l'état du cluster après B12 : transit/ (chains, lien,
# scanner, tsa, vex), nix-transit/ avec audit_non_hmac_request_keys=input, clé cache ed25519, politique nix-signature, audit fichier.
# Étapes : releve, pose, pose une seconde fois (journal effacé, refus attendu), puis signer sur une COPIE de cache-openbao.
# Usage : poc/benchmarks/nix/b16-banc.sh > poc/benchmarks/nix/resultats/b16-banc.log 2>&1
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
BAO=$HOME/.cache/supply-chain-poc/07a/bao-2.7.2/bao
BAO_SHA256=9c5f36287c673f386e1533e9c044169a248e4ee50dd54810fa766e95bd41b788
export BANC=$HOME/.cache/supply-chain-poc/nix-b16-banc
export BANC_ADDR=https://127.0.0.1:18203
echo "début : $(date -u +%FT%TZ) ; b16-banc.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)…"
[ "$(sha256sum < "$BAO" | cut -c1-64)" = "$BAO_SHA256" ] || { echo "KO   sha256 de bao"; exit 1; }
[ -d "$BANC/travail/racine" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-b16-banc/travail"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b16-banc"
mkdir -p "$BANC/tls" "$BANC/bin" "$BANC/home"; (umask 077 && mkdir -p "$BANC/secrets/bao-home")
ln -s "$BAO" "$BANC/bin/bao"
printf 'audit "file" "banc" {\n  options {\n    file_path = "%s"\n  }\n}\n' "$BANC/audit.log" > "$BANC/audit.hcl"
HOME=$BANC/secrets/bao-home "$BAO" server -dev -dev-tls -dev-tls-cert-dir="$BANC/tls" -dev-listen-address=127.0.0.1:18203 \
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
echo "supply-chain-nix-1:$(rb read -format=json nix-transit/keys/cache | jq -r '.data.keys["1"].public_key')" > "$BANC/cle-publique-cache.txt"
echo "banc prêt : audit $(rb audit list -format=json | jq -r 'keys | join(",")') ; transit/keys $(rb list -format=json transit/keys | jq -c .) ; nix-transit/keys $(rb list -format=json nix-transit/keys | jq -c .)"
# Copie de cache-openbao : narinfo copiés, NAR et reste par liens physiques (jamais réécrits par b16-signer.sh, qui n'ajoute que des fichiers).
C=$HOME/.cache/supply-chain-poc/nix-cache/cache-openbao; mkdir -p "$BANC/cache-openbao"
cp -al "$C/nar" "$BANC/cache-openbao/nar"; cp "$C/nix-cache-info" "$BANC/cache-openbao/"; cp "$C"/*.narinfo "$BANC/cache-openbao/"
echo "copie du cache : $(ls "$BANC/cache-openbao"/*.narinfo | wc -l) narinfo"
for e in releve pose; do echo "=== $e"; ./b16-openbao.sh "$e"; echo "code $?"; done
echo "=== pose, seconde fois (journal du banc effacé)"
rm -f -- "$BANC/resultats/b16-openbao-pose.log"; ./b16-openbao.sh pose; echo "code $?"
echo "=== signer (BANC)"
./b16-signer.sh; echo "code $?"
echo "=== cache réel inchangé"
echo "     cache-openbao : $(ls "$C"/*.narinfo | wc -l) narinfo ; attestations/ $( [ -e "$C/attestations" ] && echo PRÉSENT || echo absent)"
echo "fin : $(date -u +%FT%TZ)"
