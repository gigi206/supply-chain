#!/usr/bin/env bash
# Comptes de lignes dans Loki, par Grafana (compte auditeur, mot de passe lu, jamais affiché), depuis DEPUIS (UTC). Aucune écriture, aucun corps de ligne.
# Attendus écrits avant la lecture : OpenBao journalise requête et réponse, soit 2 lignes par appel.
# Corrigé après une première lecture (9 lignes de connexion au lieu de 6) : le filtre comptait aussi les lignes de révocation du journal du serveur.
set -uo pipefail; export LC_ALL=C; O=$HOME/.cache/supply-chain-poc/08; D=${DEPUIS:?date UTC}; ko=0
r=$(($(date -u +%s) - $(date -u -d "$D" +%s)))
q() { printf 'user = "auditeur:%s"\n' "$(cat "$O/secrets/grafana-auditeur.password")" | curl -sS -K - --max-time 30 --cacert "$O/pki/ca-poc.crt" -H 'Content-Type: application/json' -X POST https://192.168.161.13:3001/api/ds/query \
  -d "$(jq -nc --arg q "sum(count_over_time($1 [${r}s]))" --arg t "$(date -u +%s)000" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')" \
  | jq -r 'if .results.A.error or (.results.A | not) then "erreur" else ([.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | add // 0 | tostring) end' 2> /dev/null || echo illisible; }
att() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; ko=1; fi; }
echo "# lire_traces.sh, $(date -u +%FT%TZ), depuis $D"
B='{espace="openbao", pod="openbao-0"}'; Z='{noeud="sc-stockage", source="audit-zot"}'
echo "témoins : pod OpenBao $(q "$B"), audit de Zot $(q "$Z"), audit de l'API $(q '{noeud="sc-confiance", source="audit-k8s"}') ligne(s)"
att "OpenBao, écriture du mot de passe de proprietaire" "$(q "$B |= \"auth/userpass/users/proprietaire/password\"")" 2
att "OpenBao, signatures par la clé vex" "$(q "$B |= \"transit/sign/vex\"")" 4
att "OpenBao, connexions de proprietaire (essai et deux signatures)" "$(q "$B |= \"auth/userpass/login/proprietaire\" |= \"\\\"type\\\":\"")" 6
att "OpenBao, sessions de proprietaire révoquées (journal du serveur, hors audit)" "$(q "$B |= \"revoked lease\" |= \"auth/userpass/login/proprietaire\"")" 3
for x in sample-app sample-app-deb; do
  att "Zot, manifestes écrits par poc-vex dans builds/vex/$x" "$(q "$Z |= \"poc-vex\" |= \"PUT\" |= \"/v2/builds/vex/$x/manifests/\"")" 1
  att "Zot, manifestes de scan écrits dans builds/scan/$x" "$(q "$Z |= \"PUT\" |= \"/v2/builds/scan/$x/manifests/\"")" 2
done
att "Zot, autres écritures de poc-vex hors builds/vex" "$(q "$Z |= \"poc-vex\" |= \"PUT\" != \"/v2/builds/vex/\"")" 0
exit $ko
