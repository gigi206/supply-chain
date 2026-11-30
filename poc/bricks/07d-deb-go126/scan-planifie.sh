#!/usr/bin/env bash
# Brique 07d, réserve « scan planifié » gardée à la clôture (30/11) : relevé en LECTURE SEULE du Job que le CronJob
# scan/scan-sample-app-deb lance à 11:15 UTC le 01/12, premier passage planifié sur 17cc214b (cible portée en R8d le 30/11,
# après le passage planifié du 30/11). Copie de la forme de scan-planifie.sh de la 07c, retouche comprise (lancement planifié
# lu sur nom, début, lastScheduleTime et annotation ; ownerReferences ne prouve que l'appartenance). Rien n'est écrit dans
# le cluster ; aucun Event n'est lu. Prédictions : resultats/scan-planifie-predictions.md. Un seul passage.
# Usage (racine du dépôt) : bash poc/bricks/07d-deb-go126/scan-planifie.sh   (journal : resultats/scan-planifie.log, refusé s'il existe)
set -uo pipefail
export LC_ALL=C KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
h=$(cd "$(dirname "$0")" && pwd)
J=$h/resultats/scan-planifie.log
[ ! -e "$J" ] || { echo "existe déjà : $J" >&2; exit 1; }
B=17cc214b
P=2026-12-01T11:15:00Z
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
masque() { sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]'; }
cibles() { jq -r '[.spec.template.spec.initContainers[]?.env[]? | select(.name == "IMAGE") | .value | sub(".*@sha256:"; "") | .[0:8]] | join(",")'; }
{
echo "# relevé du Job planifié du scan du deb, $(date -u +%FT%TZ), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
CJ=$(kubectl get cronjob -n scan scan-sample-app-deb -o json)
echo "$CJ" | jq -r '"CronJob : schedule \(.spec.schedule), fuseau \(.spec.timeZone // "-"), suspend \(.spec.suspend // false), succès gardés \(.spec.successfulJobsHistoryLimit), échecs gardés \(.spec.failedJobsHistoryLimit), lastScheduleTime \(.status.lastScheduleTime), lastSuccessfulTime \(.status.lastSuccessfulTime // "-")"'
UID_CJ=$(echo "$CJ" | jq -r .metadata.uid)
attendu "Q1 CronJob non suspendu" "$(echo "$CJ" | jq -r '.spec.suspend // false')" false
attendu "Q1 lastScheduleTime" "$(echo "$CJ" | jq -r .status.lastScheduleTime)" "$P"
attendu "Q1 cible du CronJob" "$(echo "$CJ" | jq '{spec: .spec.jobTemplate.spec}' | cibles)" "$B,$B,$B"
echo "Jobs de l'espace scan :"
kubectl get jobs -n scan -o json | jq -r --arg u "$UID_CJ" '.items[] | "  \(.metadata.name) | propriétaire \([.metadata.ownerReferences[]? | select(.uid == $u) | "CronJob controller=\(.controller // false)"] | join(",") | if . == "" then "aucun" else . end) | lancement \(.metadata.annotations["cronjob.kubernetes.io/instantiate"] // "planifié") | début \(.status.startTime) | fin \(.status.completionTime // "-") | réussi \(.status.succeeded // 0) | IMAGE \([.spec.template.spec.initContainers[]?.env[]? | select(.name == "IMAGE") | .value | sub(".*@sha256:"; "") | .[0:8]] | join(","))"' | masque
n=scan-sample-app-deb-$(( $(date -u -d "$P" +%s) / 60 ))
echo "## passage $P : Job attendu $n"
if ! JS=$(kubectl get job -n scan "$n" -o json 2>/dev/null); then
  attendu "Q2 $n présent" absent present
else
  attendu "Q2 $n présent" present present
  attendu "Q2 $n appartient au CronJob (controller)" "$(echo "$JS" | jq -r --arg u "$UID_CJ" '[.metadata.ownerReferences[]? | select(.uid == $u and .controller == true)] | length')" 1
  attendu "Q2 $n sans annotation de lancement manuel" "$(echo "$JS" | jq -r '.metadata.annotations["cronjob.kubernetes.io/instantiate"] // "planifié"')" "planifié"
  attendu "Q2 $n début à l'heure planifiée" "$(echo "$JS" | jq -r .status.startTime)" "$P"
  attendu "Q2 $n réussi" "$(echo "$JS" | jq -r '.status.succeeded // 0')" 1
  attendu "Q2 $n cible" "$(echo "$JS" | cibles)" "$B,$B,$B"
  echo "  début $(echo "$JS" | jq -r .status.startTime), fin $(echo "$JS" | jq -r '.status.completionTime // "-"')"
  pod=$(kubectl get pods -n scan -l "job-name=$n" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
  if [ -z "$pod" ]; then
    echo "  pod : absent (journal du conteneur non lisible)"
  else
    L=$(kubectl logs -n scan "$pod" --all-containers 2>/dev/null | grep -E '^(SCAN|PUBLIE)\|' | cut -c1-260 | masque)
    echo "$L" | sed 's/^/  /'
    attendu "Q3 $n SCAN| sur $B, 5 vulnérabilités, 0 KEV, 5 écartées par un VEX" "$(echo "$L" | grep -c "^SCAN|.*sample-app-deb@sha256:$B.*, 5 vulnérabilités, 0 KEV, 5 écartée(s) par un VEX")" 1
    attendu "Q3 $n PUBLIE| referrer de $B" "$(echo "$L" | grep -c "^PUBLIE|.*builds/scan/sample-app-deb@sha256:.*referrer de sha256:$B")" 1
  fi
fi
echo "## bilan : $N cas, $KO écart(s)"
} 2>&1 | sed -u "s#$HOME#~#g" | tee "$J"
