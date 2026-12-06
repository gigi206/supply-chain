#!/usr/bin/env bash
# Buildah sous Kata, suite : une forme qui garderait le bac à sable de BuildKit sans privileged exige un /proc non masqué
# (procMount: Unmasked), lequel exige des user namespaces de pod (hostUsers: false). Ce banc mesure si le cluster
# l'accepte sous Kata. Fonctions ProcMountType et UserNamespacesSupport actives (API et kubelet de sc-build, relevé du
# 06/12 23:04:07Z) ; le nœud déclare userNamespaces: false pour le handler kata (true pour runc).
# Pods (busybox, sleep court) :
#   u0-temoin   : Kata, root sans privilège, sans hostUsers ni procMount (témoin positif : doit tourner) ;
#   u1-hostusers: Kata, hostUsers: false ;
#   u2-unmasked : Kata, hostUsers: false et procMount: Unmasked ;
#   u3-sans-userns (dry-run seulement) : Kata, procMount: Unmasked sans hostUsers: false.
# Relevés : admission (dry-run serveur), puis phase, raison et message d'attente ou d'échec, et, s'il tourne, uid_map et
# masquage de /proc vus par le conteneur. Prédictions : README.md, section « Bac à sable sans privileged ».
# Demande du propriétaire : « Oui, mesure-la ». Rien n'est signé ni publié ; les pods sont supprimés.
#
# Usage (racine du dépôt) : poc/benchmarks/buildah-kata/essai-userns.sh
set -uo pipefail
export LC_ALL=C
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/buildah-kata
mkdir -p "$R" "$T"
J=$R/passage-userns.log
NS=builds
BUSYBOX=sc-stockage.poc.test:5000/amont/rancher/mirrored-library-busybox@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f
ETIQUETTE=essai-buildah-kata-userns

masque() { sed -u -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }
exec > >(masque | tee -a "$J") 2>&1

SONDE='echo "uid_map : $(tr -s " " < /proc/self/uid_map | tr "\n" "/")"
echo "chemins masqués de /proc : $(grep -c -E " /proc/(kcore|keys|timer_list|sched_debug|acpi|scsi|bus|fs|irq|sys|sysrq-trigger) " /proc/mounts) montages"
grep -E "^CapEff:" /proc/self/status'

pod_json() { # nom extra-spec-json extra-sc-json
  jq -n --arg n "$1" --argjson es "$2" --argjson ec "$3" --arg i "$BUSYBOX" --arg s "$SONDE" --arg e "$ETIQUETTE" '
    {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"app.kubernetes.io/name": $e}},
     spec: ({restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, enableServiceLinks: false,
       terminationGracePeriodSeconds: 5, runtimeClassName: "kata", nodeSelector: {zone: "build"},
       tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
       containers: [{name: "essai", image: $i, command: ["sh", "-c", $s],
         securityContext: ({runAsUser: 0, runAsGroup: 0, runAsNonRoot: false, privileged: false, allowPrivilegeEscalation: true} + $ec),
         resources: {requests: {cpu: "10m", memory: "32Mi"}, limits: {cpu: "200m", memory: "128Mi"}}}]} + $es)}' > "$T/$1.json"
}
pod_json u0-temoin '{}' '{}'
pod_json u1-hostusers '{"hostUsers": false}' '{}'
pod_json u2-unmasked '{"hostUsers": false}' '{"procMount": "Unmasked"}'
pod_json u3-sans-userns '{}' '{"procMount": "Unmasked"}'

echo "=== passage du $(date -u +%FT%TZ)"
kubectl get node sc-build -o json | jq -r '.status.runtimeHandlers[] | select(.name == "kata" or .name == "runc") | "handler \(.name) : userNamespaces \(.features.userNamespaces)"'
for p in u0-temoin u1-hostusers u2-unmasked u3-sans-userns; do
  if kubectl create --dry-run=server -f "$T/$p.json" > "$T/$p.dryrun" 2>&1; then echo "OK   admission (dry-run) $p"
  else echo "REFUS admission (dry-run) $p : $(tail -n 3 "$T/$p.dryrun" | tr '\n' ' ' | cut -c1-400)"; fi
done
n=$(kubectl get pipelineruns -n $NS -o json | jq '[.items[] | select(.status.completionTime == null)] | length')
[ "$n" = 0 ] || { echo "KO   $n PipelineRun(s) actif(s) dans builds : arrêt"; exit 1; }
for p in u0-temoin u1-hostusers u2-unmasked; do
  grep -q '^OK   admission (dry-run) '"$p"'$' "$J" || { echo "--- $p : non créé (refusé à l'admission)"; continue; }
  kubectl delete pod -n $NS "$p" --ignore-not-found --wait=true > /dev/null
  d=$(date -u +%T)
  kubectl create -f "$T/$p.json" > /dev/null 2>"$T/$p.create" || { echo "--- $p : création refusée : $(tr '\n' ' ' < "$T/$p.create" | cut -c1-300)"; continue; }
  ph=""
  for k in $(seq 45); do
    ph=$(kubectl get pod -n $NS "$p" -o jsonpath='{.status.phase}')
    case "$ph" in Succeeded|Failed) break ;; esac
    sleep 2
  done
  echo "--- $p : phase ${ph:-?}, début $d, fin $(date -u +%T)"
  kubectl get pod -n $NS "$p" -o json | jq -r '"  statut : reason=\(.status.reason // "-") message=\((.status.message // "-")[0:250])",
    (.status.containerStatuses[]? | "  conteneur : \((.state // {}) | to_entries | map("\(.key) \(.value.reason // "-") \((.value.message // "")[0:250])") | join(", "))")'
  kubectl get events -n $NS --field-selector involvedObject.name=$p -o json | jq -r '.items[] | select(.type == "Warning") | "  événement : \(.reason) : \(.message[0:300])"' | sort -u | head -n 5
  kubectl logs -n $NS "$p" > "$R/$p.log" 2>&1 && sed 's/^/     /' "$R/$p.log"
  kubectl delete pod -n $NS "$p" --ignore-not-found --wait=false > /dev/null
done
echo "=== fin du passage $(date -u +%FT%TZ)"
