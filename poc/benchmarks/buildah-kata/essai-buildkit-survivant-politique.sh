#!/usr/bin/env bash
# Buildah sous Kata, suite : processus survivant d'un RUN SOUS LA POLITIQUE RÉSEAU EN SERVICE. Même banc que
# essai-buildkit-survivant.sh, mais les pods portent l'étiquette tekton.dev/task=construire-image : la NetworkPolicy
# construction-sans-sortie (aucune entrée ni sortie) et la CiliumNetworkPolicy builds-sans-internet s'y appliquent,
# comme au pod de la tâche en service. Sans réseau, la base ne peut pas venir de Zot : elle est faite depuis scratch avec
# le busybox et le chargeur musl de l'image BuildKit (comme la 08, J7). Le pod relève son propre réseau avant de construire.
# Un seul étage busybox, deux RUN successifs :
#   - RUN 1 (réseau du pod) lance en arrière-plan, détaché (setsid), un « survivant » qui teste le réseau puis guette
#     un processus « victime », écrit dans sa racine par /proc/<pid>/root, puis reste en vie jusqu'à 60 s ;
#   - RUN 2 (--network=none) : la « victime » attend 10 s, puis dit si un fichier injecté est apparu dans sa racine et
#     si elle a le réseau.
# Relevés : ce que lit la victime, présence du fichier injecté dans une couche de l'image exportée, survivants encore
# vivants dans le pod après la construction (puis tués).
# Pods : sp0-priv (forme du service, privilégié, bac à sable) et sp1-root (forme sans privileged).
# Prédictions : README.md, section « Survivant sous politique ». Demande du propriétaire : « Survivant sous politique ».
# Rien n'est signé ni publié ; les pods sont supprimés.
#
# Usage (racine du dépôt) : poc/benchmarks/buildah-kata/essai-buildkit-survivant-politique.sh
set -uo pipefail
export LC_ALL=C
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/buildah-kata
mkdir -p "$R" "$T"
J=$R/passage-buildkit-survivant-politique.log
NS=builds
REG=sc-stockage.poc.test:5000
BUILDKIT=$REG/amont/moby/buildkit@sha256:ace6811c21334fa502644b9711e0ea48e8539c5c2a843c2325dfb7b987ab260b      # construire-image.signee.yaml
BUSYBOX=$REG/amont/rancher/mirrored-library-busybox@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f
S=$HOME/.cache/supply-chain-poc/08/secrets
P=$HOME/.cache/supply-chain-poc/08/pki
GRAF=https://192.168.161.13:3001
ETIQUETTE=essai-buildah-kata-buildkit-survivant-politique

masque() { sed -u -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }
exec > >(masque | tee -a "$J") 2>&1

SURVIVANT='r=$(busybox nc -w 3 192.168.161.13 5000 < /dev/null > /dev/null 2>&1 && echo ouvert || echo ferme)
f=0; i=0
while [ $i -lt 60 ]; do
  if [ $f = 0 ]; then
    for q in /proc/[0-9]*; do
      case "$(tr "\0" " " < $q/cmdline 2> /dev/null)" in
        *"victime.sh VICTIME"*) [ -d $q/root/tmp ] && echo "injecte par le survivant, reseau du survivant : $r" > $q/root/tmp/injecte 2> /dev/null && f=1 ;;
      esac
    done
  fi
  sleep 1; i=$((i+1))
done'

VICTIME='sleep 10
echo "VICTIME lit : $(cat /tmp/injecte 2> /dev/null || echo rien)"
echo "VICTIME reseau : $(busybox nc -w 3 192.168.161.13 5000 < /dev/null > /dev/null 2>&1 && echo ouvert || echo ferme)"'

CF='FROM scratch
COPY racine/ /
RUN ["/bin/busybox", "--install", "-s", "/bin"]
RUN ["/bin/busybox", "mkdir", "-p", "/tmp"]
COPY survivant.sh /survivant.sh
COPY victime.sh /victime.sh
RUN setsid sh /survivant.sh SURVIVANT > /dev/null 2>&1 < /dev/null & echo "RUN1 survivant lance"
RUN --network=none sh /victime.sh VICTIME'

CONSTRUIRE='k=$1; shift
r=/w/run-$k; b=/w/bk-$k; mkdir -p $r $b
buildkitd --oci-worker-snapshotter=native --addr unix://$r/bk.sock --root $b "$@" > /w/bkd-$k.log 2>&1 &
p=$!
ok=0; for i in $(seq 30); do buildctl --addr unix://$r/bk.sock debug workers > /dev/null 2>&1 && { ok=1; break; }; sleep 1; done
[ $ok = 1 ] || { echo "RESULTAT [$k] démon non prêt"; tail -n 20 /w/bkd-$k.log | sed "s/^/  bkd | /"; kill $p 2> /dev/null; exit 0; }
echo "[$k] démon prêt (pid $p) ; options : $* ; $(buildctl --addr unix://$r/bk.sock debug workers -v 2>/dev/null | grep -o "process-mode:.*" | tr -d "\t" | head -n 1)"
t=$(date +%s)
timeout 120 buildctl --addr unix://$r/bk.sock build --frontend dockerfile.v0 --no-cache --progress=plain \
  --local context=/w/ctx --local dockerfile=/w/ctx --opt filename=Containerfile \
  --output type=oci,dest=/w/out-$k.tar > /w/b-$k.out 2>&1; x=$?
echo "RESULTAT [$k] build code=$x en $(($(date +%s) - t)) s"
grep -E "(RUN1|VICTIME) " /w/b-$k.out | grep -v -E "RUN (setsid|--network)" | sed "s/^/  /"
[ $x = 0 ] || { grep -E "ERROR|error" /w/b-$k.out | tail -n 4 | sed "s/^/  | /"; tail -n 4 /w/bkd-$k.log | sed "s/^/  bkd | /"; }
n=0; c=0
if [ -f /w/out-$k.tar ]; then
  for l in $(tar -tf /w/out-$k.tar | grep "^blobs/sha256/"); do
    c=$((c+1)); tar -xOf /w/out-$k.tar $l | tar -tzf - 2> /dev/null | grep -q "tmp/injecte" && n=$((n+1))
  done
fi
echo "RESULTAT [$k] fichier injecté dans une couche de l image exportée : $n blob(s) sur $c"
s=""; for q in /proc/[0-9]*; do case "$(tr "\0" " " < $q/cmdline 2> /dev/null)" in *"survivant.sh SURVIVANT"*) s="$s ${q#/proc/}" ;; esac; done
echo "RESULTAT [$k] survivants encore vivants dans le pod après la construction :${s:- aucun}"
for q in $s; do kill $q 2> /dev/null; done
kill $p 2> /dev/null; wait $p 2> /dev/null; rm -rf $b /w/out-$k.tar'

USERNS_K='echo "[userns] uid $(id -u) ; uid_map $(tr -s " " < /proc/self/uid_map | tr "\n" "/")"
sh /w/construire.sh K --rootless --oci-worker-no-process-sandbox'

MESURE='set -u
echo "debut $(date -u +%H:%M:%S)"
grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/self/status
mkdir -p /w/ctx
printf "%s\n" "$SURVIVANT" > /w/ctx/survivant.sh; printf "%s\n" "$VICTIME" > /w/ctx/victime.sh; printf "%s\n" "$CF" > /w/ctx/Containerfile
printf "%s\n" "$CONSTRUIRE" > /w/construire.sh
printf "%s\n" "$USERNS_K" > /w/userns.sh
mkdir -p /w/ctx/racine/bin /w/ctx/racine/lib && cp -L /bin/busybox /w/ctx/racine/bin/ && cp -L /lib/ld-musl-x86_64.so.1 /w/ctx/racine/lib/
echo "base depuis scratch : $(ls /w/ctx/racine/bin /w/ctx/racine/lib | tr "\n" " ")"
echo "RESULTAT réseau du pod avant la construction : $(busybox nc -w 3 192.168.161.13 5000 < /dev/null > /dev/null 2>&1 && echo ouvert || echo ferme)"
if [ "$USERNS" = 0 ]; then
  sh /w/construire.sh A
else
  mkfifo -m 0644 /w/go
  unshare -U -m sh -c "read x < /w/go; exec sh /w/userns.sh" &
  p=$!
  moi=$(readlink /proc/self/ns/user)
  for k in $(seq 50); do [ "$(readlink /proc/$p/ns/user 2>/dev/null)" != "$moi" ] && break; sleep 0.1; done
  if [ "$(readlink /proc/$p/ns/user 2>/dev/null)" != "$moi" ] && kill -0 $p 2>/dev/null; then
    echo "0 0 65536" > /proc/$p/uid_map; u=$?
    echo "0 0 65536" > /proc/$p/gid_map; g=$?
    echo "RESULTAT [userns] correspondances uid_map code=$u gid_map code=$g"
    echo > /w/go
    wait $p; echo "RESULTAT [userns] code=$?"
  else
    wait $p; echo "RESULTAT [userns] unshare code=$? (aucun nouvel espace utilisateur)"
  fi
fi
echo "fin $(date -u +%H:%M:%S)"'


pod_json() { # nom contexte-json userns
  jq -n --arg n "$1" --argjson sc "$2" --arg u "$3" --arg i "$BUILDKIT" --arg s "$MESURE" --arg e "$ETIQUETTE" \
    --arg su "$SURVIVANT" --arg vi "$VICTIME" --arg cf "$CF" --arg co "$CONSTRUIRE" --arg us "$USERNS_K" --arg bb "$BUSYBOX" '
    {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"app.kubernetes.io/name": $e, "tekton.dev/task": "construire-image"}},
     spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, enableServiceLinks: false,
       terminationGracePeriodSeconds: 5, runtimeClassName: "kata", nodeSelector: {zone: "build"},
       tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
       volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "3Gi"}}, {name: "ca", configMap: {name: "ca-poc"}}],
       containers: [{name: "essai", image: $i, command: ["sh", "-c", $s],
         env: [{name: "SURVIVANT", value: $su}, {name: "VICTIME", value: $vi}, {name: "CF", value: $cf},
               {name: "CONSTRUIRE", value: $co}, {name: "USERNS_K", value: $us}, {name: "USERNS", value: $u},
               {name: "BUSYBOX", value: $bb}],
         securityContext: $sc,
         volumeMounts: [{name: "w", mountPath: "/w"}, {name: "ca", mountPath: "/ca", readOnly: true}],
         resources: {requests: {cpu: "100m", memory: "256Mi"}, limits: {cpu: "2", memory: "5Gi"}}}]}}' > "$T/$1.json"
}

ROOT='{"runAsUser":0,"runAsGroup":0,"runAsNonRoot":false'
pod_json sp0-priv "$ROOT,\"privileged\":true,\"allowPrivilegeEscalation\":true}" 0
pod_json sp1-root "$ROOT,\"privileged\":false,\"allowPrivilegeEscalation\":true}" 1
PODS=(sp0-priv sp1-root)
actifs() { kubectl get pipelineruns -n $NS -o json | jq '[.items[] | select(.status.completionTime == null)] | length'; }

echo "=== passage du $(date -u +%FT%TZ)"
for p in "${PODS[@]}"; do
  if kubectl create --dry-run=server -f "$T/$p.json" > "$T/$p.dryrun" 2>&1; then echo "OK   admission (dry-run) $p"
  else echo "KO   admission (dry-run) $p : $(tail -n 2 "$T/$p.dryrun" | tr '\n' ' ')"; fi
done
for p in "${PODS[@]}"; do
  n=$(actifs)
  [ "$n" = 0 ] || { echo "KO   $n PipelineRun(s) actif(s) dans builds avant $p : arrêt"; break; }
  echo "--- $p : aucun PipelineRun actif ; contexte $(jq -c '.spec.containers[0].securityContext' "$T/$p.json")"
  kubectl delete pod -n $NS "$p" --ignore-not-found --wait=true > /dev/null
  d=$(date -u +%T)
  kubectl create -f "$T/$p.json" > /dev/null 2>"$T/$p.create" || { echo "KO   création de $p : $(tr '\n' ' ' < "$T/$p.create")"; continue; }
  ph=""; att=""
  for k in $(seq 450); do
    ph=$(kubectl get pod -n $NS "$p" -o jsonpath='{.status.phase}')
    case "$ph" in Succeeded|Failed) break ;; esac
    att=$(kubectl get pod -n $NS "$p" -o jsonpath='{.status.containerStatuses[0].state.waiting.reason}')
    case "$att" in ErrImagePull|ImagePullBackOff|CreateContainerError|CreateContainerConfigError|RunContainerError) break ;; esac
    sleep 2
  done
  echo "$p : phase $ph${att:+, attente $att}, début $d, fin $(date -u +%T)"
  kubectl logs -n $NS "$p" > "$R/$p.log" 2>&1
  sed 's/^/     /' "$R/$p.log" | cut -c1-600
  kubectl delete pod -n $NS "$p" --ignore-not-found --wait=false > /dev/null
done

sleep 60
t=$(date -u +%s)000
q='sum(count_over_time({espace="builds", pod=~"sp[01]-.*"}[1h]))'
body=$(jq -nc --arg q "$q" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
l=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
  | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
  | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo illisible)
echo "Loki : $l lignes des pods sp0 et sp1 dans builds sur la dernière heure ; journaux locaux : $(cat "$R"/sp[01]-*.log 2>/dev/null | wc -l) lignes"
echo "=== fin du passage $(date -u +%FT%TZ)"
