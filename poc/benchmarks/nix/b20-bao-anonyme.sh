#!/usr/bin/env bash
# Jalon B20 (27/11/2026) : sur un OpenBao 2.7.2 JETABLE (mode dev, audit fichier, nix-transit/ réglé comme sur le cluster), une
# requête de signature SANS jeton, avec un input de 300 000 octets, est-elle auditée, et l'input y est-il en clair ? Si oui, elle
# sert de témoin sur le vrai trajet (audit d'OpenBao → stdout → Alloy → relais → Loki) sans jeton ni écriture d'état.
# Usage : poc/benchmarks/nix/b20-bao-anonyme.sh > poc/benchmarks/nix/resultats/b20-bao-anonyme.log 2>&1
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
BAO=$HOME/.cache/supply-chain-poc/07a/bao-2.7.2/bao
W=$HOME/.cache/supply-chain-poc/nix-b20-bao-anonyme
echo "début : $(date -u +%FT%TZ) ; b20-bao-anonyme.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)…"
[ "$(sha256sum < "$BAO" | cut -c1-64)" = 9c5f36287c673f386e1533e9c044169a248e4ee50dd54810fa766e95bd41b788 ] || { echo "KO sha256 de bao"; exit 1; }
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b20-bao-anonyme"; mkdir -p "$W/tls"; (umask 077 && mkdir -p "$W/secrets/home")
printf 'audit "file" "banc" {\n  options {\n    file_path = "%s"\n  }\n}\n' "$W/audit.log" > "$W/audit.hcl"
HOME=$W/secrets/home "$BAO" server -dev -dev-tls -dev-tls-cert-dir="$W/tls" -dev-listen-address=127.0.0.1:18205 -config="$W/audit.hcl" > "$W/secrets/bao.out" 2>&1 & bp=$!
trap 'kill $bp 2>/dev/null; wait $bp 2>/dev/null' EXIT
for _ in $(seq 80); do [ -s "$W/tls/vault-ca.pem" ] && [ -s "$W/secrets/home/.vault-token" ] && break; sleep 0.25; done
rb() { HOME=$W/secrets/home BAO_ADDR=https://127.0.0.1:18205 BAO_CACERT=$W/tls/vault-ca.pem "$BAO" "$@"; }
for _ in $(seq 40); do rb status > /dev/null 2>&1 && break; sleep 0.25; done
rb secrets enable -path=nix-transit transit > /dev/null; rb secrets tune -audit-non-hmac-request-keys=input nix-transit/ > /dev/null
rb write -f nix-transit/keys/attestation type=ed25519 > /dev/null
python3 -I -c 'import base64; print("{\"input\":\"" + base64.b64encode(b"T" * 225000).decode() + "\"}")' > "$W/corps.json"
echo "corps : $(wc -c < "$W/corps.json") octets"
echo "POST sans jeton : HTTP $(curl -s -o /dev/null -w '%{http_code}' --cacert "$W/tls/vault-ca.pem" -H 'Content-Type: application/json' --data-binary @"$W/corps.json" https://127.0.0.1:18205/v1/nix-transit/sign/attestation)"
sleep 1
jq -c 'select(.request.path=="nix-transit/sign/attestation") | {type, erreur: (.error // ""), auth: (.auth.display_name // "anonyme"), input: (.request.data.input // "" | if startswith("hmac-sha256:") then "HMAC" elif length > 1000 then "EN CLAIR (\(length) caractères)" else . end)}' "$W/audit.log"
echo "longueur des lignes d'audit concernées : $(grep 'nix-transit/sign/attestation' "$W/audit.log" | awk '{print length($0)}' | paste -sd' ' -)"
kill $bp; wait $bp 2>/dev/null; trap - EXIT
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b20-bao-anonyme"
echo "fin : $(date -u +%FT%TZ) ; banc effacé"
