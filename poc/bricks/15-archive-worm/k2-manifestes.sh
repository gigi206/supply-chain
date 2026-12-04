#!/usr/bin/env bash
# Brique 15, jalon K2, recadré hors cluster le 04/12/2026 (après « rook-ceph (Recommandé) », 19:30:50Z) : manifestes de l'essai par
# Rook rendus et contrôlés sur l'hôte. Rien n'est envoyé au cluster, à une VM ni à un hôte externe. Prédictions : resultats/k2-predictions.md.
#   deriver    crds, common et operator de Rook v1.21.3 tirés des blobs gardés par le relevé Rook (empreinte git comparée à
#              arbre.tsv, sha256 imprimés), modifiés par yq ; rook/*.yaml rendus (image de Ceph, disque) ; variante de pods-isolation
#              (sélecteur NotIn rook-ceph) tirée d'admission.yaml de la 08, non modifié ; règles de la 08c passées en Deny
#   controler  images, objets CSI, placement, limites, somme des limites, espaces, inventaire des objets de portée cluster (J7)
#   kyverno    CLI de Kyverno (mise) sur le pod de l'opérateur et sur deux témoins privilégiés à hostPath (rook-ceph, autre)
# Rendus dans ~/.cache/supply-chain-poc/15/k2 (hors git : le texte de Rook n'est pas recopié dans le dépôt).
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/k2-manifestes.sh deriver controler kyverno
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
J=$HOME/.cache/supply-chain-poc/15/jr
K=$HOME/.cache/supply-chain-poc/15/k2
ADM=$here/../08-trust-plane/politique/admission.yaml
DUR=$here/../08c-durcissement/politiques/kyverno/durcissement.yaml
ZOT=sc-stockage.poc.test:5000
# Manifestes linux/amd64 seuls (le nœud est en amd64 ; choix de la session annoncé avec la question de K3, 04/12/2026) ; aux
# passages 1 à 3, les digests des index (Rook 3956e9b9…, Ceph 4337ac8a…), journaux gardés sous k2-*-index*.log.
export IMAGE_ROOK=${IMAGE_ROOK:-$ZOT/amont/rook/ceph@sha256:bf09f463b8cdeaed8db300c277f9adce7220e573e1ad64cd61cbd1801e26d9bc}
export IMAGE_CEPH=${IMAGE_CEPH:-$ZOT/amont/ceph/ceph@sha256:b2f0255d0e2626473e72f2ded7e67dfaf546272f1c6fa699e1aaffce288b6e57}
DISQUE=${DISQUE:-/dev/disk/by-id/virtio-rook-osd-1}   # K4 (04/12/2026) : chemin stable du disque de série rook-osd-1
mkdir -p "$R" "$K/pods"
ko=0
verdict() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; ko=1; fi; }

etape_deriver() {
  local n p f b
  echo "yq : $(yq --version) ; kyverno : $(kyverno version 2>/dev/null | grep -m1 -i version)"
  echo "## blobs gardés de Rook"
  for n in crds common operator; do
    p=deploy/examples/$n.yaml; f=$J/fichiers/deploy_examples_$n.yaml
    b=$(awk -F'\t' -v p="$p" '$2 == p {print $1}' "$J/arbre.tsv")
    verdict "$p, empreinte git du blob" "$(git hash-object "$f")" "$b"
    echo "     sha256 $(sha256sum < "$f" | cut -c1-64)"
  done
  echo "## rendus"
  cp "$J/fichiers/deploy_examples_crds.yaml" "$K/crds.yaml"
  yq 'with(select(.kind == "Namespace"); .metadata.labels += {"pod-security.kubernetes.io/enforce": "privileged",
        "pod-security.kubernetes.io/audit": "privileged", "pod-security.kubernetes.io/warn": "privileged"})' \
    "$J/fichiers/deploy_examples_common.yaml" > "$K/common.yaml"
  yq 'select(.kind == "ConfigMap" or .kind == "Deployment") | select(.metadata.name != "rook-csi-operator-image-set-configmap")
      | with(select(.metadata.name == "rook-ceph-operator-config"); .data.ROOK_CREATE_CSI_OPERATOR_RESOURCES = "false")
      | with(select(.kind == "Deployment");
          .spec.template.spec.containers[0].image = strenv(IMAGE_ROOK)
          | (.spec.template.spec.containers[0].env[] | select(.name == "ROOK_CURRENT_NAMESPACE_ONLY")).value = "true"
          | .spec.template.spec.nodeSelector = {"zone": "stockage"}
          | .spec.template.spec.containers[0].resources = {"requests": {"cpu": "100m", "memory": "128Mi"},
                                                           "limits": {"cpu": "500m", "memory": "384Mi"}})' \
    "$J/fichiers/deploy_examples_operator.yaml" > "$K/operator.yaml"
  sed -e "s#@IMAGE_CEPH@#$IMAGE_CEPH#" -e "s#@DISQUE@#$DISQUE#" "$here/rook/cluster.yaml" > "$K/cluster.yaml"
  cp "$here/rook/objectstore.yaml" "$K/objectstore.yaml"
  yq 'select(.metadata.name == "pods-isolation")' "$ADM" > "$K/pods-isolation-origine.yaml"
  yq 'select(.metadata.name == "pods-isolation") | .spec.matchConstraints.namespaceSelector = {"matchExpressions":
        [{"key": "kubernetes.io/metadata.name", "operator": "NotIn", "values": ["rook-ceph"]}]}' "$ADM" > "$K/pods-isolation-rook.yaml"
  sed 's/^  validationActions: \[Audit\]$/  validationActions: [Deny]/' "$DUR" > "$K/durcissement-deny.yaml"
  for f in crds common operator cluster objectstore pods-isolation-origine pods-isolation-rook durcissement-deny; do
    echo "  $f.yaml : $(yq -N 'select(.kind != null) | .kind' "$K/$f.yaml" | wc -l) objets, sha256 $(sha256sum < "$K/$f.yaml" | cut -c1-16)…"
  done
  echo "## variante de pods-isolation face à l'origine (diff des rendus yq)"
  diff "$K/pods-isolation-origine.yaml" "$K/pods-isolation-rook.yaml" | sed 's/^/  /'
  echo "## actions de durcissement-deny : $(yq -N '.spec.validationActions[]' "$K/durcissement-deny.yaml" | sort | uniq -c | tr '\n' ' ')"
}

etape_controler() {
  local f
  echo "## N1 : images des rendus"
  yq -N '.. | select(tag == "!!map" and has("image")) | .image' "$K/operator.yaml" "$K/cluster.yaml" "$K/objectstore.yaml" \
    | grep -v '^null$' | sort -u > "$K/images.txt"
  sed 's/^/  /' "$K/images.txt"
  verdict "images hors de Zot ou sans digest" "$(grep -cvE "^$ZOT/.+@sha256:[0-9a-f]{64}$" "$K/images.txt")" 0
  verdict "noms d'autres registres dans operator.yaml rendu" "$(grep -cE 'docker\.io|quay\.io|registry\.k8s\.io|ghcr\.io' "$K/operator.yaml")" 0
  echo "## objets CSI"
  verdict "objets csi.ceph.io rendus" "$(yq -N 'select(.apiVersion == "csi.ceph.io/v1") | .kind' "$K/operator.yaml" | wc -l)" 0
  verdict "ROOK_CREATE_CSI_OPERATOR_RESOURCES" "$(yq -N 'select(.metadata.name == "rook-ceph-operator-config") | .data.ROOK_CREATE_CSI_OPERATOR_RESOURCES' "$K/operator.yaml")" false
  verdict "ROOK_ENABLE_DISCOVERY_DAEMON" "$(yq -N 'select(.metadata.name == "rook-ceph-operator-config") | .data.ROOK_ENABLE_DISCOVERY_DAEMON' "$K/operator.yaml")" false
  verdict "ROOK_CEPH_ALLOW_LOOP_DEVICES" "$(yq -N 'select(.metadata.name == "rook-ceph-operator-config") | .data.ROOK_CEPH_ALLOW_LOOP_DEVICES' "$K/operator.yaml")" false
  verdict "ROOK_CURRENT_NAMESPACE_ONLY" "$(yq -N 'select(.kind == "Deployment") | .spec.template.spec.containers[0].env[] | select(.name == "ROOK_CURRENT_NAMESPACE_ONLY") | .value' "$K/operator.yaml")" true
  echo "## placement"
  verdict "opérateur, nodeSelector" "$(yq -N -o=json -I=0 'select(.kind == "Deployment") | .spec.template.spec.nodeSelector' "$K/operator.yaml")" '{"zone":"stockage"}'
  verdict "cluster, placement.all" "$(yq -N -o=json -I=0 'select(.kind == "CephCluster") | .spec.placement.all.nodeAffinity.requiredDuringSchedulingIgnoredDuringExecution.nodeSelectorTerms[0].matchExpressions' "$K/cluster.yaml")" '[{"key":"zone","operator":"In","values":["stockage"]}]'
  verdict "passerelle, placement" "$(yq -N -o=json -I=0 'select(.kind == "CephObjectStore") | .spec.gateway.placement.nodeAffinity.requiredDuringSchedulingIgnoredDuringExecution.nodeSelectorTerms[0].matchExpressions' "$K/objectstore.yaml")" '[{"key":"zone","operator":"In","values":["stockage"]}]'
  verdict "stockage, useAllNodes et useAllDevices" "$(yq -N 'select(.kind == "CephCluster") | [.spec.storage.useAllNodes, .spec.storage.useAllDevices] | join(",")' "$K/cluster.yaml")" false,false
  echo "  stockage : $(yq -N -o=json -I=0 'select(.kind == "CephCluster") | .spec.storage.nodes' "$K/cluster.yaml")"
  echo "## N2 : limites"
  verdict "conteneurs de l'opérateur sans limite de CPU ou de mémoire" "$(yq -N 'select(.kind == "Deployment") | .spec.template.spec.containers[] | select((.resources.limits.cpu == null) or (.resources.limits.memory == null)) | .name' "$K/operator.yaml" | wc -l)" 0
  verdict "clés de ressources du cluster sans limite de CPU ou de mémoire" "$(yq -N 'select(.kind == "CephCluster") | .spec.resources | to_entries[] | select((.value.limits.cpu == null) or (.value.limits.memory == null)) | .key' "$K/cluster.yaml" | wc -l)" 0
  verdict "passerelle sans limite de CPU ou de mémoire" "$(yq -N 'select(.kind == "CephObjectStore" and ((.spec.gateway.resources.limits.cpu == null) or (.spec.gateway.resources.limits.memory == null))) | .metadata.name' "$K/objectstore.yaml" | wc -l)" 0
  # passage 1 : l'expression finissait par une chaîne littérale, imprimée par yq pour chacun des 3 documents (faux KO)
  echo "## N3 : somme des limites de mémoire des pods permanents (opérateur, mon, mgr, osd, passerelle)"
  { yq -N 'select(.kind == "Deployment") | "opérateur " + .spec.template.spec.containers[0].resources.limits.memory' "$K/operator.yaml"
    yq -N 'select(.kind == "CephCluster") | .spec.resources | to_entries[] | select(.key == "mon" or .key == "mgr" or .key == "osd") | .key + " " + .value.limits.memory' "$K/cluster.yaml"
    yq -N 'select(.kind == "CephObjectStore") | "passerelle " + .spec.gateway.resources.limits.memory' "$K/objectstore.yaml"; } > "$K/limites.txt"
  sed 's/^/  /' "$K/limites.txt"
  awk '{v=$2; sub(/Mi$/, "", v); t+=v} END {printf "  somme : %d Mio (%.2f Gio) ; disponible relevé par K1 : 4156 Mio\n", t, t/1024; exit !(t < 4156)}' "$K/limites.txt" \
    && echo "OK   somme sous 4156 Mio" || { echo "KO   somme au-dessus de 4156 Mio"; ko=1; }
  echo "## espace rook-ceph : étiquettes Pod Security du rendu (ajouté au passage 3)"
  verdict "étiquettes de l'espace" "$(yq -N -o=json -I=0 'select(.kind == "Namespace") | .metadata.labels' "$K/common.yaml")" \
    '{"pod-security.kubernetes.io/enforce":"privileged","pod-security.kubernetes.io/audit":"privileged","pod-security.kubernetes.io/warn":"privileged"}'
  echo "## écarts de rook/cluster.yaml à cluster-test.yaml de Rook, CephCluster (feuilles : chemin = valeur ; < exemple, > nôtre ; ajouté au passage 3)"
  for f in "$J/fichiers/deploy_examples_cluster-test.yaml" "$here/rook/cluster.yaml"; do
    yq -N 'select(.kind == "CephCluster") | .spec | .. | select(tag != "!!map" and tag != "!!seq") | (path | join(".")) + " = " + (. | tostring)' "$f" \
      | sort > "$K/feuilles-$(basename "$f")"
  done
  diff "$K/feuilles-deploy_examples_cluster-test.yaml" "$K/feuilles-cluster.yaml" | grep '^[<>]' | sed 's/^/  /'
  echo "## N4 : espaces des objets à espace"
  echo "  $(yq -N 'select(.metadata.namespace != null) | .metadata.namespace' "$K/common.yaml" "$K/operator.yaml" "$K/cluster.yaml" "$K/objectstore.yaml" | sort | uniq -c | tr '\n' ' ')"
  verdict "objets hors de rook-ceph" "$(yq -N 'select(.metadata.namespace != null and .metadata.namespace != "rook-ceph") | .metadata.name' "$K/common.yaml" "$K/operator.yaml" "$K/cluster.yaml" "$K/objectstore.yaml" | wc -l)" 0
  echo "## inventaire des objets de portée cluster (à retirer à J7, en plus de l'espace et de /var/lib/rook)"
  for f in crds common; do
    yq -N 'select(.kind == "CustomResourceDefinition" or .kind == "ClusterRole" or .kind == "ClusterRoleBinding" or .kind == "Namespace") | .kind + " " + .metadata.name' "$K/$f.yaml"
  done | sort | tee "$K/inventaire-cluster.txt" | sed 's/^/  /'
  echo "  total : $(wc -l < "$K/inventaire-cluster.txt") ; $(cut -d' ' -f1 "$K/inventaire-cluster.txt" | sort | uniq -c | tr '\n' ' ')"
}

pod_temoin() { # $1 = espace ; pod privilégié à hostPath, image dans Zot par digest, limites posées
  cat <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: temoin-privilegie
  namespace: $1
spec:
  serviceAccountName: temoin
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

cli() { # $1 = politiques (séparées par des espaces), $2 = ressource, $3 = fichier de valeurs ou vide ; imprime politique=résultat
  local v=() p
  [ -n "$3" ] && v=(--values-file "$3")
  # shellcheck disable=SC2086
  kyverno apply $1 --resource "$2" "${v[@]}" --policy-report --output-format json > "$K/cli.json" 2> "$K/cli.err" || true
  p=$(jq -r '[.results[]? // .[]?.results[]? | "\(.policy)=\(.result)"] | unique | join(" ")' "$K/cli.json" 2>/dev/null)
  # le nom de la règle du compte default porte le motif masqué par le journal : renommé pour garder la ligne
  echo "${p:-aucun résultat ; erreur : $(head -c 200 "$K/cli.err" | tr '\n' ' ')}" | sed 's/jeton-compte-default/regle-compte-default/g'
}

etape_kyverno() {
  local o=$K/pods-isolation-origine.yaml r=$K/pods-isolation-rook.yaml d=$K/durcissement-deny.yaml e
  yq 'select(.kind == "Deployment") | {"apiVersion": "v1", "kind": "Pod", "metadata": {"name": "rook-ceph-operator-essai",
      "namespace": "rook-ceph"}, "spec": .spec.template.spec}' "$K/operator.yaml" > "$K/pods/operateur.yaml"
  for e in rook-ceph autre; do
    pod_temoin "$e" > "$K/pods/temoin-$e.yaml"
    cat > "$K/pods/valeurs-$e.yaml" <<EOF
apiVersion: cli.kyverno.io/v1alpha1
kind: Values
namespaceSelector:
- name: $e
  labels:
    kubernetes.io/metadata.name: $e
EOF
  done
  echo "## N5 : pod de l'opérateur (variante de pods-isolation et règles de la 08c en Deny)"
  echo "  sans valeurs : $(cli "$r $d" "$K/pods/operateur.yaml" "")"
  echo "  avec valeurs : $(cli "$r $d" "$K/pods/operateur.yaml" "$K/pods/valeurs-rook-ceph.yaml")"
  echo "## N6 et N7 : témoins privilégiés à hostPath, politique d'origine puis variante"
  for e in autre rook-ceph; do
    echo "  $e, origine, sans valeurs : $(cli "$o" "$K/pods/temoin-$e.yaml" "")"
    echo "  $e, variante, sans valeurs : $(cli "$r" "$K/pods/temoin-$e.yaml" "")"
    echo "  $e, origine, avec valeurs : $(cli "$o" "$K/pods/temoin-$e.yaml" "$K/pods/valeurs-$e.yaml")"
    echo "  $e, variante, avec valeurs : $(cli "$r" "$K/pods/temoin-$e.yaml" "$K/pods/valeurs-$e.yaml")"
  done
}

for e in "$@"; do
  echo "# k2-manifestes.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/k2-$e.log"
  ko=0
  "etape_$e" > "$K/sortie.txt" 2>&1
  sed "s#$HOME#~#g" "$K/sortie.txt" | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee -a "$R/k2-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), contrôles en échec : $ko" | tee -a "$R/k2-$e.log"
done
