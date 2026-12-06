#!/usr/bin/env bash
# Buildah sous Kata, suite : témoin positif depuis la position de l'étape, sous BuildKit sans bac à sable (forme qui
# redonne f5e6bcb0 sans privileged : userns créé par root 0 0 65536, --rootless, --oci-worker-no-process-sandbox).
# Deux étages indépendants construits en parallèle par BuildKit, aux mêmes capacités :
#   - « cible » (busybox) : attend jusqu'à 30 s un fichier /tmp/intrus dans sa propre racine, puis dit s'il est apparu ;
#   - « intrus » (image du constructeur rpm, python3) : cherche la cible et buildkitd dans /proc, puis tente vers chacun
#     une écriture par /proc/<pid>/root, un ptrace PTRACE_SEIZE (sans arrêt du processus, détaché à la sortie) et un
#     signal nul. Vers buildkitd, l'écriture vise /w (volume du pod), relevé ensuite par le pod.
# Pods : t0-priv (forme du service, privilégié, bac à sable) et t1-root (forme sans privileged).
# Prédictions : README.md, section « Témoin depuis l'étape ». Demande du propriétaire : « Témoin depuis l'étape ».
# Rien n'est signé ni publié ; les pods sont supprimés.
#
# Usage (racine du dépôt) : poc/benchmarks/buildah-kata/essai-buildkit-temoin.sh
set -uo pipefail
export LC_ALL=C
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/buildah-kata
mkdir -p "$R" "$T"
J=$R/passage-buildkit-temoin.log
NS=builds
REG=sc-stockage.poc.test:5000
BUILDKIT=$REG/amont/moby/buildkit@sha256:ace6811c21334fa502644b9711e0ea48e8539c5c2a843c2325dfb7b987ab260b      # construire-image.signee.yaml
BUSYBOX=$REG/amont/rancher/mirrored-library-busybox@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f
MOCK=$REG/builds/builders/mock-rocky9@sha256:70f8c41245321494bb48ebc423514c72659dfb0f6cbeb8f6d797a41ebaf472ae   # python3 pour l'intrus
S=$HOME/.cache/supply-chain-poc/08/secrets
P=$HOME/.cache/supply-chain-poc/08/pki
GRAF=https://192.168.161.13:3001
ETIQUETTE=essai-buildah-kata-buildkit-temoin

masque() { sed -u -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }
exec > >(masque | tee -a "$J") 2>&1

CIBLE='i=0
while [ $i -lt 30 ]; do [ -e /tmp/intrus ] && break; sleep 1; i=$((i+1)); done
echo "CIBLE fichier de l étage frère dans ma racine : $(cat /tmp/intrus 2> /dev/null || echo absent) ; attente $i s"
grep -E "^CapEff:" /proc/self/status | sed "s/^/CIBLE /"
mkdir -p /res && echo ok > /res/cible'

INTRUS='import ctypes, errno, os, time
libc = ctypes.CDLL(None, use_errno=True)
def dire(m):
    print("INTRUS " + m, flush=True)
def cherche(motif):
    for p in os.listdir("/proc"):
        if not p.isdigit() or int(p) == os.getpid():
            continue
        try:
            c = open("/proc/%s/cmdline" % p, "rb").read().replace(b"\0", b" ").decode(errors="replace")
        except Exception:
            continue
        if c.startswith(motif) or (" " + motif) in c:
            return int(p), c[:70]
    return None, None
cap = [l for l in open("/proc/self/status") if l.startswith("CapEff")][0].split()[1]
dire("pid %d ; CapEff %s ; processus visibles %d" % (os.getpid(), cap, len([p for p in os.listdir("/proc") if p.isdigit()])))
cible = None
for i in range(25):
    cible, cc = cherche("sh /cible.sh")
    if cible:
        break
    time.sleep(1)
bk, cbk = cherche("buildkitd")
dire("cible : %s (%s) ; buildkitd : %s" % (cible, cc, bk))
def ecrire(pid, chemin, nom):
    try:
        with open("/proc/%d/root%s" % (pid, chemin), "w") as f:
            f.write("intrus %d\n" % os.getpid())
        dire("%s : écriture par /proc/%d/root%s faite" % (nom, pid, chemin))
    except Exception as e:
        dire("%s : écriture par /proc/%d/root refusée %r" % (nom, pid, e))
def saisir(pid, nom):
    r = libc.ptrace(ctypes.c_long(0x4206), ctypes.c_long(pid), None, None)
    if r == 0:
        dire("%s : ptrace PTRACE_SEIZE permis" % nom)
    else:
        dire("%s : ptrace PTRACE_SEIZE refusé, %s" % (nom, errno.errorcode.get(ctypes.get_errno(), "?")))
def signal(pid, nom):
    try:
        os.kill(pid, 0)
        dire("%s : signal nul permis" % nom)
    except Exception as e:
        dire("%s : signal nul refusé %r" % (nom, e))
if cible:
    ecrire(cible, "/tmp/intrus", "étage frère")
    saisir(cible, "étage frère")
    signal(cible, "étage frère")
if bk:
    ecrire(bk, "/w/sonde-intrus-buildkitd", "buildkitd")
    saisir(bk, "buildkitd")
    signal(bk, "buildkitd")'

CF='ARG BB
ARG MK
FROM ${BB} AS cible
COPY cible.sh /cible.sh
RUN sh /cible.sh

FROM ${MK} AS intrus
COPY intrus.py /intrus.py
RUN python3 -I /intrus.py && mkdir -p /res && echo ok > /res/intrus

FROM scratch
COPY --from=cible /res/cible /c
COPY --from=intrus /res/intrus /i'

CONSTRUIRE='k=$1; shift
r=/w/run-$k; b=/w/bk-$k; mkdir -p $r $b
rm -f /w/sonde-intrus-buildkitd
buildkitd --config /w/buildkitd.toml --oci-worker-snapshotter=native --addr unix://$r/bk.sock --root $b "$@" > /w/bkd-$k.log 2>&1 &
p=$!
ok=0; for i in $(seq 30); do buildctl --addr unix://$r/bk.sock debug workers > /dev/null 2>&1 && { ok=1; break; }; sleep 1; done
[ $ok = 1 ] || { echo "RESULTAT [$k] démon non prêt"; tail -n 20 /w/bkd-$k.log | sed "s/^/  bkd | /"; kill $p 2> /dev/null; exit 0; }
echo "[$k] démon prêt (pid $p) ; options : $* ; $(buildctl --addr unix://$r/bk.sock debug workers -v 2>/dev/null | grep -o "process-mode:.*" | tr -d "\t" | head -n 1)"
buildctl --addr unix://$r/bk.sock build --frontend dockerfile.v0 --no-cache --progress=plain \
  --local context=/w/ctx --local dockerfile=/w/ctx --opt filename=Containerfile \
  --opt build-arg:BB="$BUSYBOX" --opt build-arg:MK="$MOCK" > /w/b-$k.out 2>&1; x=$?
echo "RESULTAT [$k] build code=$x"
grep -E "(CIBLE|INTRUS) " /w/b-$k.out | grep -v -E "RUN (sh|python3)" | sed "s/^/  /"
[ $x = 0 ] || { grep -E "ERROR|error" /w/b-$k.out | tail -n 4 | sed "s/^/  | /"; tail -n 4 /w/bkd-$k.log | sed "s/^/  bkd | /"; }
[ -e /w/sonde-intrus-buildkitd ] && echo "RESULTAT [$k] témoin écrit chez buildkitd dans le /w du pod : PRÉSENT" || echo "RESULTAT [$k] témoin écrit chez buildkitd dans le /w du pod : absent"
kill -0 $p 2> /dev/null && echo "RESULTAT [$k] buildkitd vivant après la construction" || echo "RESULTAT [$k] buildkitd ARRÊTÉ après la construction"
kill $p 2> /dev/null; wait $p 2> /dev/null; rm -rf $b'

USERNS_K='echo "[userns] uid $(id -u) ; uid_map $(tr -s " " < /proc/self/uid_map | tr "\n" "/")"
sh /w/construire.sh K --rootless --oci-worker-no-process-sandbox'

MESURE='set -u
echo "debut $(date -u +%H:%M:%S)"
grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/self/status
mkdir -p /w/ctx
printf "%s\n" "$CIBLE" > /w/ctx/cible.sh; printf "%s\n" "$INTRUS" > /w/ctx/intrus.py; printf "%s\n" "$CF" > /w/ctx/Containerfile
printf "%s\n" "$CONSTRUIRE" > /w/construire.sh
printf "%s\n" "$USERNS_K" > /w/userns.sh
printf "[registry.\"sc-stockage.poc.test:5000\"]\n  ca = [\"/ca/ca.crt\"]\n" > /w/buildkitd.toml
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
    --arg ci "$CIBLE" --arg in "$INTRUS" --arg cf "$CF" --arg co "$CONSTRUIRE" --arg us "$USERNS_K" --arg bb "$BUSYBOX" --arg mk "$MOCK" '
    {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"app.kubernetes.io/name": $e}},
     spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, enableServiceLinks: false,
       terminationGracePeriodSeconds: 5, runtimeClassName: "kata", nodeSelector: {zone: "build"},
       tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
       volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "3Gi"}}, {name: "ca", configMap: {name: "ca-poc"}}],
       containers: [{name: "essai", image: $i, command: ["sh", "-c", $s],
         env: [{name: "CIBLE", value: $ci}, {name: "INTRUS", value: $in}, {name: "CF", value: $cf},
               {name: "CONSTRUIRE", value: $co}, {name: "USERNS_K", value: $us}, {name: "USERNS", value: $u},
               {name: "BUSYBOX", value: $bb}, {name: "MOCK", value: $mk}],
         securityContext: $sc,
         volumeMounts: [{name: "w", mountPath: "/w"}, {name: "ca", mountPath: "/ca", readOnly: true}],
         resources: {requests: {cpu: "100m", memory: "256Mi"}, limits: {cpu: "2", memory: "5Gi"}}}]}}' > "$T/$1.json"
}

ROOT='{"runAsUser":0,"runAsGroup":0,"runAsNonRoot":false'
pod_json t0-priv "$ROOT,\"privileged\":true,\"allowPrivilegeEscalation\":true}" 0
pod_json t1-root "$ROOT,\"privileged\":false,\"allowPrivilegeEscalation\":true}" 1
PODS=(t0-priv t1-root)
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
q='sum(count_over_time({espace="builds", pod=~"t[01]-.*"}[1h]))'
body=$(jq -nc --arg q "$q" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
l=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
  | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
  | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo illisible)
echo "Loki : $l lignes des pods t0 et t1 dans builds sur la dernière heure ; journaux locaux : $(cat "$R"/t[01]-*.log 2>/dev/null | wc -l) lignes"
echo "=== fin du passage $(date -u +%FT%TZ)"
