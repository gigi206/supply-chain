#!/usr/bin/env bash
# Brique 17, J10, complément de l'étape audit (relecture du conseiller après le commit d4345a71, amendé en 0743ff9b) : le témoin
# T9b et la requête T9c n'avaient pas le même sélecteur, et le compte suivait les écritures de 30 à 40 s. Comptes seulement,
# par Grafana (compte auditeur), jamais les corps ; aucune écriture. Même lecture que celle accordée pour J10 (« comptes
# d'audit, fichier du pod et Grafana »). Journal : resultats/j10-audit-2.log (le premier journal reste).
# Usage (racine du dépôt) : bash poc/bricks/17-hermeticity-trace/j10-audit-complement.sh
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
O8=$HOME/.cache/supply-chain-poc/08
GRAF=https://192.168.161.13:3001
L=$R/j10-audit-2.log
[ ! -e "$L" ] || { echo "$L existe déjà : rien n'est écrasé" >&2; exit 1; }
loki() { # comme j10-cle.sh
  local t=$(date -u +%s)000 body
  body=$(jq -nc --arg q "$1" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -sS -K - --max-time 30 --cacert "$O8/pki/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
    | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo "illisible"
}
printf '%s\t%s\t%s\n' "17 J10 complément d'audit" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "" >> "$R/chrono.tsv"
{
  echo "# j10-audit-complement.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ) ; $(git -C "$here" rev-parse --short=8 HEAD)"
  S='{espace="openbao", pod="openbao-0"}'
  echo "lignes du pod, sélecteur du témoin (1 h) : $(loki "sum(count_over_time($S[1h]))")"
  echo "lignes du pod vues aussi par job=~\".+\" (1 h) : $(loki 'sum(count_over_time({job=~".+", espace="openbao", pod="openbao-0"}[1h]))')"
  for m in transit/keys/trace transit/sign/trace trace-signature transit/; do
    echo "sélecteur du témoin |= \"$m\" (3 h) : $(loki "sum(count_over_time($S |= \"$m\" [3h]))")"
  done
  for m in transit/keys/trace transit/sign/trace trace-signature; do
    echo "requête de T9c, job=~\".+\" |= \"$m\" (3 h) : $(loki "sum(count_over_time({job=~\".+\"} |= \"$m\" [3h]))")"
  done
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed -u -e "s#$HOME#~#g" -e '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee "$L"
printf '%s\t%s\t%s\n' "17 J10 complément d'audit fait" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "" >> "$R/chrono.tsv"
