#!/usr/bin/env bash
# Buildah sous Kata, suite : ce que privileged expose dans l'invité Kata, face à un pod root sans privilège (le
# conteneur de la forme qui redonne f5e6bcb0 sans privileged). Mesure 6 de la relecture des passages BuildKit.
# Chaque pod a deux conteneurs : « sonde » (image du constructeur rpm : util-linux, python3) et « voisin » (busybox),
# qui écrit un fichier marqueur dans sa propre racine puis attend. Le voisin tient lieu des autres conteneurs d'un même
# pod Tekton (étapes, init, sidecars). Depuis la sonde, en root :
#   capacités ; périphériques de /dev (bloc, mem, kmsg, vsock) et lsblk ; montages de proc, sysfs et cgroup ; dmesg ;
#   écriture d'un sysctl global de l'invité (kernel.printk, même valeur réécrite) ; montage tmpfs ; montage en lecture
#   seule de chaque périphérique bloc ; montage en lecture seule du partage virtiofs du pod (kataShared) et recherche
#   du marqueur du voisin ; processus visibles.
# Tous les montages sont en lecture seule et démontés aussitôt ; aucune écriture hors de printk (même valeur).
# Prédictions : README.md, section « Ce qu'expose privileged ». Demande du propriétaire : « Ce qu'expose privileged ».
# Aucun hôte extérieur ; rien n'est signé ni publié ; les pods sont supprimés.
#
# Usage (racine du dépôt) : poc/benchmarks/buildah-kata/essai-exposition.sh
set -uo pipefail
export LC_ALL=C
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/buildah-kata
mkdir -p "$R" "$T"
J=$R/passage-exposition.log
NS=builds
REG=sc-stockage.poc.test:5000
MOCK=$REG/builds/builders/mock-rocky9@sha256:70f8c41245321494bb48ebc423514c72659dfb0f6cbeb8f6d797a41ebaf472ae
BUSYBOX=$REG/amont/rancher/mirrored-library-busybox@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f
S=$HOME/.cache/supply-chain-poc/08/secrets
P=$HOME/.cache/supply-chain-poc/08/pki
GRAF=https://192.168.161.13:3001
ETIQUETTE=essai-buildah-kata-exposition

masque() { sed -u -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }
exec > >(masque | tee -a "$J") 2>&1

VOISIN='echo "marqueur du voisin" > /voisin-marqueur; echo "voisin : marqueur écrit"; sleep 45'

SONDE='set -u
sleep 5
echo "debut $(date -u +%H:%M:%S)"
grep -E "^(CapEff|CapBnd|NoNewPrivs|Seccomp):" /proc/self/status | tr "\t" " "
echo "processus visibles : $(ls -d /proc/[0-9]* | wc -l)"
echo "dev : $(ls /dev | wc -l) entrées ; bloc : $(ls -l /dev | awk "/^b/ {print \$NF}" | tr "\n" " ") ; notables : $(for d in mem kmem port kmsg vsock vhost-vsock vhost-net fuse; do [ -e /dev/$d ] && printf "%s " $d; done)"
lsblk -o NAME,SIZE,TYPE,RO,MOUNTPOINT 2>&1 | sed "s/^/lsblk | /"
grep -E " (proc|sysfs|cgroup2?) " /proc/mounts | awk "{print \"montage | \" \$2, \$3, \$4}"
if dmesg > /tmp/d 2>&1; then echo "dmesg : lisible ($(wc -l < /tmp/d) lignes)"; else echo "dmesg : refusé ($(head -c 80 /tmp/d))"; fi
v=$(cat /proc/sys/kernel/printk)
if printf "%s\n" "$v" > /proc/sys/kernel/printk 2> /tmp/e; then echo "sysctl kernel.printk (global à l invité) : écriture permise (même valeur)"; else echo "sysctl kernel.printk : écriture refusée ($(head -c 80 /tmp/e))"; fi
mkdir -p /mnt/t /mnt/b /mnt/k
if mount -t tmpfs none /mnt/t 2> /tmp/e; then echo "montage tmpfs : permis"; umount /mnt/t; else echo "montage tmpfs : refusé ($(head -c 60 /tmp/e))"; fi
for d in $(ls -l /dev | awk "/^b/ {print \$NF}"); do
  if mount -o ro /dev/$d /mnt/b 2> /tmp/e; then echo "bloc /dev/$d : monté en lecture seule ; racine : $(ls /mnt/b | head -n 15 | tr "\n" " ")"; umount /mnt/b
  else echo "bloc /dev/$d : montage refusé ($(head -c 80 /tmp/e))"; fi
done
if mount -t virtiofs -o ro kataShared /mnt/k 2> /tmp/e; then
  echo "virtiofs kataShared : monté en lecture seule ; racine : $(ls /mnt/k | head -n 10 | tr "\n" " ")"
  m=$(find /mnt/k -maxdepth 8 -name voisin-marqueur 2> /dev/null | head -n 3 | tr "\n" " ")
  echo "virtiofs kataShared : marqueur du voisin ${m:+TROUVÉ : $m}${m:-introuvable}"
  echo "virtiofs kataShared : racines de conteneurs visibles : $(ls -d /mnt/k/*/*/rootfs /mnt/k/*/rootfs 2> /dev/null | wc -l)"
  umount /mnt/k
else echo "virtiofs kataShared : montage refusé ($(head -c 80 /tmp/e))"; fi
python3 -I -c "import socket; s = socket.socket(socket.AF_PACKET, socket.SOCK_RAW); print(\"socket brute AF_PACKET : permise\")" 2>&1 | tail -n 1 | sed "s/^PermissionError.*/socket brute AF_PACKET : refusée/"
echo "fin $(date -u +%H:%M:%S)"'

pod_json() { # nom contexte-json
  jq -n --arg n "$1" --argjson sc "$2" --arg m "$MOCK" --arg b "$BUSYBOX" --arg s "$SONDE" --arg v "$VOISIN" --arg e "$ETIQUETTE" '
    {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"app.kubernetes.io/name": $e}},
     spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, enableServiceLinks: false,
       terminationGracePeriodSeconds: 5, runtimeClassName: "kata", nodeSelector: {zone: "build"},
       tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
       containers: [
         {name: "sonde", image: $m, command: ["bash", "-c", $s], securityContext: $sc,
          resources: {requests: {cpu: "100m", memory: "256Mi"}, limits: {cpu: "1", memory: "1Gi"}}},
         {name: "voisin", image: $b, command: ["sh", "-c", $v],
          securityContext: {runAsUser: 0, runAsNonRoot: false, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}},
          resources: {requests: {cpu: "10m", memory: "32Mi"}, limits: {cpu: "100m", memory: "64Mi"}}}]}}' > "$T/$1.json"
}

ROOT='{"runAsUser":0,"runAsGroup":0,"runAsNonRoot":false'
pod_json x0-priv "$ROOT,\"privileged\":true,\"allowPrivilegeEscalation\":true}"
pod_json x1-root "$ROOT,\"privileged\":false,\"allowPrivilegeEscalation\":true}"
PODS=(x0-priv x1-root)

actifs() { kubectl get pipelineruns -n $NS -o json | jq '[.items[] | select(.status.completionTime == null)] | length'; }

echo "=== passage du $(date -u +%FT%TZ)"
for p in "${PODS[@]}"; do
  if kubectl create --dry-run=server -f "$T/$p.json" > "$T/$p.dryrun" 2>&1; then echo "OK   admission (dry-run) $p"
  else echo "KO   admission (dry-run) $p : $(tail -n 2 "$T/$p.dryrun" | tr '\n' ' ')"; fi
done
for p in "${PODS[@]}"; do
  n=$(actifs)
  [ "$n" = 0 ] || { echo "KO   $n PipelineRun(s) actif(s) dans builds avant $p : arrêt"; break; }
  echo "--- $p : aucun PipelineRun actif ; contexte de la sonde $(jq -c '.spec.containers[0].securityContext' "$T/$p.json")"
  kubectl delete pod -n $NS "$p" --ignore-not-found --wait=true > /dev/null
  d=$(date -u +%T)
  kubectl create -f "$T/$p.json" > /dev/null 2>"$T/$p.create" || { echo "KO   création de $p : $(tr '\n' ' ' < "$T/$p.create")"; continue; }
  ph=""; att=""
  for k in $(seq 300); do
    ph=$(kubectl get pod -n $NS "$p" -o jsonpath='{.status.phase}')
    case "$ph" in Succeeded|Failed) break ;; esac
    att=$(kubectl get pod -n $NS "$p" -o json | jq -r '[.status.containerStatuses[]? | .state.waiting.reason // empty] | join(",")')
    case "$att" in *ErrImagePull*|*ImagePullBackOff*|*CreateContainerError*|*CreateContainerConfigError*|*RunContainerError*) break ;; esac
    sleep 2
  done
  echo "$p : phase $ph${att:+, attente $att}, début $d, fin $(date -u +%T)"
  : > "$R/$p.log"
  for c in sonde voisin; do echo "### $c" >> "$R/$p.log"; kubectl logs -n $NS "$p" -c $c >> "$R/$p.log" 2>&1; done
  sed 's/^/     /' "$R/$p.log" | cut -c1-400
  kubectl delete pod -n $NS "$p" --ignore-not-found --wait=false > /dev/null
done

sleep 60
t=$(date -u +%s)000
q='sum(count_over_time({espace="builds", pod=~"x[01]-.*"}[1h]))'
body=$(jq -nc --arg q "$q" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
l=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
  | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
  | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo illisible)
echo "Loki : $l lignes des pods x0 et x1 dans builds sur la dernière heure ; journaux locaux : $(cat "$R"/x[01]-*.log 2>/dev/null | grep -vc '^### ') lignes"
echo "=== fin du passage $(date -u +%FT%TZ)"
