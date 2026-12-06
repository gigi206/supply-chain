#!/usr/bin/env bash
# Buildah sous Kata, suite : BuildKit en root NON privilégié sous Kata, pendant exact de la mesure faite pour buildah.
# Image BuildKit de construire-image (v0.34.1, ace6811c), buildkitd en root, snapshotter natif, racine en mémoire.
# Quatre variantes dans un pod root sans privilège (k1-root) :
#   a : défaut (bac à sable des processus) ;
#   b : --oci-worker-no-process-sandbox ;
#   c : dans un espace utilisateur créé par root, correspondance 0 0 65536 écrite d'un seul appel (pas de newuidmap,
#       plusieurs UID : les deux causes d'échec de la 08, lchown 65534 et devpts gid=5), --rootless ;
#   d : comme c, avec --oci-worker-no-process-sandbox.
# Témoin k0-privilegie (variante a en pod privilégié, la voie A) : arrêt s'il ne construit pas.
# Containerfile : deux RUN sur busybox, l'un avec --network=none, l'autre sans, chacun tente une connexion vers Zot.
# Prédictions : README.md, section « BuildKit non privilégié ». Demande du propriétaire : « Oui, mesure-le ».
# Aucun hôte extérieur ; rien n'est signé ni publié ; les pods sont supprimés.
#
# Usage (racine du dépôt) : poc/benchmarks/buildah-kata/essai-buildkit.sh
set -uo pipefail
export LC_ALL=C
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/buildah-kata
mkdir -p "$R" "$T"
J=$R/passage-buildkit.log
NS=builds
REG=sc-stockage.poc.test:5000
BUILDKIT=$REG/amont/moby/buildkit@sha256:ace6811c21334fa502644b9711e0ea48e8539c5c2a843c2325dfb7b987ab260b      # construire-image.signee.yaml
BASE=$REG/amont/rancher/mirrored-library-busybox@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f
S=$HOME/.cache/supply-chain-poc/08/secrets
P=$HOME/.cache/supply-chain-poc/08/pki
GRAF=https://192.168.161.13:3001
ETIQUETTE=essai-buildah-kata-buildkit

masque() { sed -u -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }
exec > >(masque | tee -a "$J") 2>&1

CONTAINERFILE='ARG BASE
FROM ${BASE}
RUN --network=none echo "preuve-none: uid=$(id -u) ; reseau: $(busybox nc -w 3 192.168.161.13 5000 < /dev/null > /dev/null 2>&1 && echo ouvert || echo ferme)"
RUN echo "preuve-defaut: uid=$(id -u) ; reseau: $(busybox nc -w 3 192.168.161.13 5000 < /dev/null > /dev/null 2>&1 && echo ouvert || echo ferme)"'

# lancer.sh <variante> [options de buildkitd] : un démon, une construction, relevés, arrêt.
LANCER='v=$1; shift
r=/w/run-$v; b=/w/bk-$v; mkdir -p $r $b
buildkitd --config /w/buildkitd.toml --oci-worker-snapshotter=native --addr unix://$r/bk.sock --root $b "$@" > /w/bkd-$v.log 2>&1 &
k=$!
ok=0; for i in $(seq 30); do buildctl --addr unix://$r/bk.sock debug workers > /dev/null 2>&1 && { ok=1; break; }; sleep 1; done
if [ $ok = 0 ]; then echo "RESULTAT [$v] démon non prêt en 30 s"; tail -n 6 /w/bkd-$v.log | sed "s/^/  bkd | /"; kill $k 2> /dev/null; wait $k 2> /dev/null; rm -rf $b; exit 0; fi
echo "[$v] démon prêt ; options : $* ; $(buildctl --addr unix://$r/bk.sock debug workers -v 2>/dev/null | grep -o "process-mode:.*" | tr -d "\t" | head -n 1)"
buildctl --addr unix://$r/bk.sock build --frontend dockerfile.v0 --no-cache --progress=plain \
  --local context=/w/ctx --local dockerfile=/w/ctx --opt filename=Containerfile --opt build-arg:BASE="$BASE" > /w/b-$v.out 2>&1; c=$?
echo "RESULTAT [$v] build code=$c"
grep -E "preuve-(none|defaut):" /w/b-$v.out | grep -v "RUN " | sed "s/^/  /"
[ $c = 0 ] || { grep -E "ERROR|error" /w/b-$v.out | tail -n 4 | sed "s/^/  | /"; tail -n 4 /w/bkd-$v.log | sed "s/^/  bkd | /"; }
kill $k 2> /dev/null; wait $k 2> /dev/null; rm -rf $b'

USERNS_K='l=""; for n in user pid mnt net; do l="$l $n=$(readlink /proc/self/ns/$n | tr -dc 0-9)"; done
echo "[userns] uid $(id -u) ; uid_map $(tr -s " " < /proc/self/uid_map | tr "\n" "/") ; gid_map $(tr -s " " < /proc/self/gid_map | tr "\n" "/") ; ns$l"
grep -E "^CapEff:" /proc/self/status | sed "s/^/[userns] /"
sh /w/lancer.sh c --rootless
sh /w/lancer.sh d --rootless --oci-worker-no-process-sandbox'

MESURE='set -u
echo "debut $(date -u +%H:%M:%S)"
grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/self/status
echo "outils : $(buildkitd --version 2>&1 | head -n 1) ; unshare $(command -v unshare || echo absent) ; mkfifo $(command -v mkfifo || echo absent)"
mkdir -p /w/ctx
printf "%s\n" "$CONTAINERFILE" > /w/ctx/Containerfile
printf "%s\n" "$LANCER" > /w/lancer.sh
printf "%s\n" "$USERNS_K" > /w/userns.sh
printf "[registry.\"sc-stockage.poc.test:5000\"]\n  ca = [\"/ca/ca.crt\"]\n" > /w/buildkitd.toml
for v in $DIRECT; do
  case $v in a) sh /w/lancer.sh a ;; b) sh /w/lancer.sh b --oci-worker-no-process-sandbox ;; esac
done
if [ "$USERNS" = 1 ]; then
  mkfifo -m 0644 /w/go
  unshare -U -m sh -c "read x < /w/go; exec sh /w/userns.sh" &
  p=$!
  moi=$(readlink /proc/self/ns/user)
  for k in $(seq 50); do [ "$(readlink /proc/$p/ns/user 2>/dev/null)" != "$moi" ] && break; sleep 0.1; done
  if [ "$(readlink /proc/$p/ns/user 2>/dev/null)" != "$moi" ] && kill -0 $p 2>/dev/null; then
    # Une seule ligne par fichier : une seule écriture, quel que soit le printf de l image.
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

pod_json() { # nom contexte-json direct userns
  jq -n --arg n "$1" --argjson sc "$2" --arg d "$3" --arg u "$4" --arg i "$BUILDKIT" --arg s "$MESURE" --arg e "$ETIQUETTE" \
    --arg cf "$CONTAINERFILE" --arg la "$LANCER" --arg us "$USERNS_K" --arg b "$BASE" '
    {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"app.kubernetes.io/name": $e}},
     spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, enableServiceLinks: false,
       terminationGracePeriodSeconds: 5, runtimeClassName: "kata", nodeSelector: {zone: "build"},
       tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
       volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "2Gi"}}, {name: "ca", configMap: {name: "ca-poc"}}],
       containers: [{name: "essai", image: $i, command: ["sh", "-c", $s],
         env: [{name: "BASE", value: $b}, {name: "CONTAINERFILE", value: $cf}, {name: "LANCER", value: $la},
               {name: "USERNS_K", value: $us}, {name: "DIRECT", value: $d}, {name: "USERNS", value: $u}],
         securityContext: $sc,
         volumeMounts: [{name: "w", mountPath: "/w"}, {name: "ca", mountPath: "/ca", readOnly: true}],
         resources: {requests: {cpu: "100m", memory: "256Mi"}, limits: {cpu: "2", memory: "3Gi"}}}]}}' > "$T/$1.json"
}

ROOT='{"runAsUser":0,"runAsGroup":0,"runAsNonRoot":false'
pod_json k0-privilegie "$ROOT,\"privileged\":true,\"allowPrivilegeEscalation\":true}" "a" 0
pod_json k1-root "$ROOT,\"privileged\":false,\"allowPrivilegeEscalation\":true}" "a b" 1
PODS=(k0-privilegie k1-root)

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
  if [ "$p" = k0-privilegie ] && ! grep -q 'RESULTAT \[a\] build code=0' "$R/$p.log"; then
    echo "KO   le témoin privilégié n'a pas construit : la suite ne mesurerait rien, arrêt"; break
  fi
done

sleep 60
t=$(date -u +%s)000
q='sum(count_over_time({espace="builds", pod=~"k[01]-.*"}[1h]))'
body=$(jq -nc --arg q "$q" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
l=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
  | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
  | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo illisible)
echo "Loki : $l lignes des pods k0 et k1 dans builds sur la dernière heure ; journaux locaux : $(cat "$R"/k[01]-*.log 2>/dev/null | wc -l) lignes"
echo "=== fin du passage $(date -u +%FT%TZ)"
