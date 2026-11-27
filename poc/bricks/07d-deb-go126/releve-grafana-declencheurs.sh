#!/usr/bin/env bash
# relevé de la reconstruction du deb par le rattrapage (étape 7, déclencheurs) dans Grafana (lecture seule, compte auditeur) ;
# copie de releve-grafana-etape7.sh (fonctions gq, P, L inchangées), motifs des déclencheurs, KPI des provenances de la 20
# Brique 07d (27/11/2026). Usage : bash poc/bricks/07d-deb-go126/releve-grafana-declencheurs.sh
set -uo pipefail
O8=$HOME/.cache/supply-chain-poc/08
gq() { printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" | curl -sS -K - --cacert "$O8/pki/ca-poc.crt" 'https://192.168.161.13:3001/api/ds/query' -H 'Content-Type: application/json' -d "$1"; }
P() { gq "$(jq -nc --arg e "$1" '{queries:[{refId:"A",datasource:{uid:"prometheus"},expr:$e,instant:true}],from:"now-5m",to:"now"}')" | jq -r '.results.A.frames[]? | ((.schema.fields[1].labels // {}) | to_entries | map(.key+"="+.value) | join(",")) + " " + ((.data.values[1] // [])[-1]|tostring)'; }
L() { gq "$(jq -nc --arg e "$1" '{queries:[{refId:"A",datasource:{uid:"loki"},expr:$e,queryType:"instant"}],from:"now-3h",to:"now"}')" | jq -r '.results.A.frames[]? | ([.schema.fields[].labels // empty] | add // {} | to_entries | map(.key+"="+.value) | join(",")) + " " + ((.data.values[1] // [])[-1]|tostring)'; }
echo "# relevé $(date -u +%FT%TZ)"
echo "## alertes actives"; P 'ALERTS{alertstate="firing"}'; P 'count(ALERTS{alertstate="firing"}) or vector(0)'
echo "## KPI : provenances de PipelineRun par digest du deb (exportateur de la 20)"; P 'kpi_provenances_pipelinerun' | grep -E "734e2abd|60f25f5c"
echo "## KPI : signatures refusées, passage de l'exportateur"; P 'kpi_signatures_refusees'; P 'time() - kpi_exportateur_passage_timestamp_seconds'
echo "## Loki : lignes citant les objets de la reconstruction (3 h)"
for m in sample-app-deb-6391fd43 rattrapage-deb; do echo "-- $m"; L "sum by (job) (count_over_time({job=~\".+\"} |= \"$m\" [3h]))"; done
echo "-- CronJob rattrapage-deb (patch, 3 h)"; L 'sum by (job) (count_over_time({job=~".+"} |= "cronjobs" |= "rattrapage-deb" [3h]))'
