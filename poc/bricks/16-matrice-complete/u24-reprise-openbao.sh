#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon T : reprise de la plateforme après le redémarrage des VM du 18/12 (libvirtd réparé), sur le
# modèle des lignes 147 à 160 de 08-trust-plane/redemarrer.sh, sans arrêt des VM ni relance d'Alloy, de Kata ou des CronJobs.
#   1. journaux des étapes de la 08 (lancer) et leur chrono.tsv dans resultats/u24-reprise/ (RESULTATS de commun.sh) : aucun
#      journal de la 08 n'est écrasé
#   2. openbao.sh deverrouiller : descellement (clé passée par l'entrée standard, jamais affichée), attente du pod prêt
#   3. openbao.sh controle : même clé Transit chains que le témoin signé du 01/12 (lecture et vérification openssl sur l'hôte)
#   4. pod de la TSA recréé (nouveau jeton OpenBao au démarrage), attente du Deployment (180 s)
#   5. pod du contrôleur de Chains recréé (identifiants relus dans OpenBao), attente du Deployment (180 s)
#   6. tsa.sh temoin : un jeton d'horodatage demandé depuis l'espace horodatage et vérifié sur l'hôte (signature de la TSA)
# Arrêt au premier échec. Journal : resultats/u24-reprise-openbao.log. Usage (racine du dépôt) :
#   DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-reprise-openbao.sh   (mode 664 : par bash)
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
D=$here/resultats/u24-reprise
J=$here/resultats/u24-reprise-openbao.log
[ ! -e "$J" ] || { echo "$J existe déjà : rien n'est écrasé" >&2; exit 1; }
export KUBECONFIG=${KUBECONFIG:-$HOME/.kube/supply-chain-poc.yaml}
exec > >(sed -u "s#$HOME#~#g" | tee "$J") 2>&1
echo "# u24-reprise-openbao.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ) ; $(git -C "$here" rev-parse --short=8 HEAD)"
echo "## 1. journaux des étapes de la 08 dans ${D#"$here"/}"
[ ! -e "$D" ] || { echo "KO   $D existe déjà" >&2; exit 1; }
mkdir -p "$D"
export RESULTATS=$D
echo "## 2. et 3. descellement puis contrôle de la clé chains ($(date -u +%H:%M:%SZ))"
mise run confiance:openbao -- deverrouiller controle
echo "## 4. TSA ($(date -u +%H:%M:%SZ))"
kubectl delete pod -n tsa -l app=timestamp-authority --wait=false </dev/null >/dev/null
kubectl rollout status -n tsa deployment/timestamp-authority --timeout=180s </dev/null
echo "## 5. Chains ($(date -u +%H:%M:%SZ))"
kubectl delete pod -n tekton-chains -l app.kubernetes.io/part-of=tekton-chains,app.kubernetes.io/component=controller --wait=true </dev/null >/dev/null
kubectl rollout status -n tekton-chains deployment/tekton-chains-controller --timeout=180s </dev/null
echo "## 6. témoin de la TSA ($(date -u +%H:%M:%SZ))"
mise run confiance:tsa -- temoin
echo "## charges non prêtes après la reprise"
for k in deploy sts ds; do
  kubectl get "$k" -A -o json </dev/null | jq -r --arg k "$k" '.items[] | {ns:.metadata.namespace, n:.metadata.name, v:(.spec.replicas // .status.desiredNumberScheduled // 0), p:(.status.readyReplicas // .status.numberReady // 0)} | select(.p < .v) | "\($k) \(.ns)/\(.n) : \(.p)/\(.v)"'
done
echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
