#!/usr/bin/env bash
# Buildah (moteur de podman build) en root non privilégié sous Kata : protocole et prédictions dans README.md.
# Demande du propriétaire du 06/12/2026 : « on peut mesurer buildah en root non privilégié sous Kata ».
# Pods d'essai dans builds (Kata) : témoin privilégié d'abord (arrêt s'il ne construit rien), puis root sans privilège,
# + SETFCAP, + SYS_ADMIN. Variante « userns » (forme de konflux-build-cli en root : unshare utilisateur + montage,
# root gardé, plage d'UID) dans p1 et p2. Aucun hôte extérieur : image et base tirées du Zot du PoC par digest.
# Rien n'est signé ni publié ; les pods sont supprimés.
#
# Usage (racine du dépôt) : poc/benchmarks/buildah-kata/essai.sh
set -uo pipefail
export LC_ALL=C
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/buildah-kata
mkdir -p "$R" "$T"
J=$R/passage.log
NS=builds
IMAGE=sc-stockage.poc.test:5000/builds/builders/mock-rocky9@sha256:70f8c41245321494bb48ebc423514c72659dfb0f6cbeb8f6d797a41ebaf472ae   # construire-rpm.m1b.signee.yaml
BASE=sc-stockage.poc.test:5000/amont/rancher/mirrored-library-busybox@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f   # comme la 17
S=$HOME/.cache/supply-chain-poc/08/secrets
P=$HOME/.cache/supply-chain-poc/08/pki
GRAF=https://192.168.161.13:3001
ETIQUETTE=essai-buildah-kata

masque() { sed -u -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }
exec > >(masque | tee -a "$J") 2>&1

# serie.sh <mode> : matrice (overlay, vfs) x (chroot, oci), racines /w/<mode>-*, sans cache de construction.
# oci : --network=none ; chroot : réseau du pod en série directe, unshare --net en série userns (forme de Konflux).
# TEMOIN_RESEAU n'est plus lu depuis le passage 3 : chroot en série directe sert de témoin « ouvert ».
SERIE='m=$1
echo "[$m] uid $(id -u) ; espace utilisateur $(readlink /proc/self/ns/user) ; uid_map $(tr -s " " < /proc/self/uid_map | tr "\n" "/")"
grep -E "^CapEff:" /proc/self/status | sed "s/^/[$m] /"
for d in overlay vfs; do
  g="--root /w/$m-c-$d --runroot /w/$m-run-$d --storage-driver $d --cgroup-manager cgroupfs --events-backend file"
  podman $g pull -q "$BASE" > /w/$m-pull-$d.out 2>&1; rc=$?
  echo "RESULTAT [$m] pull pilote=$d code=$rc"
  [ $rc = 0 ] || tail -n 5 /w/$m-pull-$d.out | sed "s/^/  | /"
  for i in chroot oci; do
    # Passage 3 : oci avec --network=none ; chroot sans option réseau (podman la refuse), sous unshare --net en userns.
    if [ $i = oci ]; then r=none; pre=""; n="--network=none"
    elif [ $m = userns ]; then r=unshare-net; pre="unshare --net"; n=""
    else r=pod; pre=""; n=""; fi
    if [ $rc != 0 ]; then echo "RESULTAT [$m] build pilote=$d isolation=$i reseau=$r code=saute"; continue; fi
    o=/w/$m-b-$d-$i.out
    $pre podman $g build --no-cache --isolation=$i $n --pull=never --build-arg BASE="$BASE" -t essai-$i -f /w/ctx/Containerfile /w/ctx > $o 2>&1; b=$?
    echo "RESULTAT [$m] build pilote=$d isolation=$i reseau=$r code=$b"
    grep -E "^preuve:" $o | sed "s/^/  | /"
    [ $b = 0 ] || tail -n 6 $o | sed "s/^/  | /"
    if [ $b != 0 ] && grep -q setrlimit $o; then
      # Passage 3 : reprise avec les limites dures lues dans le pod, pour séparer limite du pod et frontière de privilège.
      hu=$(ulimit -Hu); hn=$(ulimit -Hn); [ "$hu" = unlimited ] && hu=-1; [ "$hn" = unlimited ] && hn=-1
      $pre podman $g build --no-cache --isolation=$i $n --ulimit nproc=$hu:$hu --ulimit nofile=$hn:$hn --pull=never --build-arg BASE="$BASE" -t essai-$i -f /w/ctx/Containerfile /w/ctx > $o.ulimit 2>&1; b=$?
      echo "RESULTAT [$m] build-ulimit pilote=$d isolation=$i reseau=$r nproc=$hu nofile=$hn code=$b"
      grep -E "^preuve:" $o.ulimit | sed "s/^/  | /"
      [ $b = 0 ] || tail -n 6 $o.ulimit | sed "s/^/  | /"
    fi
  done
done'

# Script du pod : relevés, série directe, puis série dans un espace utilisateur (USERNS=1). Sort toujours en 0.
MESURE='set -u
echo "debut $(date -u +%H:%M:%S)"
echo "uid $(id -u)"
grep -E "^(CapEff|CapBnd|NoNewPrivs|Seccomp):" /proc/self/status
echo "uid_map $(tr -s " " < /proc/self/uid_map)"
echo "limites : nproc douce $(ulimit -Su) dure $(ulimit -Hu) ; nofile douce $(ulimit -Sn) dure $(ulimit -Hn)"
podman --version
echo "moteur buildah de podman : $(podman --root /w/info --runroot /w/info-run --cgroup-manager cgroupfs --events-backend file info --format "{{.Host.BuildahVersion}}" 2>&1 | tail -n 1)"
echo "unshare : $(unshare --version 2>&1) ; option --map-auto : $(unshare --help 2>&1 | grep -c -- --map-auto)"
c=/etc/containers/certs.d/sc-stockage.poc.test:5000
mkdir -p "$c" /w/ctx && cp /ca/ca.crt "$c/ca.crt"
cat > /w/ctx/Containerfile <<"FIN"
ARG BASE
FROM ${BASE}
RUN echo construit > /preuve && (busybox nc -w 3 192.168.161.13 5000 < /dev/null > /dev/null 2>&1 && echo ouvert || echo ferme) > /reseau
RUN echo "preuve: $(cat /preuve) ; reseau: $(cat /reseau)"
FIN
printf "%s\n" "$SERIE" > /w/serie.sh
bash /w/serie.sh direct
if [ "$USERNS" = 1 ]; then
  # Forme de konflux-build-cli en root (unshare --map-root-user --map-auto --mount), correspondances écrites à la main :
  # 0 -> 0, puis une plage de 65536 UID et GID. Le fils attend les correspondances, puis exec (capacités recalculées).
  mkfifo -m 0644 /w/go
  unshare --user --mount bash -c "read x < /w/go; exec bash /w/serie.sh userns" &
  p=$!
  moi=$(readlink /proc/self/ns/user)
  for k in $(seq 50); do [ "$(readlink /proc/$p/ns/user 2>/dev/null)" != "$moi" ] && break; sleep 0.1; done
  if [ "$(readlink /proc/$p/ns/user 2>/dev/null)" != "$moi" ] && kill -0 $p 2>/dev/null; then
    # Passage 3 : /usr/bin/printf (coreutils) écrit en un seul appel ; le printf intégré de bash en faisait deux (passage 2).
    /usr/bin/printf "0 0 1\n1 100000 65536\n" > /proc/$p/uid_map; u=$?
    /usr/bin/printf "0 0 1\n1 100000 65536\n" > /proc/$p/gid_map; v=$?
    echo "RESULTAT [userns] correspondances uid_map code=$u gid_map code=$v ; uid_map $(tr -s " " < /proc/$p/uid_map | tr "\n" "/") ; gid_map $(tr -s " " < /proc/$p/gid_map | tr "\n" "/")"
    echo > /w/go
    wait $p; echo "RESULTAT [userns] serie code=$?"
  else
    wait $p; echo "RESULTAT [userns] unshare code=$? (aucun nouvel espace utilisateur)"
  fi
fi
echo "fin $(date -u +%H:%M:%S)"'

pod_json() { # nom contexte-json userns(0|1) temoin-reseau(0|1) : pod d'essai dans $T/<nom>.json
  jq -n --arg n "$1" --argjson sc "$2" --arg u "$3" --arg tr "$4" --arg i "$IMAGE" --arg s "$MESURE" --arg serie "$SERIE" \
    --arg b "$BASE" --arg e "$ETIQUETTE" '
    {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"app.kubernetes.io/name": $e}},
     spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, enableServiceLinks: false,
       terminationGracePeriodSeconds: 5, runtimeClassName: "kata", nodeSelector: {zone: "build"},
       tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
       volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "1Gi"}}, {name: "ca", configMap: {name: "ca-poc"}}],
       containers: [{name: "essai", image: $i, command: ["bash", "-c", $s],
         env: [{name: "BASE", value: $b}, {name: "SERIE", value: $serie}, {name: "USERNS", value: $u}, {name: "TEMOIN_RESEAU", value: $tr}],
         securityContext: $sc,
         volumeMounts: [{name: "w", mountPath: "/w"}, {name: "ca", mountPath: "/ca", readOnly: true}],
         resources: {requests: {cpu: "100m", memory: "256Mi"}, limits: {cpu: "2", memory: "3Gi"}}}]}}' > "$T/$1.json"
}

ROOT='{"runAsUser":0,"runAsGroup":0,"runAsNonRoot":false'
declare -A CTX=(
  [p0-privilegie]="$ROOT,\"privileged\":true,\"allowPrivilegeEscalation\":true}"
  [p1-root]="$ROOT,\"privileged\":false,\"allowPrivilegeEscalation\":true}"
  [p2-setfcap]="$ROOT,\"privileged\":false,\"allowPrivilegeEscalation\":true,\"capabilities\":{\"add\":[\"SETFCAP\"]}}"
  [p3-sysadmin]="$ROOT,\"privileged\":false,\"allowPrivilegeEscalation\":true,\"capabilities\":{\"add\":[\"SYS_ADMIN\"]}}"
)
declare -A USERNS=([p0-privilegie]=0 [p1-root]=1 [p2-setfcap]=1 [p3-sysadmin]=0)
declare -A TEMOIN=([p0-privilegie]=1 [p1-root]=0 [p2-setfcap]=0 [p3-sysadmin]=0)
PODS=(p0-privilegie p1-root p2-setfcap p3-sysadmin)

actifs() { kubectl get pipelineruns -n $NS -o json | jq '[.items[] | select(.status.completionTime == null)] | length'; }

echo "=== passage du $(date -u +%FT%TZ)"
echo "image : $IMAGE"
echo "base  : $BASE"

# Admission : dry-run serveur des quatre pods.
for p in "${PODS[@]}"; do
  pod_json "$p" "${CTX[$p]}" "${USERNS[$p]}" "${TEMOIN[$p]}"
  if kubectl create --dry-run=server -f "$T/$p.json" > "$T/$p.dryrun" 2>&1; then echo "OK   admission (dry-run) $p"
  else echo "KO   admission (dry-run) $p : $(tail -n 2 "$T/$p.dryrun" | tr '\n' ' ')"; fi
done

# Pods, un par un ; le témoin d'abord.
for p in "${PODS[@]}"; do
  n=$(actifs)
  [ "$n" = 0 ] || { echo "KO   $n PipelineRun(s) actif(s) dans builds avant $p : arrêt"; break; }
  echo "--- $p : aucun PipelineRun actif ; contexte $(jq -c '.spec.containers[0].securityContext' "$T/$p.json") ; userns ${USERNS[$p]} ; témoin réseau ${TEMOIN[$p]}"
  kubectl delete pod -n $NS "$p" --ignore-not-found --wait=true > /dev/null
  d=$(date -u +%T)
  kubectl create -f "$T/$p.json" > /dev/null 2>"$T/$p.create" || { echo "KO   création de $p : $(tr '\n' ' ' < "$T/$p.create")"; continue; }
  ph=""; att=""
  for k in $(seq 300); do
    ph=$(kubectl get pod -n $NS "$p" -o jsonpath='{.status.phase}')
    case "$ph" in Succeeded|Failed) break ;; esac
    att=$(kubectl get pod -n $NS "$p" -o jsonpath='{.status.containerStatuses[0].state.waiting.reason}')
    case "$att" in ErrImagePull|ImagePullBackOff|CreateContainerError|CreateContainerConfigError|RunContainerError) break ;; esac
    sleep 2
  done
  echo "$p : phase $ph${att:+, attente $att}, début $d, fin $(date -u +%T)"
  kubectl get pod -n $NS "$p" -o json | jq -r '.status.containerStatuses[]? | "  état : \((.state // {}) | to_entries | map("\(.key) \(.value.reason // "-") code \(.value.exitCode // "-")") | join(", "))"'
  kubectl logs -n $NS "$p" > "$R/$p.log" 2>&1
  sed 's/^/     /' "$R/$p.log"
  kubectl delete pod -n $NS "$p" --ignore-not-found --wait=false > /dev/null
  if [ "$p" = p0-privilegie ] && ! grep -qE 'RESULTAT \[direct\] build .* code=0$' "$R/$p.log"; then
    echo "KO   le témoin privilégié n'a construit aucune image : les autres pods ne mesureraient rien, arrêt"; break
  fi
done

# Loki : lignes des pods vues par Grafana (compte auditeur), sur la dernière heure.
sleep 60
t=$(date -u +%s)000
q='sum(count_over_time({espace="builds", pod=~"p[0-3]-.*"}[1h]))'
body=$(jq -nc --arg q "$q" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
l=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
  | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
  | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo illisible)
echo "Loki : $l lignes des pods p0 à p3 dans builds sur la dernière heure ; journaux locaux : $(cat "$R"/p[0-3]-*.log 2>/dev/null | wc -l) lignes"
echo "=== fin du passage $(date -u +%FT%TZ)"
