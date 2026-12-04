#!/usr/bin/env bash
# Brique 15, jalon K5 : pose de Rook dans le cluster. Accord du propriétaire : « Lance K5 », 04/12/2026 (20:16:38Z), sur la question
# « Je lance K5 : exclusion de politique, espace privileged et pose de Rook ? ». Prédictions A1 à A7 et plan : resultats/k5-predictions.md.
#   avant     pods-isolation en service comparée au fichier de la 08 (champs du dépôt seulement : les valeurs par défaut de l'API
#             ne comptent pas) ; arrêt si elles diffèrent ; Rook absent ; étiquette kubernetes.io/hostname de sc-stockage
#   variante  variante de pods-isolation (rendue par K2) appliquée comme la 08 pose ses politiques (kubectl apply -f, attente de
#             status.conditionStatus.ready, 2 s) ; espace rook-ceph (étiquettes Pod Security privileged) créé
#   temoin    pod privilégié à hostPath, compte default sans jeton monté, à blanc côté serveur : admis dans rook-ceph, refusé
#             dans bancc par pods-isolation (« test 4 ») ; arrêt sinon
#   pose      CRD (server-side), rôles et comptes, opérateur (attente), CephCluster (attente de la santé et de l'OSD),
#             CephObjectStore et comptes (attente) ; arrêt au premier refus d'admission, échec de tirage ou redémarrages répétés
#   lecture   pods, images, états, Events d'avertissement (raison, objet, classe du motif ; jamais le message), Secrets des comptes
#             (noms seuls), sc-stockage par ssh en lecture (mémoire, place)
#   retrait   NON LANCÉ par K5, sur accord à part : cleanupPolicy, ressources de Rook supprimées pendant que l'opérateur tourne,
#             puis opérateur, rôles, CRD, espace ; pods-isolation reposée depuis le fichier de la 08 et comparée
# Jamais describe, ni message d'Event, ni contenu de Secret ; journal de l'opérateur lu par motifs seulement, en cas d'échec.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/k5-pose.sh avant variante temoin pose lecture
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/k5
K=$HOME/.cache/supply-chain-poc/15/k2
O=$HOME/.cache/supply-chain-poc/08
ADM=$here/../08-trust-plane/politique/admission.yaml
NS=rook-ceph
IMAGE_CEPH=sc-stockage.poc.test:5000/amont/ceph/ceph@sha256:b2f0255d0e2626473e72f2ded7e67dfaf546272f1c6fa699e1aaffce288b6e57
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
SSH_OPTS=(-i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
sur_stockage() { ssh "${SSH_OPTS[@]}" poc@192.168.161.13 "$@" </dev/null; }
k() { kubectl "$@" </dev/null; }
mkdir -p "$R" "$T"
ko=0
arret() { echo "ARRÊT : $*"; ko=1; }

COMPARE=$(cat <<'PY'
import json, sys
depot, service = (json.load(open(f)) for f in sys.argv[1:3])
ecarts, defauts = [], []
def court(v):
    t = json.dumps(v, ensure_ascii=False, sort_keys=True); return t if len(t) <= 120 else t[:120] + '…'
def comparer(x, y, c):
    if isinstance(x, dict) and isinstance(y, dict):
        for k in sorted(set(x) | set(y)):
            if k not in y: ecarts.append(f'{c}.{k} : dans le dépôt seulement')
            elif k not in x: defauts.append(f'{c}.{k}')
            else: comparer(x[k], y[k], f'{c}.{k}')
    elif isinstance(x, list) and isinstance(y, list) and len(x) == len(y):
        for i, (u, v) in enumerate(zip(x, y)): comparer(u, v, f'{c}[{i}]')
    elif x != y: ecarts.append(f'{c} : dépôt {court(x)} ; en service {court(y)}')
comparer(depot.get('spec'), service.get('spec'), 'spec')
print(('égal' if not ecarts else 'DIFFÉRENT') + f' ({len(ecarts)} écart(s) ; champs ajoutés par l\'API, non comptés : {len(defauts)})')
for e in ecarts: print('     ' + e)
for d in defauts: print('     ajouté par l\'API : ' + d)
PY
)
comparer_isolation() { # fichier-du-dépôt (document pods-isolation) ; imprime égal ou DIFFÉRENT
  yq -o=json 'select(.metadata.name == "pods-isolation")' "$1" > "$T/depot.json"
  k get validatingpolicy pods-isolation -o json > "$T/service.json" || { echo "ABSENT"; return; }
  python3 -I -c "$COMPARE" "$T/depot.json" "$T/service.json"
}

attendre_politique() { local i
  for i in $(seq 60); do
    [ "$(k get validatingpolicy pods-isolation -o jsonpath='{.status.conditionStatus.ready}' 2>/dev/null)" = true ] && break; sleep 1
  done
  [ "$i" -lt 60 ] || { arret "pods-isolation jamais prête"; return 1; }
  sleep 2; echo "  politique prête après $i s (+2 s)"
}

classe() { # lit un message sur stdin, imprime sa classe sans le recopier
  local m; m=$(cat)
  case $m in
    *pods-isolation*|*"test 4"*) echo "pods-isolation" ;;
    *limites-obligatoires*|*"limites de mémoire"*) echo "limites-obligatoires" ;;
    *images-zot-par-digest*|*"image du Zot"*) echo "images-zot-par-digest" ;;
    *PodSecurity*|*"violates"*) echo "Pod Security" ;;
    *"compte default"*) echo "compte default" ;;
    *zone*) echo "politique de zone" ;;
    *quota*|*exceeded*) echo "quota" ;;
    "") echo "vide" ;;
    *) echo "autre" ;;
  esac
}

avertissements() { # Events d'avertissement de l'espace : raison, objet, classe du motif
  k -n "$NS" get events -o json > "$T/events.json" 2>/dev/null || return 0
  jq -r '.items[] | select(.type == "Warning") | [.reason, .involvedObject.kind, .involvedObject.name, (.count // 1 | tostring)] | @tsv' "$T/events.json" | sort | uniq > "$T/avert.tsv"
  local r ki n c i=0
  while IFS=$'\t' read -r r ki n c; do
    i=$((i + 1)); [ "$i" -le 30 ] || continue
    echo "  avertissement : $r ; $ki/$n ; $c fois ; classe : $(jq -r --arg r "$r" --arg n "$n" '[.items[] | select(.reason == $r and .involvedObject.name == $n) | .message][0] // ""' "$T/events.json" | classe)"
  done < "$T/avert.tsv"
  echo "  avertissements distincts : $(wc -l < "$T/avert.tsv")"
}

etat_pods() {
  k -n "$NS" get pods -o json > "$T/pods.json" 2>/dev/null
  jq -r '.items[] | "  \(.metadata.name)\t\(.status.phase)\t\(.spec.nodeName // "-")\tredémarrages \([.status.containerStatuses[]?.restartCount] | add // 0)\tattente \([.status.containerStatuses[]?, .status.initContainerStatuses[]? | .state.waiting.reason // empty] | unique | join(",") | if . == "" then "-" else . end)\tfin \([.status.containerStatuses[]? | .lastState.terminated.reason // empty] | unique | join(",") | if . == "" then "-" else . end)"' "$T/pods.json"
}

bloque() { # vrai si un pod est en échec de tirage, de configuration ou redémarre trop, ou si un contrôleur n'a pas pu créer un pod
  jq -e '[.items[] | (.status.containerStatuses[]?, .status.initContainerStatuses[]?) | select((.state.waiting.reason // "") | test("ErrImagePull|ImagePullBackOff|InvalidImageName|CreateContainerConfigError|CreateContainerError")) ] | length > 0' "$T/pods.json" >/dev/null 2>&1 && { echo "échec de tirage ou de création de conteneur"; return 0; }
  jq -e '[.items[] | .status.containerStatuses[]? | select(.restartCount >= 4)] | length > 0' "$T/pods.json" >/dev/null 2>&1 && { echo "redémarrages répétés"; return 0; }
  jq -e '[.items[] | .status.containerStatuses[]? | select((.lastState.terminated.reason // "") == "OOMKilled")] | length > 0' "$T/pods.json" >/dev/null 2>&1 && { echo "conteneur tué pour mémoire"; return 0; }
  k -n "$NS" get events -o json 2>/dev/null | jq -e '[.items[] | select(.reason == "FailedCreate")] | length > 0' >/dev/null 2>&1 && { echo "création de pod refusée (FailedCreate)"; return 0; }
  return 1
}

journal_operateur() {
  echo "  journal de l'opérateur, motifs d'erreur seulement (20 dernières lignes) :"
  k -n "$NS" logs deploy/rook-ceph-operator --tail=3000 2>/dev/null | grep -E ' E \||ERROR|failed|denied|forbidden|refus' | tail -20 \
    | cut -c1-220 | sed -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | sed 's/^/    /'
}

attendre() { # libellé délai-en-s commande-de-test ; surveille les blocages entre deux essais
  local nom=$1 delai=$2 debut b; shift 2; debut=$(date +%s)
  while :; do
    if "$@"; then echo "OK   $nom après $(( $(date +%s) - debut )) s"; return 0; fi
    etat_pods > /dev/null
    if b=$(bloque); then arret "$nom : $b après $(( $(date +%s) - debut )) s"; etat_pods; avertissements; journal_operateur; return 1; fi
    [ $(( $(date +%s) - debut )) -lt "$delai" ] || { arret "$nom : délai de $delai s dépassé"; etat_pods; avertissements; journal_operateur; return 1; }
    sleep 10
  done
}

operateur_pret() { [ "$(k -n "$NS" get deploy rook-ceph-operator -o jsonpath='{.status.availableReplicas}' 2>/dev/null)" = 1 ]; }
cluster_sain() {
  local h; h=$(k -n "$NS" get cephcluster archive -o jsonpath='{.status.ceph.health}' 2>/dev/null)
  [ "$h" = HEALTH_OK ] || [ "$h" = HEALTH_WARN ] || return 1
  [ "$(k -n "$NS" get pods -l app=rook-ceph-osd -o json 2>/dev/null | jq '[.items[] | select(.status.phase == "Running")] | length')" -ge 1 ]
}
store_pret() {
  [ "$(k -n "$NS" get cephobjectstore archive -o jsonpath='{.status.phase}' 2>/dev/null)" = Ready ] || return 1
  [ "$(k -n "$NS" get secrets -o json 2>/dev/null | jq '[.items[].metadata.name | select(test("^rook-ceph-object-user-archive-(ecrivain|administrateur)$"))] | length')" = 2 ]
}

etape_avant() {
  echo "kubectl : $(kubectl version --client -o json 2>/dev/null | jq -r .clientVersion.gitVersion) ; yq : $(yq --version | awk '{print $NF}')"
  echo "## A1 : pods-isolation en service face au fichier de la 08"
  comparer_isolation "$ADM" | tee "$T/a1.txt"
  head -1 "$T/a1.txt" | grep -q '^égal' || { arret "pods-isolation en service diffère du fichier de la 08"; return 1; }
  echo "## Rook absent"
  echo "  espace $NS : $(k get namespace "$NS" -o name 2>/dev/null || echo absent) ; CRD ceph.rook.io : $(k get crd -o json | jq '[.items[] | select(.spec.group == "ceph.rook.io")] | length')"
  [ "$(k get namespace "$NS" -o name 2>/dev/null)" = "" ] || { arret "espace $NS déjà présent"; return 1; }
  echo "## sc-stockage : kubernetes.io/hostname = $(k get node sc-stockage -o jsonpath='{.metadata.labels.kubernetes\.io/hostname}')"
}

etape_variante() {
  echo "## variante de pods-isolation (sélecteur NotIn rook-ceph)"
  k apply -f "$K/pods-isolation-rook.yaml" | sed 's/^/  /'
  attendre_politique || return 1
  echo "  sélecteur en service : $(k get validatingpolicy pods-isolation -o json | jq -c '.spec.matchConstraints.namespaceSelector')"
  echo "## espace $NS"
  yq 'select(.kind == "Namespace")' "$K/common.yaml" | kubectl apply -f - | sed 's/^/  /'   # entrée standard lue : pas k()
  echo "  étiquettes : $(k get namespace "$NS" -o json | jq -c '.metadata.labels | with_entries(select(.key | startswith("pod-security")))')"
}

temoin() { cat <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: temoin-k5
  namespace: $1
spec:
  serviceAccountName: default
  automountServiceAccountToken: false
  containers:
  - name: temoin
    image: $IMAGE_CEPH
    securityContext: {privileged: true}
    resources:
      limits: {cpu: 100m, memory: 64Mi}
    volumeMounts: [{name: dev, mountPath: /dev}]
  volumes:
  - name: dev
    hostPath: {path: /dev}
EOF
}

etape_temoin() {
  local e rc
  for e in "$NS" bancc; do
    temoin "$e" > "$T/temoin-$e.yaml"; rc=0
    k apply --dry-run=server -f "$T/temoin-$e.yaml" > "$T/temoin-$e.out" 2>&1 || rc=$?
    echo "  $e : code $rc ; classe du motif : $([ "$rc" = 0 ] && echo admis || classe < "$T/temoin-$e.out")"
  done
  grep -q 'created (server dry run)' "$T/temoin-$NS.out" || { arret "témoin refusé dans $NS"; return 1; }
  [ "$(classe < "$T/temoin-bancc.out")" = pods-isolation ] || { arret "témoin de bancc non refusé par pods-isolation"; return 1; }
  echo "OK   A2 : admis à blanc dans $NS, refusé dans bancc par pods-isolation"
}

etape_pose() {
  echo "## CRD (server-side), rôles et comptes, opérateur"
  k apply --server-side -f "$K/crds.yaml" > "$T/crds.out" 2>&1 || { arret "CRD : $(tail -1 "$T/crds.out" | cut -c1-200)"; return 1; }
  echo "  CRD : $(grep -c 'serverside-applied' "$T/crds.out") appliquées"
  k apply -f "$K/common.yaml" > "$T/common.out" 2>&1 || { arret "common : $(tail -1 "$T/common.out" | cut -c1-200)"; return 1; }
  echo "  common : $(wc -l < "$T/common.out") objets"
  k apply -f "$K/operator.yaml" > "$T/operator.out" 2>&1 || { arret "operator : $(tail -1 "$T/operator.out" | cut -c1-200)"; return 1; }
  sed 's/^/  /' "$T/operator.out"
  attendre "A3 opérateur prêt" 300 operateur_pret || return 1
  echo "## CephCluster"
  k apply -f "$K/cluster.yaml" | sed 's/^/  /'
  attendre "A5 cluster sain avec un OSD" 1200 cluster_sain || return 1
  echo "## CephObjectStore et comptes"
  k apply -f "$K/objectstore.yaml" | sed 's/^/  /'
  attendre "A6 object store prêt, Secrets des comptes" 900 store_pret || return 1
}

etape_lecture() {
  echo "## pods de $NS (nom, phase, nœud, redémarrages, attente, dernière fin)"
  etat_pods
  echo "## images des pods"
  jq -r '[.items[] | (.spec.containers[], .spec.initContainers[]?) | .image] | unique[] | "  " + .' "$T/pods.json"
  echo "## A7 : conteneurs tués pour mémoire : $(jq '[.items[] | .status.containerStatuses[]? | select((.lastState.terminated.reason // "") == "OOMKilled")] | length' "$T/pods.json")"
  echo "## CephCluster : $(k -n "$NS" get cephcluster archive -o json | jq -c '{phase: .status.phase, sante: .status.ceph.health, capacite: .status.ceph.capacity}')"
  echo "## CephObjectStore : $(k -n "$NS" get cephobjectstore archive -o json | jq -c '{phase: .status.phase}')"
  echo "## comptes S3 : $(k -n "$NS" get cephobjectstoreuser -o json | jq -c '[.items[] | {nom: .metadata.name, phase: .status.phase}]')"
  echo "## Secrets des comptes (noms seuls) : $(k -n "$NS" get secrets -o json | jq -r '[.items[].metadata.name | select(startswith("rook-ceph-object-user-"))] | join(", ")')"
  echo "## Events d'avertissement"; avertissements
  echo "## sc-stockage (ssh, lecture)"
  sur_stockage 'free -m | sed "s/^/  /"; df -B1 --output=target,avail / | sed "s/^/  /"; echo "  /var/lib/rook : $(du -sh /var/lib/rook 2>/dev/null | cut -f1 || echo illisible)"'
}

etape_retrait() { # NON LANCÉ par K5 : accord à part
  echo "## cleanupPolicy, puis ressources de Rook supprimées pendant que l'opérateur tourne"
  # --ignore-not-found : le retrait part aussi d'un état partiel (arrêt de K5 avant le CephCluster, 04/12/2026)
  k -n "$NS" get cephcluster archive -o name >/dev/null 2>&1 \
    && k -n "$NS" patch cephcluster archive --type merge -p '{"spec":{"cleanupPolicy":{"confirmation":"yes-really-destroy-data"}}}' | sed 's/^/  /'
  k delete -f "$K/objectstore.yaml" --ignore-not-found --wait=true --timeout=600s | sed 's/^/  /'
  k delete -f "$K/cluster.yaml" --ignore-not-found --wait=true --timeout=900s | sed 's/^/  /'
  echo "## opérateur, rôles et comptes, CRD, espace"
  k delete -f "$K/operator.yaml" --ignore-not-found --wait=true --timeout=300s | sed 's/^/  /'
  k delete -f "$K/common.yaml" --ignore-not-found --wait=true --timeout=600s | sed 's/^/  /'
  k delete -f "$K/crds.yaml" --ignore-not-found --wait=true --timeout=300s | sed 's/^/  /'
  echo "## pods-isolation reposée depuis le fichier de la 08"
  yq 'select(.metadata.name == "pods-isolation")' "$ADM" | kubectl apply -f - | sed 's/^/  /'   # entrée standard lue : pas k()
  attendre_politique || return 1
  comparer_isolation "$ADM"
  echo "  sélecteur en service : $(k get validatingpolicy pods-isolation -o json | jq -c '.spec.matchConstraints.namespaceSelector')"
  echo "  espace $NS : $(k get namespace "$NS" -o name 2>/dev/null || echo absent) ; CRD ceph.rook.io : $(k get crd -o json | jq '[.items[] | select(.spec.group == "ceph.rook.io")] | length')"
}

for e in "$@"; do
  echo "# k5-pose.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/k5-$e.log"
  ko=0
  "etape_$e" > "$T/sortie.txt" 2>&1
  sed "s#$HOME#~#g" "$T/sortie.txt" | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee -a "$R/k5-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), arrêts : $ko" | tee -a "$R/k5-$e.log"
  [ "$ko" = 0 ] || break
done
