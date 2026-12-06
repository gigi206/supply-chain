#!/usr/bin/env bash
# Buildah sous Kata, suite : sample-app réelle construite par BuildKit en root SANS privileged ni capacité ajoutée,
# dans la forme mesurée le 06/12 (variante d) : espace utilisateur créé par root (0 0 65536), --rootless,
# --oci-worker-no-process-sandbox. Mêmes arguments de buildctl que construire-image signée (Dockerfile d56985c1,
# builder en layout OCI, deps en contexte local, SOURCE_DATE_EPOCH=0, rewrite-timestamp). Prédictions : README.md,
# section « sample-app par BuildKit sans privilège ». Demande du propriétaire : « Oui, sample-app ».
#
# Deux pods Kata dans builds, mêmes init que essai-sample-app.sh (étapes de preparer-entrees signée) :
#   b0-privilegie : témoin, forme du service (root privilégié, bac à sable), une construction A ;
#   b1-root       : root sans privilège, deux constructions K1 et K2 dans la forme d.
# Référence : f5e6bcb0 (TaskRun du 01/12), analysée dans les pods de la même façon. Rien n'est signé ni publié.
#
# Usage (racine du dépôt) : poc/benchmarks/buildah-kata/essai-buildkit-sample-app.sh
set -uo pipefail
export LC_ALL=C
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/buildah-kata
mkdir -p "$R" "$T"
J=$R/passage-buildkit-sample-app.log
NS=builds
REG=sc-stockage.poc.test:5000
BUILDKIT=$REG/amont/moby/buildkit@sha256:ace6811c21334fa502644b9711e0ea48e8539c5c2a843c2325dfb7b987ab260b      # étape sources de preparer-entrees et construire-image
OUTILS=$REG/plateforme/outils-horodatage@sha256:c7bebae2bd33e57792988b8ba215536dd9360a9871ec0bdf807ee94d4c1f4ca0  # étape entrees de preparer-entrees
DEPOT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f
FERMETURE=$REG/builds/fermetures/sample-app@sha256:74c265e703fb1ab823b64ac7d62c31c73b5e426895a15d54c57670bdfbffbcdd
WEB_DIST=$REG/entrees/sample-app/web-dist@sha256:47f72275aa786c3c2d4393d7601e118fb2b1a17d928dca477f6dac89eb852bcb
BUILDER=$REG/plateforme/builder-go-voie-d@sha256:8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7
REFERENCE=$REG/builds/sample-app@sha256:f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7   # BuildKit, voie A (TaskRun du 01/12)
TACHE=$repo/poc/bricks/08-trust-plane/politique/taches/construire-image.signee.yaml
DF_SHA=d56985c19fe26f361b824ac7de71b88590310356fcbba0bc4842323c200b0619
S=$HOME/.cache/supply-chain-poc/08/secrets
P=$HOME/.cache/supply-chain-poc/08/pki
GRAF=https://192.168.161.13:3001
ETIQUETTE=essai-buildah-kata-buildkit-sample-app

masque() { sed -u -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }
exec > >(masque | tee -a "$J") 2>&1

# Dockerfile tiré de la tâche signée, vérifié ici puis dans le pod.
DF=$(awk "/cat > \/tmp\/df\/Dockerfile <<'FIN'/{f=1;next} /^      FIN\$/{f=0} f" "$TACHE" | sed 's/^      //')
[ "$(printf '%s\n' "$DF" | sha256sum | cut -c1-64)" = $DF_SHA ] || { echo "KO   Dockerfile extrait de la tâche signée : empreinte différente"; exit 1; }

# Étapes de preparer-entrees (signée), reprises : sources (git), puis entrees (oras).
SOURCES='set -eu
e=/w/entrees
export HOME=/tmp GIT_CONFIG_NOSYSTEM=1 GIT_SSL_CAINFO=/ca/ca.crt GIT_TERMINAL_PROMPT=0
git clone --quiet --no-checkout "$DEPOT" /tmp/depot
git -C /tmp/depot checkout --quiet --detach "$COMMIT"
[ "$(git -C /tmp/depot rev-parse HEAD)" = "$COMMIT" ] || { echo "HEAD différent du commit demandé" >&2; exit 1; }
echo "$(git --version) ; commit $COMMIT, arbre $(git -C /tmp/depot rev-parse HEAD^{tree})"
mkdir -p "$e/src"
git -C /tmp/depot archive --format=tar HEAD | tar -xf - -C "$e/src"'
ENTREES='set -eu
export HOME=/tmp
e=/w/entrees
oras pull --no-tty --ca-file /ca/ca.crt -o "$e/deps" "$FERMETURE" > /dev/null
oras pull --no-tty --ca-file /ca/ca.crt -o "$e/src/web/dist" "$WEB_DIST" > /dev/null
oras cp --no-tty --from-ca-file /ca/ca.crt "$BUILDER" --to-oci-layout "$e/builder:builder" > /dev/null
oras cp --no-tty --from-ca-file /ca/ca.crt "$REFERENCE" --to-oci-layout "$e/reference:reference" > /dev/null
i=$(sed -n "s/.*\"digest\": *\"\(sha256:[0-9a-f]\{64\}\)\".*/\1/p" "$e/builder/index.json")
[ "$i" = "${BUILDER#*@}" ] || { echo "layout de l image de build : $i" >&2; exit 1; }
echo "fermeture : $(find "$e/deps" -type f | wc -l) fichiers ; web/dist : $(find "$e/src/web/dist" -type f | wc -l) fichiers ; image de build en layout OCI : $i"'

# analyse.sh <layout> : manifeste, configuration, couches et binaire sample-app (sans python : sh, sed, grep, tar).
ANALYSE='d=$1
m=$(sed -n "s/.*\"digest\": *\"\(sha256:[0-9a-f]\{64\}\)\".*/\1/p" $d/index.json | head -n 1)
set -- $(grep -o "sha256:[0-9a-f]\{64\}" $d/blobs/sha256/${m#sha256:})
cfg=$1; shift
vide=e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
bin=absent
for l in "$@"; do
  for n in sample-app ./sample-app; do
    x=$(tar -xzOf $d/blobs/sha256/${l#sha256:} $n 2> /dev/null | sha256sum | cut -c1-64)
    [ "$x" != "$vide" ] && { bin=$x; break 2; }
  done
done
echo "RESULTAT image manifeste=$m configuration=$cfg couches=$* binaire=$bin"'

# construire.sh <etiquette> [options de buildkitd] : arguments de buildctl de construire-image signée.
CONSTRUIRE='k=$1; shift
r=/w/run-$k; b=/w/bk-$k; mkdir -p $r $b /w/out
buildkitd --oci-worker-snapshotter=native --addr unix://$r/bk.sock --root $b "$@" > /w/bkd-$k.log 2>&1 &
p=$!
ok=0; for i in $(seq 30); do buildctl --addr unix://$r/bk.sock debug workers > /dev/null 2>&1 && { ok=1; break; }; sleep 1; done
[ $ok = 1 ] || { echo "RESULTAT build $k démon non prêt"; tail -n 20 /w/bkd-$k.log | sed "s/^/  bkd | /"; kill $p 2> /dev/null; exit 0; }
echo "[$k] démon prêt ; options : $* ; $(buildctl --addr unix://$r/bk.sock debug workers -v 2>/dev/null | grep -o "process-mode:.*" | tr -d "\t" | head -n 1)"
t=$(date +%s)
buildctl --addr unix://$r/bk.sock build --frontend dockerfile.v0 --no-cache --opt build-arg:SOURCE_DATE_EPOCH=0 \
  --local context=/w/e/src --local dockerfile=/w/df --opt filename=Dockerfile \
  --oci-layout magasin=/w/e/builder --opt context:builder=oci-layout://magasin@$BUILDER_DIGEST \
  --local deps=/w/e/deps --opt context:deps=local:deps \
  --output type=oci,dest=/w/out/$k.tar,rewrite-timestamp=true > /w/b-$k.out 2>&1; c=$?
echo "RESULTAT build $k code=$c en $(($(date +%s) - t)) s ; racine de BuildKit $(du -sm $b | cut -f1) Mo"
[ $c = 0 ] || { grep -E "ERROR|error" /w/b-$k.out | tail -n 6 | sed "s/^/  | /"; tail -n 6 /w/bkd-$k.log | sed "s/^/  bkd | /"; }
kill $p 2> /dev/null; wait $p 2> /dev/null; rm -rf $b
if [ $c = 0 ]; then mkdir -p /w/o-$k && tar -xf /w/out/$k.tar -C /w/o-$k && sh /w/analyse.sh /w/o-$k; rm -rf /w/o-$k /w/out/$k.tar; fi'

USERNS_K='l=""; for n in user pid mnt net; do l="$l $n=$(readlink /proc/self/ns/$n | tr -dc 0-9)"; done
echo "[userns] uid $(id -u) ; uid_map $(tr -s " " < /proc/self/uid_map | tr "\n" "/") ; ns$l"
sh /w/construire.sh K1 --rootless --oci-worker-no-process-sandbox
sh /w/construire.sh K2 --rootless --oci-worker-no-process-sandbox'

MESURE='set -u
echo "debut $(date -u +%H:%M:%S)"
grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/self/status
echo "$(buildkitd --version 2>&1 | head -n 1)"
mkdir -p /w/df
cp -r /w/entrees /w/e && rm -rf /w/entrees
printf "%s\n" "$DF" > /w/df/Dockerfile
echo "Dockerfile : $(sha256sum < /w/df/Dockerfile | cut -c1-64) (attendu $DF_SHA)"
printf "%s\n" "$ANALYSE" > /w/analyse.sh
printf "%s\n" "$CONSTRUIRE" > /w/construire.sh
printf "%s\n" "$USERNS_K" > /w/userns.sh
echo "entrees : $(find /w/e/src -type f | wc -l) fichiers de source, $(find /w/e/deps -type f | wc -l) de fermeture ; espace /w $(du -sm /w | cut -f1) Mo"
echo "référence (BuildKit, voie A, Zot) :"; sh /w/analyse.sh /w/e/reference; rm -rf /w/e/reference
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

RESTREINT='{"runAsNonRoot":true,"runAsUser":65532,"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]},"seccompProfile":{"type":"RuntimeDefault"}}'
pod_json() { # nom contexte-json userns
  jq -n --arg n "$1" --argjson sc "$2" --arg u "$3" --arg e "$ETIQUETTE" --arg bk "$BUILDKIT" --arg ou "$OUTILS" \
    --arg sources "$SOURCES" --arg entrees "$ENTREES" --arg s "$MESURE" --arg c "$CONSTRUIRE" --arg an "$ANALYSE" --arg us "$USERNS_K" \
    --arg df "$DF" --arg dfs "$DF_SHA" --arg depot "$DEPOT" --arg commit "$COMMIT" --arg ferm "$FERMETURE" --arg web "$WEB_DIST" \
    --arg bld "$BUILDER" --arg ref "$REFERENCE" --arg bldd "${BUILDER#*@}" --argjson restreint "$RESTREINT" '
    {requests: {cpu: "100m", memory: "128Mi"}, limits: {cpu: "1", memory: "512Mi"}} as $petit
    | [{name: "w", mountPath: "/w"}, {name: "ca", mountPath: "/ca", readOnly: true}] as $montages
    | {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"app.kubernetes.io/name": $e}},
     spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, enableServiceLinks: false,
       terminationGracePeriodSeconds: 5, runtimeClassName: "kata", nodeSelector: {zone: "build"},
       tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
       volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "4Gi"}}, {name: "ca", configMap: {name: "ca-poc"}}],
       initContainers: [
         {name: "sources", image: $bk, command: ["sh", "-c", $sources], env: [{name: "DEPOT", value: $depot}, {name: "COMMIT", value: $commit}],
          securityContext: $restreint, resources: $petit, volumeMounts: $montages},
         {name: "entrees", image: $ou, command: ["sh", "-c", $entrees],
          env: [{name: "FERMETURE", value: $ferm}, {name: "WEB_DIST", value: $web}, {name: "BUILDER", value: $bld}, {name: "REFERENCE", value: $ref}],
          securityContext: $restreint, resources: $petit, volumeMounts: $montages}],
       containers: [{name: "essai", image: $bk, command: ["sh", "-c", $s],
         env: [{name: "DF", value: $df}, {name: "DF_SHA", value: $dfs}, {name: "CONSTRUIRE", value: $c}, {name: "ANALYSE", value: $an},
               {name: "USERNS_K", value: $us}, {name: "USERNS", value: $u}, {name: "BUILDER_DIGEST", value: $bldd}],
         securityContext: $sc, volumeMounts: $montages,
         resources: {requests: {cpu: "2", memory: "1Gi"}, limits: {cpu: "2", memory: "6Gi"}}}]}}' > "$T/$1.json"
}

ROOT='{"runAsUser":0,"runAsGroup":0,"runAsNonRoot":false'
pod_json b0-privilegie "$ROOT,\"privileged\":true,\"allowPrivilegeEscalation\":true}" 0
pod_json b1-root "$ROOT,\"privileged\":false,\"allowPrivilegeEscalation\":true}" 1
PODS=(b0-privilegie b1-root)

actifs() { kubectl get pipelineruns -n $NS -o json | jq '[.items[] | select(.status.completionTime == null)] | length'; }

echo "=== passage du $(date -u +%FT%TZ)"
echo "commit $COMMIT ; fermeture ${FERMETURE#*@} ; web-dist ${WEB_DIST#*@} ; image de build ${BUILDER#*@} ; référence ${REFERENCE#*@}"
echo "OK   Dockerfile extrait de la tâche signée : $DF_SHA"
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
  for k in $(seq 600); do
    ph=$(kubectl get pod -n $NS "$p" -o jsonpath='{.status.phase}')
    case "$ph" in Succeeded|Failed) break ;; esac
    att=$(kubectl get pod -n $NS "$p" -o json | jq -r '[.status.initContainerStatuses[]?, .status.containerStatuses[]? | .state.waiting.reason // empty] | join(",")')
    case "$att" in *ErrImagePull*|*ImagePullBackOff*|*CreateContainerError*|*CreateContainerConfigError*|*RunContainerError*) break ;; esac
    sleep 2
  done
  echo "$p : phase $ph${att:+, attente $att}, début $d, fin $(date -u +%T)"
  kubectl get pod -n $NS "$p" -o json | jq -r '.status.initContainerStatuses[]?, .status.containerStatuses[]? | "  \(.name) : \((.state // {}) | to_entries | map("\(.key) \(.value.reason // "-") code \(.value.exitCode // "-")") | join(", "))"'
  : > "$R/$p.log"
  for c in sources entrees essai; do echo "### $c" >> "$R/$p.log"; kubectl logs -n $NS "$p" -c $c >> "$R/$p.log" 2>&1; done
  sed 's/^/     /' "$R/$p.log"
  kubectl delete pod -n $NS "$p" --ignore-not-found --wait=false > /dev/null
done

sleep 60
t=$(date -u +%s)000
q='sum(count_over_time({espace="builds", pod=~"b[01]-.*"}[1h]))'
body=$(jq -nc --arg q "$q" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
l=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
  | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
  | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo illisible)
echo "Loki : $l lignes des pods b0 et b1 dans builds sur la dernière heure ; journaux locaux : $(cat "$R"/b[01]-*.log 2>/dev/null | grep -vc '^### ') lignes"
echo "=== fin du passage $(date -u +%FT%TZ)"
