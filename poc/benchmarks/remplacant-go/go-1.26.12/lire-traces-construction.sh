#!/usr/bin/env bash
# Traces de la bascule de la construction dans Loki, avant l'extinction. Lecture seule ; lit controle.key, jamais affichée. Usage : DEPUIS=<epoch d'avant la bascule> bash <ce fichier>
# Attendus écrits le 30/12/2026 à 22:42Z, avant la bascule : deux constructions, chacune une écriture de l'image par poc-images et deux enveloppes (.att) par poc-build,
# chacune horodatée par poc-horodatage. Écritures .sig de poc-build : montrées, non jugées (Chains peut ne rien réécrire). Aucun autre compte.
set -uo pipefail; export LC_ALL=C; h=$(cd "$(dirname "$0")" && pwd); O=$HOME/.cache/supply-chain-poc/08 N=0 KO=0; NI=$(awk -F'\t' '$1 == "image" {print $2}' "$h/predits.tsv")
lire() { curl -sS --noproxy '*' --max-time 30 --cacert "$O/pki/ca-poc.crt" --cert "$O/pki/controle.crt" --key "$O/secrets/controle.key" -G https://192.168.161.13:3100/loki/api/v1/query_range --data-urlencode "query={source=\"audit-zot\"} |= \"$1\"" --data-urlencode "start=${DEPUIS:?epoch}" --data-urlencode limit=1000 \
  | jq -r '.data.result[]?.values[]? | .[1] | fromjson? | select(.action == "PUT" and (.object | contains("/manifests/"))) | "\(.time[0:19])Z \(.subject) \(.object | sub(".*/manifests/"; "")) \(.status)"' | sort; }
echo "# lire-traces-construction.sh, $(date -u +%FT%TZ), depuis $(date -u -d "@$DEPUIS" +%FT%TZ)"
for c in "/v2/builds/sample-app/|poc-build .att=4,poc-images=2" "/v2/horodatage/bundles/manifests/$NI|poc-horodatage=4"; do N=$((N + 1))
  for _ in $(seq 24); do x=$(lire "${c%%|*}"); n=$(awk 'NF {s = $3 ~ /\.sig$/ ? " .sig" : ($3 ~ /\.att$/ ? " .att" : ""); if (s != " .sig") print $2 s}' <<< "$x" | sort | uniq -c | awk '{k = $2; if (NF > 2) k = k " " $3; print k "=" $1}' | paste -sd, -); [ "$n" != "${c#*|}" ] || break; sleep 5; done
  if [ "$n" = "${c#*|}" ]; then echo "OK   manifestes sous ${c%%|*} : $n"; else echo "KO   manifestes sous ${c%%|*} : ${n:-aucun} (attendu ${c#*|})"; KO=$((KO + 1)); fi; sed '/^$/d; s/^/       /' <<< "$x" | cut -c1-200; done
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"; [ "$KO" = 0 ]
