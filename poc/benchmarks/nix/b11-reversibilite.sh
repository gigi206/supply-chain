#!/usr/bin/env bash
# Banc B11 (26/11/2026) : réversibilité de la pose (prédictions R1 à R5 dans resultats/b11-predictions.md, commitées avant).
# OpenBao 2.7.2 jetable NEUF (mode dev, 127.0.0.1:18201), séparé de b11-banc.sh. Pose de P1 refaite, transit/vex en témoin.
# Jeton racine du mode dev dans ~/.cache/supply-chain-poc/nix-b11-rev/secrets (0600, lu par tools/secrets-depot.sh).
# Usage : poc/benchmarks/nix/b11-reversibilite.sh > poc/benchmarks/nix/resultats/b11-reversibilite.log 2>&1
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
BAO=$HOME/.cache/supply-chain-poc/07a/bao-2.7.2/bao
BAO_SHA256=9c5f36287c673f386e1533e9c044169a248e4ee50dd54810fa766e95bd41b788
W=$HOME/.cache/supply-chain-poc/nix-b11-rev
A=https://127.0.0.1:18201
echo "début : $(date -u +%FT%TZ)"
[ "$(sha256sum < "$BAO" | cut -c1-64)" = "$BAO_SHA256" ] || { echo "KO   sha256 de bao"; exit 1; }
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b11-rev"
mkdir -p "$W/tls"; (umask 077 && mkdir -p "$W/secrets/bao-home")
HOME=$W/secrets/bao-home "$BAO" server -dev -dev-tls -dev-tls-cert-dir="$W/tls" -dev-listen-address=127.0.0.1:18201 > "$W/secrets/bao.out" 2>&1 & bp=$!
trap 'kill $bp 2>/dev/null; wait $bp 2>/dev/null' EXIT
for _ in $(seq 80); do [ -s "$W/tls/vault-ca.pem" ] && [ -s "$W/secrets/bao-home/.vault-token" ] && break; sleep 0.25; done
rb() { HOME=$W/secrets/bao-home BAO_ADDR=$A BAO_CACERT=$W/tls/vault-ca.pem "$BAO" "$@"; }
for _ in $(seq 40); do rb status > /dev/null 2>&1 && break; sleep 0.25; done
echo "OpenBao du banc : $(rb status -format=json | jq -r '"version \(.version), scellé \(.sealed)"')"
printf 'X-Vault-Token: %s\n' "$(cat "$W/secrets/bao-home/.vault-token")" > "$W/secrets/racine.entete"; chmod 600 "$W/secrets/racine.entete"
api() { local m=$1 p=$2; shift 2; local corps=(); [ -n "${1:-}" ] && corps=(--data-binary "$1")
  curl -s -S -X "$m" --cacert "$W/tls/vault-ca.pem" -H @"$W/secrets/racine.entete" -H 'Content-Type: application/json' "${corps[@]}" -w '\n%{http_code}\n' "$A/v1/$p"; }
code() { tail -1; }
msg() { sed '$d' | jq -r '(.errors // []) | join(" ; ")' 2>/dev/null | cut -c1-160; }
pubcache() { rb read -format=json nix-transit/keys/cache 2>/dev/null | jq -r '.data.keys["1"].public_key' || echo absente; }
E=$(printf %s 'banc B11 R' | base64)
temoin() { # R5 : clé publique et version de transit/vex, et signature par la racine
  local j; j=$(rb read -format=json transit/keys/vex)
  echo "     R5 témoin vex : version $(jq -r .data.latest_version <<< "$j"), clé publique sha256 $(jq -r '.data.keys["1"].public_key' <<< "$j" | sha256sum | cut -c1-16) ; signature : HTTP $(api POST transit/sign/vex "{\"input\":\"$E\"}" | code)"; }

echo "## Pose (P1 de b11-banc.sh, sans jeton du signataire) et témoins"
rb secrets enable transit > /dev/null; rb write -f transit/keys/vex type=ecdsa-p256 > /dev/null
rb secrets enable -path=nix-transit transit > /dev/null; rb secrets tune -audit-non-hmac-request-keys=input nix-transit/ > /dev/null
rb write -f nix-transit/keys/cache type=ed25519 exportable=false allow_plaintext_backup=false > /dev/null
P0=$(pubcache); echo "     clé cache : $(rb read -format=json nix-transit/keys/cache | jq -r '.data | "type=\(.type) deletion_allowed=\(.deletion_allowed)"') ; clé publique $P0"
temoin

echo "## R1 : suppression avec deletion_allowed=false"
r=$(api DELETE nix-transit/keys/cache); echo "     DELETE nix-transit/keys/cache : HTTP $(code <<< "$r") $(msg <<< "$r")"
echo "     clé après R1 : $( [ "$(pubcache)" = "$P0" ] && echo intacte || echo CHANGÉE)"

echo "## R2 : deletion_allowed=true, puis suppression"
r=$(api POST nix-transit/keys/cache/config '{"deletion_allowed":true}'); echo "     config deletion_allowed=true : HTTP $(code <<< "$r")"
r=$(api DELETE nix-transit/keys/cache); echo "     DELETE nix-transit/keys/cache : HTTP $(code <<< "$r") $(msg <<< "$r")"
echo "     lecture après R2 : HTTP $(api GET nix-transit/keys/cache | code)"
temoin

echo "## R3 : clé recréée, puis moteur nix-transit/ désactivé"
rb write -f nix-transit/keys/cache type=ed25519 exportable=false allow_plaintext_backup=false > /dev/null; P1=$(pubcache)
echo "     clé recréée : $P1"
rb secrets disable nix-transit/ 2>&1 | sed 's/^/     | /'
echo "     montages après R3 : $(rb secrets list -format=json | jq -r 'keys | join(",")')"
r=$(api POST nix-transit/sign/cache "{\"input\":\"$E\"}"); echo "     signature par nix-transit/cache : HTTP $(code <<< "$r") $(msg <<< "$r")"
temoin

echo "## R4 : moteur et clé recréés"
rb secrets enable -path=nix-transit transit > /dev/null; rb write -f nix-transit/keys/cache type=ed25519 exportable=false allow_plaintext_backup=false > /dev/null
P2=$(pubcache); echo "     clé recréée : $P2"
for x in "P0:$P0" "P1:$P1"; do [ "${x#*:}" = "$P2" ] && echo "     identique à ${x%%:*} (anomalie)" || echo "     différente de ${x%%:*}"; done
temoin
echo "fin : $(date -u +%FT%TZ)"
