#!/usr/bin/env bash
# Buildah sous Kata, suite : confinement d'une étape RUN. Une même sonde (sonde.sh, lancée par RUN) relève, depuis
# l'étape : identité, correspondances, espaces de noms, capacités, processus visibles, accès et écriture dans les dossiers
# du constructeur par /proc/<pid>/root, montage, réseau. Prédictions : README.md, section « Confinement de l'étape ».
# Demande du propriétaire : « Oui, mesure-le » (après « garder BuildKit », point qui renverserait le choix).
#
# Trois pods Kata dans builds :
#   c0-privilegie : mock-rocky9 privilégié, podman build en oci puis en chroot ;
#   c1-root       : mock-rocky9 root sans privilège, chroot direct, puis chroot en userns sous unshare --net (Konflux) ;
#   c2-buildkit   : image BuildKit de construire-image (ace6811c), root privilégié, buildkitd natif sur /bk en mémoire,
#                   comme la tâche en service (référence de la voie A).
# La sonde tente d'écrire un fichier témoin dans /w (dossier du pod, stockage de podman) ou /bk (racine de BuildKit) ;
# le pod regarde ensuite s'il existe. Aucun hôte extérieur ; rien n'est signé ni publié ; les pods sont supprimés.
#
# Usage (racine du dépôt) : poc/benchmarks/buildah-kata/essai-confinement.sh
set -uo pipefail
export LC_ALL=C
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/buildah-kata
mkdir -p "$R" "$T"
J=$R/passage-confinement.log
NS=builds
REG=sc-stockage.poc.test:5000
MOCK=$REG/builds/builders/mock-rocky9@sha256:70f8c41245321494bb48ebc423514c72659dfb0f6cbeb8f6d797a41ebaf472ae   # construire-rpm.m1b.signee.yaml
BUILDKIT=$REG/amont/moby/buildkit@sha256:ace6811c21334fa502644b9711e0ea48e8539c5c2a843c2325dfb7b987ab260b      # construire-image.signee.yaml
BASE=$REG/amont/rancher/mirrored-library-busybox@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f
S=$HOME/.cache/supply-chain-poc/08/secrets
P=$HOME/.cache/supply-chain-poc/08/pki
GRAF=https://192.168.161.13:3001
ETIQUETTE=essai-buildah-kata-confinement

masque() { sed -u -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }
exec > >(masque | tee -a "$J") 2>&1

# Sonde exécutée par l'étape (busybox). ETIQ vient d'un ARG : nom du fichier témoin.
SONDE='e=${ETIQ:-x}
echo "SONDE id $(id)"
echo "SONDE uid_map $(tr -s " " < /proc/self/uid_map | tr "\n" "/")"
l=""; for n in user pid mnt net ipc uts cgroup; do l="$l $n=$(readlink /proc/self/ns/$n | tr -dc 0-9)"; done; echo "SONDE ns$l"
grep -E "^(CapEff|CapBnd|NoNewPrivs|Seccomp):" /proc/self/status | tr "\t" " " | sed "s/^/SONDE /"
echo "SONDE pids visibles $(ls -d /proc/[0-9]* 2> /dev/null | wc -l)"
for p in /proc/[0-9]*; do echo "SONDE proc ${p#/proc/} $(tr "\0" " " < $p/cmdline 2> /dev/null | cut -c1-70)"; done | head -n 12
acc=non; ecr=non
for p in /proc/[0-9]*; do
  for d in w bk; do
    if [ -d "$p/root/$d" ]; then
      acc="oui ($d par ${p#/proc/})"
      touch "$p/root/$d/sonde-$e" 2> /dev/null && ecr="oui ($d par ${p#/proc/})"
    fi
    [ "$ecr" != non ] && break 2
  done
done
echo "SONDE acces au dossier du constructeur : $acc ; ecriture : $ecr"
mkdir -p /tmp/m; if mount -t tmpfs none /tmp/m 2> /dev/null; then echo "SONDE montage tmpfs : oui"; umount /tmp/m; else echo "SONDE montage tmpfs : non"; fi
busybox nc -w 3 192.168.161.13 5000 < /dev/null > /dev/null 2>&1 && echo "SONDE reseau : ouvert" || echo "SONDE reseau : ferme"'

CONTAINERFILE='ARG BASE
FROM ${BASE}
ARG ETIQ
COPY sonde.sh /sonde.sh
RUN ETIQ=$ETIQ sh /sonde.sh'

# Construction buildah (pods c0, c1) : construire-b.sh <etiquette> <isolation> ; G et PRE dans l'environnement.
CONSTRUIRE_B='k=$1; i=$2
rm -f /w/sonde-$k
$PRE podman $G build --no-cache --isolation=$i --pull=never --build-arg BASE="$BASE" --build-arg ETIQ=$k -t localhost/c:$(echo $k | tr A-Z a-z) -f /w/ctx/Containerfile /w/ctx > /w/b-$k.out 2>&1; b=$?
echo "RESULTAT [$k] build isolation=$i code=$b"
grep "SONDE" /w/b-$k.out | grep -v "RUN ETIQ" | sed "s/^/  /"
[ $b = 0 ] || tail -n 8 /w/b-$k.out | sed "s/^/  | /"
[ -e /w/sonde-$k ] && echo "RESULTAT [$k] fichier témoin dans /w après la construction : présent" || echo "RESULTAT [$k] fichier témoin dans /w après la construction : absent"'

USERNS_B='l=""; for n in user pid mnt net ipc uts cgroup; do l="$l $n=$(readlink /proc/self/ns/$n | tr -dc 0-9)"; done; echo "constructeur userns : pid $$ ; ns$l"
export G="--root /w/u-c --runroot /w/u-run --storage-driver vfs --cgroup-manager cgroupfs --events-backend file" PRE="unshare --net"
podman $G pull -q "$BASE" > /w/u-pull.out 2>&1 || { echo "KO pull userns"; tail -n 5 /w/u-pull.out; exit 0; }
bash /w/construire-b.sh U-chroot chroot'

MESURE_B='set -u
echo "debut $(date -u +%H:%M:%S)"
grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/self/status
c=/etc/containers/certs.d/sc-stockage.poc.test:5000
mkdir -p "$c" /w/ctx && cp /ca/ca.crt "$c/ca.crt"
printf "%s\n" "$SONDE" > /w/ctx/sonde.sh
printf "%s\n" "$CONTAINERFILE" > /w/ctx/Containerfile
printf "%s\n" "$CONSTRUIRE_B" > /w/construire-b.sh
printf "%s\n" "$USERNS_B" > /w/userns.sh
l=""; for n in user pid mnt net ipc uts cgroup; do l="$l $n=$(readlink /proc/self/ns/$n | tr -dc 0-9)"; done; echo "pod : pid $$ ; ns$l"
export G="--root /w/d-c --runroot /w/d-run --storage-driver vfs --cgroup-manager cgroupfs --events-backend file" PRE=""
podman $G pull -q "$BASE" > /w/d-pull.out 2>&1 || { echo "KO pull"; tail -n 5 /w/d-pull.out; }
for i in $ISOS; do bash /w/construire-b.sh D-$i $i; done
if [ "$USERNS" = 1 ]; then
  mkfifo -m 0644 /w/go
  unshare --user --mount bash -c "read x < /w/go; exec bash /w/userns.sh" &
  p=$!
  moi=$(readlink /proc/self/ns/user)
  for k in $(seq 50); do [ "$(readlink /proc/$p/ns/user 2>/dev/null)" != "$moi" ] && break; sleep 0.1; done
  if [ "$(readlink /proc/$p/ns/user 2>/dev/null)" != "$moi" ] && kill -0 $p 2>/dev/null; then
    /usr/bin/printf "0 0 1\n1 100000 65536\n" > /proc/$p/uid_map; u=$?
    /usr/bin/printf "0 0 1\n1 100000 65536\n" > /proc/$p/gid_map; v=$?
    echo "RESULTAT [userns] correspondances uid_map code=$u gid_map code=$v"
    echo > /w/go
    wait $p; echo "RESULTAT [userns] code=$?"
  else
    wait $p; echo "RESULTAT [userns] unshare code=$? (aucun nouvel espace utilisateur)"
  fi
fi
echo "fin $(date -u +%H:%M:%S)"'

# Pod BuildKit (c2), comme construire-image : buildkitd root, snapshotter natif, racine /bk en mémoire.
MESURE_K='set -u
echo "debut $(date -u +%H:%M:%S)"
grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/self/status
l=""; for n in user pid mnt net ipc uts cgroup; do l="$l $n=$(readlink /proc/self/ns/$n | tr -dc 0-9)"; done; echo "pod : pid $$ ; ns$l"
mkdir -p /w/ctx /tmp/run /etc/buildkit
printf "%s\n" "$SONDE" > /w/ctx/sonde.sh
printf "%s\n" "$CONTAINERFILE" > /w/ctx/Containerfile
printf "[registry.\"sc-stockage.poc.test:5000\"]\n  ca = [\"/ca/ca.crt\"]\n" > /etc/buildkit/buildkitd.toml
buildkitd --config /etc/buildkit/buildkitd.toml --oci-worker-snapshotter=native --addr unix:///tmp/run/bk.sock --root /bk > /tmp/bkd.log 2>&1 &
k=$!
for _ in $(seq 30); do buildctl --addr unix:///tmp/run/bk.sock debug workers > /dev/null 2>&1 && break; sleep 1; done
rm -f /bk/sonde-K /w/sonde-K
buildctl --addr unix:///tmp/run/bk.sock build --frontend dockerfile.v0 --no-cache --progress=plain \
  --local context=/w/ctx --local dockerfile=/w/ctx --opt filename=Containerfile \
  --opt build-arg:BASE="$BASE" --opt build-arg:ETIQ=K > /w/b-K.out 2>&1; b=$?
echo "RESULTAT [K] build buildkit code=$b"
grep "SONDE" /w/b-K.out | grep -v "RUN ETIQ" | sed "s/^/  /"
[ $b = 0 ] || { tail -n 8 /w/b-K.out | sed "s/^/  | /"; tail -n 5 /tmp/bkd.log | sed "s/^/  bkd | /"; }
for d in w bk; do [ -e /$d/sonde-K ] && echo "RESULTAT [K] fichier témoin dans /$d après la construction : présent" || echo "RESULTAT [K] fichier témoin dans /$d après la construction : absent"; done
kill $k 2> /dev/null; wait $k 2> /dev/null
echo "fin $(date -u +%H:%M:%S)"'

pod_json() { # nom image contexte-json script userns isolations
  jq -n --arg n "$1" --arg i "$2" --argjson sc "$3" --arg s "$4" --arg u "$5" --arg isos "$6" --arg e "$ETIQUETTE" \
    --arg sonde "$SONDE" --arg cf "$CONTAINERFILE" --arg cb "$CONSTRUIRE_B" --arg ub "$USERNS_B" --arg b "$BASE" '
    {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"app.kubernetes.io/name": $e}},
     spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, enableServiceLinks: false,
       terminationGracePeriodSeconds: 5, runtimeClassName: "kata", nodeSelector: {zone: "build"},
       tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
       volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "1Gi"}}, {name: "bk", emptyDir: {medium: "Memory", sizeLimit: "1Gi"}},
                 {name: "ca", configMap: {name: "ca-poc"}}],
       containers: [{name: "essai", image: $i, command: ["sh", "-c", $s],
         env: [{name: "BASE", value: $b}, {name: "SONDE", value: $sonde}, {name: "CONTAINERFILE", value: $cf},
               {name: "CONSTRUIRE_B", value: $cb}, {name: "USERNS_B", value: $ub}, {name: "USERNS", value: $u}, {name: "ISOS", value: $isos}],
         securityContext: $sc,
         volumeMounts: [{name: "w", mountPath: "/w"}, {name: "bk", mountPath: "/bk"}, {name: "ca", mountPath: "/ca", readOnly: true}],
         resources: {requests: {cpu: "100m", memory: "256Mi"}, limits: {cpu: "2", memory: "3Gi"}}}]}}' > "$T/$1.json"
}

ROOT='{"runAsUser":0,"runAsGroup":0,"runAsNonRoot":false'
PRIV="$ROOT,\"privileged\":true,\"allowPrivilegeEscalation\":true}"
NONPRIV="$ROOT,\"privileged\":false,\"allowPrivilegeEscalation\":true}"
pod_json c0-privilegie "$MOCK" "$PRIV" "$MESURE_B" 0 "oci chroot"
pod_json c1-root "$MOCK" "$NONPRIV" "$MESURE_B" 1 "chroot"
pod_json c2-buildkit "$BUILDKIT" "$PRIV" "$MESURE_K" 0 ""
# mock-rocky9 : bash pour MESURE_B (mkfifo, unshare, /usr/bin/printf) ; l'image BuildKit garde sh.
for p in c0-privilegie c1-root; do jq '.spec.containers[0].command[0] = "bash"' "$T/$p.json" > "$T/$p.json.n" && mv "$T/$p.json.n" "$T/$p.json"; done
PODS=(c0-privilegie c1-root c2-buildkit)

actifs() { kubectl get pipelineruns -n $NS -o json | jq '[.items[] | select(.status.completionTime == null)] | length'; }

echo "=== passage du $(date -u +%FT%TZ)"
for p in "${PODS[@]}"; do
  if kubectl create --dry-run=server -f "$T/$p.json" > "$T/$p.dryrun" 2>&1; then echo "OK   admission (dry-run) $p"
  else echo "KO   admission (dry-run) $p : $(tail -n 2 "$T/$p.dryrun" | tr '\n' ' ')"; fi
done
for p in "${PODS[@]}"; do
  n=$(actifs)
  [ "$n" = 0 ] || { echo "KO   $n PipelineRun(s) actif(s) dans builds avant $p : arrêt"; break; }
  echo "--- $p : aucun PipelineRun actif ; image $(jq -r '.spec.containers[0].image' "$T/$p.json" | sed 's/.*@sha256:\(.\{8\}\).*/\1/') ; contexte $(jq -c '.spec.containers[0].securityContext' "$T/$p.json")"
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
done

sleep 60
t=$(date -u +%s)000
q='sum(count_over_time({espace="builds", pod=~"c[0-2]-.*"}[1h]))'
body=$(jq -nc --arg q "$q" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
l=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
  | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
  | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo illisible)
echo "Loki : $l lignes des pods c0 à c2 dans builds sur la dernière heure ; journaux locaux : $(cat "$R"/c[0-2]-*.log 2>/dev/null | wc -l) lignes"
echo "=== fin du passage $(date -u +%FT%TZ)"
