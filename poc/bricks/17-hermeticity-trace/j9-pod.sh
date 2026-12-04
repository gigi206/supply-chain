#!/usr/bin/env bash
# Brique 17, jalon J9 (voie 1, « Essai signé ») : un pod d'essai, Tetragon v1.8.0 dans l'invité Kata sous le noyau -debug
# (handler kata-essai), dans kube-system, qui produit les événements et le sujet de la trace signée plus tard (J10, J11).
# Accord du propriétaire : « Lance J9 (Recommandé) », 04/12/2026 (11:10:30Z). Prédictions : resultats/j9-predictions.md.
# Variante de j7-tetragon.sh (non modifié). Écarts, tous dans ce fichier :
#   - un seul pod (celui du pod 1 de J7, sans shareProcessNamespace) et deux dry-runs ;
#   - sentinelle : après tetra tracingpolicy add (code 0), le même kubectl exec crée /var/run/tetragon/politique-chargee ;
#     le témoin monte le volume export en lecture seule et ne commence qu'après elle ;
#   - deux shells : le sh principal du témoin (né avant l'agent) lance le marqueur A et le nc A, puis un shell fils (né
#     après l'agent, script dans la variable FILS) lance le marqueur B, produit le sujet par /bin/busybox tee dans un
#     emptyDir, l'écrit dans son journal (préfixe « sujet| ») avec sa somme, puis lance le nc B ;
#   - relevé : UID du pod, identifiants des conteneurs, début et fin du témoin, sha256 de la politique, chemins de clés
#     (sans valeurs) du premier événement de chaque type, nombre et sha256 du fichier d'événements ; sujet reconstruit
#     sur l'hôte (le digest qui fait foi), somme du pod en recoupement ;
#   - retrait : le troisième nom ajouté par l'import (sha256:<configuration>, complément de J7) est retiré avec les deux
#     autres ; les sorties restent dans ~/.cache/supply-chain-poc/17/j9 (jusqu'à l'enveloppe vérifiée, J11).
# Aucun hôte extérieur : image de l'archive de J6 (sha256 recontrôlé), noyau de l'archive Kata du cache de la 08.
#
# Usage (racine du dépôt), en arrière-plan : DISTRO=rke2 mise exec -- poc/bricks/17-hermeticity-trace/j9-pod.sh
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
H08=$here/../08-trust-plane
. "$H08/commun.sh"
[ "$DISTRO" = rke2 ] || { echo "KO   J9 exige DISTRO=rke2 (DISTRO=$DISTRO)" >&2; exit 1; }
T=$HOME/.cache/supply-chain-poc/17/j9
mkdir -p "$T"

ARCHIVE=$O/telechargements/kata/kata-static-4.3.1-amd64.tar.zst
ARCHIVE_SHA=1463a2b86845f4d3d8e87f2f764ec59856fc0fee3520967a79ade32762be2e97   # KATA_STATIC_SHA de kata.sh
NOYAU=vmlinux-6.18.56-208-debug
CONF_ARCHIVE=opt/kata/share/defaults/kata-containers/runtime-rs/configuration-qemu-runtime-rs.toml
CONF_SHA=915b45824b6e13c28944b7a0ee9f923398debbd136507303ec09c3d3af0eed3c       # kata-manifeste.txt, ligne 5
BUSYBOX=$REG/amont/rancher/mirrored-library-busybox@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f   # comme J4
TG_ARCHIVE=$HOME/.cache/supply-chain-poc/17/j6/tetragon-amd64.tar
TG_ARCHIVE_SHA=bf5fbd966c0addf04e35d247674eef0ce2b164607fec6943734d8601fbe73cba   # J6
TG_TAG=quay.io/cilium/tetragon:v1.8.0
TG_IMAGE=quay.io/cilium/tetragon@sha256:ecd2dc7dc31beccc54e40b7a3180f4a7c1f5feb27c901c26fb83af80bd38504f   # amd64, J6
TG_CONFIG=sha256:189763672677480d714c762aeb693e129d186597e7d84319c66615c1725ec297   # troisième nom ajouté par l'import (J7)
VM_TAR=/var/lib/kata-essai/tetragon-amd64.tar
GRAF=https://192.168.161.13:3001
MESURE='echo "noyau : $(uname -r)"; if [ -e /sys/kernel/btf/vmlinux ]; then echo "btf : présent"; else echo "btf : absent"; fi'
# Témoin (shell principal, né avant l'agent) : attend la sentinelle, marqueur A et nc A, puis le shell fils (FILS).
# Ni $$ ni $(NOM) : Kubernetes les réécrit (J7). Les marqueurs sont bâtis à l'exécution.
TEMOIN='until [ -e /var/run/tetragon/politique-chargee ]; do sleep 1; done
echo "sentinelle vue $(date -u +%H:%M:%S)"
m="J9A$(date +%s)"
/bin/busybox echo "$m" > /dev/null & f=$!; wait "$f"
echo "marqueur A $(date -u +%H:%M:%S) $m fils $f"
/bin/busybox nc -w 1 127.0.0.1 9 < /dev/null > /dev/null 2>&1; echo "nc A $(date -u +%H:%M:%S) code $?"
sh -c "$FILS"; echo "shell fils code $?"
echo "temoin fin"'
# Shell fils, né après l'agent : marqueur B, sujet (contenu anodin, il part dans Loki), somme en recoupement, nc B.
FILS='echo "fils debut $(date -u +%H:%M:%S)"
m="J9B$(date +%s)"
/bin/busybox echo "$m" > /dev/null & f=$!; wait "$f"
echo "marqueur B $(date -u +%H:%M:%S) $m fils $f"
printf "brique 17, J9 : sujet de la trace d essai\nmarqueur %s\n" "$m" | /bin/busybox tee /travail/j9-sujet.txt > /dev/null; echo "tee code $?"
while IFS= read -r l; do echo "sujet|$l"; done < /travail/j9-sujet.txt
echo "somme $(/bin/busybox sha256sum /travail/j9-sujet.txt 2>&1)"
/bin/busybox nc -w 1 127.0.0.1 9 < /dev/null > /dev/null 2>&1; echo "nc B $(date -u +%H:%M:%S) code $?"
echo "fils fin"'
LECTEUR='until [ -e /var/run/tetragon/tetragon.log ]; do sleep 1; done; exec tail -F /var/run/tetragon/tetragon.log'
# Politique de connexion : celle de J7 (texte écrit de mémoire par la session), renommée, chargée après le démarrage.
POLITIQUE='apiVersion: cilium.io/v1alpha1
kind: TracingPolicy
metadata:
  name: j9-connect
spec:
  kprobes:
  - call: "tcp_connect"
    syscall: false
    args:
    - index: 0
      type: "sock"'

masque() { sed -u -e "s#$HOME#~#g" -e '/jeton\|token/I c\[ligne masquée : motif jeton|token]' -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }

# --- reprises de j4-noyau.sh ---
runtime() {
  sur sc-build "sudo $D_CRICTL info" 2>/dev/null | jq -c --arg h "$1" '.config.containerd.runtimes[$h] // empty | {runtimeType, runtimePath,
    privileged_without_host_devices, PodAnnotations, ContainerAnnotations, ConfigPath: .options.ConfigPath}' 2>/dev/null || true
}
conforme_vm() {
  grep -vF ' -> ' "$H08/resultats/kata-manifeste.txt" > "$T/manifeste.sha256"
  sur sc-build "cd / && sha256sum -c --quiet" < "$T/manifeste.sha256" > "$T/vm.out" 2>&1 || return 1
  [ "$(sur sc-build 'cd / && find opt/kata -type l -printf "%p -> %l\n" | sort')" = "$(grep -F ' -> ' "$H08/resultats/kata-manifeste.txt")" ] \
    && [ "$(sur sc-build 'find /opt/kata -type f | wc -l')" = "$(wc -l < "$T/manifeste.sha256")" ]
}
suspendre() {
  local i n r
  kubectl patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":true}}' >/dev/null
  for i in $(seq "$1"); do
    n=$(kubectl get pipelineruns -n builds -o json | jq '[.items[] | select(.status.completionTime == null)] | length')
    r=$(kubectl get pods -A --field-selector spec.nodeName=sc-build,status.phase=Running -o json \
      | jq '[.items[] | select(([.metadata.ownerReferences[]?.kind] | index("DaemonSet")) == null)] | length')
    [ "$n" = 0 ] && [ "$r" = 0 ] && { echo "rattrapage suspendu ; aucun PipelineRun actif, aucun pod hors DaemonSet sur sc-build"; return 0; }
    echo "attente $i : $n PipelineRun(s) actif(s), $r pod(s) hors DaemonSet sur sc-build"
    [ "$i" = "$1" ] || sleep 30
  done
  reprendre; return 1
}
reprendre() { kubectl patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":false}}' >/dev/null; echo "rattrapage repris"; }
redemarrer_agent() {
  local d=$(date +%s) k e i ok
  sur sc-build "sudo systemctl restart $D_AGENT"
  for i in $(seq 90); do
    k=$(runtime kata); e=$(runtime kata-essai); ok=0
    if [ "$1" = oui ]; then [ -n "$e" ] && ok=1; else [ -z "$e" ] && ok=1; fi
    [ -n "$k" ] && [ "$ok" = 1 ] && break
    sleep 2
  done
  kubectl wait --for=condition=Ready node/sc-build --timeout=180s >/dev/null || { echo "KO   sc-build non Ready"; return 1; }
  echo "$D_AGENT : $(sur sc-build "systemctl is-active $D_AGENT") ; kata chargé : $([ -n "$k" ] && echo oui || echo non) ; kata-essai chargé : $([ -n "$e" ] && echo oui || echo non) ; sc-build Ready $(( $(date +%s) - d )) s après le redémarrage"
}

# --- propres à J7, reprises ---
loki() { # requête LogQL de compte : nombre sur une heure, par Grafana (compte auditeur) ; « illisible » sinon
  local t=$(date -u +%s)000 body
  body=$(jq -nc --arg q "$1" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
    | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
    | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo "illisible"
}

controle_json() { # nom : pod restreint de builds sous kata (comme pod_json de J4)
  jq -n --arg n "$1" --arg i "$BUSYBOX" --arg s "$MESURE" '{apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds"},
    spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
      tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}], runtimeClassName: "kata",
      securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      containers: [{name: "mesure", image: $i, command: ["sh", "-c", $s],
        securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}},
        resources: {requests: {cpu: "10m", memory: "32Mi"}, limits: {cpu: "500m", memory: "256Mi"}}}]}}' > "$T/$1.json"
}
controle() { # nom : pod de contrôle lancé, terminé, journal
  controle_json "$1"
  kubectl delete pod -n builds "$1" --ignore-not-found --wait=true >/dev/null
  kubectl create -f "$T/$1.json" >/dev/null || { echo "KO   création de $1"; return 1; }
  kubectl wait -n builds "pod/$1" --for=jsonpath='{.status.phase}'=Succeeded --timeout=240s >/dev/null || { echo "KO   $1 non terminé"; kubectl delete pod -n builds "$1" --ignore-not-found --wait=false >/dev/null; return 1; }
  echo "### $1 (kata) :"; kubectl logs -n builds "$1" | sed 's/^/     /'
  kubectl delete pod -n builds "$1" --ignore-not-found --wait=false >/dev/null
}

essai_json() { # nom espace runtimeClass image-tetragon image-busybox compte partage(true|false) : pod d'essai, dans $T/<nom>.json
  jq -n --arg n "$1" --arg ns "$2" --arg rc "$3" --arg it "$4" --arg ib "$5" --arg sa "$6" --argjson sh "$7" \
    --arg temoin "$TEMOIN" --arg fils "$FILS" --arg lecteur "$LECTEUR" '
    {runAsNonRoot: true, runAsUser: 65532, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}, seccompProfile: {type: "RuntimeDefault"}} as $restreint
    | {requests: {cpu: "10m", memory: "32Mi"}, limits: {cpu: "100m", memory: "64Mi"}} as $petit
    | {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: $ns},
    spec: {restartPolicy: "Never", serviceAccountName: $sa, automountServiceAccountToken: false, enableServiceLinks: false,
      shareProcessNamespace: $sh, terminationGracePeriodSeconds: 5, runtimeClassName: $rc, nodeSelector: {zone: "build"},
      tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
      volumes: [{name: "export", emptyDir: {}}, {name: "travail", emptyDir: {}}],
      containers: [
        {name: "tetragon", image: $it, imagePullPolicy: "Never",
         command: ["/usr/bin/tetragon", "--enable-k8s-api=false", "--enable-cri=false",
                   "--export-filename=/var/run/tetragon/tetragon.log", "--export-file-perm=644"],
         securityContext: {privileged: true},
         volumeMounts: [{name: "export", mountPath: "/var/run/tetragon"}],
         resources: {requests: {cpu: "100m", memory: "256Mi"}, limits: {cpu: "1", memory: "1Gi"}}},
        {name: "temoin", image: $ib, command: ["sh", "-c", $temoin], env: [{name: "FILS", value: $fils}], securityContext: $restreint, resources: $petit,
         volumeMounts: [{name: "export", mountPath: "/var/run/tetragon", readOnly: true}, {name: "travail", mountPath: "/travail"}]},
        {name: "lecteur", image: $ib, command: ["sh", "-c", $lecteur], securityContext: $restreint, resources: $petit,
         volumeMounts: [{name: "export", mountPath: "/var/run/tetragon", readOnly: true}]}]}}' > "$T/$1.json"
}

ensembles() { # préfixe : noms d'images, digests de contenus et clés d'instantanés de containerd (k8s.io), triés, dans $T/<préfixe>.*
  sur sc-build "sudo $D_CTR -n k8s.io images ls -q" | sort > "$T/$1.images"
  sur sc-build "sudo $D_CTR -n k8s.io content ls -q" | sort > "$T/$1.contenus"
  sur sc-build "sudo $D_CTR -n k8s.io snapshots ls" | awk 'NR > 1 {print $1}' | sort > "$T/$1.instantanes"
  echo "$1 : $(wc -l < "$T/$1.images") noms, $(wc -l < "$T/$1.contenus") contenus, $(wc -l < "$T/$1.instantanes") instantanés"
}

etat_conteneurs() { # pod : état de chaque conteneur (raison, code, redémarrages), jamais le message des Events
  kubectl get pod -n kube-system "$1" -o json | jq -r '.status.containerStatuses[]? | "  \(.name) : \((.state // {}) | to_entries | map("\(.key) \(.value.reason // "-") code \(.value.exitCode // "-")") | join(", ")) ; redémarrages \(.restartCount)"'
}

attendre_tetragon() { # pod : conteneur tetragon démarré (code 0), ou raison d'attente/de fin (code 1), 240 s au plus
  local i s
  for i in $(seq 120); do
    s=$(kubectl get pod -n kube-system "$1" -o json | jq -r '.status.containerStatuses[]? | select(.name == "tetragon") | (.state // {}) | to_entries[0] | "\(.key) \(.value.reason // "-")"')
    case "$s" in running*) echo "tetragon démarré ($((i * 2)) s)"; return 0 ;; terminated*) echo "KO   tetragon terminé : $s"; return 1 ;; esac
    case "$s" in *ErrImageNeverPull*|*ImagePullBackOff*|*ErrImagePull*|*CreateContainerError*|*CreateContainerConfigError*) echo "KO   tetragon en attente : $s"; return 1 ;; esac
    sleep 2
  done
  echo "KO   tetragon non démarré en 240 s : ${s:-aucun état}"; return 1
}

rattachement() { # un événement process_exec sur l'entrée standard : PID, binaire, parent, PID du parent, docker, uid
  jq -c '{pid: .process_exec.process.pid, binaire: .process_exec.process.binary, parent: (.process_exec.parent.binary // null),
    pid_parent: (.process_exec.parent.pid // null), docker: (.process_exec.process.docker // null), uid: .process_exec.process.uid}' 2>/dev/null
}

exec_egal() { # binaire arguments fichier : événements process_exec égaux (binaire et arguments), dans le fichier ; leur nombre
  jq -c --arg b "$1" --arg a "$2" 'select(.process_exec.process.binary == $b and .process_exec.process.arguments == $a)' "$T/j9-tetragon.events" > "$3" 2>/dev/null
  wc -l < "$3"
}

analyser() { # pod : comptes par égalité, rattachement, chemins de clés, sujet ; code 1 si un niveau manque
  local p=$1 ev=$T/$1.events ko=0 ma mb pf c t d cid s1 s2
  grep '^{' "$T/$p.lecteur" > "$ev" || true
  echo "événements JSON recopiés : $(wc -l < "$ev") ; sha256 du fichier d'événements : $(sha256sum < "$ev" | cut -c1-64)"
  echo "types : $(jq -r 'keys[] | select(test("^process_|^policy_|^rate_"))' "$ev" 2>/dev/null | sort | uniq -c | awk '{printf "%s %s ; ", $2, $1}')"
  echo "binaires des exec (10 premiers) :"
  jq -r 'select(.process_exec) | .process_exec.process.binary' "$ev" 2>/dev/null | sort | uniq -c | sort -rn | head -10 | sed 's/^/    /'
  echo "## chemins de clés (sans valeurs) du premier événement de chaque type"
  for t in $(jq -r 'keys[] | select(test("^process_"))' "$ev" 2>/dev/null | sort -u); do
    jq -c --arg t "$t" 'select(has($t))' "$ev" | head -1 > "$T/premier.$t.json"
    echo "  $t : $(jq -r '[paths | map(if type == "number" then "[]" else . end) | join(".")] | unique | join(" ")' "$T/premier.$t.json" 2>/dev/null)"
  done
  echo "## S5 : marqueurs et parents"
  ma=$(awk '$1 == "marqueur" && $2 == "A" {print $4}' "$T/$p.temoin"); mb=$(awk '$1 == "marqueur" && $2 == "B" {print $4}' "$T/$p.temoin")
  if [ -n "$ma" ]; then
    c=$(exec_egal /bin/busybox "echo $ma" "$T/marqueur-A.json")
    echo "  marqueur A (shell principal, né avant l'agent) : $c événement(s) ; rattachement : $(head -1 "$T/marqueur-A.json" | rattachement)"
    [ "$c" -gt 0 ] || ko=1
  else echo "  marqueur A absent du journal du témoin"; ko=1; fi
  jq -c 'select(.process_exec.process.binary == "/bin/sh" and ((.process_exec.process.arguments // "") | contains("fils debut")))' "$ev" > "$T/fils.json" 2>/dev/null
  pf=$(head -1 "$T/fils.json" | jq -r '.process_exec.process.pid // empty' 2>/dev/null)
  echo "  exécution du shell fils : $(wc -l < "$T/fils.json") événement(s) ; rattachement : $(head -1 "$T/fils.json" | rattachement) ; longueur des arguments : $(head -1 "$T/fils.json" | jq '.process_exec.process.arguments | length' 2>/dev/null)"
  [ -n "$pf" ] || { echo "  exécutions de /bin/sh : $(jq -c 'select(.process_exec.process.binary == "/bin/sh")' "$ev" 2>/dev/null | wc -l)"; ko=1; }
  if [ -n "$mb" ]; then
    c=$(exec_egal /bin/busybox "echo $mb" "$T/marqueur-B.json")
    echo "  marqueur B (shell fils, né après l'agent) : $c événement(s) ; rattachement : $(head -1 "$T/marqueur-B.json" | rattachement)"
    echo "  parent de B = exécution du shell fils (PID $pf) : $([ -n "$pf" ] && [ "$(head -1 "$T/marqueur-B.json" | jq -r '.process_exec.parent.pid // empty')" = "$pf" ] && echo oui || echo non)"
    [ "$c" -gt 0 ] || ko=1
  else echo "  marqueur B absent du journal du témoin"; ko=1; fi
  c=$(exec_egal /bin/busybox "tee /travail/j9-sujet.txt" "$T/tee.json")
  echo "  tee du sujet : $c événement(s) ; rattachement : $(head -1 "$T/tee.json" | rattachement) ; parent = shell fils : $([ -n "$pf" ] && [ "$(head -1 "$T/tee.json" | jq -r '.process_exec.parent.pid // empty')" = "$pf" ] && echo oui || echo non)"
  [ "$c" -gt 0 ] || ko=1
  echo "## S6 : connexions (kprobe tcp_connect, /bin/busybox « nc -w 1 127.0.0.1 9 »)"
  echo "  codes de nc : $(grep '^nc ' "$T/$p.temoin" | awk '{print $2 "=" $5}' | tr '\n' ' ')"
  jq -c 'select(.process_kprobe.function_name == "tcp_connect" and .process_kprobe.process.binary == "/bin/busybox" and .process_kprobe.process.arguments == "nc -w 1 127.0.0.1 9")' "$ev" > "$T/nc.json" 2>/dev/null
  echo "  événements tcp_connect : $(jq -c 'select(.process_kprobe.function_name == "tcp_connect")' "$ev" 2>/dev/null | wc -l) ; dont nc vers la boucle : $(wc -l < "$T/nc.json")"
  jq -r '"    nc : PID \(.process_kprobe.process.pid), parent \(.process_kprobe.parent.binary // "-") (PID \(.process_kprobe.parent.pid // "-")), heure \(.time[11:19])"' "$T/nc.json" 2>/dev/null
  [ "$(wc -l < "$T/nc.json")" -ge 2 ] || ko=1
  echo "## S9 : champ docker et identifiant du conteneur témoin"
  d=$(head -1 "$T/marqueur-A.json" | jq -r '.process_exec.process.docker // empty' 2>/dev/null)
  cid=$(jq -r '.status.containerStatuses[]? | select(.name == "temoin") | .containerID // empty' "$T/$p.pod.json" | sed 's#^containerd://##')
  echo "  docker : ${#d} caractères ; identifiant Kubernetes : ${#cid} caractères ; préfixe : $([ -n "$d" ] && [[ $cid == "$d"* ]] && echo oui || echo non)"
  echo "## S8 : sujet"
  grep '^sujet|' "$T/$p.temoin" | cut -c7- > "$T/sujet.txt"
  s1=$(sha256sum < "$T/sujet.txt" | cut -c1-64); s2=$(awk '$1 == "somme" {print $2}' "$T/$p.temoin")
  echo "  sujet reconstruit sur l'hôte : $(wc -l < "$T/sujet.txt") lignes, $(wc -c < "$T/sujet.txt") octets, sha256 $s1"
  echo "  somme écrite dans le pod : ${s2:-absente} ; égales : $([ "$s1" = "$s2" ] && echo oui || echo non)"
  [ -s "$T/sujet.txt" ] || ko=1
  return $ko
}

mesurer() { # nom : le pod d'essai, de la création à la suppression ; code 1 si un niveau manque
  local p=$1 rc=0 d t0 i h pr deb fin_
  essai_json "$p" kube-system kata-essai "$TG_IMAGE" "$BUSYBOX" default false
  kubectl delete pod -n kube-system "$p" --ignore-not-found --wait=true >/dev/null
  t0=$(date +%s)
  kubectl create -f "$T/$p.json" >/dev/null || { echo "KO   création de $p"; return 1; }
  echo "### $p (shareProcessNamespace false), créé à $(date -u +%H:%M:%S)"
  if ! attendre_tetragon "$p"; then etat_conteneurs "$p"; rc=1
  else
    for i in $(seq 60); do
      kubectl exec -n kube-system "$p" -c tetragon -- tetra status > "$T/$p.status" 2>&1 && break
      sleep 2
    done
    echo "tetra status ($(date -u +%H:%M:%S), essai $i) : $(head -1 "$T/$p.status" | cut -c1-160)"
    h=$(date -u +%H:%M:%S)
    printf '%s\n' "$POLITIQUE" | kubectl exec -i -n kube-system "$p" -c tetragon -- sh -c 'cat > /tmp/j9-connect.yaml && tetra tracingpolicy add /tmp/j9-connect.yaml && touch /var/run/tetragon/politique-chargee' > "$T/$p.politique" 2>&1
    pr=$?
    echo "politique tcp_connect chargée puis sentinelle posée, commande lancée à $h : code $pr ; $(tail -1 "$T/$p.politique" | cut -c1-160)"
    [ "$pr" = 0 ] || rc=1
    for i in $(seq 120); do
      [ "$(kubectl get pod -n kube-system "$p" -o json | jq -r '.status.containerStatuses[]? | select(.name == "temoin") | .state | keys[0]')" = terminated ] && break
      [ $(( $(date +%s) - t0 )) -ge 240 ] && break
      sleep 2
    done
    sleep 5
  fi
  echo "fenêtre close à $(date -u +%H:%M:%S), $(( $(date +%s) - t0 )) s après la création"
  etat_conteneurs "$p"
  echo "## relevé du pod (S10)"
  kubectl get pod -n kube-system "$p" -o json > "$T/$p.pod.json"
  jq -r '"UID du pod : \(.metadata.uid) (\(.metadata.uid | length) caractères)"' "$T/$p.pod.json"
  jq -r '.status.containerStatuses[]? | "  conteneur \(.name) : \(.containerID // "-")"' "$T/$p.pod.json"
  deb=$(jq -r '.status.containerStatuses[]? | select(.name == "temoin") | .state.terminated.startedAt // empty' "$T/$p.pod.json")
  fin_=$(jq -r '.status.containerStatuses[]? | select(.name == "temoin") | .state.terminated.finishedAt // empty' "$T/$p.pod.json")
  echo "témoin : début ${deb:--}, fin ${fin_:--}$([ -n "$deb" ] && [ -n "$fin_" ] && echo " ; durée $(( $(date -d "$fin_" +%s) - $(date -d "$deb" +%s) )) s")"
  echo "sha256 du texte de la politique : $(printf '%s\n' "$POLITIQUE" | sha256sum | cut -c1-64)"
  kubectl logs -n kube-system "$p" -c temoin > "$T/$p.temoin" 2>&1 || true
  kubectl logs -n kube-system "$p" -c lecteur > "$T/$p.lecteur" 2>&1 || true
  kubectl logs -n kube-system "$p" -c tetragon > "$T/$p.tetragon" 2>&1 || true
  echo "## témoin (hors marqueurs, nc et sujet) :"; grep -v -E '^(marqueur|nc|sujet\|)' "$T/$p.temoin" | sed 's/^/    /'
  echo "## journal de tetragon : $(wc -l < "$T/$p.tetragon") lignes ; niveaux : $(grep -o -E 'level=[a-z]+' "$T/$p.tetragon" | sort | uniq -c | awk '{printf "%s %s ; ", $2, $1}')"
  grep -E 'level=(error|fatal|panic)' "$T/$p.tetragon" | cut -c1-240 | head -12 | sed 's/^/    /'
  analyser "$p" || rc=1
  kubectl delete pod -n kube-system "$p" --ignore-not-found --wait=true --timeout=120s >/dev/null || echo "KO   suppression de $p"
  echo "## Loki (30 s après la suppression)"; sleep 30
  for c in temoin lecteur tetragon; do
    d=$(loki "sum(count_over_time({espace=\"kube-system\", pod=\"$p\", conteneur=\"$c\"}[1h]))")
    echo "lignes de $p/$c dans Loki (1 h) : $d"
    [ "$d" = illisible ] && rc=1
  done
  return $rc
}

etape_avant() {
  local f n e r ko=0
  echo "## nœuds"; kubectl get nodes -o json | jq -r '.items[] | "  \(.metadata.name) : Ready \([.status.conditions[] | select(.type == "Ready")][0].status)"'
  echo "## Grafana : comptage de {espace=\"kube-system\"} sur une heure"
  n=$(loki 'sum(count_over_time({espace="kube-system"}[1h]))'); echo "  lignes : $n"
  [ "$n" = illisible ] && { echo "KO   Grafana ne répond pas : arrêt avant tout ssh"; return 1; }
  echo "## politiques d'images en service"
  kubectl get imagevalidatingpolicies.policies.kyverno.io -o json 2>&1 | jq -r '.items[]? | "  IVP \(.metadata.name) : \(.spec.validationActions) \([.spec.matchImageReferences[]?.glob])"' 2>/dev/null
  echo "  ImageValidatingPolicy : $(kubectl get imagevalidatingpolicies.policies.kyverno.io -o name 2>/dev/null | wc -l)"
  echo "  images-zot-par-digest : $(kubectl get validatingpolicies.policies.kyverno.io images-zot-par-digest -o jsonpath='{.spec.validationActions}' 2>&1)"
  echo "## pod de contrôle sous kata"
  controle j9-0-kata-avant || return 1
  echo "## RuntimeClass kata-essai"
  kubectl apply --server-side -f "$here/essai/runtimeclass-essai.yaml" >/dev/null
  kubectl get runtimeclass kata-essai -o json | jq -c '{handler, overhead, scheduling}'
  echo "## dry-runs serveur (même fonction ; différences : espace, RuntimeClass, image, compte de service)"
  for f in false; do
    essai_json "j9-essai-$f" kube-system kata-essai "$TG_IMAGE" "$BUSYBOX" default "$f"
    essai_json "j9-jumeau-$f" builds kata "$BUSYBOX" "$BUSYBOX" build "$f"
    for e in "j9-essai-$f" "j9-jumeau-$f"; do
      if kubectl create --dry-run=server -f "$T/$e.json" > "$T/dry.out" 2>&1; then echo "OK   $e (shareProcessNamespace $f) admis"
      else r=$(tr '\n' ' ' < "$T/dry.out" | cut -c1-300); echo "KO   $e (shareProcessNamespace $f) refusé : $r"; ko=1; fi
    done
  done
  if [ "$ko" = 1 ]; then kubectl delete runtimeclass kata-essai --ignore-not-found >/dev/null; echo "RuntimeClass kata-essai supprimée"; return 1; fi
}

etape_pose() {
  local c v
  echo "## section kata avant la pose"
  runtime kata | tee "$T/kata-avant.json"
  [ -s "$T/kata-avant.json" ] || { echo "KO   runtime kata absent de crictl info"; return 1; }
  echo "## snapshotter (crictl info) : $(sur sc-build "sudo $D_CRICTL info" 2>/dev/null | jq -c '{snapshotter: .config.containerd.snapshotter, kata: .config.containerd.runtimes.kata.snapshotter}' 2>/dev/null)"
  echo "## /opt/kata conforme au manifeste avant la pose : $(conforme_vm && echo oui || echo NON)"
  echo "## rattrapage"
  suspendre 1 || { echo "KO   suspension refusée : rien n'est copié"; return 1; }
  echo oui > "$T/pose-commencee"
  echo "## archives : Kata $(echo "$ARCHIVE_SHA  $ARCHIVE" | sha256sum -c --quiet && echo "sha256 revérifié" || echo KO) ; Tetragon $(echo "$TG_ARCHIVE_SHA  $TG_ARCHIVE" | sha256sum -c --quiet && echo "sha256 revérifié" || echo KO)"
  echo "$ARCHIVE_SHA  $ARCHIVE" | sha256sum -c --quiet && echo "$TG_ARCHIVE_SHA  $TG_ARCHIVE" | sha256sum -c --quiet || return 1
  mkdir -p "$T/charge" "$T/essai"
  zstd -dc "$ARCHIVE" | tar -x -C "$T/charge" "./opt/kata/share/kata-containers/$NOYAU" "./$CONF_ARCHIVE"
  echo "$CONF_SHA  $T/charge/$CONF_ARCHIVE" | sha256sum -c --quiet && echo "OK   configuration de l'archive = celle du manifeste" || return 1
  cp "$T/charge/opt/kata/share/kata-containers/$NOYAU" "$T/essai/$NOYAU" || return 1
  c=$(grep -c '^kernel = ' "$T/charge/$CONF_ARCHIVE")
  [ "$c" = 1 ] || { echo "KO   $c lignes kernel dans la configuration"; return 1; }
  sed "s#^kernel = .*#kernel = \"/var/lib/kata-essai/$NOYAU\"#" "$T/charge/$CONF_ARCHIVE" > "$T/essai/configuration-essai.toml"
  echo "diff de la configuration d'essai :"; diff "$T/charge/$CONF_ARCHIVE" "$T/essai/configuration-essai.toml" | sed 's/^/  /'
  (cd "$T/essai" && sha256sum "$NOYAU" configuration-essai.toml) > "$T/essai.sha256"
  v=$(sur sc-build 'df -B1M --output=avail /var/lib | tail -1' | tr -d ' ')
  echo "## sc-build : place libre sous /var/lib : $v Mo"
  [ "$v" -gt 1024 ] || { echo "KO   moins de 1024 Mo libres"; return 1; }
  tar -C "$T/essai" -cf - "$NOYAU" configuration-essai.toml \
    | sur sc-build 'sudo install -d -m 0755 /var/lib/kata-essai && sudo tar -C /var/lib/kata-essai --no-same-owner -xf -'
  sur sc-build 'cd /var/lib/kata-essai && sha256sum -c --quiet' < "$T/essai.sha256" && echo "OK   /var/lib/kata-essai : noyau et configuration conformes" || return 1
  echo "## fichier d'appoint"
  sur sc-build 'sudo tee /var/lib/rancher/rke2/agent/etc/containerd/config-v3.toml.d/kata-essai.toml >/dev/null && sudo chmod 0644 /var/lib/rancher/rke2/agent/etc/containerd/config-v3.toml.d/kata-essai.toml' < "$here/essai/kata-essai.toml"
  sur sc-build 'sudo cat /var/lib/rancher/rke2/agent/etc/containerd/config-v3.toml.d/kata-essai.toml' | cmp -s - "$here/essai/kata-essai.toml" \
    && echo "OK   kata-essai.toml posé, identique au fichier versionné" || return 1
  echo "## redémarrage de $D_AGENT"
  redemarrer_agent oui || return 1
  echo "## import de l'image (rattrapage toujours suspendu)"
  ensembles avant-import
  sur sc-build "sudo tee $VM_TAR >/dev/null" < "$TG_ARCHIVE"
  v=$(sur sc-build "sudo sha256sum $VM_TAR" | cut -c1-64)
  [ "$v" = "$TG_ARCHIVE_SHA" ] && echo "OK   archive sur sc-build : sha256 $v" || { echo "KO   archive sur sc-build : sha256 $v"; return 1; }
  sur sc-build "sudo $D_CTR -n k8s.io images import --platform linux/amd64 $VM_TAR" 2>&1 | sed 's/^/  ctr : /'
  sur sc-build "sudo find $VM_TAR -delete"
  ensembles apres-import
  for c in images contenus instantanes; do comm -13 "$T/avant-import.$c" "$T/apres-import.$c" > "$T/ajouts.$c"; echo "  ajouts ($c) : $(wc -l < "$T/ajouts.$c")"; done
  sed 's/^/    nom ajouté : /' "$T/ajouts.images"
  grep -qx "$TG_TAG" "$T/apres-import.images" && grep -qx "$TG_IMAGE" "$T/apres-import.images" && echo "OK   R2 : deux noms (étiquette et digest)" || { echo "KO   R2 : noms manquants"; return 1; }
  grep -qx "$TG_CONFIG" "$T/apres-import.images" && echo "OK   S2 : troisième nom $TG_CONFIG présent" || echo "ÉCART S2 : troisième nom $TG_CONFIG absent"
  sur sc-build "sudo $D_CRICTL inspecti $TG_IMAGE" > "$T/inspecti.json" 2>&1 && echo "OK   R2 : crictl inspecti trouve $TG_IMAGE (id $(jq -r '.status.id // "?"' "$T/inspecti.json" | cut -c1-19))" || { echo "KO   R2 : crictl inspecti : $(head -1 "$T/inspecti.json" | cut -c1-200)"; return 1; }
  reprendre
  echo "## sections après la pose"
  echo "kata-essai : $(runtime kata-essai)"
  runtime kata > "$T/kata-apres.json"
  cmp -s "$T/kata-avant.json" "$T/kata-apres.json" && echo "OK   section kata identique avant et après la pose" || { echo "ÉCART section kata changée :"; cat "$T/kata-apres.json"; }
  echo "## /opt/kata conforme au manifeste après la pose : $(conforme_vm && echo oui || echo NON)"
}

etape_mesure() {
  echo "## pod d'essai, sans shareProcessNamespace"
  mesurer j9-tetragon
}

etape_retrait() {
  local p c r ko=0
  echo "## pods d'essai supprimés (avant la suspension)"
  for p in j9-tetragon; do kubectl delete pod -n kube-system "$p" --ignore-not-found --wait=true --timeout=120s >/dev/null || ko=1; done
  echo "pods j9 restants dans kube-system : $(kubectl get pods -n kube-system -o name | grep -c 'j9-' || true) (0 attendu)"
  echo "## rattrapage"
  suspendre 20 || { echo "KO   suspension refusée après 20 essais : retrait à faire (image importée, handler kata-essai déclaré, RuntimeClass supprimée)"; kubectl delete runtimeclass kata-essai --ignore-not-found >/dev/null; return 1; }
  echo "## image retirée"
  sur sc-build "sudo $D_CTR -n k8s.io images rm --sync $TG_TAG $TG_IMAGE $TG_CONFIG" 2>&1 | sed 's/^/  ctr : /'
  if [ -s "$T/avant-import.images" ]; then
    ensembles apres-retrait
    for c in images contenus instantanes; do
      [ -f "$T/ajouts.$c" ] || continue
      r=$(comm -12 "$T/ajouts.$c" "$T/apres-retrait.$c" | wc -l)
      echo "  ajouts de l'import encore présents ($c) : $r (0 attendu)"; [ "$r" = 0 ] || ko=1
    done
  fi
  echo "  noms tetragon ou $TG_CONFIG restants : $(sur sc-build "sudo $D_CTR -n k8s.io images ls -q" | grep -c -e tetragon -e "$TG_CONFIG" || true) (0 attendu)"
  echo "## fichier d'appoint et dossier d'essai supprimés"
  sur sc-build 'sudo rm -f /var/lib/rancher/rke2/agent/etc/containerd/config-v3.toml.d/kata-essai.toml && if [ -d /var/lib/kata-essai ]; then sudo find /var/lib/kata-essai -delete; fi; ls -d /var/lib/kata-essai 2>/dev/null | wc -l; ls /var/lib/rancher/rke2/agent/etc/containerd/config-v3.toml.d/' \
    | paste -sd' ' | sed 's/^/dossier d essai restant (0 attendu) puis fichiers d appoint : /'
  echo "## redémarrage de $D_AGENT"
  redemarrer_agent non || { reprendre; return 1; }
  reprendre
  echo "## RuntimeClass kata-essai"
  kubectl delete runtimeclass kata-essai --ignore-not-found >/dev/null
  echo "RuntimeClass kata-essai : $(kubectl get runtimeclass kata-essai -o name 2>/dev/null | wc -l) (0 attendu)"
  echo "## état après le retrait"
  echo "kata-essai dans crictl info : $([ -n "$(runtime kata-essai)" ] && echo présent || echo absent)"
  runtime kata > "$T/kata-retrait.json"
  [ -s "$T/kata-avant.json" ] && { cmp -s "$T/kata-avant.json" "$T/kata-retrait.json" && echo "OK   section kata identique à celle d'avant la pose" || { echo "ÉCART section kata différente d'avant la pose"; ko=1; }; }
  echo "/opt/kata conforme au manifeste : $(conforme_vm && echo oui || { ko=1; echo NON; })"
  echo "## pod de contrôle sous kata"
  controle j9-9-kata-apres || ko=1
  echo "## S14 : sorties gardées dans $T : $(find "$T" -type f | wc -l) fichiers ; événements $([ -s "$T/j9-tetragon.events" ] && echo présents || echo absents) ; sujet $([ -s "$T/sujet.txt" ] && echo présent || echo absent)"
  return $ko
}

lance() { # étape : journal resultats/j9-<étape>.log ; code de l'étape
  local rc
  chrono "17 J9 $1"
  { echo "# j9-pod.sh $1, $(date -u +%Y-%m-%dT%H:%M:%SZ)"; ( "etape_$1" ); echo "code $?" > "$T/rc"; } 2>&1 | masque | tee "$R/j9-$1.log"
  rc=$(sed 's/code //' "$T/rc")
  echo "# fin $1 (code $rc), $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j9-$1.log"
  chrono "17 J9 $1 fait" "code $rc"
  return "$rc"
}

fin() { echo "$1" > "$T/code-final"; exit "$1"; }
RETRAIT_FAIT=non
signal() { # INT ou TERM : retrait joué une fois si la pose a commencé
  trap '' INT TERM
  echo "signal reçu à $(date -u +%H:%M:%S)" | tee -a "$R/j9-signal.log"
  if grep -qx oui "$T/pose-commencee" && [ "$RETRAIT_FAIT" = non ]; then RETRAIT_FAIT=oui; lance retrait; fi
  fin 130
}
trap signal INT TERM

[ -d "$T" ] && find "$T" -mindepth 1 -delete   # restes d'un passage précédent (ensembles, journaux bruts)
echo non > "$T/pose-commencee"
echo en-cours > "$T/code-final"
lance avant || fin 1
lance pose; rp=$?
if ! grep -qx oui "$T/pose-commencee"; then
  echo "pose arrêtée avant toute copie : RuntimeClass kata-essai supprimée"
  kubectl delete runtimeclass kata-essai --ignore-not-found >/dev/null
  reprendre
  fin 1
fi
rm_=0
[ "$rp" = 0 ] && { lance mesure || rm_=1; }
RETRAIT_FAIT=oui
lance retrait; rr=$?
[ "$rp" = 0 ] && [ "$rm_" = 0 ] && [ "$rr" = 0 ] && fin 0
fin 1
