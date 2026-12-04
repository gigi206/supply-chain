#!/usr/bin/env bash
# Brique 15, jalon K1 : lecture groupée, rien d'écrit nulle part. Accord du propriétaire : « Lance », 04/12/2026 (17:24:58Z),
# sur la question « Je lance K1, la lecture groupée du cluster, de sc-stockage et des images ? ». Prédictions : resultats/k1-predictions.md.
#   cluster   kubectl get … -o json, champs choisis (jamais describe, ni objet de webhook entier, ni exec, apply, edit, delete) :
#             nœuds, pods de sc-stockage, espaces et Pod Security, politiques d'admission et leurs portées, filtres de Kyverno,
#             politiques réseau, quotas et plages de limites, présence de Rook
#   noeud     sc-stockage par ssh en lecture, sans sudo : mémoire, noyau, module rbd, disques, place libre, udev
#   images    oras 1.3.6 sans identifiants : docker.io/rook/ceph:v1.21.3 (descripteur, plateformes, referrers, étiquettes cosign,
#             manifeste amd64 et taille des couches, hôtes joints relevés par nom) ; quay.io/ceph/ceph:v20.2.5 (manifeste amd64, taille)
#   code      rook/rook à v1.21.3 par api.github.com (gh sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes
#             partent sous le compte GitHub du propriétaire) : privileged et hostPath dans les spécifications des pods d'OSD et de mon
#   Constantes reprises de 08-trust-plane/commun.sh (KUBECONFIG, IP, options ssh), sans charger ce fichier.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/k1-lecture.sh cluster noeud images code
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/k1
O=$HOME/.cache/supply-chain-poc/08
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
SSH_OPTS=(-i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
sur_stockage() { ssh "${SSH_OPTS[@]}" poc@192.168.161.13 "$@" </dev/null; }
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@" </dev/null; }
mkdir -p "$R" "$T/docker" "$T/fichiers"
printf '{}\n' > "$T/docker/config.json"
oras() { command oras "$@" --registry-config "$T/docker/config.json" </dev/null; }
kg() { kubectl get "$@" -o json </dev/null 2> "$T/kg.err" || echo "  (kubectl get $1 : $(head -c 160 "$T/kg.err" | tr '\n' ' '))" >&2; }

etape_cluster() {
  echo "## nœuds (nom, zone, taints, mémoire allouable et capacité)"
  kg nodes | jq -r '.items[] | "  \(.metadata.name)\tzone=\(.metadata.labels.zone // "-")\ttaints=\([.spec.taints[]? | "\(.key)=\(.value // ""):\(.effect)"] | join(","))\tallouable=\(.status.allocatable.memory)\tcapacité=\(.status.capacity.memory)\tnoyau=\(.status.nodeInfo.kernelVersion)"'
  echo "## pods de sc-stockage (espace/nom, demandes et limites de mémoire de ses conteneurs)"
  kubectl get pods -A --field-selector spec.nodeName=sc-stockage -o json </dev/null \
    | jq -r '.items[] | "  \(.metadata.namespace)/\(.metadata.name)\tdemandes=\([.spec.containers[].resources.requests.memory // "-"] | join(","))\tlimites=\([.spec.containers[].resources.limits.memory // "-"] | join(","))"'
  echo "## espaces et étiquettes Pod Security"
  kg namespaces | jq -r '.items[] | "  \(.metadata.name)\t\([.metadata.labels // {} | to_entries[] | select(.key | startswith("pod-security.kubernetes.io/")) | "\(.key | ltrimstr("pod-security.kubernetes.io/"))=\(.value)"] | join(","))"'
  echo "## politiques de Kyverno (ValidatingPolicy) : nom, actions, espaces visés ou exclus"
  kg validatingpolicies.policies.kyverno.io | jq -r '.items[] | "  \(.metadata.name)\t\(.spec.validationActions // [] | join(","))\t\(.spec.matchConstraints.namespaceSelector.matchExpressions // [] | map("\(.operator) \(.values | join(","))") | join(" ; "))"'
  echo "## autres politiques de Kyverno (ClusterPolicy) et politiques d'admission natives (noms)"
  kg clusterpolicies.kyverno.io | jq -r '.items[] | "  ClusterPolicy \(.metadata.name)"'
  kg validatingadmissionpolicies.admissionregistration.k8s.io | jq -r '.items[] | "  ValidatingAdmissionPolicy \(.metadata.name)"'
  echo "## filtres de ressources de Kyverno (ConfigMap kyverno, clé resourceFilters, entrées citant un espace)"
  kubectl -n kyverno get configmap kyverno -o json </dev/null 2>/dev/null | jq -r '.data.resourceFilters // "absente"' \
    | tr ']' '\n' | tr -d '[' | grep -E ',(kube-system|kyverno|\*|rook-ceph)[,]' | sed 's/^/  /' | head -20
  echo "## politiques réseau (espace/nom)"
  kg networkpolicies -A | jq -r '.items[] | "  NetworkPolicy \(.metadata.namespace)/\(.metadata.name)"'
  kg ciliumnetworkpolicies.cilium.io -A | jq -r '.items[] | "  CiliumNetworkPolicy \(.metadata.namespace)/\(.metadata.name)"'
  kg ciliumclusterwidenetworkpolicies.cilium.io | jq -r '.items[] | "  CiliumClusterwideNetworkPolicy \(.metadata.name)\tnodeSelector=\(.spec.nodeSelector != null)\tendpointSelector=\(.spec.endpointSelector // {} | tostring | .[0:80])"'
  echo "## quotas et plages de limites (espace/nom)"
  kg resourcequotas -A | jq -r '.items[] | "  ResourceQuota \(.metadata.namespace)/\(.metadata.name)"'
  kg limitranges -A | jq -r '.items[] | "  LimitRange \(.metadata.namespace)/\(.metadata.name)"'
  echo "## Rook : espace rook-ceph, ressources ceph.rook.io"
  echo "  espace rook-ceph : $(kubectl get namespace rook-ceph -o name </dev/null 2>/dev/null || echo absent)"
  echo "  CRD ceph.rook.io : $(kg crd | jq '[.items[] | select(.spec.group == "ceph.rook.io")] | length')"
}

etape_noeud() {
  sur_stockage 'set -u
    echo "## sc-stockage, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "noyau : $(uname -r)"
    echo "mémoire (free -m) :"; free -m | sed "s/^/  /"
    echo "module rbd : fichier $(/usr/sbin/modinfo -F filename rbd 2>&1 | head -1) ; chargé : $(grep -c "^rbd " /proc/modules)"
    echo "disques (lsblk) :"; lsblk -o NAME,SIZE,TYPE,FSTYPE | sed "s/^/  /"
    echo "place libre :"; df -h --output=target,size,avail / /var/lib /var/lib/rancher /var/lib/zot 2>&1 | sed "s/^/  /"
    echo "systemd-udevd : $(systemctl is-active systemd-udevd)"'
}

image() { # $1 = référence ; descripteur, plateformes, referrers, manifeste amd64 et taille des couches
  local d m
  oras manifest fetch --descriptor "$1" > "$T/desc.json" 2>&1
  jq -r '"  descripteur : \(.mediaType), \(.digest), \(.size) octets"' "$T/desc.json" 2>/dev/null || { sed 's/^/  /' "$T/desc.json" | head -3; return; }
  d=$(jq -r .digest "$T/desc.json")
  oras manifest fetch "${1%%:*}@$d" > "$T/index.json" 2>&1
  echo "  plateformes : $(jq -r '[.manifests[]?.platform | "\(.os)/\(.architecture)"] | join(", ")' "$T/index.json")"
  oras discover --format json "${1%%:*}@$d" > "$T/ref.json" 2>&1
  echo "  referrers OCI : $(jq -r '(.referrers // .manifests // []) | length' "$T/ref.json" 2>/dev/null || head -c 160 "$T/ref.json" | tr '\n' ' ')"
  m=$(jq -r '.manifests[]? | select(.platform.os == "linux" and .platform.architecture == "amd64") | .digest' "$T/index.json" | head -1)
  oras manifest fetch "${1%%:*}@$m" > "$T/amd64.json" 2>&1
  echo "  manifeste amd64 : $m ; couches : $(jq '.layers | length' "$T/amd64.json") ; taille des couches : $(jq '[.layers[].size] | add' "$T/amd64.json") octets"
}

etape_images() {
  echo "## docker.io/rook/ceph:v1.21.3"
  image docker.io/rook/ceph:v1.21.3
  oras repo tags docker.io/rook/ceph > "$T/etiquettes-rook.txt" 2> "$T/etiquettes-rook.err"
  echo "  étiquettes : $(wc -l < "$T/etiquettes-rook.txt") ; objets cosign (sha256-*, .sig, .att, .sbom) : $(grep -cE '^sha256-|\.(sig|att|sbom)$' "$T/etiquettes-rook.txt") ; erreur : $(head -c 160 "$T/etiquettes-rook.err" | tr '\n' ' ')"
  echo "  hôtes joints pour docker.io (noms seulement, d'après le mode débogage d'oras) :"
  command oras manifest fetch --descriptor --debug docker.io/rook/ceph:v1.21.3 --registry-config "$T/docker/config.json" </dev/null 2>&1 \
    | grep -oE 'https://[A-Za-z0-9.-]+' | sort -u | sed 's/^/    /'
  echo "## quay.io/ceph/ceph:v20.2.5"
  image quay.io/ceph/ceph:v20.2.5
}

etape_code() {
  local p b f
  echo "## rook/rook à v1.21.3 : privileged et hostPath dans les spécifications des pods (toutes les lignes)"
  for p in pkg/operator/ceph/cluster/osd/spec.go pkg/operator/ceph/cluster/mon/spec.go pkg/operator/ceph/controller/spec.go; do
    b=$(awk -F'\t' -v p="$p" '$2 == p {print $1}' "$HOME/.cache/supply-chain-poc/15/jr/arbre.tsv")
    f=$T/fichiers/$(printf '%s' "$p" | tr '/' '_')
    [ -n "$b" ] || { echo "  $p : absent de l'arbre gardé"; continue; }
    [ -s "$f" ] || gh api "repos/rook/rook/git/blobs/$b" --jq .content | base64 -d > "$f" 2>/dev/null
    [ -s "$f" ] || { echo "  $p : illisible"; continue; }
    echo "  $p ($(wc -l < "$f") lignes) : $(grep -ciE 'privileged|hostpath' "$f") lignes du motif"
    grep -n -iE 'privileged|hostpath' "$f" | cut -c1-200 | sed 's/^/    /'
  done
}

for e in "$@"; do
  echo "# k1-lecture.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/k1-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee -a "$R/k1-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/k1-$e.log"
done
