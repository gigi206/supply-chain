#!/usr/bin/env bash
# relevés de l'étape 7 dans Grafana (lecture seule, compte auditeur) ; copie de releve-grafana.sh, motifs de l'étape 7
# Brique 07d (26/11/2026). Usage : bash poc/bricks/07d-deb-go126/releve-grafana-etape7.sh
set -uo pipefail
O8=$HOME/.cache/supply-chain-poc/08
gq() { printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" | curl -sS -K - --cacert "$O8/pki/ca-poc.crt" 'https://192.168.161.13:3001/api/ds/query' -H 'Content-Type: application/json' -d "$1"; }
P() { gq "$(jq -nc --arg e "$1" '{queries:[{refId:"A",datasource:{uid:"prometheus"},expr:$e,instant:true}],from:"now-5m",to:"now"}')" | jq -r '.results.A.frames[]? | ((.schema.fields[1].labels // {}) | to_entries | map(.key+"="+.value) | join(",")) + " " + ((.data.values[1] // [])[-1]|tostring)'; }
L() { gq "$(jq -nc --arg e "$1" '{queries:[{refId:"A",datasource:{uid:"loki"},expr:$e,queryType:"instant"}],from:"now-3h",to:"now"}')" | jq -r '.results.A.frames[]? | ([.schema.fields[].labels // empty] | add // {} | to_entries | map(.key+"="+.value) | join(",")) + " " + ((.data.values[1] // [])[-1]|tostring)'; }
echo "# relevé $(date -u +%FT%TZ)"
echo "## alertes actives"; P 'ALERTS{alertstate="firing"}'; P 'count(ALERTS{alertstate="firing"}) or vector(0)'
echo "## disque"; P 'disque_utilise_ratio'
echo "## Loki : lignes citant les objets de l'étape 7 (3 h)"
for m in scan-sample-app-deb-07d signes/sample-app-deb signes/depot-apt poc-lien transit/keys/lien lien-signature fraicheur-scan entrees-scan; do echo "-- $m"; L "sum by (job) (count_over_time({job=~\".+\"} |= \"$m\" [3h]))"; done
echo "-- CronJob scan-sample-app-deb (replace, 3 h)"; L 'sum by (job) (count_over_time({job=~".+"} |= "cronjobs" |= "scan-sample-app-deb" [3h]))'
echo "## sources de Loki (1 h)"; L 'sum by (job) (count_over_time({job=~".+"} [1h]))'
echo "## disque des nœuds (kubelet)"; P 'kubelet_volume_stats_available_bytes' | head -3; P 'node_filesystem_avail_bytes{mountpoint="/"}'
