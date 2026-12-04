#!/usr/bin/env bash
# Brique 15, J7, audit de J6 dans Grafana. Accord du propriétaire : « Lis puis étends », 04/12/2026 (20:58:08Z), sur la question
# « Pour l'audit de J6 dans Grafana, je lis Loki puis j'étends la collecte à sc-stockage ? ». Prédictions D0 à D6 : resultats/j7-predictions.md.
#   lire     Loki par Grafana (compte auditeur passé par -K -, comptes seuls, jamais les corps) sur la fenêtre de J6 : témoin
#            openbao-0, pods de rook-ceph, Events de rook-ceph, journal système de sc-stockage ; lignes d'accès du pod de RGW
#            comptées par compte S3 (kubectl logs, comptes seuls)
#   etendre  si D1 vaut 0 : pods.alloy (rôle « noeud » de la 19b) posé seul sur sc-stockage (sudo), alloy validate, redémarrage ;
#            lignes perdues d'Alloy lues avant et après (métriques locales) ; arrêt et retrait du fichier si la validation échoue
#   relire   après 120 s : mêmes comptes sur la fenêtre de J6 (D5), lignes du compte ecrivain, lignes perdues (D6)
# Le retrait de pods.alloy (écart à la ligne 262 de la 19b) n'est pas fait ici.
#
#   complement  (ajouté après le passage) D2 sur la fenêtre de K5
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/j7-audit.sh lire etendre relire [complement]
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/j7
O8=$HOME/.cache/supply-chain-poc/08
GRAF=https://192.168.161.13:3001
NS=rook-ceph
FENETRE_DEBUT=2026-12-04T20:37:41Z
FENETRE_FIN=2026-12-04T20:48:30Z
MINUTES=11
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
SSH_OPTS=(-i "$O8/ssh/id_ed25519" -o UserKnownHostsFile="$O8/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
sur_stockage() { ssh "${SSH_OPTS[@]}" poc@192.168.161.13 "$@" </dev/null; }
mkdir -p "$R" "$T"
ko=0
arret() { echo "ARRÊT : $*"; ko=1; }

loki() { # expression LogQL instantanée à la fin de la fenêtre de J6 ; somme des valeurs (comme la 17)
  local t body
  t=$(date -u -d "$FENETRE_FIN" +%s)000
  body=$(jq -nc --arg q "$1" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -sS -K - --max-time 30 --cacert "$O8/pki/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
    | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo "illisible"
}

comptes_loki() {
  echo "  D0 témoin {espace=\"openbao\", pod=\"openbao-0\"} : $(loki "sum(count_over_time({espace=\"openbao\", pod=\"openbao-0\"}[${MINUTES}m]))")"
  echo "  D1 {espace=\"$NS\"} : $(loki "sum(count_over_time({espace=\"$NS\"}[${MINUTES}m]))")"
  echo "  D1 {espace=\"$NS\", pod=~\"rook-ceph-rgw.*\"} |= \"ecrivain\" : $(loki "sum(count_over_time({espace=\"$NS\", pod=~\"rook-ceph-rgw.*\"} |= \"ecrivain\" [${MINUTES}m]))")"
  echo "  D1 {espace=\"$NS\", pod=~\"rook-ceph-rgw.*\"} |= \" 403 \" : $(loki "sum(count_over_time({espace=\"$NS\", pod=~\"rook-ceph-rgw.*\"} |= \" 403 \" [${MINUTES}m]))")"
  echo "  D2 {source=\"evenements-k8s\"} |= \"$NS\" : $(loki "sum(count_over_time({source=\"evenements-k8s\"} |= \"$NS\" [${MINUTES}m]))")"
  echo "  D3 {source=\"journal\", noeud=\"sc-stockage\"} : $(loki "sum(count_over_time({source=\"journal\", noeud=\"sc-stockage\"}[${MINUTES}m]))")"
}

perdues() { sur_stockage 'curl -s http://127.0.0.1:12345/metrics | grep -E "^loki_write_(dropped_entries_total|sent_entries_total)" | sed "s/^/  /"'; }

etape_lire() {
  local p
  echo "## Loki, fenêtre de J6 ($FENETRE_DEBUT à $FENETRE_FIN, ${MINUTES} min), comptes seuls"
  comptes_loki | tee "$T/avant.txt"
  echo "## D4 : lignes d'accès du pod de RGW, par compte S3 (comptes seuls)"
  p=$(kubectl -n "$NS" get pods -l app=rook-ceph-rgw -o jsonpath='{.items[0].metadata.name}' </dev/null)
  kubectl -n "$NS" logs "$p" --since-time="$FENETRE_DEBUT" </dev/null 2>/dev/null > "$T/rgw.log"
  echo "  lignes d'accès : $(grep -cE '"(GET|PUT|DELETE|HEAD|POST) ' "$T/rgw.log") ; portant ecrivain : $(grep -E '"(GET|PUT|DELETE|HEAD|POST) ' "$T/rgw.log" | grep -c ' ecrivain ') ; portant administrateur : $(grep -E '"(GET|PUT|DELETE|HEAD|POST) ' "$T/rgw.log" | grep -c ' administrateur ')"
  echo "  refus (403) portant un compte : $(grep -E '"(GET|PUT|DELETE|HEAD|POST) [^"]*" 403' "$T/rgw.log" | grep -cE ' (ecrivain|administrateur) ')"
  find "$T" -maxdepth 1 -name rgw.log -delete
}

etape_etendre() {
  local d1
  d1=$(grep '  D1 {espace="rook-ceph"} :' "$T/avant.txt" | awk '{print $NF}')
  [ "$d1" = 0 ] || { echo "D1 vaut $d1 : la collecte existe déjà, rien n'est posé"; return 0; }
  echo "## Alloy de sc-stockage avant : fichiers de configuration et lignes perdues"
  sur_stockage 'ls /etc/alloy/config/ | sed "s/^/  /"; echo "  actif : $(systemctl is-active alloy)"'
  perdues
  echo "## pose de pods.alloy (sudo)"
  scp "${SSH_OPTS[@]}" "$here/../19b-journalisation/config/alloy/noeud/pods.alloy" poc@192.168.161.13:/tmp/pods.alloy </dev/null \
    || { arret "copie de pods.alloy"; return 1; }
  sur_stockage 'set -e
    sudo install -m 0640 -g alloy /tmp/pods.alloy /etc/alloy/config/pods.alloy && rm -f /tmp/pods.alloy
    if ! sudo /usr/local/bin/alloy validate /etc/alloy/config >/dev/null 2>&1; then
      sudo rm -f /etc/alloy/config/pods.alloy; echo "  validation refusée : pods.alloy retiré, Alloy non redémarré"; exit 3
    fi
    echo "  configuration valide ; sha256 de pods.alloy : $(sha256sum < /etc/alloy/config/pods.alloy | cut -c1-16)…"
    sudo systemctl restart alloy; sleep 5
    echo "  actif après redémarrage : $(systemctl is-active alloy)"' || { arret "pose de pods.alloy"; return 1; }
  echo "  sha256 attendu (dépôt) : $(sha256sum < "$here/../19b-journalisation/config/alloy/noeud/pods.alloy" | cut -c1-16)…"
}

etape_relire() {
  echo "## attente de 120 s (envoi de l'historique des pods du nœud)"; sleep 120
  echo "## Loki, mêmes comptes sur la fenêtre de J6 (D5)"
  comptes_loki | tee "$T/apres.txt"
  echo "## D6 : lignes envoyées et perdues par l'Alloy de sc-stockage"
  perdues
  sur_stockage 'echo "  erreurs ou avertissements d'"'"'Alloy depuis 3 min : $(sudo journalctl -u alloy --since "-3 min" -o cat 2>/dev/null | grep -cE "level=(error|warn)")"'
}

etape_complement() { # ajouté après le passage : D2 sur la fenêtre de K5 (les Events de rook-ceph datent de la pose, pas de J6)
  local fin=$FENETRE_FIN
  FENETRE_FIN=2026-12-04T20:31:00Z
  echo "## D2 sur la fenêtre de K5 (2026-12-04T20:18:00Z à 20:31:00Z, 13 min)"
  echo "  {source=\"evenements-k8s\"} |= \"$NS\" : $(loki "sum(count_over_time({source=\"evenements-k8s\"} |= \"$NS\" [13m]))")"
  echo "  témoin {source=\"evenements-k8s\"} : $(loki 'sum(count_over_time({source="evenements-k8s"}[13m]))')"
  FENETRE_FIN=$fin
}

for e in "$@"; do
  echo "# j7-audit.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j7-$e.log"
  ko=0
  "etape_$e" > "$T/sortie.txt" 2>&1
  sed "s#$HOME#~#g" "$T/sortie.txt" | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee -a "$R/j7-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), arrêts : $ko" | tee -a "$R/j7-$e.log"
  [ "$ko" = 0 ] || break
done
