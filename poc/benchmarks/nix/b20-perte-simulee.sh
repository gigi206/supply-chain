#!/usr/bin/env bash
# Jalon B20 (27/11/2026), simulation d'une perte pour LignesPerdues (« Simuler une perte ») : témoin sur le VRAI trajet, comme
# b20-loki-temoin.sh, mais avec un input de 1 000 000 caractères. Les deux lignes d'audit (environ 1 000 450 et 1 000 712
# octets) dépassent la limite de Loki (983 040) et restent sous le lot de 1 Mio d'Alloy (banc : resultats/b20-perte-banc.log).
# Écritures : une requête de signature SANS jeton, refusée (403), qui ajoute deux lignes à l'audit réel d'OpenBao (perdues pour
# Loki, gardées par le fichier d'audit). Aucun jeton, aucune écriture d'état. Effet : LignesPerdues sonne environ 10 min,
# notifiée au seul récepteur local (D4). Suivi : Prometheus, Alertmanager, récepteur, puis lecture par l'auditeur dans Grafana.
# Usage (racine du dépôt) : poc/benchmarks/nix/b20-perte-simulee.sh > poc/benchmarks/nix/resultats/b20-perte-simulee.log 2>&1
# ABANDONNÉ le 27/11/2026, jamais lancé (« Oui on s'en tient à nix ») : voir passation-session-principale.md. Refus d'exécution.
echo "KO   envoi réel abandonné (passation-session-principale.md)" >&2; exit 1
set -uo pipefail
export LC_ALL=C
declare -A IP=([sc-confiance]=192.168.161.11 [sc-build]=192.168.161.12 [sc-stockage]=192.168.161.13)
SSH_OPTS=(-i "$HOME/.cache/supply-chain-poc/08/ssh/id_ed25519" -o UserKnownHostsFile="$HOME/.cache/supply-chain-poc/08/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
sur() { local vm=$1; shift; ssh "${SSH_OPTS[@]}" "poc@${IP[$vm]}" "$@"; }
O8=$HOME/.cache/supply-chain-poc/08; CA=$O8/pki/ca-poc.crt; GRAF=https://192.168.161.13:3001
NOM_TLS=openbao.openbao.svc.cluster.local
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
W=$HOME/.cache/supply-chain-poc/nix-b20-perte-simulee; rm -rf -- "$W"; mkdir -p "$W"
M=B20PERTE$(date -u +%Y%m%dT%H%M%SZ)
N=LignesPerdues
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
# Comme observabilite.sh de la 19 (etat_alerte, attendre, recues, attendre_recue)
etat_alerte() {
  local p a
  p=$(sur sc-stockage "curl -s http://127.0.0.1:9090/api/v1/alerts" | jq -r --arg n "$1" \
    '[.data.alerts[] | select(.labels.alertname == $n) | .state] | unique | if length == 0 then "inactive" else join(",") end')
  a=$(sur sc-stockage "curl -s http://127.0.0.1:9093/api/v2/alerts" | jq -r --arg n "$1" \
    '[.[] | select(.labels.alertname == $n) | .status.state] | unique | if length == 0 then "absente" else join(",") end')
  echo "$p|$a"
}
attendre() { # nom état-visé délai-en-s
  local n=$1 vise=$2 fin=$((SECONDS + $3)) e prec=""
  while [ $SECONDS -lt $fin ]; do
    e=$(etat_alerte "$n")
    [ "$e" = "$prec" ] || { echo "     $(date -u +%H:%M:%S) $n : prometheus=${e%|*}, alertmanager=${e#*|}"; prec=$e; }
    [ "$e" = "$vise" ] && return 0
    sleep 5
  done
  echo "KO   $n : « $vise » non atteint en $3 s"; return 1
}
recues() { # nom époque statut
  sur sc-stockage "sudo journalctl -u recepteur-alertes --since @$2 -o short-iso --no-pager" \
    | grep -F "\"alerte\": \"$1\"" | grep -F "\"statut\": \"$3\"" || true
}
attendre_recue() { # nom époque statut délai-en-s
  local fin=$((SECONDS + $4)) l
  while [ $SECONDS -lt $fin ]; do
    l=$(recues "$1" "$2" "$3")
    [ -n "$l" ] && { sed 's/^/     reçu : /' <<<"$l"; return 0; }
    sleep 5
  done
  echo "KO   $1 : aucune notification « $3 » reçue en $4 s"; return 1
}
alertes_en_cours() { sur sc-stockage "curl -s http://127.0.0.1:9090/api/v1/alerts" | jq -r '[.data.alerts[] | "\(.labels.alertname)=\(.state)"] | unique | if length == 0 then "aucune" else join(" ") end'; }

echo "début : $(date -u +%FT%TZ) ; b20-perte-simulee.sh $(sha256sum < "$0" | cut -c1-16)… ; marqueur $M"
echo "## S1, avant"
E=$(etat_alerte "$N"); echo "     $N : prometheus=${E%|*}, alertmanager=${E#*|} ; alertes en cours : $(alertes_en_cours)"
[ "$E" = "inactive|absente" ] || { echo "KO   $N déjà active : arrêt avant tout envoi"; exit 1; }
compteurs
echo "     limite en service : $(sur sc-stockage "sudo curl -s --cacert /etc/loki/tls/ca-poc.crt --cert /etc/loki/tls/loki-interne.crt --key /etc/loki/tls/loki-interne.key https://192.168.161.13:3100/config" | grep -E '^  max_line_size:' | tr -s ' ')"
echo "## requête sans jeton (input de 1 000 000 caractères, marqueur en tête)"
python3 -I -c 'import sys; m=sys.argv[1]; print("{\"input\":\"" + m + "T" * (1000000 - len(m)) + "\"}")' "$M" > "$W/corps.json"
kubectl port-forward -n openbao pod/openbao-0 --address 127.0.0.1 :8200 > "$W/redirection.log" 2>&1 & PF=$!
for _ in $(seq 75); do PORT=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9][0-9]*\) -> 8200$/\1/p' "$W/redirection.log" | head -1); [ -n "$PORT" ] && break; sleep 0.2; done
T0=$(date -u +%s)
echo "     POST sans jeton : HTTP $(curl -s -o /dev/null -w '%{http_code}' --resolve "$NOM_TLS:$PORT:127.0.0.1" --cacert "$CA" -H 'Content-Type: application/json' --data-binary @"$W/corps.json" "https://$NOM_TLS:$PORT/v1/nix-transit/sign/attestation") à $(date -u -d @"$T0" +%FT%TZ)"
kill "$PF" 2>/dev/null; wait "$PF" 2>/dev/null
echo "## S4, déclenchement (3 min au plus)"
attendre "$N" "firing|active" 180 && echo "     déclenchée $(( $(date -u +%s) - T0 )) s après la requête"
attendre_recue "$N" "$T0" firing 120
echo "     étiquettes dans Prometheus : $(sur sc-stockage "curl -s http://127.0.0.1:9090/api/v1/alerts" | jq -r --arg n "$N" '[.data.alerts[] | select(.labels.alertname == $n) | "reason=\(.labels.reason) severite=\(.labels.severite) valeur=\(.value)"] | join(" ; ")')"
echo "## S2, S3 (60 s après la requête au moins)"
sleep $(( 60 - ($(date -u +%s) - T0) > 0 ? 60 - ($(date -u +%s) - T0) : 0 ))
echo "     lignes du marqueur dans Loki (auditeur, Grafana, 10 min) : $(gq loki "sum(count_over_time({source=\"pods\", espace=\"openbao\"} |= \"$M\" [10m]))")"
compteurs
echo "## S5, lecture par l'auditeur à travers Grafana"
echo "     ALERTS firing : $(gq prometheus "ALERTS{alertname=\"$N\", alertstate=\"firing\"}")"
sleep 20
echo "     notifications du récepteur dans Loki (15 min) : $(gq loki "sum(count_over_time({unite=\"recepteur-alertes.service\"} |= \"$N\" [15m]))")"
echo "## S6, résolution (15 min au plus après la requête)"
attendre "$N" "inactive|absente" $(( 900 - ($(date -u +%s) - T0) )) && echo "     résolue $(( $(date -u +%s) - T0 )) s après la requête"
attendre_recue "$N" "$T0" resolved 180
sleep 20
echo "     notifications du récepteur dans Loki, auditeur (20 min) : $(gq loki "sum by (statut) (count_over_time({unite=\"recepteur-alertes.service\"} |= \"$N\" | json [20m]))")"
echo "## S7"
echo "     alertes en cours : $(alertes_en_cours)"
echo "     alertes déclenchées pendant l'essai (Prometheus, $(( ($(date -u +%s) - T0) / 60 + 1 )) min) : $(sur sc-stockage "curl -s -G http://127.0.0.1:9090/api/v1/query --data-urlencode 'query=count by (alertname) (max_over_time(ALERTS{alertstate=\"firing\"}[$(( ($(date -u +%s) - T0) / 60 + 1 ))m]))'" | jq -r '[.data.result[] | "\(.metric.alertname)"] | if length == 0 then "aucune" else join(" ") end')"
rm -rf -- "$W"
echo "fin : $(date -u +%FT%TZ)"
