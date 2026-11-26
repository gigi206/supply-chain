#!/usr/bin/env bash
# Jalon B12 (26/11/2026) : b12-openbao.sh rejoué sur un OpenBao 2.7.2 JETABLE avant la pose sur le cluster
# (prédictions dans resultats/b12-predictions.md). transit/ y reçoit chains, scanner, tsa et vex, comme sur le cluster.
# Étapes jouées : releve, pose, puis pose une seconde fois (journal effacé) : refus attendu sans écriture.
# Usage : poc/benchmarks/nix/b12-banc.sh > poc/benchmarks/nix/resultats/b12-banc.log 2>&1
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
BAO=$HOME/.cache/supply-chain-poc/07a/bao-2.7.2/bao
BAO_SHA256=9c5f36287c673f386e1533e9c044169a248e4ee50dd54810fa766e95bd41b788
export BANC=$HOME/.cache/supply-chain-poc/nix-b12-banc
export BANC_ADDR=https://127.0.0.1:18202
echo "début : $(date -u +%FT%TZ)"
[ "$(sha256sum < "$BAO" | cut -c1-64)" = "$BAO_SHA256" ] || { echo "KO   sha256 de bao"; exit 1; }
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b12-banc"
mkdir -p "$BANC/tls" "$BANC/bin" "$BANC/home"; (umask 077 && mkdir -p "$BANC/secrets/bao-home")
ln -s "$BAO" "$BANC/bin/bao"
HOME=$BANC/secrets/bao-home "$BAO" server -dev -dev-tls -dev-tls-cert-dir="$BANC/tls" -dev-listen-address=127.0.0.1:18202 > "$BANC/secrets/bao.out" 2>&1 & bp=$!
trap 'kill $bp 2>/dev/null; wait $bp 2>/dev/null' EXIT
for _ in $(seq 80); do [ -s "$BANC/tls/vault-ca.pem" ] && [ -s "$BANC/secrets/bao-home/.vault-token" ] && break; sleep 0.25; done
cp "$BANC/secrets/bao-home/.vault-token" "$BANC/secrets/racine.token"; chmod 600 "$BANC/secrets/racine.token"
rb() { HOME=$BANC/secrets/bao-home BAO_ADDR=$BANC_ADDR BAO_CACERT=$BANC/tls/vault-ca.pem "$BAO" "$@"; }
for _ in $(seq 40); do rb status > /dev/null 2>&1 && break; sleep 0.25; done
rb secrets enable transit > /dev/null
for k in chains scanner tsa vex; do rb write -f "transit/keys/$k" type=ecdsa-p256 exportable=false allow_plaintext_backup=false > /dev/null; done
printf 'path "transit/sign/vex" {\n  capabilities = ["update"]\n}\n' | rb policy write vex-signature - > /dev/null
echo "banc prêt : transit/keys = $(rb list -format=json transit/keys | jq -c .)"
for e in releve pose; do echo "=== $e"; ./b12-openbao.sh "$e"; echo "code $?"; done
echo "=== pose, seconde fois (journal du banc effacé)"
rm -f -- "$BANC/resultats/b12-openbao-pose.log"; ./b12-openbao.sh pose; echo "code $?"
echo "=== témoin : relance de releve sans effacer son journal"
./b12-openbao.sh releve; echo "code $?"
echo "fin : $(date -u +%FT%TZ)"
