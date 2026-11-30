#!/usr/bin/env bash
# Brique 07d, préparation de la clôture (30/11/2026) : élément « sans entrée stdlib@1.24.4 » du seuil, mesuré sur le deb en service
# 17cc214b. Relevé en lecture seule, par l'auditeur dans Grafana, des entrées que entrees-scan écrit dans Loki (une ligne par entrée
# et par scan, 07b tranche 1 ; cible portée sur 17cc214b en R8d). Copie de la forme de deb-go-6859.sh de la 07c. Comptes et
# étiquettes seulement : aucune ligne brute archivée. Rien n'est écrit, ni sur les VM, ni dans Zot, ni dans Grafana.
# Prédictions : resultats/cloture-predictions.md, commitées avant le lancement.
# Correction du 30/11 (passage -1, C2 à 6) : la requête par identifiant filtre id=~".+", comme la première ; sans ce filtre, une ligne
# sans id entrait dans le compte (nature non mesurée ; R8e compte à part un document VEX par scan, piste probable).
# Usage (racine du dépôt) : bash poc/bricks/07d-deb-go126/cloture-stdlib.sh   (journal : resultats/cloture-stdlib.log, refusé s'il existe)
set -uo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
J=$h/resultats/cloture-stdlib.log
[ ! -e "$J" ] || { echo "existe déjà : $J" >&2; exit 1; }
O8=$HOME/.cache/supply-chain-poc/08
CA=$O8/pki/ca-poc.crt
GRAF=https://192.168.161.13:3001
T=$HOME/.cache/supply-chain-poc/07d/cloture-stdlib   # chemin écrit en entier dans find : effacé à la sortie
[ ! -e ~/.cache/supply-chain-poc/07d/cloture-stdlib ] || find ~/.cache/supply-chain-poc/07d/cloture-stdlib -delete
mkdir -p "$T"
trap 'find ~/.cache/supply-chain-poc/07d/cloture-stdlib -delete' EXIT
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
loki() { # requête LogQL instantanée, réponse JSON de /api/ds/query ; mot de passe par l'entrée standard de curl
  local t
  t=$(date -u +%s)000
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -sS -K - --cacert "$CA" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" \
      -d "$(jq -nc --arg q "$1" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant"}]}')"
}
lignes() { jq -r '[.results.A.frames[]? | "\(.schema.fields[1].labels // {} | tojson) \(.data.values[1][0])"] | sort | .[]'; }
S='{source="journal", unite="entrees-scan.service"}'
{
echo "# entrées du scan du deb par paquet, relevé dans Loki, $(date -u +%FT%TZ), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
echo "## entrées par scan du deb (24 h)"
loki "sum by (depot, scannedAt) (count_over_time($S | json | depot=\"builds/scan/sample-app-deb\" | id=~\".+\" [24h]))" | lignes | tee "$T/scans"
D=$(sed -E 's/.*"scannedAt":"([^"]+)".*/\1/' "$T/scans" | sort | tail -1)
echo "dernier scan du deb : $D"
echo "## entrées du dernier scan, par identifiant et paquet"
loki "sum by (id, package, kev) (count_over_time($S | json | depot=\"builds/scan/sample-app-deb\" | scannedAt=\"$D\" | id=~\".+\" [24h]))" | lignes | tee "$T/ids"
attendu "C1 scans du deb dans Loki sur 24 h, après R8a (scannedAt du 30/11 à partir de 20:00Z)" "$(grep -c '"scannedAt":"2026-11-30T2[0-3]' "$T/scans")" 2
attendu "C2 entrées du dernier scan" "$(awk '{s += $NF} END {print s + 0}' "$T/ids")" 5
attendu "C3 entrées sur un paquet stdlib dans le dernier scan" "$(grep -c '"package":"[^"]*stdlib' "$T/ids")" 0
attendu "C4 entrées GO-2026-6859 dans le dernier scan" "$(grep -c '"id":"GO-2026-6859"' "$T/ids")" 0
attendu "C5 entrées sur go-chi/chi dans le dernier scan" "$(grep '"package":"[^"]*go-chi/chi' "$T/ids" | awk '{s += $NF} END {print s + 0}')" 5
attendu "C6 entrées KEV dans le dernier scan" "$(grep -c '"kev":"true"' "$T/ids")" 0
echo "## bilan : $N cas, $KO écart(s)"
} 2>&1 | sed -u "s#$HOME#~#g" | tee "$J"
