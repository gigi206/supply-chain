#!/usr/bin/env bash
# Brique 07c, réserve « scan planifié » : relevé en LECTURE SEULE des Jobs du CronJob scan/scan-sample-app encore gardés
# par Kubernetes (passages planifiés de 09:30 UTC des 25 et 26/11 sur f5e6bcb0). Rien n'est écrit dans le cluster ;
# aucun Event n'est lu. Prédictions : resultats/scan-planifie-predictions.md. Un seul passage.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
B=f5e6bcb0
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
masque() { sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]'; }
{
echo "# relevé des Jobs planifiés du scan de sample-app, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
CJ=$(kubectl get cronjob -n scan scan-sample-app -o json)
echo "$CJ" | jq -r '"CronJob : schedule \(.spec.schedule), suspend \(.spec.suspend // false), succès gardés \(.spec.successfulJobsHistoryLimit), échecs gardés \(.spec.failedJobsHistoryLimit), lastScheduleTime \(.status.lastScheduleTime), lastSuccessfulTime \(.status.lastSuccessfulTime // "-")"'
UID_CJ=$(echo "$CJ" | jq -r .metadata.uid)
echo "Jobs de l'espace scan :"
kubectl get jobs -n scan -o json | jq -r --arg u "$UID_CJ" '.items[] | "  \(.metadata.name) | propriétaire \([.metadata.ownerReferences[]? | select(.uid == $u) | "CronJob controller=\(.controller // false)"] | join(",") | if . == "" then "aucun" else . end) | lancement \(.metadata.annotations["cronjob.kubernetes.io/instantiate"] // "planifié") | début \(.status.startTime) | fin \(.status.completionTime // "-") | réussi \(.status.succeeded // 0) | IMAGE \([.spec.template.spec.initContainers[]?.env[]? | select(.name == "IMAGE") | .value | sub(".*@sha256:"; "") | .[0:8]] | join(","))"' | masque
for p in 2026-11-25T09:30:00Z 2026-11-26T09:30:00Z; do
  n=scan-sample-app-$(( $(date -u -d "$p" +%s) / 60 ))
  echo "## passage $p : Job attendu $n"
  if ! kubectl get job -n scan "$n" -o json > /dev/null 2>&1; then
    attendu "$n présent" absent present
    continue
  fi
  JS=$(kubectl get job -n scan "$n" -o json)
  attendu "$n présent" present present
  attendu "$n créé par le CronJob (controller)" "$(echo "$JS" | jq -r --arg u "$UID_CJ" '[.metadata.ownerReferences[]? | select(.uid == $u and .controller == true)] | length')" 1
  attendu "$n non manuel" "$(echo "$JS" | jq -r '.metadata.annotations["cronjob.kubernetes.io/instantiate"] // "planifié"')" "planifié"
  attendu "$n réussi" "$(echo "$JS" | jq -r '.status.succeeded // 0')" 1
  attendu "$n cible" "$(echo "$JS" | jq -r '[.spec.template.spec.initContainers[]?.env[]? | select(.name == "IMAGE") | .value | sub(".*@sha256:"; "") | .[0:8]] | join(",")')" "$B,$B,$B"
  echo "  début $(echo "$JS" | jq -r .status.startTime), fin $(echo "$JS" | jq -r '.status.completionTime // "-"')"
  pod=$(kubectl get pods -n scan -l "job-name=$n" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
  if [ -z "$pod" ]; then echo "  pod : absent (journal du conteneur non lisible)"; continue; fi
  L=$(kubectl logs -n scan "$pod" --all-containers 2>/dev/null | grep -E '^(SCAN|PUBLIE)\|' | cut -c1-260 | masque)
  echo "$L" | sed 's/^/  /'
  attendu "$n SCAN| sur $B, 5 vulnérabilités, 0 KEV" "$(echo "$L" | grep -c "SCAN|.*sample-app@sha256:$B.*, 5 vulnérabilités, 0 KEV")" 1
  attendu "$n PUBLIE|" "$(echo "$L" | grep -c 'PUBLIE|')" 1
done
echo "## bilan : $N cas, $KO écart(s)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
