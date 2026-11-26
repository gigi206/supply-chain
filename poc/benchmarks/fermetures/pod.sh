#!/usr/bin/env bash
# Pod d'essai de prefetch-gomod (fermer.py, code 2c396824) dans le cluster, avant toute signature (levier (e) du 10/11/2026) : un pod
# nu de builds, car tekton-references (Deny) n'admet que des bundles signés. Rendu par tache.py pod (même script que le banc).
#   releve     lecture seule : espace builds, politiques réseau et d'admission, config-defaults, pod de la version 1 en service
#              (copie dans ~/.cache/supply-chain-argo-l3/tache/pod/service-pod.json), nœud de build, image d'outils dans Zot
#   miroir     lecture seule de Forgejo : miroir nu de workspace/sample-app (~/.cache/supply-chain-argo-l3/tache/forgejo), pour
#              tache.sh passage_forgejo (la prédiction du pod)
#   admission  rendu (tache.py pod), puis kubectl create --dry-run=server de chaque objet : rien n'est écrit ; hubble lisible
#   essai      ÉCRIT DANS LE CLUSTER, sur accord (ACCORD='<réponse du propriétaire>') : crée la ConfigMap du code, le PVC et le pod ;
#              attend la fin, garde l'état final, les journaux des conteneurs et les flux Hubble de l'IP du pod ; supprime le pod
#              (PVC et ConfigMap gardés pour le second pod, publier-fermeture)
#   nettoyer   sur accord : supprime par leur nom le PVC et la ConfigMap
# Sortie sur stdout (journaux sous resultats/ par l'appelant) ; heures par date -u.
set -euo pipefail
export LC_ALL=C
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
F=$(cd "$(dirname "$0")" && pwd)
B=$F/../../bricks
H=$B/08-trust-plane
P=$HOME/.cache/supply-chain-poc/08/pki
C=$HOME/.cache/supply-chain-argo-l3/tache
O=$C/pod
TETE=6391fd437f26696847041be3226bbbf633f55a2f   # tache.py TETE
NOM_POD=essai-prefetch-gomod                     # tache.py NOM_POD
NOM_PVC=essai-prefetch-gomod-sortie              # tache.py NOM_PVC
k() { kubectl "$@"; }
spec_depot() { k create --dry-run=client -f "$1" -o json | jq -S .spec; }
cm_nom() { jq -r .metadata.name "$O/configmap.json"; }
selection() { # labels (JSON) : politiques de builds qui sélectionnent un pod qui les porte (selecteurs.jq)
  { k get networkpolicy -n builds -o json; k get ciliumnetworkpolicy -n builds -o json; } \
    | jq -r -L "$H" --argjson l "$1" 'include "selecteurs"; .items[] | .kind //= "" | select(selectionne($l)) | nom' | sort | paste -sd' ' -
}
agent() { k -n kube-system get pods -l k8s-app=cilium --field-selector "spec.nodeName=$1" -o jsonpath='{.items[0].metadata.name}'; }
flux() { # nœud depuis ip : flux de Hubble émis par une IP de pod (comme bricks/03-deps-closure/prefetch.sh), comptés
  { k -n kube-system exec "$(agent "$1")" -c cilium-agent -- hubble observe --since "$2" --from-ip "$3" -o json 2>/dev/null || true; } \
    | jq -r '.flow | "\(.verdict) \(.IP.destination // "-"):\((.l4.TCP.destination_port // .l4.UDP.destination_port // "-") | tostring) \(.drop_reason_desc // "")"' \
    | sort | uniq -c | sort -rn
}

etape_releve() {
  echo "## cluster"
  k version -o json | jq -r '"serveur \(.serverVersion.gitVersion)"'
  k get nodes -o json | jq -r '.items[] | "\(.metadata.name) zone=\(.metadata.labels.zone // "-") prêt=\(.status.conditions[] | select(.type == "Ready") | .status) taints=\([.spec.taints[]? | "\(.key)=\(.value // ""):\(.effect)"] | join(","))"'
  echo "## espace builds"
  k get ns builds -o json | jq -r '.metadata.labels | to_entries[] | select(.key | startswith("pod-security")) | "\(.key)=\(.value)"'
  echo "LimitRange : $(k get limitrange -n builds -o name | paste -sd' ' -) ; ResourceQuota : $(k get resourcequota -n builds -o name | paste -sd' ' -)"
  k get sa -n builds build -o json | jq -r '"compte build : automountServiceAccountToken=\(.automountServiceAccountToken | tojson), secrets=\([.secrets[]?.name] | join(","))"'
  echo "## pods présents dans builds (hors terminés)"
  k get pods -n builds -o json | jq -r '.items[] | select(.status.phase != "Succeeded" and .status.phase != "Failed") | "\(.metadata.name) \(.status.phase) tâche=\(.metadata.labels["tekton.dev/task"] // "-") nœud=\(.spec.nodeName // "-")"'
  echo "pods terminés : $(k get pods -n builds --field-selector=status.phase=Succeeded -o name | wc -l) réussis, $(k get pods -n builds --field-selector=status.phase=Failed -o name | wc -l) échoués"
  echo "objets de l'essai : pod $(k get pod -n builds "$NOM_POD" -o name 2>/dev/null || echo absent), pvc $(k get pvc -n builds "$NOM_PVC" -o name 2>/dev/null || echo absent)"
  echo "## ConfigMaps"
  echo "fermer-* : $(k get cm -n builds -o name | grep -c '^configmap/fermer-' || true)"
  k get cm -n builds ca-poc -o json | jq -r '"ca-poc : clés \(.data | keys | join(","))"'
  cmp -s <(k get cm -n builds ca-poc -o jsonpath='{.data.ca\.crt}') "$P/ca-poc.crt" && echo "ca-poc/ca.crt = ~/.cache/supply-chain-poc/08/pki/ca-poc.crt" || echo "ca-poc/ca.crt DIFFÉRENT de la pki de l'hôte"
  echo "## réseau : prefetch-sortie, déployée face au dépôt"
  if k get ciliumnetworkpolicy -n builds prefetch-sortie > /dev/null 2>&1; then
    diff <(k get ciliumnetworkpolicy -n builds prefetch-sortie -o json | jq -S .spec) <(spec_depot "$H/politique/prefetch-sortie.yaml") > /dev/null \
      && echo "spec identique à 08-trust-plane/politique/prefetch-sortie.yaml" || { echo "spec DIFFÉRENTE :"; diff <(k get ciliumnetworkpolicy -n builds prefetch-sortie -o json | jq -S .spec) <(spec_depot "$H/politique/prefetch-sortie.yaml") || true; }
  else echo "prefetch-sortie ABSENTE"; fi
  echo "## réseau : builds-sans-internet, déployée face au dépôt"
  k get ciliumnetworkpolicy -n builds builds-sans-internet -o json | jq -r '"NotIn déployé : \(.spec.endpointSelector.matchExpressions[] | select(.key == "tekton.dev/task") | .values | join(","))"'
  diff <(k get ciliumnetworkpolicy -n builds builds-sans-internet -o json | jq -S .spec) <(spec_depot "$B/08c-durcissement/politiques/cilium-sortie/builds-sans-internet.yaml") > /dev/null \
    && echo "spec identique au dépôt" || { echo "spec différente du dépôt :"; diff <(k get ciliumnetworkpolicy -n builds builds-sans-internet -o json | jq -S .spec) <(spec_depot "$B/08c-durcissement/politiques/cilium-sortie/builds-sans-internet.yaml") || true; }
  echo "## réseau : politiques de builds qui sélectionnent un pod au label tekton.dev/task=prefetch-gomod (selecteurs.jq)"
  selection '{"tekton.dev/task": "prefetch-gomod"}'
  echo "toutes les politiques de builds : $( { k get networkpolicy -n builds -o name; k get ciliumnetworkpolicy -n builds -o name; } | sed 's#.*/##' | sort | paste -sd' ' -)"
  echo "politiques de cluster (Cilium) : $(k get ciliumclusterwidenetworkpolicy -o name | sed 's#.*/##' | sort | paste -sd' ' -)"
  k get ciliumclusterwidenetworkpolicy -o json | jq -r '.items[] | "  \(.metadata.name) : endpointSelector=\(.spec.endpointSelector // "-" | tojson) nodeSelector=\(.spec.nodeSelector // "-" | tojson)"'
  echo "## admission : Kyverno"
  for r in validatingpolicies.policies.kyverno.io imagevalidatingpolicies.policies.kyverno.io mutatingpolicies.policies.kyverno.io generatingpolicies.policies.kyverno.io clusterpolicies.kyverno.io policies.kyverno.io; do
    k get "$r" -A -o json 2>/dev/null | jq -r --arg r "${r%%.*}" '.items[] | "\($r) \(.metadata.namespace // "-")/\(.metadata.name) actions=\(.spec.validationActions // [.spec.validationFailureAction // "-"] | join(","))"' || true   # type absent : rien
  done
  echo "## admission : webhooks"
  k get validatingwebhookconfigurations -o name | sed 's#.*/##' | paste -sd' ' -
  k get mutatingwebhookconfigurations -o name | sed 's#.*/##' | paste -sd' ' -
  echo "## Tekton : config-defaults"
  k get cm -n tekton-pipelines config-defaults -o json | jq -r '.data | to_entries[] | select(.key != "_example") | "\(.key) :\n\(.value)"'
  echo "## pod de référence : version 1 de prefetch-gomod en service (Hermeto, params depot et commit), f2-prefetch-1-prefetch-pod"
  mkdir -p "$O"
  local p=pod/f2-prefetch-1-prefetch-pod
  if k get -n builds "$p" -o json > "$O/service-pod.json"; then
    echo "copie : ~/.cache/supply-chain-argo-l3/tache/pod/service-pod.json, sha256 $(sha256sum < "$O/service-pod.json" | cut -c1-16)"
    jq -r '"\(.metadata.name) \(.status.phase) créé \(.metadata.creationTimestamp) nœud \(.spec.nodeName)",
      "labels : \(.metadata.labels | to_entries | map(.key + "=" + .value) | join(" "))",
      "runtimeClassName=\(.spec.runtimeClassName // "-") serviceAccount=\(.spec.serviceAccountName) automount=\(.spec.automountServiceAccountToken | tojson) activeDeadlineSeconds=\(.spec.activeDeadlineSeconds) enableServiceLinks=\(.spec.enableServiceLinks) nodeSelector=\(.spec.nodeSelector | tojson) tolerations=\(.spec.tolerations | map(select(.key == "zone")) | tojson)",
      "securityContext du pod : \(.spec.securityContext | tojson)",
      (.spec.initContainers[]?, .spec.containers[] | "conteneur \(.name) : image \(.image | sub("@sha256:(?<d>.{12}).*"; "@\(.d)")) ressources \(.resources | tojson) sc \(.securityContext | tojson)"),
      "volumes : \(.spec.volumes | map(.name + "(" + (keys - ["name"] | join(",")) + ")") | join(" "))"' "$O/service-pod.json"
    echo "TaskRun : $(jq -r '.metadata.labels["tekton.dev/taskRun"]' "$O/service-pod.json")"
    echo "politiques de builds qui sélectionnent ce pod (ses labels complets) : $(selection "$(jq .metadata.labels "$O/service-pod.json")")"
  else echo "aucun"; fi
  echo "## stockage"
  k get storageclass -o json | jq -r '.items[] | "\(.metadata.name) défaut=\(.metadata.annotations["storageclass.kubernetes.io/is-default-class"] // "-") \(.provisioner) \(.volumeBindingMode) \(.reclaimPolicy)"'
  echo "PVC de builds : $(k get pvc -n builds -o name | wc -l) ; nommés essai-* : $(k get pvc -n builds -o name | grep -c '^persistentvolumeclaim/essai-' || true)"
  echo "## TaskRuns de prefetch-gomod présents"
  k get taskrun -n builds -l tekton.dev/task=prefetch-gomod -o json | jq -r '.items[] | "\(.metadata.name) \(.status.conditions[0].reason) \(.status.startTime) → \(.status.completionTime)"'
  echo "## nœud de build : capacité et demandes"
  for n in $(k get nodes -l zone=build -o name); do
    k describe "$n" | sed -n '/^Allocatable:/,/^System Info:/p' | grep -E '^\s+(cpu|memory|ephemeral-storage):' | head -3
    k describe "$n" | sed -n '/^Allocated resources:/,/^Events:/p' | grep -E '^\s+(cpu|memory)\s'
  done
  echo "## image d'outils du prefetch dans Zot (lecture anonyme depuis l'hôte)"
  mise exec -- oras manifest fetch --descriptor --ca-file "$P/ca-poc.crt" 192.168.161.13:5000/plateforme/outils-prefetch@sha256:68e0ae705de5a8f993f168d8252b3218d7d3ed76e704cf24d4414006aea7b8cc | jq -r '"\(.digest) \(.mediaType) \(.size) o"'
}

etape_miroir() {
  local m=$C/forgejo/sample-app.git g
  g() { HOME=$C/githome GIT_CONFIG_NOSYSTEM=1 /usr/bin/git "$@"; }
  mkdir -p "$C/githome" "$C/forgejo"
  rm -rf -- "${m:?}"
  g -c http.sslCAInfo="$P/ca-poc.crt" clone --quiet --mirror https://192.168.161.13:3000/workspace/sample-app.git "$m"
  echo "miroir : $(g -C "$m" for-each-ref --format='%(refname) %(objectname:short=12)' | paste -sd' ' -)"
  echo "$TETE : $(g -C "$m" cat-file -t "$TETE")"
  for f in go.mod go.sum; do
    a=$(g -C "$m" show "$TETE:$f" | sha256sum | cut -c1-64); b=$(sha256sum < "$F/../../sample-app/$f" | cut -c1-64)
    echo "$f à ${TETE:0:8} : ${a:0:16} ; poc/sample-app (dépôt du banc) : ${b:0:16} : $([ "$a" = "$b" ] && echo égaux || echo DIFFÉRENTS)"
  done
  echo "fichiers à ${TETE:0:8} : $(g -C "$m" ls-tree -r --name-only "$TETE" | wc -l)"
}

etape_admission() {
  local f c
  "$F/tache.sh" pod
  echo "ConfigMap : $(jq '[.data | to_entries[] | (.key | utf8bytelength) + (.value | utf8bytelength)] | add' "$O/configmap.json") octets de données (plafond d'un objet : 1 Mio)"
  echo "politiques de builds qui sélectionnent le pod d'essai (ses labels) : $(selection "$(jq .metadata.labels "$O/pod.json")")"
  for f in configmap pvc pod; do
    c=0; k create --dry-run=server -f "$O/$f.json" -o json > "$O/$f.dry.json" 2> "$O/$f.dry.err" || c=$?
    echo "$f : kubectl create --dry-run=server, code $c ; avertissements : $(grep -c . "$O/$f.dry.err" || true)"
    sed 's/^/     /' "$O/$f.dry.err"
  done
  echo "pod admis : volumes $(jq -r '[.spec.volumes[].name] | join(",")' "$O/pod.dry.json") ; jeton monté : $(jq '[.spec.volumes[] | select(.projected)] | length' "$O/pod.dry.json")"
  local q='{l: .metadata.labels, i: .spec.initContainers | map({name, image, command, env, resources, securityContext, volumeMounts}),
    c: .spec.containers | map({name, image, command, env, resources, securityContext, volumeMounts}), v: .spec.volumes}'
  cmp -s <(jq -S "$q" "$O/pod.json") <(jq -S "$q | .v |= map(if .configMap then .configMap |= del(.defaultMode) else . end)" "$O/pod.dry.json") \
    && echo "pod admis face au rendu (labels, conteneurs, volumes) : égal, hors defaultMode des volumes configMap ($(jq -c '[.spec.volumes[] | select(.configMap) | .configMap.defaultMode]' "$O/pod.dry.json"), défaut du serveur)" \
    || { echo "pod admis face au rendu : DIFFÉRENT"; diff <(jq -S "$q" "$O/pod.json") <(jq -S "$q" "$O/pod.dry.json") | cut -c1-200 || true; }
  echo "défauts du serveur : $(jq -c '.spec | {imagePullPolicy: [.initContainers[].imagePullPolicy, .containers[].imagePullPolicy], enableServiceLinks, dnsPolicy, priority, terminationGracePeriodSeconds}' "$O/pod.dry.json")"
  echo "hubble dans l'agent de sc-build : $(k -n kube-system exec "$(agent sc-build)" -c cilium-agent -- hubble observe --last 1 -o json 2>/dev/null | jq -r 'if .flow.verdict then "lisible (verdict du dernier flux du nœud : \(.flow.verdict))" else "illisible" end' | head -1)"
}

etape_essai() {
  local cm ip="" ph="" t0 x
  [ -n "${ACCORD:-}" ] || { echo "KO   ACCORD absent : l'essai écrit dans le cluster" >&2; exit 2; }
  echo "accord du propriétaire : $ACCORD"
  [ -s "$O/pod.dry.json" ] || { echo "KO   admission non jouée" >&2; exit 1; }
  cm=$(cm_nom)
  for x in "pod/$NOM_POD" "pvc/$NOM_PVC" "configmap/$cm"; do
    ! k get -n builds "$x" > /dev/null 2>&1 || { echo "KO   $x existe déjà" >&2; exit 1; }
  done
  echo "rendus : configmap $(sha256sum < "$O/configmap.json" | cut -c1-16), pvc $(sha256sum < "$O/pvc.json" | cut -c1-16), pod $(sha256sum < "$O/pod.json" | cut -c1-16)"
  k create -f "$O/configmap.json"
  k create -f "$O/pvc.json"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ); echo "pod créé à $t0"
  k create -f "$O/pod.json"
  # À partir d'ici, aucune erreur de collecte n'arrête l'étape : elle va toujours jusqu'à la suppression du pod.
  set +e +o pipefail
  for _ in $(seq 240); do   # au plus 4 min environ, sous la limite d'une commande au premier plan ; le pod a 900 s (activeDeadlineSeconds)
    x=$(k get pod -n builds "$NOM_POD" -o jsonpath='{.status.podIP}' 2>/dev/null); [ -z "$x" ] || ip=$x
    ph=$(k get pod -n builds "$NOM_POD" -o jsonpath='{.status.phase}' 2>/dev/null)
    case $ph in Succeeded|Failed) break ;; esac
    sleep 1
  done
  echo "fin de l'attente : $(date -u +%Y-%m-%dT%H:%M:%SZ), phase ${ph:--}, IP relevée ${ip:--}"
  k get pod -n builds "$NOM_POD" -o json > "$O/pod-fin.json"
  jq -r '"nœud \(.spec.nodeName)",
    (.status.initContainerStatuses[]?, .status.containerStatuses[]? | "conteneur \(.name) : \(.state | to_entries[0] | "\(.key) code=\(.value.exitCode // "-") raison=\(.value.reason // "-") \(.value.startedAt // "") → \(.value.finishedAt // "")") ; image \(.imageID | sub(".*@"; ""))")' "$O/pod-fin.json"
  echo "## événements du pod"
  k get events -n builds --field-selector "involvedObject.name=$NOM_POD" -o json | jq -r '.items | sort_by(.lastTimestamp // .eventTime) | .[] | "  \(.lastTimestamp // .eventTime) \(.type) \(.reason) : \(.message | .[0:200])"'
  echo "## journal du conteneur placer"
  k logs -n builds "$NOM_POD" -c placer 2>&1 | sed 's/^/  | /'
  echo "## journal du conteneur step-fermer"
  k logs -n builds "$NOM_POD" -c step-fermer 2>&1 | sed 's/^/  | /'
  echo "## flux Hubble émis par ${ip:--} depuis $t0 (liste vide ou destination manquante : PD8 non tenue)"
  [ -z "$ip" ] || flux "$(jq -r .spec.nodeName "$O/pod-fin.json")" "$t0" "$ip" | sed 's/^/  /'
  echo "## PVC"
  k get pvc -n builds "$NOM_PVC" -o json | jq -r '"\(.metadata.name) \(.status.phase) volume \(.spec.volumeName) \(.status.capacity.storage)"'
  k delete pod -n builds "$NOM_POD" --wait=true --timeout=120s
  echo "pod supprimé : $(date -u +%Y-%m-%dT%H:%M:%SZ) ($(k get pod -n builds "$NOM_POD" -o name 2>&1 | head -1)) ; gardés pour le second pod : pvc/$NOM_PVC, configmap/$cm"
  set -e -o pipefail
  [ "$ph" = Succeeded ]
}

etape_nettoyer() {
  [ -n "${ACCORD:-}" ] || { echo "KO   ACCORD absent : la suppression écrit dans le cluster" >&2; exit 2; }
  echo "accord du propriétaire : $ACCORD"
  k delete -n builds pvc "$NOM_PVC" --ignore-not-found --wait=true
  k delete -n builds configmap "$(cm_nom)" --ignore-not-found
}

[ $# = 1 ] && declare -F "etape_$1" > /dev/null || { sed -n '4,13p' "$0"; exit 2; }
date -u +%Y-%m-%dT%H:%M:%SZ
"etape_$1"
date -u +%Y-%m-%dT%H:%M:%SZ
