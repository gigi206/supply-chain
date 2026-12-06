#!/usr/bin/env bash
# Buildah sous Kata, suite : sample-app réelle construite par podman build (moteur buildah), isolation chroot, en root
# SANS privileged ni capacité ajoutée, dans la forme de Konflux (espace utilisateur créé par root, unshare --net autour
# de la construction). Prédictions : README.md, section « sample-app ». Demande du propriétaire : « Oui, sample-app ».
#
# Un pod Kata dans builds (s1-root) :
#   - init « sources » : étape sources de preparer-entrees (signée), même image buildkit, même UID 65532 restreint ;
#   - init « entrees » : étape entrees de preparer-entrees, même image outils-horodatage (oras), mêmes références que le
#     PipelineRun en service du 01/12 (sample-app-6391fd43…-preparer) ;
#   - conteneur « essai » (mock-rocky9, podman 5.8.2) : image de build chargée depuis le layout OCI, puis trois
#     constructions du Dockerfile de construire-image signée (sha256 d56985c1, vérifié) : D (chroot, réseau du pod,
#     témoin), U1 et U2 (chroot en userns sous unshare --net). Digests d'image et du binaire relevés.
# Références : image f5e6bcb0 (BuildKit, voie A, en service), binaire 56f3cd7d (Go 1.26.11, construction.sh).
# Rien n'est signé ni publié ; le pod est supprimé.
#
# Usage (racine du dépôt) : poc/benchmarks/buildah-kata/essai-sample-app.sh
set -uo pipefail
export LC_ALL=C
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/buildah-kata
mkdir -p "$R" "$T"
J=$R/passage-sample-app.log
NS=builds
REG=sc-stockage.poc.test:5000
IMAGE=$REG/builds/builders/mock-rocky9@sha256:70f8c41245321494bb48ebc423514c72659dfb0f6cbeb8f6d797a41ebaf472ae   # construire-rpm.m1b.signee.yaml
BUILDKIT=$REG/amont/moby/buildkit@sha256:ace6811c21334fa502644b9711e0ea48e8539c5c2a843c2325dfb7b987ab260b      # étape sources de preparer-entrees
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
ETIQUETTE=essai-buildah-kata-sample-app
POD=s1-root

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

# construire.sh <etiquette> : une construction chroot du Dockerfile signé, image poussée en layout OCI, digests relevés.
# Le préfixe (unshare --net) est passé par PRE ; le stockage par G.
CONSTRUIRE='k=$1
echo "  espace /w avant $k : $(df -m /w | awk "NR == 2 {print \$3 \" Mo utilisés sur \" \$2}")"
t=$(date +%s)
$PRE podman $G build --no-cache --isolation=chroot --pull=never --format oci $SDE \
  --build-context builder=container-image://localhost/builder:voie-d --build-context deps=/w/e/deps \
  -f /w/df/Dockerfile -t localhost/sortie:$k /w/e/src > /w/b-$k.out 2>&1; b=$?
echo "RESULTAT build $k code=$b en $(($(date +%s) - t)) s"
[ $b = 0 ] || { tail -n 12 /w/b-$k.out | sed "s/^/  | /"; df -m /w | sed "s/^/  df | /"; exit 0; }
grep -c -E "^(STEP|COMMIT)" /w/b-$k.out | sed "s/^/  lignes STEP et COMMIT : /"
podman $G push --quiet localhost/sortie:$k oci:/w/sortie-$k:sample-app > /w/p-$k.out 2>&1; p=$?
echo "RESULTAT push $k code=$p"
[ $p = 0 ] || { tail -n 5 /w/p-$k.out | sed "s/^/  | /"; exit 0; }
python3 -I /w/analyse.py /w/sortie-$k
rm -rf /w/sortie-$k
podman $G rmi -f localhost/sortie:$k > /dev/null 2>&1; podman $G image prune -f > /dev/null 2>&1
echo "  espace /w après nettoyage : $(df -m /w | awk "NR == 2 {print \$3 \" Mo utilisés sur \" \$2}")"'

# analyse.py <layout> : digests du manifeste, de la configuration, des couches et du binaire sample-app.
ANALYSE='import hashlib, json, sys, tarfile
d = sys.argv[1]
def h(x): return x.split(":")[1]
def chemin(x): return d + "/blobs/sha256/" + h(x)
idx = json.load(open(d + "/index.json"))
m = idx["manifests"][0]["digest"]
man = json.load(open(chemin(m)))
cfgd = man["config"]["digest"]
cfg = json.load(open(chemin(cfgd)))
couches = man["layers"]
b = None
for c in couches:
    with tarfile.open(chemin(c["digest"])) as t:
        for e in t.getmembers():
            if e.name.lstrip("./") == "sample-app":
                b = hashlib.sha256(t.extractfile(e).read()).hexdigest()
cc = cfg.get("config", {})
types = [c["mediaType"] for c in couches]
print("RESULTAT image manifeste=%s configuration=%s couches=%d binaire=%s" % (m, cfgd, len(couches), b))
print("  types : %s ; %s" % (man.get("mediaType"), types))
print("  couches : %s" % [c["digest"] for c in couches])
print("  config : created=%s user=%s entrypoint=%s historique=%d" % (cfg.get("created"), cc.get("User"), cc.get("Entrypoint"), len(cfg.get("history", []))))
'

# charger.sh <etiquette> : image de build chargée depuis le layout OCI, sans réseau (stockage par G).
CHARGER='podman $G pull -q oci:/w/e/builder:builder > /w/charger-$1.out 2>&1 \
  && podman $G tag "$(tail -n 1 /w/charger-$1.out)" localhost/builder:voie-d \
  && { x=$(podman $G images --digests --format "{{.Digest}}" localhost/builder:voie-d); [ "$x" = "$BUILDER_DIGEST" ] && echo "OK image de build chargée ($1) : $x" || echo "KO image de build chargée ($1) : $x, attendu $BUILDER_DIGEST"; } \
  || { echo "KO chargement de l image de build ($1)"; tail -n 5 /w/charger-$1.out | sed "s/^/  | /"; }'

# userns.sh : lancé dans l espace utilisateur ; stockage à part, construction sous unshare --net.
USERNS_SCRIPT='export G="--root /w/u-c --runroot /w/u-run --storage-driver overlay --cgroup-manager cgroupfs --events-backend file" PRE="unshare --net"
echo "[userns] uid $(id -u) ; uid_map $(tr -s " " < /proc/self/uid_map | tr "\n" "/")"
timeout 4 bash -c "echo > /dev/tcp/192.168.161.13/5000" 2> /dev/null && r=ouvert || r=ferme; echo "RESULTAT [userns] connexion vers Zot sans unshare --net : $r"
unshare --net timeout 4 bash -c "echo > /dev/tcp/192.168.161.13/5000" 2> /dev/null && r=ouvert || r=ferme; echo "RESULTAT [userns] connexion vers Zot sous unshare --net : $r"
bash /w/charger.sh U
bash /w/construire.sh U1
bash /w/construire.sh U2'

MESURE='set -u
echo "debut $(date -u +%H:%M:%S)"
grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/self/status
podman --version
c=/etc/containers/certs.d/sc-stockage.poc.test:5000
mkdir -p "$c" /w/df && cp /ca/ca.crt "$c/ca.crt"
printf "%s\n" "$DF" > /w/df/Dockerfile
echo "Dockerfile : $(sha256sum < /w/df/Dockerfile | cut -c1-64) (attendu $DF_SHA)"
printf "%s\n" "$CONSTRUIRE" > /w/construire.sh
# Entrées recopiées en root (les init les ont écrites en 65532, UID absent de l espace utilisateur).
echo "espace /w au départ : $(df -m /w | awk "NR == 2 {print \$3 \" Mo utilisés sur \" \$2}")"
cp -r --no-preserve=ownership /w/entrees /w/e && rm -rf /w/entrees
printf "%s\n" "$ANALYSE" > /w/analyse.py
echo "référence (BuildKit, voie A) :"; python3 -I /w/analyse.py /w/e/reference; rm -rf /w/e/reference
echo "entrees : $(find /w/e/src -type f | wc -l) fichiers de source, $(find /w/e/deps -type f | wc -l) de fermeture"
if podman build --help 2>/dev/null | grep -q -- --rewrite-timestamp; then export SDE="--source-date-epoch 0 --rewrite-timestamp"; else export SDE=""; fi
echo "options de date : ${SDE:-absentes}"
printf "%s\n" "$CHARGER" > /w/charger.sh
printf "%s\n" "$USERNS_SCRIPT" > /w/userns.sh
# D : témoin, chroot avec le réseau du pod.
export G="--root /w/d-c --runroot /w/d-run --storage-driver overlay --cgroup-manager cgroupfs --events-backend file" PRE=""
bash /w/charger.sh D
bash /w/construire.sh D
podman $G system reset --force > /dev/null 2>&1; rm -rf /w/d-c /w/d-run
echo "espace /w après le retrait du stockage de D : $(df -m /w | awk "NR == 2 {print \$3 \" Mo utilisés sur \" \$2}")"
# U1 et U2 : forme de Konflux, espace utilisateur créé par root, unshare --net autour de la construction.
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
echo "fin $(date -u +%H:%M:%S)"'

RESTREINT='{"runAsNonRoot":true,"runAsUser":65532,"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]},"seccompProfile":{"type":"RuntimeDefault"}}'
ROOT='{"runAsUser":0,"runAsGroup":0,"runAsNonRoot":false,"privileged":false,"allowPrivilegeEscalation":true}'
jq -n --arg n "$POD" --arg e "$ETIQUETTE" --arg i "$IMAGE" --arg bk "$BUILDKIT" --arg ou "$OUTILS" \
  --arg sources "$SOURCES" --arg entrees "$ENTREES" --arg s "$MESURE" --arg c "$CONSTRUIRE" --arg ch "$CHARGER" --arg us "$USERNS_SCRIPT" --arg an "$ANALYSE" --arg df "$DF" --arg dfs "$DF_SHA" \
  --arg depot "$DEPOT" --arg commit "$COMMIT" --arg ferm "$FERMETURE" --arg web "$WEB_DIST" --arg bld "$BUILDER" --arg ref "$REFERENCE" --arg bldd "${BUILDER#*@}" \
  --argjson restreint "$RESTREINT" --argjson root "$ROOT" '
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
     containers: [{name: "essai", image: $i, command: ["bash", "-c", $s],
       env: [{name: "DF", value: $df}, {name: "DF_SHA", value: $dfs}, {name: "CONSTRUIRE", value: $c}, {name: "CHARGER", value: $ch}, {name: "USERNS_SCRIPT", value: $us}, {name: "ANALYSE", value: $an}, {name: "BUILDER_DIGEST", value: $bldd}],
       securityContext: $root, volumeMounts: $montages,
       resources: {requests: {cpu: "2", memory: "1Gi"}, limits: {cpu: "2", memory: "6Gi"}}}]}}' > "$T/$POD.json"

echo "=== passage du $(date -u +%FT%TZ)"
echo "image d'essai : $IMAGE ; commit $COMMIT ; fermeture ${FERMETURE#*@} ; web-dist ${WEB_DIST#*@} ; image de build ${BUILDER#*@}"
echo "OK   Dockerfile extrait de la tâche signée : $DF_SHA"
if kubectl create --dry-run=server -f "$T/$POD.json" > "$T/$POD.dryrun" 2>&1; then echo "OK   admission (dry-run) $POD"
else echo "KO   admission (dry-run) $POD : $(tail -n 2 "$T/$POD.dryrun" | tr '\n' ' ')"; exit 1; fi
n=$(kubectl get pipelineruns -n $NS -o json | jq '[.items[] | select(.status.completionTime == null)] | length')
[ "$n" = 0 ] || { echo "KO   $n PipelineRun(s) actif(s) dans builds : arrêt"; exit 1; }
echo "--- $POD : aucun PipelineRun actif ; contexte $(jq -c '.spec.containers[0].securityContext' "$T/$POD.json")"
kubectl delete pod -n $NS "$POD" --ignore-not-found --wait=true > /dev/null
d=$(date -u +%T)
kubectl create -f "$T/$POD.json" > /dev/null 2>"$T/$POD.create" || { echo "KO   création : $(tr '\n' ' ' < "$T/$POD.create")"; exit 1; }
ph=""; att=""
for k in $(seq 600); do
  ph=$(kubectl get pod -n $NS "$POD" -o jsonpath='{.status.phase}')
  case "$ph" in Succeeded|Failed) break ;; esac
  att=$(kubectl get pod -n $NS "$POD" -o json | jq -r '[.status.initContainerStatuses[]?, .status.containerStatuses[]? | .state.waiting.reason // empty] | join(",")')
  case "$att" in *ErrImagePull*|*ImagePullBackOff*|*CreateContainerError*|*CreateContainerConfigError*|*RunContainerError*) break ;; esac
  sleep 2
done
echo "$POD : phase $ph${att:+, attente $att}, début $d, fin $(date -u +%T)"
kubectl get pod -n $NS "$POD" -o json | jq -r '.status.initContainerStatuses[]?, .status.containerStatuses[]? | "  \(.name) : \((.state // {}) | to_entries | map("\(.key) \(.value.reason // "-") code \(.value.exitCode // "-")") | join(", "))"'
: > "$R/$POD.log"
for c in sources entrees essai; do echo "### $c" >> "$R/$POD.log"; kubectl logs -n $NS "$POD" -c $c >> "$R/$POD.log" 2>&1; done
sed 's/^/     /' "$R/$POD.log"
kubectl delete pod -n $NS "$POD" --ignore-not-found --wait=false > /dev/null

echo "références : image f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7 (BuildKit, en service) ; binaire 56f3cd7d256562bef660f596de462af4105462356858b11f71cd04761c13b5c2"
sleep 60
t=$(date -u +%s)000
q='sum(count_over_time({espace="builds", pod="s1-root"}[1h]))'
body=$(jq -nc --arg q "$q" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
l=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
  | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
  | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo illisible)
echo "Loki : $l lignes du pod $POD dans builds sur la dernière heure ; journal local : $(grep -vc '^### ' "$R/$POD.log") lignes"
echo "=== fin du passage $(date -u +%FT%TZ)"
