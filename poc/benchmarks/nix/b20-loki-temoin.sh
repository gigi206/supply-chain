#!/usr/bin/env bash
# Jalon B20 (27/11/2026), écart Loki (« Relever la limite Loki ») : témoin sur le VRAI trajet après le relèvement. Une requête de
# signature SANS jeton vers nix-transit/sign/attestation de l'OpenBao du cluster, input de 300 000 caractères portant un marqueur :
# refusée (403), auditée en clair (banc : resultats/b20-bao-anonyme.log), donc deux lignes d'environ 300 Ko dans l'audit
# (fichier et sortie standard) → Alloy → relais → Loki. Aucun jeton, aucune écriture d'état dans OpenBao ; deux lignes d'audit.
# Puis : lignes du marqueur lues par l'auditeur à travers Grafana (| json compris), compteurs de rejet de Loki et d'Alloy avant/après.
# Usage (racine du dépôt) : poc/benchmarks/nix/b20-loki-temoin.sh > poc/benchmarks/nix/resultats/b20-loki-temoin.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
# sur <vm> <commande> : comme commun.sh de la 08 (non chargé : il exige « here » et crée des dossiers au chargement)
declare -A IP=([sc-confiance]=192.168.161.11 [sc-build]=192.168.161.12 [sc-stockage]=192.168.161.13)
SSH_OPTS=(-i "$HOME/.cache/supply-chain-poc/08/ssh/id_ed25519" -o UserKnownHostsFile="$HOME/.cache/supply-chain-poc/08/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
sur() { local vm=$1; shift; ssh "${SSH_OPTS[@]}" "poc@${IP[$vm]}" "$@"; }
O8=$HOME/.cache/supply-chain-poc/08; CA=$O8/pki/ca-poc.crt; GRAF=https://192.168.161.13:3001
NOM_TLS=openbao.openbao.svc.cluster.local
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
W=$HOME/.cache/supply-chain-poc/nix-b20-loki-temoin; rm -rf -- "$W"; mkdir -p "$W"
M=B20TEMOIN$(date -u +%Y%m%dT%H%M%SZ)
gq() { # gq <source loki|prometheus> <expr> : requête instantanée par l'auditeur à travers Grafana, une ligne par série
  local t body; t=$(date -u +%s)000
  body=$(jq -nc --arg q "$2" --arg t "$t" --arg u "$1" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:$u},expr:$q,instant:true,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" | curl -sS -K - --cacert "$CA" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" \
    | jq -r '[.results.A.frames[]? | select((.data.values | length) > 1) | "\(.schema.fields[1].labels | to_entries | map("\(.key)=\(.value)") | join(",")) \(.data.values[1][0])"] | if length == 0 then "aucune série" else join(" ; ") end'
}
compteurs() {
  echo "     Loki, rejets line_too_long : $(sur sc-stockage "sudo curl -s --cacert /etc/loki/tls/ca-poc.crt --cert /etc/loki/tls/loki-interne.crt --key /etc/loki/tls/loki-interne.key https://192.168.161.13:3100/metrics" | grep -E '^loki_discarded_samples_total\{.*line_too_long' | awk '{print $NF}' | paste -sd' ' -)"
  echo "     Alloy (relais), réponses 400 : $(gq prometheus 'sum(loki_write_request_duration_seconds_count{job="alloy", status_code="400"})') ; entrées perdues : $(gq prometheus 'sum by (reason) (loki_write_dropped_entries_total{job="alloy"} > 0)')"
}
echo "début : $(date -u +%FT%TZ) ; b20-loki-temoin.sh $(sha256sum < "$0" | cut -c1-16)… ; marqueur $M"
echo "## avant"
compteurs
echo "     limite en service : $(sur sc-stockage "sudo curl -s --cacert /etc/loki/tls/ca-poc.crt --cert /etc/loki/tls/loki-interne.crt --key /etc/loki/tls/loki-interne.key https://192.168.161.13:3100/config" | grep -E '^  max_line_size:' | tr -s ' ')"
echo "## requête sans jeton (input de 300 000 caractères, marqueur en tête)"
python3 -I -c 'import sys; m=sys.argv[1]; print("{\"input\":\"" + m + "T" * (300000 - len(m)) + "\"}")' "$M" > "$W/corps.json"
kubectl port-forward -n openbao pod/openbao-0 --address 127.0.0.1 :8200 > "$W/redirection.log" 2>&1 & PF=$!
for _ in $(seq 75); do PORT=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9][0-9]*\) -> 8200$/\1/p' "$W/redirection.log" | head -1); [ -n "$PORT" ] && break; sleep 0.2; done
echo "     POST sans jeton : HTTP $(curl -s -o /dev/null -w '%{http_code}' --resolve "$NOM_TLS:$PORT:127.0.0.1" --cacert "$CA" -H 'Content-Type: application/json' --data-binary @"$W/corps.json" "https://$NOM_TLS:$PORT/v1/nix-transit/sign/attestation") à $(date -u +%FT%TZ)"
kill "$PF" 2>/dev/null; wait "$PF" 2>/dev/null
echo "## après (60 s)"
sleep 60
echo "     lignes du marqueur dans Loki (auditeur, Grafana, 10 min) : $(gq loki "sum(count_over_time({source=\"pods\", espace=\"openbao\"} |= \"$M\" [10m]))")"
echo "     dont analysées par | json (request_path) : $(gq loki "sum by (type) (count_over_time({source=\"pods\", espace=\"openbao\"} |= \"$M\" | json | request_path=\"nix-transit/sign/attestation\" [10m]))")"
compteurs
rm -rf -- "$W"
echo "fin : $(date -u +%FT%TZ)"
