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
# Second pod, publier-fermeture (variante tache/publier-fermeture.yaml, qui garde bom.json) : il lit le PVC du premier et écrit dans Zot.
#   releve_publier  lecture seule : pods de publier-fermeture en service (copie du pod de référence dans
#                   ~/.cache/supply-chain-argo-l3/tache/pod2/service-pod.json), secret zot-fermetures (noms de clés seulement),
#                   règles d'admission et droits, images de l'étape et de place-scripts, dépôts de builds/fermetures/ (lecture
#                   anonyme), PVC et ConfigMap gardés, PipelineRuns récents de builds
#   admission_publier  rendu (tache.sh pod_publier), kubectl create --dry-run=server du pod ; manifeste prévu absent de Zot
#   essai_publier   ÉCRIT DANS ZOT, DÉFINITIVEMENT, sur accord (ACCORD=…) : crée le pod, attend, garde journaux et flux, supprime le
#                   pod, relit l'audit de Zot dans Loki, puis Zot depuis le poste quel que soit le code du pod : chaque digest
#                   connu (prévu, imprimé par le pas, PUT de l'audit) écrit ou non, couches, tags, catalogue. Plus de 6 min au
#                   pire : à lancer en arrière-plan
# Sortie sur stdout (journaux sous resultats/ par l'appelant) ; heures par date -u. Aucune valeur de secret n'est affichée
# (kubectl lit l'objet secret entier ; seuls les noms de clés sont imprimés).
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
O2=$C/pod2                                       # second pod
NOM_POD2=essai-publier-fermeture                 # tache.py NOM_POD2
DIGEST_PREVU=sha256:51a822e62ef19c9ab476f3de6ce50651c8837afe004e7537fc1f286151491235   # sbom.sh pod2 (resultats/sbom-pod2-1)
SIGNEE=$H/politique/taches/publier-fermeture.signee.yaml
ZOT=https://192.168.161.13:5000/v2
ACC='Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.oci.image.index.v1+json'
k() { kubectl "$@"; }
zot() { curl -sS --fail --cacert "$P/ca-poc.crt" -H "$ACC" "$ZOT/$1"; }   # lecture anonyme
zot_code() { curl -s -o /dev/null -w '%{http_code}' -I --cacert "$P/ca-poc.crt" -H "$ACC" "$ZOT/$1" || echo échec; }
audit_zot() { # motif debut(epoch) : écritures (ni GET ni HEAD) du journal d'audit de Zot dans Loki, client de contrôle de la 19b
  curl -sS --cacert "$P/ca-poc.crt" --cert "$P/controle.crt" --key "$HOME/.cache/supply-chain-poc/08/secrets/controle.key" -G \
    "https://192.168.161.13:3100/loki/api/v1/query_range" --data-urlencode "query={source=\"audit-zot\"} |= \"$1\"" \
    --data-urlencode "start=$2" --data-urlencode "limit=500" \
    | jq -r '.data.result[]?.values[]? | .[1] | fromjson? | select(.action != "GET" and .action != "HEAD") | "\(.time) \(.subject) \(.action) \(.object | sub("/blobs/uploads/[^?]*"; "/blobs/uploads/…")) \(.status)"' | sort
}
depot2() { jq -r '.spec.containers[0].env[] | select(.name == "DEPOT") | .value | sub("^sc-stockage\\.poc\\.test:5000/"; "")' "$O2/pod.json"; }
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

image_contenu() { # ref dossier [membre…] : layout OCI local de l'image (lecture anonyme de Zot), configuration, chemins utiles et
  # leurs cibles, applets de busybox ; sha256 de chaque membre nommé (binaire), tiré de la couche qui le porte
  local ref=$1 d=$2 m c l t z b x
  shift 2
  rm -rf -- "${d:?}"; mkdir -p "$d"
  mise exec -- oras cp --no-tty --from-ca-file "$P/ca-poc.crt" "$ref" --to-oci-layout "$d/l:i" > /dev/null
  m=$(jq -r '.manifests[0].digest' "$d/l/index.json" | sed 's/^sha256://')
  echo "manifeste $(jq -r .mediaType "$d/l/blobs/sha256/$m") ; digest sha256:$m"
  c=$(jq -r .config.digest "$d/l/blobs/sha256/$m" | sed 's/^sha256://')
  jq -c '.config | {User, Entrypoint, Cmd, WorkingDir, Env}' "$d/l/blobs/sha256/$c"
  for l in $(jq -r '.layers[].digest' "$d/l/blobs/sha256/$m" | sed 's/^sha256://'); do
    t=$(jq -r --arg l "sha256:$l" '.layers[] | select(.digest == $l) | .mediaType' "$d/l/blobs/sha256/$m")
    case $t in *zstd) z=--zstd ;; *gzip) z=-z ;; *) z= ;; esac
    echo "$z" > "$d/couche-${l:0:12}.z"
    tar $z -tvf "$d/l/blobs/sha256/$l" 2>/dev/null > "$d/couche-${l:0:12}.liste"
    echo "couche ${l:0:12} $t : $(wc -l < "$d/couche-${l:0:12}.liste") entrées ; liens vers busybox : $(grep -cE '( -> |link to )(/?busybox/busybox|bin/\[)$' "$d/couche-${l:0:12}.liste" || true)"
    grep -E '[0-9]{2}:[0-9]{2} (\./|/)?(busybox/(busybox|sh|base64|sha256sum|find|sed|sort|cut|cat|printf|touch)|bin/(busybox|sh|base64|sha256sum|find|sed|sort|cut|cat|printf|touch)|usr/local/bin/oras|tmp/|etc/passwd)( |$)' "$d/couche-${l:0:12}.liste" \
      | awk '{ $1=$2=$3=$4=$5=""; sub(/^ +/, ""); print "  " $0 }' || true   # couche sans chemin utile : rien
  done
  for x in "$@"; do
    b=$(grep -lE "[0-9]{2}:[0-9]{2} (\./|/)?${x}\$" "$d"/couche-*.liste | tail -1)   # la dernière couche qui le porte l'emporte
    [ -n "$b" ] || { echo "membre $x : absent"; continue; }
    l=$(basename "$b" .liste); l=${l#couche-}
    echo "membre $x : couche $l, sha256 $(tar $(cat "$d/couche-$l.z") -xOf "$d/l/blobs/sha256/$(ls "$d/l/blobs/sha256" | grep "^$l")" --wildcards "*$x" 2>/dev/null | sha256sum | cut -c1-64)"
  done
}

etape_releve_publier() {
  local p tr img ps
  mkdir -p "$O2"
  echo "## pods de publier-fermeture dans builds (tous)"
  k get pods -n builds -l tekton.dev/task=publier-fermeture -o json | jq -r '.items | sort_by(.metadata.creationTimestamp)[] | "\(.metadata.name) \(.status.phase) créé \(.metadata.creationTimestamp) pipelineRun=\(.metadata.labels["tekton.dev/pipelineRun"] // "-") nœud=\(.spec.nodeName // "-")"'
  echo "## pod de référence : publier-fermeture du PipelineRun f2-prefetch-1 (celui du pod de référence du premier pod)"
  p=$(k get pods -n builds -l tekton.dev/task=publier-fermeture,tekton.dev/pipelineRun=f2-prefetch-1 -o name | head -1)
  [ -n "$p" ] || { echo "KO   aucun pod de publier-fermeture pour f2-prefetch-1" >&2; exit 1; }
  k get -n builds "$p" -o json > "$O2/service-pod.json"
  echo "copie : ~/.cache/supply-chain-argo-l3/tache/pod2/service-pod.json, sha256 $(sha256sum < "$O2/service-pod.json" | cut -c1-16)"
  jq -r '"\(.metadata.name) \(.status.phase) créé \(.metadata.creationTimestamp) nœud \(.spec.nodeName)",
    "labels : \(.metadata.labels | to_entries | map(.key + "=" + .value) | join(" "))",
    "runtimeClassName=\(.spec.runtimeClassName // "-") serviceAccount=\(.spec.serviceAccountName) automount=\(.spec.automountServiceAccountToken | tojson) activeDeadlineSeconds=\(.spec.activeDeadlineSeconds) enableServiceLinks=\(.spec.enableServiceLinks) dnsPolicy=\(.spec.dnsPolicy) hostAliases=\(.spec.hostAliases // [] | tojson) nodeSelector=\(.spec.nodeSelector | tojson) tolerations=\(.spec.tolerations | map(select(.key == "zone")) | tojson)",
    "securityContext du pod : \(.spec.securityContext | tojson)",
    (.spec.initContainers[]?, .spec.containers[] | "conteneur \(.name) : image \(.image)",
       "    commande \((.command // []) + (.args // []) | join(" ") | .[0:220])",
       "    env \([.env[]?.name] | join(",")) ; ressources \(.resources | tojson) ; sc \(.securityContext | tojson)",
       "    montages \([.volumeMounts[]? | "\(.mountPath)\(if .readOnly then ":ro" else "" end)"] | join(" "))"),
    "volumes : \(.spec.volumes | map(.name + "(" + (if .secret then "secret " + .secret.secretName elif .configMap then "configMap " + .configMap.name elif .persistentVolumeClaim then "pvc " + .persistentVolumeClaim.claimName + (if .persistentVolumeClaim.readOnly then ",ro" else "" end) else (keys - ["name"] | join(",")) end) + ")") | join(" "))"' "$O2/service-pod.json"
  tr=$(jq -r '.metadata.labels["tekton.dev/taskRun"]' "$O2/service-pod.json")
  k get taskrun -n builds "$tr" -o json | jq -r '"TaskRun \(.metadata.name) : \(.status.conditions[0].reason) ; params \(.spec.params | map(.name + "=" + (.value | tostring)) | join(" ")) ; résultats \(.status.results // [] | map(.name + "=" + (.value | tostring)) | join(" "))"'
  echo "politiques de builds qui sélectionnent ce pod (ses labels complets) : $(selection "$(jq .metadata.labels "$O2/service-pod.json")")"
  echo "politiques de builds qui sélectionnent un pod au seul label tekton.dev/task=publier-fermeture : $(selection '{"tekton.dev/task": "publier-fermeture"}')"
  echo "## secret zot-fermetures (objet lu par kubectl ; seuls les noms de clés sont affichés)"
  k get secret -n builds zot-fermetures -o json | jq -r '"\(.metadata.name) : type \(.type), clés \(.data | keys | join(",")), créé \(.metadata.creationTimestamp)"'
  echo "pods de builds qui le montent, par tâche : $(k get pods -n builds -o json | jq -r '[.items[] | select(any(.spec.volumes[]?; .secret.secretName? == "zot-fermetures")) | .metadata.labels["tekton.dev/task"] // "sans label"] | group_by(.) | map("\(.[0])=\(length)") | join(" ")')"
  echo "## admission : politiques déployées dont une expression nomme un secret"
  k get validatingpolicies.policies.kyverno.io -o json | jq -r '.items[] | .metadata.name as $n | [(.spec.validations // [])[], (.spec.variables // [])[], (.spec.matchConditions // [])[] | .expression | select(test("secret"; "i"))] | select(length > 0) | "  \($n) : \(map(gsub("\\s+"; " ") | .[0:200]) | join(" | "))"'
  echo "## droits (SubjectAccessReview, rien d'écrit) : créer un pod dans builds ; lire le secret zot-fermetures"
  for a in "" system:serviceaccount:builds:build system:serviceaccount:tekton-pipelines:tekton-pipelines-controller; do
    echo "  ${a:-kubeconfig du poste} : pods/create $(k auth can-i create pods -n builds ${a:+--as=$a} 2>&1) ; secrets/get $(k auth can-i get secret/zot-fermetures -n builds ${a:+--as=$a} 2>&1)"
  done
  echo "## image de l'étape publier : tâche signée face au pod de référence"
  img=$(grep -oE 'sc-stockage\.poc\.test:5000/plateforme/outils-horodatage@sha256:[0-9a-f]{64}' "$SIGNEE" | sort -u)
  echo "tâche signée : $img ($(echo "$img" | wc -l) référence)"
  echo "pod de référence : $(jq -r '.spec.containers[] | select(.name == "step-publier") | .image' "$O2/service-pod.json") ; imageID $(jq -r '.status.containerStatuses[] | select(.name == "step-publier") | .imageID | sub(".*@"; "")' "$O2/service-pod.json")"
  image_contenu "${img/sc-stockage.poc.test/192.168.161.13}" "$O2/image-etape" busybox/busybox usr/local/bin/oras
  echo "binaires de la répétition (sbom_publie.py) : busybox $(sha256sum < /nix/store/md5ikacq7vzcr3xxx58i2miy4iz0dipj-busybox-static-x86_64-unknown-linux-musl-1.36.1/bin/busybox | cut -c1-64) ; oras de mise $(sha256sum < "$(mise exec -- which oras)" | cut -c1-64)"
  ps=$(jq -r '.spec.initContainers[] | select(.name == "place-scripts") | .image' "$O2/service-pod.json")
  echo "## image de place-scripts (pod de référence) : $ps"
  image_contenu "${ps/sc-stockage.poc.test/192.168.161.13}" "$O2/image-place"
  echo "## Zot : dépôts de builds/fermetures/ et leurs tags (lecture anonyme)"
  zot _catalog | jq -r '.repositories[]' | sort > "$O2/catalogue"
  echo "catalogue : $(wc -l < "$O2/catalogue") dépôts, dont $(grep -c '^builds/fermetures/' "$O2/catalogue") sous builds/fermetures/"
  for r in $(grep '^builds/fermetures/' "$O2/catalogue"); do
    echo "  $r : $(zot "$r/tags/list" | jq -r '(.tags // []) | "\(length) tags : \(sort | join(" ") | .[0:200])"')"
  done
  echo "## zot.json du dépôt (posé le 23/11 21:37:28 par stockage.sh, 8068 octets ; dernier changement du fichier : 1dd1b59e, 23/11 13:19:57 UTC)"
  echo "taille : $(wc -c < "$H/stockage/zot.json") octets"
  echo "clés de accessControl : $(jq -c '.http.accessControl | keys' "$H/stockage/zot.json") (aucune adminPolicy)"
  echo "règles qui accordent delete : $(jq '[.http.accessControl.repositories[] | .policies[]?, {actions: .anonymousPolicy} | select(.actions | index("delete"))] | length' "$H/stockage/zot.json")"
  jq -r '.http.accessControl.repositories | to_entries[] | select(.key == "builds/fermetures/**") | "builds/fermetures/** : anonyme \(.value.anonymousPolicy | join(",")) ; \(.value.policies | map("\(.users | join(",")) \(.actions | join(","))\(if .conditions then " si " + (.conditions | map(.expression) | join(" et ")) else "" end)") | join(" ; "))"' "$H/stockage/zot.json"
  jq -r '.storage | "stockage : gc \(.gc), gcDelay \(.gcDelay) ; rétention : \(.retention.policies | map("\(.repositories | join(",")) deleteUntagged=\(.deleteUntagged) deleteReferrers=\(.deleteReferrers)") | join(" ; "))"' "$H/stockage/zot.json"
  echo "## PVC et ConfigMap gardés par le premier pod"
  k get pvc -n builds "$NOM_PVC" -o json | jq -r '"\(.metadata.name) \(.status.phase) \(.status.capacity.storage) \(.spec.accessModes | join(",")) volume \(.spec.volumeName)"'
  k get pv "$(k get pvc -n builds "$NOM_PVC" -o jsonpath='{.spec.volumeName}')" -o json | jq -r '"volume : nœud \(.spec.nodeAffinity.required.nodeSelectorTerms[0].matchExpressions[0].values | join(","))"'
  echo "pods qui montent le PVC : $(k get pods -n builds -o json | jq -r --arg c "$NOM_PVC" '[.items[] | select(any(.spec.volumes[]?; .persistentVolumeClaim.claimName? == $c)) | .metadata.name] | join(" ") | if . == "" then "aucun" else . end')"
  echo "configmap/fermer-49f060449a : $(k get cm -n builds fermer-49f060449a -o jsonpath='{.immutable}' 2>&1)"
  echo "objet du second pod : pod $(k get pod -n builds "$NOM_POD2" -o name 2>/dev/null || echo absent)"
  echo "## PipelineRuns de builds créés depuis 2026-11-26T20:00:00Z (autres sessions)"
  k get pipelinerun -n builds -o json | jq -r '.items[] | select(.metadata.creationTimestamp > "2026-11-26T20:00:00Z") | "  \(.metadata.name) \(.status.conditions[0].reason // "-") \(.status.startTime // "-") → \(.status.completionTime // "-")"'
}

etape_admission_publier() {
  local c r q
  "$F/tache.sh" pod_publier
  echo "politiques de builds qui sélectionnent le second pod (ses labels) : $(selection "$(jq .metadata.labels "$O2/pod.json")")"
  c=0; k create --dry-run=server -f "$O2/pod.json" -o json > "$O2/pod.dry.json" 2> "$O2/pod.dry.err" || c=$?
  echo "pod : kubectl create --dry-run=server, code $c ; avertissements : $(grep -c . "$O2/pod.dry.err" || true)"
  sed 's/^/     /' "$O2/pod.dry.err"
  [ "$c" = 0 ] || exit "$c"
  echo "pod admis : volumes $(jq -r '[.spec.volumes[] | .name + "(" + (keys - ["name"] | join(",")) + ")"] | join(" ")' "$O2/pod.dry.json") ; jeton monté : $(jq '[.spec.volumes[] | select(.projected)] | length' "$O2/pod.dry.json")"
  q='{l: .metadata.labels, i: .spec.initContainers | map({name, image, command, env, resources, securityContext, volumeMounts}),
    c: .spec.containers | map({name, image, command, env, resources, securityContext, volumeMounts}), v: .spec.volumes}'
  cmp -s <(jq -S "$q" "$O2/pod.json") <(jq -S "$q | .v |= map(if .configMap then .configMap |= del(.defaultMode) elif .secret then .secret |= del(.defaultMode) else . end)" "$O2/pod.dry.json") \
    && echo "pod admis face au rendu (labels, conteneurs, volumes) : égal, hors defaultMode des volumes configMap et secret ($(jq -c '[.spec.volumes[] | (.configMap // .secret // empty) | .defaultMode]' "$O2/pod.dry.json"), défaut du serveur)" \
    || { echo "pod admis face au rendu : DIFFÉRENT"; diff <(jq -S "$q" "$O2/pod.json") <(jq -S "$q" "$O2/pod.dry.json") | cut -c1-200 || true; }
  echo "défauts du serveur : $(jq -c '.spec | {imagePullPolicy: [.initContainers[].imagePullPolicy, .containers[].imagePullPolicy], enableServiceLinks, dnsPolicy, priority, terminationGracePeriodSeconds}' "$O2/pod.dry.json")"
  r=$(depot2)
  echo "dépôt de publication : $r ; manifeste prévu $DIGEST_PREVU : HTTP $(zot_code "$r/manifests/$DIGEST_PREVU") (404 attendu : pas encore écrit)"
  echo "tags de $r : $(zot "$r/tags/list" | jq -c '.tags // [] | sort') ; catalogue : $(zot _catalog | jq '.repositories | length') dépôts"
  echo "hubble dans l'agent de sc-build : $(k -n kube-system exec "$(agent sc-build)" -c cilium-agent -- hubble observe --last 1 -o json 2>/dev/null | jq -r 'if .flow.verdict then "lisible (verdict du dernier flux du nœud : \(.flow.verdict))" else "illisible" end' | head -1)"
}

etape_essai_publier() {
  local ip="" ph="" t0 x r c tags0 cat0 m ds d e img
  [ -n "${ACCORD:-}" ] || { echo "KO   ACCORD absent : l'essai écrit dans Zot, définitivement" >&2; exit 2; }
  echo "accord du propriétaire : $ACCORD"
  [ -s "$O2/pod.dry.json" ] || { echo "KO   admission non jouée" >&2; exit 1; }
  ! k get -n builds "pod/$NOM_POD2" > /dev/null 2>&1 || { echo "KO   pod/$NOM_POD2 existe déjà" >&2; exit 1; }
  [ "$(k get pvc -n builds "$NOM_PVC" -o jsonpath='{.status.phase}')" = Bound ] || { echo "KO   PVC $NOM_PVC non lié" >&2; exit 1; }
  x=$(k get pods -n builds -o json | jq -r --arg c "$NOM_PVC" '[.items[] | select(any(.spec.volumes[]?; .persistentVolumeClaim.claimName? == $c)) | .metadata.name] | join(" ")')
  [ -z "$x" ] || { echo "KO   PVC monté par : $x" >&2; exit 1; }
  r=$(depot2)
  c=$(zot_code "$r/manifests/$DIGEST_PREVU")
  [ "$c" = 404 ] || { echo "KO   $r@$DIGEST_PREVU : HTTP $c avant l'essai (404 attendu)" >&2; exit 1; }
  tags0=$(zot "$r/tags/list" | jq -c '.tags // [] | sort'); cat0=$(zot _catalog | jq -c '.repositories | sort')
  echo "avant : $r@$DIGEST_PREVU HTTP $c ; tags $tags0 ; catalogue $(echo "$cat0" | jq length) dépôts"
  echo "rendu : pod $(sha256sum < "$O2/pod.json" | cut -c1-16)"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ); echo "pod créé à $t0"
  k create -f "$O2/pod.json"
  # À partir d'ici, aucune erreur de collecte n'arrête l'étape : elle va jusqu'à la suppression du pod, puis relit Zot.
  set +e +o pipefail
  for _ in $(seq 240); do   # au plus 4 min environ ; le pod a 900 s (activeDeadlineSeconds)
    x=$(k get pod -n builds "$NOM_POD2" -o jsonpath='{.status.podIP}' 2>/dev/null); [ -z "$x" ] || ip=$x
    ph=$(k get pod -n builds "$NOM_POD2" -o jsonpath='{.status.phase}' 2>/dev/null)
    case $ph in Succeeded|Failed) break ;; esac
    sleep 1
  done
  echo "fin de l'attente : $(date -u +%Y-%m-%dT%H:%M:%SZ), phase ${ph:--}, IP relevée ${ip:--}"
  k get pod -n builds "$NOM_POD2" -o json > "$O2/pod-fin.json"
  jq -r '"nœud \(.spec.nodeName)",
    (.status.initContainerStatuses[]?, .status.containerStatuses[]? | "conteneur \(.name) : \(.state | to_entries[0] | "\(.key) code=\(.value.exitCode // "-") raison=\(.value.reason // "-") \(.value.startedAt // "") → \(.value.finishedAt // "")") ; image \(.imageID | sub(".*@"; ""))")' "$O2/pod-fin.json"
  echo "## événements du pod"
  k get events -n builds --field-selector "involvedObject.name=$NOM_POD2" -o json | jq -r '.items | sort_by(.lastTimestamp // .eventTime) | .[] | "  \(.lastTimestamp // .eventTime) \(.type) \(.reason) : \(.message | .[0:200])"'
  echo "## journal du conteneur placer"
  k logs -n builds "$NOM_POD2" -c placer 2>&1 | sed 's/^/  | /'
  echo "## journal du conteneur step-publier"
  k logs -n builds "$NOM_POD2" -c step-publier > "$O2/step-publier.log" 2>&1
  sed 's/^/  | /' "$O2/step-publier.log"
  echo "## flux Hubble émis par ${ip:--} depuis $t0"
  [ -z "$ip" ] || flux "$(jq -r .spec.nodeName "$O2/pod-fin.json")" "$t0" "$ip" | sed 's/^/  /'
  k delete pod -n builds "$NOM_POD2" --wait=true --timeout=120s
  echo "pod supprimé : $(date -u +%Y-%m-%dT%H:%M:%SZ) ($(k get pod -n builds "$NOM_POD2" -o name 2>&1 | head -1)) ; PVC et ConfigMap gardés"
  echo "## journal d'audit de Zot dans Loki : écritures sur $r depuis $t0 (attente de l'expédition par Alloy, 60 s au plus)"
  for _ in $(seq 12); do
    x=$(audit_zot "/v2/$r/" "$(date -u -d "$t0" +%s)"); echo "$x" | grep -q '/manifests/sha256:' && break; sleep 5
  done
  echo "$x" | sed 's/^/  /'
  echo "lu à $(date -u +%Y-%m-%dT%H:%M:%SZ) : $(echo "$x" | grep -c . || true) écriture(s) ; sujets $(echo "$x" | awk 'NF {print $2}' | sort -u | paste -sd' ' -)"
  echo "## Zot après, relu depuis le poste en lecture anonyme (quel que soit le code du pod)"
  # Un manifeste sans tag n'apparaît ni dans tags/list ni dans le catalogue : chaque digest connu est relu, le prévu, ceux que
  # le pas a imprimés (IMAGE_DIGEST, index du layout) et ceux des PUT de manifeste de l'audit.
  ds=$( { echo "$DIGEST_PREVU"; sed -n 's/^après : résultat IMAGE_DIGEST : //p' "$O2/step-publier.log"
          grep -oE '"digest":"sha256:[0-9a-f]{64}"' "$O2/step-publier.log" | sed 's/^"digest":"//; s/"$//'
          echo "$x" | grep -oE '/manifests/sha256:[0-9a-f]{64}' | sed 's#^/manifests/##'; } | grep -xE 'sha256:[0-9a-f]{64}' | sort -u)
  e=""; img=$(sed -n 's/^après : résultat IMAGE_DIGEST : //p' "$O2/step-publier.log")
  echo "IMAGE_DIGEST rendu par le pas : ${img:-absent}"
  for d in $ds; do
    c=$(zot_code "$r/manifests/$d")
    echo "$r@$d : HTTP $c : $([ "$c" = 200 ] && echo ÉCRIT || echo 'non écrit') ; $([ "$d" = "$DIGEST_PREVU" ] && echo prévu || echo 'NON PRÉVU')"
    if [ "$c" = 200 ] && { [ -z "$e" ] || [ "$d" = "$img" ]; }; then e=$d; fi   # écrit : celui du pas l'emporte
  done
  if [ -n "$e" ]; then
    zot "$r/manifests/$e" > "$O2/manifeste.json"
    echo "manifeste relu ($e) : sha256:$(sha256sum < "$O2/manifeste.json" | cut -c1-64) ; artifactType $(jq -r .artifactType "$O2/manifeste.json") ; $(jq '.layers | length' "$O2/manifeste.json") couches"
    jq -r '.layers[] | "  \(.annotations["org.opencontainers.image.title"]) \(.digest | sub("^sha256:"; "")) \(.size) o"' "$O2/manifeste.json" | sort > "$O2/couches"
    grep -E '^  [^ ]+ [0-9a-f]{64}$' "$O2/step-publier.log" | awk '{print "  " $1 " " $2}' | sort > "$O2/pvc"
    cat "$O2/couches"
    cmp -s <(awk '{print $1, $2}' "$O2/couches") <(awk '{print $1, $2}' "$O2/pvc") && echo "couches = fichiers du PVC (chemin et sha256, liste du pas)" || echo "couches DIFFÉRENTES des fichiers du PVC"
  else echo "aucun manifeste écrit parmi les digests connus"; fi
  m=$(zot "$r/tags/list" | jq -c '.tags // [] | sort')
  echo "tags de $r : $m ($([ "$m" = "$tags0" ] && echo inchangés || echo CHANGÉS))"
  for d in $ds; do echo "  .sig/.att de ${d:0:19}… : $(echo "$m" | jq -r --arg h "sha256-${d#sha256:}" '[.[] | select(startswith($h))] | length')"; done
  echo "catalogue : $([ "$(zot _catalog | jq -c '.repositories | sort')" = "$cat0" ] && echo inchangé || echo CHANGÉ)"
  set -e -o pipefail
  [ "$ph" = Succeeded ]
}

etape_nettoyer() {
  [ -n "${ACCORD:-}" ] || { echo "KO   ACCORD absent : la suppression écrit dans le cluster" >&2; exit 2; }
  echo "accord du propriétaire : $ACCORD"
  k delete -n builds pvc "$NOM_PVC" --ignore-not-found --wait=true
  k delete -n builds configmap "$(cm_nom)" --ignore-not-found
}

[ $# = 1 ] && declare -F "etape_$1" > /dev/null || { sed -n '4,24p' "$0"; exit 2; }
date -u +%Y-%m-%dT%H:%M:%SZ
"etape_$1"
date -u +%Y-%m-%dT%H:%M:%SZ
