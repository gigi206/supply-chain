#!/usr/bin/env bash
# Brique 15, J7, retrait de l'essai. Accord du propriétaire : « Complément puis retrait », 04/12/2026 (21:10:37Z), sur la question
# « Je fais le complément S3 (3 voies de l'admin), puis le retrait complet ? ». Prédictions F1 à F9 : resultats/j7r-predictions.md.
#   avant     F1 lignes perdues de l'Alloy de sc-stockage ; F2 empreintes des rendus de K2 dans le cache face au passage 5
#   rook      cleanupPolicy, object store et comptes puis CephCluster supprimés pendant que l'opérateur tourne, attente des jobs de
#             nettoyage, /var/lib/rook relu (sudo) ; opérateur, rôles et comptes, CRD ; espace absent ; inventaire de K2 relu
#   politique pods-isolation reposée depuis le fichier de la 08 (apply -f, politique prête), spec comparée, sélecteur absent
#   hosts     /etc/hosts de sc-stockage reposé depuis /etc/hosts.avant-k5 (sudo), empreinte 1f908d57…, copie retirée
#   disque    virsh detach-device --live --config, vdb absent de la VM, volume supprimé du pool
#   alloy     pods.alloy retiré de sc-stockage (sudo), validation, redémarrage d'Alloy ; plus de ligne de pod du nœud dans Loki
#   place     df de / sur sc-stockage (F9)
# Hors du retrait : dépôts amont/rook/ceph et amont/ceph/ceph de Zot, images décompressées sur le nœud.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/j7-retrait.sh avant rook politique hosts disque alloy place
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/j7r
K=$HOME/.cache/supply-chain-poc/15/k2
O8=$HOME/.cache/supply-chain-poc/08
ADM=$here/../08-trust-plane/politique/admission.yaml
GRAF=https://192.168.161.13:3001
NS=rook-ceph
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
SSH_OPTS=(-i "$O8/ssh/id_ed25519" -o UserKnownHostsFile="$O8/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
sur_stockage() { ssh "${SSH_OPTS[@]}" poc@192.168.161.13 "$@" </dev/null; }
k() { kubectl "$@" </dev/null; }
v() { virsh -c qemu:///system "$@" </dev/null; }
mkdir -p "$R" "$T"
ko=0
arret() { echo "ARRÊT : $*"; ko=1; }
verdict() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; ko=1; fi; }

loki_maintenant() { # expression instantanée à l'heure présente, somme des valeurs (comme la 17)
  local t body
  t=$(date -u +%s)000
  body=$(jq -nc --arg q "$1" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -sS -K - --max-time 30 --cacert "$O8/pki/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
    | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo "illisible"
}
perdues() { sur_stockage 'curl -s http://127.0.0.1:12345/metrics | grep -E "^loki_write_dropped_entries_total.*ingester_error" | awk "{print \$NF}"'; }

COMPARE=$(sed -n "/^COMPARE=\$(cat <<'PY'$/,/^PY$/p" "$here/k5-pose.sh" | sed '1d;$d')

etape_avant() {
  echo "## F1 : lignes perdues (ingester_error) de l'Alloy de sc-stockage : $(perdues) (15 933 perdues relevées à 21:01:30Z)"
  echo "## F2 : empreintes des rendus de K2 (cache) face au passage 5 (k2-deriver.log)"
  local f a b
  for f in crds common operator cluster objectstore; do
    a=$(sha256sum < "$K/$f.yaml" | cut -c1-16)
    b=$(grep -E "^  $f\.yaml : " "$R/k2-deriver.log" | grep -oE 'sha256 [0-9a-f]{16}' | cut -d' ' -f2)
    verdict "F2 $f.yaml" "$a" "$b"
  done
  [ "$ko" = 0 ] || arret "rendus de K2 changés depuis le passage 5"
}

attendre() { # libellé délai commande
  local nom=$1 delai=$2 debut; shift 2; debut=$(date +%s)
  until "$@"; do
    [ $(( $(date +%s) - debut )) -lt "$delai" ] || { echo "KO   $nom : délai de $delai s dépassé"; ko=1; return 1; }
    sleep 10
  done
  echo "OK   $nom après $(( $(date +%s) - debut )) s"
}
sans_store() { ! k -n "$NS" get cephobjectstore archive -o name >/dev/null 2>&1; }
sans_cluster() { ! k -n "$NS" get cephcluster archive -o name >/dev/null 2>&1; }
nettoyage_fini() {
  local n
  n=$(k -n "$NS" get jobs -o json 2>/dev/null | jq '[.items[] | select(.metadata.name | test("cleanup"))]')
  [ "$(jq 'length' <<< "$n")" -ge 1 ] && [ "$(jq '[.[] | select((.status.succeeded // 0) >= 1)] | length' <<< "$n")" = "$(jq 'length' <<< "$n")" ]
}
sans_espace() { ! k get namespace "$NS" -o name >/dev/null 2>&1; }

etape_rook() {
  echo "## cleanupPolicy, puis object store, comptes et CephCluster (opérateur en marche)"
  k -n "$NS" patch cephcluster archive --type merge -p '{"spec":{"cleanupPolicy":{"confirmation":"yes-really-destroy-data"}}}' | sed 's/^/  /'
  k delete -f "$K/objectstore.yaml" --ignore-not-found --wait=false | sed 's/^/  /'
  attendre "object store supprimé" 600 sans_store || return 1
  k delete -f "$K/cluster.yaml" --ignore-not-found --wait=false | sed 's/^/  /'
  attendre "CephCluster supprimé" 900 sans_cluster || return 1
  attendre "jobs de nettoyage terminés" 600 nettoyage_fini || { echo "  non bloquant ; jobs vus : $(k -n "$NS" get jobs -o json | jq -c '[.items[] | {nom: .metadata.name, reussis: (.status.succeeded // 0), echecs: (.status.failed // 0)}]')"; ko=0; }
  echo "  /var/lib/rook sur sc-stockage (sudo) : $(sur_stockage 'sudo sh -c "if [ -d /var/lib/rook ]; then echo \"présent, \$(find /var/lib/rook -mindepth 1 | wc -l) entrées\"; else echo absent; fi"')"
  echo "## opérateur, rôles et comptes, CRD"
  k delete -f "$K/operator.yaml" --ignore-not-found --wait=true --timeout=300s | sed 's/^/  /'
  k delete -f "$K/common.yaml" --ignore-not-found --wait=false | sed 's/^/  /'
  attendre "espace $NS absent" 600 sans_espace || echo "  phase de l'espace : $(k get namespace "$NS" -o jsonpath='{.status.phase}')"
  k delete -f "$K/crds.yaml" --ignore-not-found --wait=true --timeout=300s | sed 's/^/  /'
  echo "## F4 : inventaire de K2 (36 objets de portée cluster)"
  local reste=0 kind nom
  while read -r kind nom; do
    k get "$kind" "$nom" -o name >/dev/null 2>&1 && { echo "  reste : $kind $nom"; reste=$((reste + 1)); }
  done < "$K/inventaire-cluster.txt"
  verdict "F4 objets de l'inventaire restants" "$reste" 0
}

etape_politique() {
  local i
  yq 'select(.metadata.name == "pods-isolation")' "$ADM" | kubectl apply -f - | sed 's/^/  /'   # entrée standard lue : pas k()
  for i in $(seq 60); do
    [ "$(k get validatingpolicy pods-isolation -o jsonpath='{.status.conditionStatus.ready}' 2>/dev/null)" = true ] && break; sleep 1
  done; sleep 2
  yq -o=json 'select(.metadata.name == "pods-isolation")' "$ADM" > "$T/depot.json"
  k get validatingpolicy pods-isolation -o json > "$T/service.json"
  python3 -I -c "$COMPARE" "$T/depot.json" "$T/service.json" | tee "$T/f5.txt" | sed 's/^/  /'
  verdict "F5 spec égale au fichier de la 08" "$(head -1 "$T/f5.txt" | awk '{print $1}')" "égal"
  verdict "F5 sélecteur d'espace" "$(k get validatingpolicy pods-isolation -o json | jq -c '.spec.matchConstraints.namespaceSelector')" null
}

etape_hosts() {
  sur_stockage 'set -e
    [ -e /etc/hosts.avant-k5 ]
    sudo cp -p /etc/hosts.avant-k5 /etc/hosts
    echo "  sha256 de /etc/hosts : $(sha256sum < /etc/hosts | cut -c1-64)"
    sudo rm -f /etc/hosts.avant-k5
    echo "  copie retirée : $([ -e /etc/hosts.avant-k5 ] && echo non || echo oui) ; getent sc-stockage.poc.test : $(getent hosts sc-stockage.poc.test)"' | tee "$T/hosts.txt"
  verdict "F6 empreinte de /etc/hosts" "$(grep -oE '[0-9a-f]{64}' "$T/hosts.txt" | head -1 | cut -c1-8)" 1f908d57
}

etape_disque() {
  v detach-device sc-stockage "$here/rook/disque-osd.xml" --live --config 2>&1 | sed 's/^/  /'
  sleep 3
  v domblklist sc-stockage | sed 's/^/  /'
  verdict "F7 vdb dans la configuration de la VM" "$(v domblklist sc-stockage | awk '{print $1}' | grep -cx vdb)" 0
  verdict "F7 vdb vu dans la VM" "$(sur_stockage 'lsblk -dno NAME | grep -cx vdb')" 0
  v vol-delete --pool supply-chain-poc sc-stockage-rook-osd.qcow2 2>&1 | sed 's/^/  /'
  verdict "F7 volume dans le pool" "$(v vol-list supply-chain-poc | grep -c sc-stockage-rook-osd)" 0
}

etape_alloy() {
  echo "  témoin avant : lignes de pods de sc-stockage dans Loki sur 2 min : $(loki_maintenant 'sum(count_over_time({espace=~".+", noeud="sc-stockage"}[2m]))')"
  sur_stockage 'set -e
    sudo rm -f /etc/alloy/config/pods.alloy
    sudo /usr/local/bin/alloy validate /etc/alloy/config >/dev/null 2>&1 && echo "  configuration valide"
    sudo systemctl restart alloy; sleep 5
    echo "  Alloy actif : $(systemctl is-active alloy) ; pods.alloy présent : $(sudo test -e /etc/alloy/config/pods.alloy && echo oui || echo non)"'
  echo "  attente de 150 s"; sleep 150
  verdict "F8 lignes de pods de sc-stockage dans Loki sur la dernière minute" "$(loki_maintenant 'sum(count_over_time({espace=~".+", noeud="sc-stockage"}[1m]))')" 0
  echo "  lignes perdues (ingester_error) depuis le redémarrage : $(perdues)"
}

etape_place() {
  sur_stockage 'df -B1 --output=target,avail / | sed "s/^/  /"'
  echo "  (8 866 684 928 octets libres après K5 ; 13 326 442 496 après K4)"
}

for e in "$@"; do
  echo "# j7-retrait.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j7r-$e.log"
  ko=0
  "etape_$e" > "$T/sortie.txt" 2>&1
  sed "s#$HOME#~#g" "$T/sortie.txt" | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee -a "$R/j7r-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), échecs : $ko" | tee -a "$R/j7r-$e.log"
  [ "$ko" = 0 ] || break
done
