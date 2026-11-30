#!/usr/bin/env bash
# Brique 07d, étape 9 (30/11/2026) : trace du push de la VSA du deb 17cc214b (rejeu-go-4.sh pousser_vsa, 22:17:36Z à 22:17:40Z)
# lue par l'auditeur à travers Grafana (Loki), lecture seule, comme r5-push-loki.log de la 10 (25/11). Requête :
# {job=~".+"} |= "builds/vsa/sample-app-deb", de 22:17:30Z à 22:18:00Z ; champs : heure, méthode, chemin, code, compte, client.
# Usage (racine du dépôt) : bash poc/bricks/07d-deb-go126/vsa-loki.sh   (journal : resultats/e9-vsa-loki.log, refusé s'il existe)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
J=$h/resultats/e9-vsa-loki.log
[ ! -e "$J" ] || { echo "existe déjà : $J" >&2; exit 1; }
O8=$HOME/.cache/supply-chain-poc/08
DEBUT=2026-11-30T22:17:30Z FIN=2026-11-30T22:18:00Z
Q='{job=~".+"} |= "builds/vsa/sample-app-deb"'
gq() { printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" | curl -sS -K - --cacert "$O8/pki/ca-poc.crt" \
  'https://192.168.161.13:3001/api/ds/query' -H 'Content-Type: application/json' -d "$1"; }
{
echo "# push de la VSA du deb lu par l'auditeur à travers Grafana (Loki), $(date -u +%FT%TZ)"
echo "# requête : $Q, $DEBUT à $FIN ; champs : heure, méthode, chemin, code, compte, client"
gq "$(jq -nc --arg e "$Q" --arg f "$(($(date -u -d "$DEBUT" +%s) * 1000))" --arg t "$(($(date -u -d "$FIN" +%s) * 1000))" \
  '{queries:[{refId:"A",datasource:{uid:"loki"},expr:$e,queryType:"range",maxLines:200}],from:$f,to:$t}')" \
  | jq -r '.results.A.frames[]? | .data.values[2][]' \
  | jq -r '[.time // "", .method // "", .path // "", (.statusCode // "" | tostring), .username // "", .clientIP // ""] | @tsv' \
  | sort
} 2>&1 | sed -u "s#$HOME#~#g" | tee "$J"
