#!/usr/bin/env bash
# Buildah sous Kata, suite : la forme par RUN de sample-app (RUN --network=none --mount=type=bind,from=deps,...)
# est-elle acceptée par l'isolation chroot, et coupe-t-elle vraiment le réseau ? Prédictions : README.md, section
# « Forme par RUN ». Demande du propriétaire du 06/12/2026 : « Oui, mesure-le ».
# Deux pods Kata dans builds : r0 privilégié (témoin, chroot et oci), r1 root sans privilège (chroot direct, et chroot
# dans un espace utilisateur sous unshare --net, forme de Konflux). Trois Containerfile :
#   F1 : RUN --network=none --mount=type=bind,from=deps,target=/deps (forme de sample-app, brique 04 ligne 7)
#   F2 : RUN --network=none seul
#   F3 : RUN --mount=type=bind,from=deps,target=/deps seul (témoin réseau « ouvert » en série directe)
# deps est un contexte nommé (--build-context deps=<dossier>), comme pour sample-app. Pilote vfs, sans cache.
# Aucun hôte extérieur ; rien n'est signé ni publié ; les pods sont supprimés.
#
# Usage (racine du dépôt) : poc/benchmarks/buildah-kata/essai-run.sh
set -uo pipefail
export LC_ALL=C
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/buildah-kata
mkdir -p "$R" "$T"
J=$R/passage-run.log
NS=builds
IMAGE=sc-stockage.poc.test:5000/builds/builders/mock-rocky9@sha256:70f8c41245321494bb48ebc423514c72659dfb0f6cbeb8f6d797a41ebaf472ae   # construire-rpm.m1b.signee.yaml
BASE=sc-stockage.poc.test:5000/amont/rancher/mirrored-library-busybox@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f   # comme la 17
S=$HOME/.cache/supply-chain-poc/08/secrets
P=$HOME/.cache/supply-chain-poc/08/pki
GRAF=https://192.168.161.13:3001
ETIQUETTE=essai-buildah-kata-run

masque() { sed -u -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }
exec > >(masque | tee -a "$J") 2>&1

# serie.sh <mode> <isolations> : pull, puis F1 à F3 pour chaque isolation. En mode userns, la construction passe sous
# unshare --net (le pull garde le réseau).
SERIE='m=$1; isos=$2
echo "[$m] uid $(id -u) ; espace utilisateur $(readlink /proc/self/ns/user) ; uid_map $(tr -s " " < /proc/self/uid_map | tr "\n" "/")"
g="--root /w/$m-c --runroot /w/$m-run --storage-driver vfs --cgroup-manager cgroupfs --events-backend file"
podman $g pull -q "$BASE" > /w/$m-pull.out 2>&1; rc=$?
echo "RESULTAT [$m] pull code=$rc"
[ $rc = 0 ] || { tail -n 5 /w/$m-pull.out | sed "s/^/  | /"; exit 0; }
pre=""; [ $m = userns ] && pre="unshare --net"
for i in $isos; do
  for f in F1 F2 F3; do
    o=/w/$m-$i-$f.out
    $pre podman $g build --no-cache --isolation=$i --pull=never --build-arg BASE="$BASE" --build-context deps=/w/deps \
      -t essai-$(echo $f | tr A-Z a-z) -f /w/ctx/$f /w/ctx > $o 2>&1; b=$?
    echo "RESULTAT [$m] build isolation=$i forme=$f code=$b"
    grep -E "^preuve:" $o | sed "s/^/  | /"
    [ $b = 0 ] || tail -n 6 $o | sed "s/^/  | /"
  done
done'

MESURE='set -u
echo "debut $(date -u +%H:%M:%S)"
grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/self/status
podman --version
c=/etc/containers/certs.d/sc-stockage.poc.test:5000
mkdir -p "$c" /w/ctx /w/deps && cp /ca/ca.crt "$c/ca.crt"
echo "fermeture lue" > /w/deps/fichier
echo "source copiee" > /w/ctx/source
L="echo \"preuve: deps=\$(cat /deps/fichier 2>/dev/null || echo absent) ; src=\$(cat /src/source) ; reseau: \$(busybox nc -w 3 192.168.161.13 5000 < /dev/null > /dev/null 2>&1 && echo ouvert || echo ferme)\""
for f in F1 F2 F3; do
  case $f in
    F1) opt="--network=none --mount=type=bind,from=deps,target=/deps" ;;
    F2) opt="--network=none" ;;
    F3) opt="--mount=type=bind,from=deps,target=/deps" ;;
  esac
  printf "ARG BASE\nFROM \${BASE} AS build\nWORKDIR /src\nCOPY source .\nRUN %s %s\n" "$opt" "$L" > /w/ctx/$f
done
echo "Containerfile F1 :"; sed "s/^/  > /" /w/ctx/F1
printf "%s\n" "$SERIE" > /w/serie.sh
bash /w/serie.sh direct "$ISOS"
if [ "$USERNS" = 1 ]; then
  mkfifo -m 0644 /w/go
  unshare --user --mount bash -c "read x < /w/go; exec bash /w/serie.sh userns chroot" &
  p=$!
  moi=$(readlink /proc/self/ns/user)
  for k in $(seq 50); do [ "$(readlink /proc/$p/ns/user 2>/dev/null)" != "$moi" ] && break; sleep 0.1; done
  if [ "$(readlink /proc/$p/ns/user 2>/dev/null)" != "$moi" ] && kill -0 $p 2>/dev/null; then
    /usr/bin/printf "0 0 1\n1 100000 65536\n" > /proc/$p/uid_map; u=$?
    /usr/bin/printf "0 0 1\n1 100000 65536\n" > /proc/$p/gid_map; v=$?
    echo "RESULTAT [userns] correspondances uid_map code=$u gid_map code=$v"
    echo > /w/go
    wait $p; echo "RESULTAT [userns] serie code=$?"
  else
    wait $p; echo "RESULTAT [userns] unshare code=$? (aucun nouvel espace utilisateur)"
  fi
fi
echo "fin $(date -u +%H:%M:%S)"'

pod_json() { # nom contexte-json userns(0|1) isolations
  jq -n --arg n "$1" --argjson sc "$2" --arg u "$3" --arg isos "$4" --arg i "$IMAGE" --arg s "$MESURE" --arg serie "$SERIE" \
    --arg b "$BASE" --arg e "$ETIQUETTE" '
    {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"app.kubernetes.io/name": $e}},
     spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, enableServiceLinks: false,
       terminationGracePeriodSeconds: 5, runtimeClassName: "kata", nodeSelector: {zone: "build"},
       tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
       volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "1Gi"}}, {name: "ca", configMap: {name: "ca-poc"}}],
       containers: [{name: "essai", image: $i, command: ["bash", "-c", $s],
         env: [{name: "BASE", value: $b}, {name: "SERIE", value: $serie}, {name: "USERNS", value: $u}, {name: "ISOS", value: $isos}],
         securityContext: $sc,
         volumeMounts: [{name: "w", mountPath: "/w"}, {name: "ca", mountPath: "/ca", readOnly: true}],
         resources: {requests: {cpu: "100m", memory: "256Mi"}, limits: {cpu: "2", memory: "3Gi"}}}]}}' > "$T/$1.json"
}

ROOT='{"runAsUser":0,"runAsGroup":0,"runAsNonRoot":false'
declare -A CTX=(
  [r0-privilegie]="$ROOT,\"privileged\":true,\"allowPrivilegeEscalation\":true}"
  [r1-root]="$ROOT,\"privileged\":false,\"allowPrivilegeEscalation\":true}"
)
declare -A USERNS=([r0-privilegie]=0 [r1-root]=1)
declare -A ISOS=([r0-privilegie]="chroot oci" [r1-root]="chroot")
PODS=(r0-privilegie r1-root)

actifs() { kubectl get pipelineruns -n $NS -o json | jq '[.items[] | select(.status.completionTime == null)] | length'; }

echo "=== passage du $(date -u +%FT%TZ)"
for p in "${PODS[@]}"; do
  pod_json "$p" "${CTX[$p]}" "${USERNS[$p]}" "${ISOS[$p]}"
  if kubectl create --dry-run=server -f "$T/$p.json" > "$T/$p.dryrun" 2>&1; then echo "OK   admission (dry-run) $p"
  else echo "KO   admission (dry-run) $p : $(tail -n 2 "$T/$p.dryrun" | tr '\n' ' ')"; fi
done

for p in "${PODS[@]}"; do
  n=$(actifs)
  [ "$n" = 0 ] || { echo "KO   $n PipelineRun(s) actif(s) dans builds avant $p : arrêt"; break; }
  echo "--- $p : aucun PipelineRun actif ; contexte $(jq -c '.spec.containers[0].securityContext' "$T/$p.json") ; userns ${USERNS[$p]} ; isolations ${ISOS[$p]}"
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
  kubectl logs -n $NS "$p" > "$R/$p.log" 2>&1
  sed 's/^/     /' "$R/$p.log"
  kubectl delete pod -n $NS "$p" --ignore-not-found --wait=false > /dev/null
  if [ "$p" = r0-privilegie ] && ! grep -qE 'RESULTAT \[direct\] build isolation=oci forme=F1 code=0$' "$R/$p.log"; then
    echo "KO   le témoin (oci, F1, pod privilégié) n'a pas construit : la suite ne mesurerait rien, arrêt (cause à lire dans le journal du pod)"; break
  fi
done

sleep 60
t=$(date -u +%s)000
q='sum(count_over_time({espace="builds", pod=~"r[01]-.*"}[1h]))'
body=$(jq -nc --arg q "$q" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
l=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
  | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
  | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo illisible)
echo "Loki : $l lignes des pods r0 et r1 dans builds sur la dernière heure ; journaux locaux : $(cat "$R"/r[01]-*.log 2>/dev/null | wc -l) lignes"
echo "=== fin du passage $(date -u +%FT%TZ)"
