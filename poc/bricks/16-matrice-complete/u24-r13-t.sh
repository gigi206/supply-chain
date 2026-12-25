#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, racine Debian 13 : banc en pod de la tâche fusionnée (ubuntu2404/racine-debian13/taches/construire-builder.yaml,
# non signée). Pods nus de builds : ni TaskRun, ni signature, ni écriture dans Zot, OpenBao laissé tel quel.
# Prédictions RT-1 à RT-13 : resultats/u24-r13-t-predictions.md. Accord : « Lancer le banc (Reco.) », réponse « 1 »,
# 2026-12-25T20:37:57Z, question 2026-12-25T20:36:42Z (journal de la session). Une seule relance, si l'échec vient du réseau ou
# d'un défaut de lecture du script, sans toucher à la tâche : PASSAGE=2 RAISON='…'.
# Modèles : u24-t-banc.sh (noble), d12-t.sh (deux prefetchs), u24-b.sh (VM). Une seule étape, dans l'ordre :
#   1. contrôles locaux ; 2. seuils de l'hôte, relus toutes les 5 min pendant 2 h au plus, jamais abaissés ; 3. virsh : réseau et VM
#   éteintes parmi les trois ; 4. disque de sc-build, lu par l'API ; 5. PVC de 3 Gi et quatre pods ; 6. à toute sortie, même en échec :
#   retrait, puis arrêt des seules VM démarrées ici. Retrait non confirmé : VM laissées allumées, et dit.
# Valeurs lues dans les fichiers (pipeline signée de Debian 12, listes, journaux), jamais recopiées.
# Usage (racine du dépôt), hors de l'application pour que le retrait survive à son arrêt :
#   systemd-run --user --wait --collect --unit=u24-r13-t -p TimeoutStopSec=1500 -p WorkingDirectory="$PWD" -E PATH="$PATH" -E DISTRO=rke2 \
#     -E ACCORD='Lancer le banc (Reco.)' "$(command -v mise)" exec -- bash poc/bricks/16-matrice-complete/u24-r13-t.sh
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, S, P, KUBECONFIG
B=$repo/poc/bricks
RES=$h/resultats
C16=$HOME/.cache/supply-chain-poc/16
PASSAGE=${PASSAGE:-1}
T=$C16/u24-r13-t-p$PASSAGE
J=$RES/u24-r13-t-passage$PASSAGE.log
MARQUEUR=$C16/u24-r13-sec-ok
TCB=$h/ubuntu2404/racine-debian13/taches/construire-builder.yaml
TPR=$h/auto-amorcage/taches/prefetch-deb.signee.yaml          # prefetch trixie : fichier signé du bundle 0af5fd86 (d12-t2-bundles-taches.log, T2-7)
TPN=$h/ubuntu2404/taches/prefetch-deb.signee.yaml
TPP=$h/ubuntu2404/taches/preparer-builder.signee.yaml
PI=$h/debian12/pipelines/builder-sbuild.signee.yaml
LCH=$h/ubuntu2404/chroot-noble.txt
J_U=$RES/u24-t-banc.log
J_D=$RES/d12-t-banc.log
CA=$P/ca-poc.crt
GRAF=https://${REG_HOTE%:*}:3001
NET=supply-chain-poc
VMS="sc-stockage sc-confiance sc-build"
NS=builds
PVC=essai-u24-r13
P_R=essai-u24-r13-prefetch-racine P_C=essai-u24-r13-prefetch-noble P_P=essai-u24-r13-preparer P_K=essai-u24-r13-construire
PODS="$P_R $P_C $P_P $P_K"
LIMITES='{"cpu": "2", "memory": "6Gi"}'
DEFAUTS=$(yq -o=json '.default' "$B/08c-durcissement/politiques/tekton-defauts.yaml")
MEM_AUTRES=5500 MEM_MIN=3000 DISQUE_SEUIL=15360   # Mo, valeurs de u24-b.sh
BESOIN_MO=1500     # Mio sur sc-build : 238 Mo de paquets, 102 d'archives, 1 072 d'image, index (u24-r13-t-predictions.md)
ECARTS=0 CREE=non GARDE="" DEMARREES="" PHASE=""

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
script_de() { yq '.spec.steps[0].script' "$1"; }
param() { T_=$1 N_=$2 yq '.spec.tasks[] | select(.name == strenv(T_)) | .params[] | select(.name == strenv(N_)) | .value' "$PI"; }
kc() { env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl "$@"; }
masque() { sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]'; }

# --- 1. valeurs et scripts rendus ---
valeurs() {
  local be1b=$h/u24-be1b.sh v
  INSTANTANE=$(sed -n 's/^SNAP=\(https:.*\)$/\1/p' "$be1b"); SDE_CHROOT=$(sed -n 's/^SDE=\([0-9]*\)$/\1/p' "$be1b")
  IR=$(sed -nE 's/^OK   E1 noble : InRelease du miroir égal au relevé : ([0-9a-f]{64})$/\1/p' "$RES/u24-be1-local.log")
  IRS=$(sed -nE 's/^OK   E1 noble-security : InRelease du miroir égal au relevé : ([0-9a-f]{64})$/\1/p' "$RES/u24-be1-local.log")
  L_CH=$(awk '{print $4, $5, $6}' "$LCH" | sort -k3,3); L_RA=$(param prefetch liste)
  GO_ARCHIVE=$(param preparer go-archive); GO_SHA=$(param preparer go-sha256)
  NODE_ARCHIVE=$(sed -n 's/^NODE_ARCHIVE=\(.*@sha256:[0-9a-f]\{64\}\)$/\1/p' "$RES/u24-node-n4-publier.log")
  NODE_SHA=$(sed -nE 's/^OK   Q2 sha256 de la copie = ligne vérifiée : ([0-9a-f]{64})$/\1/p' "$RES/u24-node-n4-publier.log")
  NODE_BIN=$(sed -nE 's/^- Le binaire extrait `bin\/node` : [0-9 ]+ octets, sha256 `([0-9a-f]{64})`.*/\1/p' "$RES/u24-node-forme-question.md")
  CA_SHA=$(sed -nE 's/^OK   LOT-3 sha256 du lot : ([0-9a-f]{64})$/\1/p' "$RES/u24-t-lot.log")
  GRAINE=$(yq '.spec.steps[0].image' "$TCB"); AMORCE_IMG=$(yq '.spec.steps[0].image' "$TPN"); OUTILS_IMG=$(yq '.spec.steps[0].image' "$TPP")
  RACINE_ATT=$(sed -n 's/^ *couche racine sha256:\([0-9a-f]*\) (\([0-9]*\) octets) ;.*/\1 \2/p' "$J_D" | sort -u)
  COUCHE_ATT=$(sed -n 's/^ *couche racine .* ; couche du chroot sha256:\([0-9a-f]*\) (\([0-9]*\) octets), .*/\1 \2/p' "$J_U" | sort -u)
  for v in INSTANTANE SDE_CHROOT IR IRS GO_ARCHIVE GO_SHA NODE_ARCHIVE NODE_SHA NODE_BIN CA_SHA GRAINE AMORCE_IMG OUTILS_IMG RACINE_ATT COUCHE_ATT; do
    [ "$(printf '%s\n' "${!v}" | grep -c .)" = 1 ] && [ "${!v}" != null ] || { echo "KO   valeur vide ou multiple : $v" >&2; exit 1; }
  done
  # shellcheck disable=SC2086
  MANIF_ATT=$(python3 -I -c 'import contextlib, io, os, runpy, sys
os.chdir(sys.argv[1])
with contextlib.redirect_stdout(io.StringIO()):
    m = runpy.run_path(sys.argv[2])["man"]
print(m(sys.argv[3], int(sys.argv[4]), sys.argv[5], int(sys.argv[6])))' "$repo" "$h/u24-r13-manifeste.py" $RACINE_ATT $COUCHE_ATT)
  N_CH=$(grep -c . <<< "$L_CH"); O_CH=$(awk '{s += $2} END {print s}' <<< "$L_CH"); N_RA=$(grep -c . <<< "$L_RA"); O_RA=$(awk '{s += $2} END {print s}' <<< "$L_RA")
  attendu "listes : paquets et octets (racine, chroot)" "$N_RA $O_RA $N_CH $O_CH" "199 133065812 132 104517806"
  attendu "liste du prefetch trixie = liste de construire" "$(param construire liste | grep . | sha256sum | cut -c1-64)" "$(grep . <<< "$L_RA" | sha256sum | cut -c1-64)"
  echo "attendus : racine $RACINE_ATT ; couche du chroot $COUCHE_ATT ; manifeste $MANIF_ATT"
}
env_json() { # NOM=valeur… : tableau env d'un conteneur
  local x; for x in "$@"; do jq -n --arg n "${x%%=*}" --arg v "${x#*=}" '{name: $n, value: $v}'; done | jq -s '.'
}
rendre() {
  local x f
  for x in "prefetch-racine:$TPR" "prefetch-noble:$TPN" "preparer:$TPP" "construire:$TCB"; do
    script_de "${x#*:}" | sed -e 's#\$(workspaces\.\([a-z]*\)\.path)#/workspace/\1#g' -e 's#\$(results\.\([A-Z_]*\)\.path)#/resultats/\1#g' > "$T/${x%%:*}.sh"
    attendu "${x%%:*} : variables de Tekton restantes" "$(grep -cE '\$\((params|workspaces|results|context)\.' "$T/${x%%:*}.sh" || true)" 0
  done
  attendu "syntaxes" "$(sh -n "$T/prefetch-racine.sh" && sh -n "$T/prefetch-noble.sh" && sh -n "$T/preparer.sh" && bash -n "$T/construire.sh" && echo ok)" ok
  env_json "INSTANTANE=$(param prefetch instantane)" "INRELEASE=$(param prefetch inrelease)" "LISTE=$L_RA" HOME=/tmp > "$T/env-prefetch-racine.json"
  env_json "INSTANTANE=$INSTANTANE" "INRELEASE=$IR" "INSTANTANE_SECURITE=$INSTANTANE" "INRELEASE_SECURITE=$IRS" "LISTE=$L_CH" "CA_SHA256=$CA_SHA" HOME=/tmp > "$T/env-prefetch-noble.json"
  env_json "GO_ARCHIVE=$GO_ARCHIVE" "GO_SHA256=$GO_SHA" "NODE_ARCHIVE=$NODE_ARCHIVE" "NODE_SHA256=$NODE_SHA" > "$T/env-preparer.json"
  env_json "INSTANTANE=$(param construire instantane)" "INRELEASE=$(param construire inrelease)" "LISTE=$L_RA" "AMORCE_PAQUETS=$(param construire amorce)" \
    "SDE=$(param construire sde)" "INCLURE=$(param construire inclure)" "GO_SHA256=$GO_SHA" "NODE_SHA256=$NODE_SHA" "NODE_BIN_SHA256=$NODE_BIN" \
    "SDE_CHROOT=$SDE_CHROOT" "INSTANTANE_CHROOT=$INSTANTANE" "INRELEASE_CHROOT=$IR" "INRELEASE_SECURITE=$IRS" "LISTE_CHROOT=$L_CH" > "$T/env-construire.json"
  attendu "variables vides ou null" "$(jq -s '[.[][] | select(.value == "" or .value == "null")] | length' "$T"/env-*.json)" 0
  for x in "prefetch-racine:$TPR" "prefetch-noble:$TPN" "preparer:$TPP" "construire:$TCB"; do
    f=${x%%:*}
    attendu "$f : variables passées = variables de la tâche" "$(jq -r '.[].name' "$T/env-$f.json" | sort | paste -sd' ')" "$(yq '.spec.steps[0].env[].name' "${x#*:}" | sort | paste -sd' ')"
  done
}

# --- pods ---
base_pod() { # nom tâche pipelineTask(ou -)
  jq -n --arg n "$1" --arg t "$2" --arg pt "$3" '{apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds",
      labels: ({"tekton.dev/task": $t, "essai": "u24-r13"} + (if $pt == "-" then {} else {"tekton.dev/pipelineTask": $pt} end))},
    spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
      tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}]}}'
}
json_prefetch() { # nom pipelineTask image script sous-chemin(ou -) lot(oui|non) hôte
  # shellcheck disable=SC2016
  local fin='set -eu; for f in /resultats/*; do echo "résultat ${f##*/} : $(cat "$f")"; done; cd /workspace/sortie/miroir; echo "arbre : $(find . -type f | wc -l) fichiers ; .deb sous pool/main : $(find pool/main -name "*.deb" | wc -l), hors de pool/main : $(find pool -name "*.deb" -not -path "pool/main/*" | wc -l)"'
  # attente du DNS propre au banc, hors de la tâche (u24-t-banc.sh) : les pods partent juste après un démarrage à froid
  # shellcheck disable=SC2016
  local dns='for i in $(seq 12); do if getent hosts "$HOTE" > /dev/null; then echo "DNS de $HOTE résolu à l essai $i"; exit 0; fi; sleep 5; done; echo "DNS de $HOTE non résolu en 12 essais" >&2; exit 1'
  base_pod "$1" prefetch-deb "$2" | jq --arg i "$3" --rawfile s "$T/$4.sh" --slurpfile e "$T/env-$4.json" --arg c "$PVC" --arg sp "$5" --arg lot "$6" --arg h "$7" --arg dns "$dns" --arg fin "$fin" --argjson r "$DEFAUTS" '
    {runAsUser: 65532, runAsGroup: 65532, runAsNonRoot: true, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}} as $sc
    | ([{name: "tmp", mountPath: "/tmp"}, {name: "resultats", mountPath: "/resultats"},
        ({name: "sortie", mountPath: "/workspace/sortie"} + (if $sp == "-" then {} else {subPath: $sp} end))]
       + (if $lot == "oui" then [{name: "ca-ubuntu", mountPath: "/etc/ca-ubuntu", readOnly: true}] else [] end)) as $vm
    | .spec += {securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      volumes: ([{name: "tmp", emptyDir: {}}, {name: "sortie", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}]
        + (if $lot == "oui" then [{name: "ca-ubuntu", configMap: {name: "ca-snapshot-ubuntu"}}] else [] end)),
      initContainers: [{name: "dns", image: $i, command: ["/bin/sh", "-c", $dns], env: [{name: "HOTE", value: $h}], securityContext: $sc, resources: $r},
        {name: "prefetch", image: $i, command: ["/bin/sh", "-c", $s], env: $e[0], securityContext: $sc, volumeMounts: $vm, resources: $r}],
      containers: [{name: "resultat", image: $i, command: ["/bin/sh", "-c", $fin], securityContext: $sc, volumeMounts: $vm, resources: $r}]}'
}
json_preparer() {
  # shellcheck disable=SC2016
  local fin='set -eu; for f in /resultats/*; do echo "résultat ${f##*/} : $(cat "$f")"; done; cd /workspace/sortie; for f in go/* node/*; do echo "$f : $(wc -c < "$f") octets, sha256 $(sha256sum "$f" | cut -c1-64)"; done'
  base_pod "$P_P" preparer-builder - | jq --arg i "$OUTILS_IMG" --rawfile s "$T/preparer.sh" --slurpfile e "$T/env-preparer.json" --arg c "$PVC" --arg fin "$fin" --argjson r "$DEFAUTS" '
    {runAsUser: 65532, runAsNonRoot: true, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}} as $sc
    | [{name: "ca-poc", mountPath: "/etc/ca-poc", readOnly: true}, {name: "tmp", mountPath: "/tmp"},
       {name: "sortie", mountPath: "/workspace/sortie"}, {name: "resultats", mountPath: "/resultats"}] as $vm
    | .spec += {securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "ca-poc", configMap: {name: "ca-poc"}}, {name: "tmp", emptyDir: {}}, {name: "sortie", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}],
      initContainers: [{name: "tirer", image: $i, command: ["/busybox/sh", "-c", $s], env: $e[0], securityContext: $sc, volumeMounts: $vm, resources: $r}],
      containers: [{name: "resultat", image: $i, command: ["/busybox/sh", "-c", $fin], securityContext: $sc, volumeMounts: $vm, resources: $r}]}'
}
json_construire() {
  base_pod "$P_K" construire-builder - | jq --arg i "$GRAINE" --slurpfile e "$T/env-construire.json" --arg c "$PVC" --argjson l "$LIMITES" '
    {privileged: true, allowPrivilegeEscalation: true, runAsUser: 0, runAsNonRoot: false} as $sc
    | .spec += {runtimeClassName: "kata", securityContext: {seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "4Gi"}}, {name: "pvc", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}],
      containers: [{name: "essai", image: $i, command: ["sleep", "3600"], env: $e[0], securityContext: $sc, resources: {requests: $l, limits: $l},
        volumeMounts: [{name: "w", mountPath: "/w"},
          {name: "pvc", mountPath: "/workspace/entrees", subPath: "miroir", readOnly: true},
          {name: "pvc", mountPath: "/workspace/chroot", subPath: "noble/miroir", readOnly: true},
          {name: "pvc", mountPath: "/workspace/go", subPath: "go", readOnly: true},
          {name: "pvc", mountPath: "/workspace/node", subPath: "node", readOnly: true},
          {name: "pvc", mountPath: "/workspace/sortie", subPath: "image"}, {name: "resultats", mountPath: "/resultats"}]}]}'
}
objet() { kc get "$1" -n "$NS" "$2" --ignore-not-found -o name < /dev/null; }   # vide si absent ; code non nul si l'API ne répond pas
attendre_fin() { # pod : phase finale, « pod absent » ou délai (20 min)
  local r=""
  for _ in $(seq 600); do
    r=$(kc get pod -n "$NS" "$1" --ignore-not-found -o jsonpath='{.status.phase}' < /dev/null 2> /dev/null || echo illisible)
    case $r in Succeeded|Failed) echo "$r"; return ;; "") echo "pod absent"; return ;; esac
    sleep 2
  done
  echo "délai ($r)"
}
pod_court() { # nom conteneurs-de-la-tâche… : création, fin, journaux dans $T/<nom>.log ; phase dans PHASE
  local c k p=$1; shift
  kc create -f "$T/$p.json" < /dev/null > /dev/null
  echo "## pod $p créé à $(date -u +%H:%M:%S)"
  PHASE=$(attendre_fin "$p")
  echo "pod $p : $PHASE à $(date -u +%H:%M:%S)"
  for c in "$@" resultat; do
    k=$(kc get pod -n "$NS" "$p" -o json < /dev/null 2> /dev/null | jq -r --arg c "$c" '[.status.initContainerStatuses[]?, .status.containerStatuses[]?] | map(select(.name == $c)) | .[0].state.terminated.exitCode // "-"' || echo "?")
    echo "### $p/$c (code $k)"
    { kc logs -n "$NS" "$p" -c "$c" < /dev/null 2>&1 || true; } | masque | sed 's/^/     /'
  done | tee "$T/$p.log"
  attendu "$p : phase" "$PHASE" Succeeded
}

# --- hôte, VM, lectures ---
v() { virsh -c qemu:///system "$@" < /dev/null; }
vm_active() { v list --name | grep -xF "$1" > /dev/null; }
net_actif() { v net-list --name | grep -xF "$NET" > /dev/null; }
mem_dispo() { awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo; }
home_libre() { stat -f -c '%a %S' /home | awk '{print int($1 * $2 / 1048576)}'; }
mem_vm() { # Mo que les VM en marche peuvent encore prendre : somme des (alloué - RSS) des qemu
  local p a u t=0
  for p in $(pgrep -f '^/usr/bin/qemu-system' || true); do
    a=$(tr '\0' ' ' < "/proc/$p/cmdline" | sed -nE 's/.* -m size=([0-9]+)k .*/\1/p'); u=$(awk '/^VmRSS:/ {print $2}' "/proc/$p/status")
    [ -n "$a" ] && [ -n "$u" ] || { echo illisible; return; }
    if [ "$a" -gt "$u" ]; then t=$((t + (a - u) / 1024)); fi
  done
  echo "$t"
}
anon() { DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA "$@" < /dev/null; }
nombre() { # source expression : somme des valeurs (0 si aucune série), « illisible » sinon (Grafana, compte auditeur)
  local t c; t=$(date -u +%s)000
  jq -nc --arg s "$1" --arg e "$2" --arg t "$t" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $s}, expr: $e, queryType: "instant", maxLines: 1}]}' > "$T/q.json"
  c=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -q -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true)
  [ "$c" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}
manque() { # depuis(époque) : ce qui ne répond pas encore ; vide si tout répond
  local n r
  [ "$(kc --request-timeout=10s get --raw=/readyz < /dev/null 2> /dev/null || true)" = ok ] || { echo API; return; }
  for n in $VMS; do
    r=$(kc --request-timeout=10s get lease -n kube-node-lease "$n" -o jsonpath='{.spec.renewTime}' < /dev/null 2> /dev/null || true)
    if [ -z "$r" ] || ! r=$(date -d "$r" +%s) || [ "$r" -lt "$1" ] || [ "$r" -lt $(($(date +%s) - 60)) ]; then printf 'bail-%s ' "$n"; continue; fi
    [ "$(kc --request-timeout=10s get node "$n" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' < /dev/null 2> /dev/null || true)" = True ] || printf 'nœud-%s ' "$n"
  done
  r=$(kc --request-timeout=10s get pods -n kyverno -o json < /dev/null 2> /dev/null | jq --argjson d "$1" '[.items[] | select(.metadata.name | startswith("kyverno-admission-controller"))
    | select(any(.status.conditions[]?; .type == "Ready" and .status == "True"))
    | select(all(.status.containerStatuses[]; (.state.running.startedAt // "1970-01-01T00:00:00Z" | fromdateiso8601) >= $d))] | length' 2> /dev/null || echo 0)
  [ "$r" -gt 0 ] 2> /dev/null || printf 'webhook-kyverno '
  [ "$(anon crane digest "$REG_HOTE/${GRAINE#*/}" 2> /dev/null || true)" = "${GRAINE#*@}" ] || printf 'zot '
  r=$(nombre loki 'sum(count_over_time({noeud="sc-build"}[5m]))'); case $r in illisible|0) printf 'loki-sc-build ' ;; esac
}
vm_demarrer() {
  local x m g seuil d s=0 a="" t0 ok2=0 dep
  for x in $VMS; do attendu "VM $x définie" "$(v list --all --name | grep -cxF "$x" || true)" 1; done
  t0=$SECONDS
  while :; do   # VM éteintes relues à chaque tour : une autre session peut en allumer pendant l'attente
    a="" s=0
    for x in $VMS; do vm_active "$x" || { a="$a $x"; s=$((s + $(v dominfo "$x" | awk '/^Max memory:/ {print int($3 / 1024)}'))); }; done
    g=$(mem_vm); case $g in ''|*[!0-9]*) echo "KO   mémoire des VM en marche illisible" >&2; exit 1 ;; esac
    seuil=$((s + g + MEM_AUTRES + MEM_MIN)); m=$(mem_dispo); d=$(home_libre)
    echo "$(date -u +%FT%TZ) : mémoire $m Mo (seuil $seuil = VM à démarrer $s + croissance des VM en marche $g + $MEM_AUTRES + $MEM_MIN) ; /home $d Mo (seuil $DISQUE_SEUIL)"
    if [ "$m" -ge "$seuil" ] && [ "$d" -ge "$DISQUE_SEUIL" ]; then break; fi
    [ $((SECONDS - t0)) -lt 7200 ] || { echo "KO   seuils de l'hôte non tenus en 2 h : rien n'est démarré" >&2; exit 1; }
    sleep 300
  done
  echo "OK   seuils de l'hôte"
  dep=$(date -u +%s); t0=$SECONDS
  net_actif || { v net-start "$NET" > /dev/null; echo "réseau $NET démarré"; }
  for x in $VMS; do   # DEMARREES ne reçoit que ce que « virsh start » a démarré ici : seules ces VM seront arrêtées
    if ! vm_active "$x" && v start "$x" > /dev/null; then DEMARREES="$DEMARREES $x"; echo "$x : démarrée à $(date -u +%FT%TZ)"
    elif vm_active "$x"; then echo "$x : trouvée allumée, laissée telle quelle (ne sera pas arrêtée)"; dep=0
    else echo "KO   $x : démarrage refusé" >&2; exit 1; fi
  done
  while [ $((SECONDS - t0)) -lt 600 ]; do   # deux lectures complètes de suite
    m=$(manque "$dep")
    if [ -z "$m" ]; then ok2=$((ok2 + 1)); [ "$ok2" -lt 2 ] || break; else ok2=0; fi
    echo "  $((SECONDS - t0)) s : ${m:-tout répond}"
    sleep 15
  done
  [ "$ok2" -ge 2 ] || { echo "KO   après $((SECONDS - t0)) s, ne répond pas : $m ; aucun pod créé" >&2; exit 1; }
  echo "OK   API, trois nœuds, Kyverno, Zot et Loki répondent : $((SECONDS - t0)) s"
}
disque_build() { # place libre de sc-build, seuil de purge lu dans la configuration du kubelet, images manquantes
  local r cap lib haut maxi nb petite besoin=$BESOIN_MO i m z o reste flou=non
  r=$(kc get --raw /api/v1/nodes/sc-build/proxy/stats/summary < /dev/null | jq -r '[.node.fs, .node.runtime.imageFs] | map(select(. != null)) | min_by(.availableBytes) | "\(.capacityBytes) \(.availableBytes)"')
  r="$r $(kc get --raw /api/v1/nodes/sc-build/proxy/configz < /dev/null | jq -r '.kubeletconfig | "\(.imageGCHighThresholdPercent) \(.nodeStatusMaxImages)"')"
  read -r cap lib haut maxi <<< "$r"
  [[ "$cap $lib $haut $maxi" =~ ^[0-9]+\ [0-9]+\ [0-9]+\ -?[0-9]+$ ]] || { echo "KO   disque ou réglages du kubelet de sc-build illisibles : $r" >&2; exit 1; }
  kc get node sc-build -o json < /dev/null > "$T/noeud.json"
  jq -r '.status.images[].names[]?' "$T/noeud.json" > "$T/images.txt"
  read -r nb petite <<< "$(jq -r '.status.images | "\(length) \(map(.sizeBytes) | min // 0)"' "$T/noeud.json")"
  echo "  images annoncées par le nœud : $nb (borne $maxi) ; la plus petite : $petite octets"
  for i in "$GRAINE" "$AMORCE_IMG" "$OUTILS_IMG"; do
    if grep -qF "${i#*@}" "$T/images.txt"; then echo "  image ${i#*/} : présente sur sc-build"; continue; fi
    m=$(anon crane manifest --platform linux/amd64 "$REG_HOTE/${i#*/}")
    # archive et arbre extrait : 2 fois la taille d'une couche non compressée, 4 fois celle d'une couche compressée (majorant choisi)
    z=$(jq '[.layers[] | .size * (if (.mediaType | test("gzip|zstd")) then 4 else 2 end)] | add / 1048576 | ceil' <<< "$m" 2> /dev/null || true)
    o=$(jq '[.layers[].size] | add' <<< "$m" 2> /dev/null || true)
    [[ "$z $o" =~ ^[0-9]+\ [0-9]+$ ]] || { echo "KO   taille de ${i#*/} illisible : aucun pod créé" >&2; exit 1; }
    # liste pleine : le kubelet garde les plus grosses images (à lire comme une hypothèse) ; plus petite que la dernière = présence inconnue
    if [ "$nb" -ge "$maxi" ] && [ "$maxi" -ge 0 ] && [ "$o" -le "$petite" ]; then flou=oui; echo "  image ${i#*/} : liste pleine, présence inconnue, $z Mio ajoutés au besoin"
    else echo "  image ${i#*/} : absente de la liste du nœud, $z Mio ajoutés au besoin"; fi
    besoin=$((besoin + z))
  done
  reste=$(((lib - besoin * 1048576) * 100 / cap))
  echo "sc-build : $((lib / 1048576)) Mio libres sur $((cap / 1048576)) ; besoin $besoin Mio ; resterait $reste % ; purge d'images sous $((100 - haut)) %"
  [ $(((lib - besoin * 1048576) * 100)) -gt $((cap * (100 - haut))) ] || { echo "KO   place de sc-build sous le seuil : aucun pod créé$([ "$flou" = non ] || echo " ; NON CONCLUANT, la présence d'une image n'a pas pu être lue")" >&2; exit 1; }
  echo "OK   place de sc-build"
}
garde() { # mémoire de l'hôte toutes les 2 s ; sous MEM_MIN Mo, retrait des pods du banc
  local m min=999999 agi=non
  while :; do
    m=$(mem_dispo); if [ "$m" -lt "$min" ]; then min=$m; echo "$min" > "$T/mem-min.txt"; fi
    if [ "$m" -lt "$MEM_MIN" ] && [ "$agi" = non ]; then
      agi=oui; echo "GARDE $(date -u +%H:%M:%S) : $m Mo disponibles sur l'hôte (seuil $MEM_MIN), retrait des pods du banc"
      # shellcheck disable=SC2086
      kc delete pod -n "$NS" $PODS --ignore-not-found --wait=false < /dev/null || true
    fi
    sleep 2
  done
}
retirer() { # 0 si l'absence des quatre pods et du PVC est lue dans l'API
  local x r reste=""
  # shellcheck disable=SC2086
  kc delete pod -n "$NS" $PODS --ignore-not-found --wait=true --timeout=300s < /dev/null > /dev/null 2>&1 || echo "W: retrait des pods non confirmé par la commande"
  kc delete pvc -n "$NS" "$PVC" --ignore-not-found --wait=true --timeout=300s < /dev/null > /dev/null 2>&1 || echo "W: retrait du PVC non confirmé par la commande"
  for x in $PODS; do r=$(objet pod "$x" 2> /dev/null) || r="$x(illisible)"; reste="$reste${r:+ $r}"; done
  r=$(objet pvc "$PVC" 2> /dev/null) || r="$PVC(illisible)"; reste="$reste${r:+ $r}"
  echo "retrait à $(date -u +%H:%M:%S) : objets restants :${reste:- aucun}"
  [ -z "$reste" ]
}
fermer() { # à toute sortie : garde, retrait, arrêt des VM démarrées ici, ligne de fin
  local c=$? x t0 ok=oui
  set +e; trap - EXIT; trap : TERM INT HUP
  [ -z "$GARDE" ] || kill "$GARDE" 2> /dev/null
  if [ "$CREE" = oui ]; then retirer || { ok=non; [ "$c" != 0 ] || c=1; }; fi
  if [ "$ok" = non ]; then echo "ÉCART retrait non confirmé : VM laissées allumées"
  else
    t0=$SECONDS
    for x in $DEMARREES; do v shutdown "$x" > /dev/null; echo "$x : arrêt demandé à $(date -u +%FT%TZ)"; done
    for x in $DEMARREES; do
      while vm_active "$x" && [ $((SECONDS - t0)) -lt 600 ]; do sleep 3; done
      vm_active "$x" && { echo "ÉCART $x encore allumée après $((SECONDS - t0)) s (rien de forcé)"; c=1; } || echo "$x : éteinte"
    done
  fi
  echo "écarts de mesure : $ECARTS ; code $c"
  echo "# fin, $(date -u +%FT%TZ)"
  exit "$c"
}
entrees_tar() { # relevé par entrée d'une liste tar -tv --full-time
  awk '{p = $1; o = $2; z = $3; d = $4 " " $5; n = ""; for (i = 6; i <= NF; i++) n = n (i > 6 ? " " : "") $i; print p, o, z, d, n}' "$1" | sort -k5
}
pieces() { # journaux de mmdebstrap, dans le cache seulement
  local f
  for f in mm-racine mm-chroot; do kc exec -n "$NS" "$P_K" -- cat "/w/$f.log" < /dev/null 2> /dev/null | masque > "$T/$f.log" || true; done
  echo "pièces gardées dans le cache : $(wc -c < "$T/mm-racine.log") et $(wc -c < "$T/mm-chroot.log") octets (mm-racine, mm-chroot)"
}
diff_a1() { # entrées du chroot du pod contre a1 de BE1b, hors Go et Node
  { grep -vE ' \./usr/local/(go(/|$)|bin/node$)' "$T/entrees-chroot.txt" || true; } > "$T/entrees-chroot-sans.txt"
  tar --numeric-owner --full-time --utc -tvf "$C16/u24-be1b/tars/a1.tar" > "$T/entrees-a1.txt"
  { diff <(entrees_tar "$T/entrees-a1.txt") <(entrees_tar "$T/entrees-chroot-sans.txt") || true; } | { grep '^[<>]' || true; } > "$T/diff-a1.txt"
  echo "entrées différentes de a1 : $(wc -l < "$T/diff-a1.txt")"; head -n 40 "$T/diff-a1.txt" | sed 's/^/  entrée | /'
}

banc() {
  local f l rc=0 m t0 d n x x1 x2
  echo "## 1. contrôles locaux"
  attendu "tâche jugée par sec (sha256 du marqueur)" "$(cut -d' ' -f2 "$MARQUEUR")" "$(sha "$TCB")"
  attendu "tâche suivie et égale à HEAD" "$(git -C "$repo" ls-files --error-unmatch "$TCB" > /dev/null 2>&1 && git -C "$repo" diff --quiet HEAD -- "$TCB" && echo oui || echo non)" oui
  valeurs; rendre
  json_prefetch "$P_R" - "$GRAINE" prefetch-racine - non snapshot.debian.org > "$T/$P_R.json"
  json_prefetch "$P_C" prefetch-noble "$AMORCE_IMG" prefetch-noble noble oui snapshot.ubuntu.com > "$T/$P_C.json"
  json_preparer > "$T/$P_P.json"; json_construire > "$T/$P_K.json"
  jq -n --arg n "$PVC" '{apiVersion: "v1", kind: "PersistentVolumeClaim", metadata: {name: $n, namespace: "builds", labels: {"essai": "u24-r13"}},
    spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "3Gi"}}}}' > "$T/pvc.json"
  [ "${SEC:-}" != oui ] || { echo "contrôles locaux seuls : fin"; return; }
  echo "## 2. seuils et VM"
  vm_demarrer
  echo "## 3. disque de sc-build, politiques, admission"
  disque_build
  for x in prefetch-deb-sortie prefetch-deb-noble-sortie; do
    kc get ciliumnetworkpolicy -n "$NS" "$x" -o json < /dev/null \
      | jq -c '{politique: .metadata.name, selecteur: .spec.endpointSelector, sorties: [.spec.egress[]? | {vers: (.toCIDRSet // .toCIDR // .toFQDNs // .toEndpoints // .toEntities), ports: [.toPorts[]?.ports[]? | "\(.port)/\(.protocol)"]}]}'
  done
  attendu "ConfigMap ca-snapshot-ubuntu" "$(kc get configmap -n "$NS" ca-snapshot-ubuntu -o json < /dev/null | jq -j '.data["ca-certificates.crt"]' | sha256sum | cut -c1-64)" "$CA_SHA"
  for x in $PODS; do attendu "pod $x absent" "$(objet pod "$x")" ""; done
  attendu "PVC $PVC absent" "$(objet pvc "$PVC")" ""
  for f in pvc $PODS; do
    if kc create --dry-run=server -f "$T/$f.json" < /dev/null > "$T/dry.out" 2>&1; then echo "OK   RT-1 admission (dry-run serveur) : $f"
    else echo "KO   RT-1 admission refusée, rien n'est créé : $f : $(head -c 400 "$T/dry.out")" >&2; exit 1; fi
  done
  kc get taskruns,pipelineruns -n "$NS" -o name < /dev/null | sort > "$T/runs-avant.txt"
  echo "## 4. prefetchs et archives"
  t0=$SECONDS
  garde & GARDE=$!
  CREE=oui
  kc create -f "$T/pvc.json" < /dev/null > /dev/null; echo "PVC $PVC créé à $(date -u +%H:%M:%S) (3Gi)"
  pod_court "$P_R" dns prefetch; l=$T/$P_R.log
  mesure "DNS résolu au premier essai (trixie)" "$(grep -c 'résolu à l essai 1$' "$l" || true)" 1
  mesure "RT-2 trixie : paquets et octets" "$(sed -n 's/^ *miroir : \([0-9]*\) paquets, \([0-9]*\) octets, en .*/\1 \2/p' "$l")" "$N_RA $O_RA"
  pod_court "$P_C" dns prefetch; l=$T/$P_C.log
  mesure "DNS résolu au premier essai (noble)" "$(grep -c 'résolu à l essai 1$' "$l" || true)" 1
  mesure "RT-2 noble : paquets et octets" "$(sed -n 's/^ *miroir : \([0-9]*\) paquets, \([0-9]*\) octets, en .*/\1 \2/p' "$l")" "$N_CH $O_CH"
  mesure "RT-2 noble : index lus" "$(grep -cE '^ *index noble(-security)?/(main|universe)/binary-amd64/Packages\.xz : ' "$l" || true)" 4
  mesure "RT-2 noble : arbre (fichiers)" "$(sed -n 's/^ *arbre : \([0-9]*\) fichiers .*/\1/p' "$l")" $((N_CH + 10))
  pod_court "$P_P" tirer; l=$T/$P_P.log
  mesure "RT-3 archive Go" "$(grep -c "go/go1\.26\.11\.linux-amd64\.tar\.gz : [0-9]* octets, sha256 $GO_SHA\$" "$l" || true)" 1
  mesure "RT-3 archive Node" "$(grep -c "node/node-v[0-9.]*-linux-x64\.tar\.xz : [0-9]* octets, sha256 $NODE_SHA\$" "$l" || true)" 1
  echo "## 5. construction (Kata)"
  kc create -f "$T/$P_K.json" < /dev/null > /dev/null; echo "## pod $P_K créé à $(date -u +%H:%M:%S)"
  kc wait -n "$NS" "pod/$P_K" --for=condition=Ready --timeout=900s < /dev/null > /dev/null || { echo "KO   pod $P_K non prêt" >&2; exit 1; }
  echo "pod prêt à $(date -u +%H:%M:%S) sur $(kc get pod -n "$NS" "$P_K" -o jsonpath='{.spec.nodeName}, runtimeClassName {.spec.runtimeClassName}' < /dev/null)"
  kc exec -i -n "$NS" "$P_K" -- sh -c 'cat > /tmp/construire.sh' < "$T/construire.sh"
  attendu "script copié (sha256)" "$(kc exec -n "$NS" "$P_K" -- sha256sum /tmp/construire.sh < /dev/null | cut -c1-64)" "$(sha "$T/construire.sh")"
  d=$SECONDS
  timeout 1500 env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl exec -n "$NS" "$P_K" -- \
    bash -c 'bash /tmp/construire.sh 2>&1 | tee -a /proc/1/fd/1; exit ${PIPESTATUS[0]}' < /dev/null > "$T/construire.log" 2>&1 || rc=$?
  d=$((SECONDS - d)); l=$T/construire.log
  echo "### script de la tâche : code $rc en $d s, fini à $(date -u +%H:%M:%S)"
  masque < "$l" | sed 's/^/     /'
  if [ "$rc" != 0 ]; then
    kc exec -n "$NS" "$P_K" -- bash -c 'for f in /w/apt-amorce.log /w/mm-*.log; do [ -e "$f" ] || continue; echo "=== fin de $f"; tail -n 60 "$f"; done; echo "=== /w"; ls -la /w' < /dev/null 2>&1 \
      | masque > "$T/diagnostic.txt" || true
    echo "### diagnostic, avant retrait"; head -n 250 "$T/diagnostic.txt" | sed 's/^/     /'
    pieces
    if kc exec -n "$NS" "$P_K" -- test -s /w/chroot.tar < /dev/null 2> /dev/null; then
      kc exec -n "$NS" "$P_K" -- env LC_ALL=C tar --numeric-owner --full-time --utc -tvf /w/chroot.tar < /dev/null > "$T/entrees-chroot.txt" 2> "$T/entrees.err" || echo "W: entrées du chroot non relevées"
      diff_a1
    fi
    echo "KO   script de la tâche : code $rc" >&2; exit 1
  fi
  echo "## 6. mesures"
  mesure "RT-4 témoins réseau en échec (2 DNS, 3 TCP)" "$(grep -c '^témoin .* : échec, code [0-9]* (attendu)$' "$l" || true)" 5
  mesure "RT-5 miroir trixie revérifié" "$(grep -c "^miroir revérifié : InRelease $(param construire inrelease), 2 index, $N_RA paquets\$" "$l" || true)" 1
  mesure "RT-5 miroir du chroot revérifié" "$(grep -c "^miroir du chroot revérifié : InRelease $IR et $IRS, 4 index, $N_CH paquets\$" "$l" || true)" 1
  mesure "RT-5 archives revérifiées" "$(grep -cE '^archive (Go|Node) revérifiée : ' "$l" || true)" 2
  mesure "RT-5 trousseau : fichiers" "$(sed -n 's/^trousseau du chroot : //p' "$l" | tr ';' '\n' | grep -c . || true)" 2
  mesure "amorce" "$(grep -cE "^apt-get install hors ligne de $(param construire amorce | wc -w) paquets : rc 0 .* ; mmdebstrap 1\.5\.7\$" "$l" || true)" 1
  x1=$(sed -n 's/^couche racine sha256:\([0-9a-f]*\) (\([0-9]*\) octets) ;.*/\1 \2/p' "$l")
  x2=$(sed -n 's/^couche racine .* ; couche du chroot sha256:\([0-9a-f]*\) (\([0-9]*\) octets), .*/\1 \2/p' "$l")
  mesure "RT-6 couche racine = Debian 12" "$x1" "$RACINE_ATT"
  mesure "RT-7 ./dev vide, une ligne de --skip" "$(grep -c '^\./dev du chroot : dossier présent, 0 entrée dessous$' "$l" || true) $(sed -n 's/^lignes « skipping output\/dev as requested » : //p' "$l")" "1 1"
  for n in "RT-8|chroot sans Go amont" "RT-8b|chroot avec Go amont" "RT-8b|chroot avec Go et Node amont"; do
    mesure "${n%%|*} ${n#*|}" "$(sed -n "s/^${n#*|} : sha256 \([0-9a-f]*\), \([0-9]*\) octets.*/\1 \2/p" "$l")" "$(sed -n "s/^ *${n#*|} : sha256 \([0-9a-f]*\), \([0-9]*\) octets.*/\1 \2/p" "$J_U" | sort -u)"
  done
  mesure "RT-9 couche du chroot = B" "$x2" "$COUCHE_ATT"
  m=$(kc exec -n "$NS" "$P_K" -- cat /resultats/DIGEST_CONSTRUIT < /dev/null 2> /dev/null || true)
  mesure "RT-10 manifeste" "$m" "sha256:$MANIF_ATT"
  n=$(sed -n 's/^tmpfs \/w : \([0-9]*\) Mo .*/\1/p' "$l" | sort -n | tail -1)
  f=$(sed -n 's/^pic du tmpfs \/w : \([0-9]*\) Mo sur \([0-9]*\) relevés.*/\1 \2/p' "$l")
  echo "  pic : échantillonneur ${f% *} Mo sur ${f#* } relevés, plus haut relevé d'étape $n Mo"
  [ "${f% *}" -le "$n" ] || n=${f% *}
  mesure "RT-11 pic ($n Mo) entre 1700 et 2100" "$([ "$n" -ge 1700 ] && [ "$n" -le 2100 ] && echo oui || echo non)" oui
  mesure "RT-11 relevés au moins la moitié des secondes ($d)" "$([ "${f#* }" -ge $((d / 2)) ] && echo oui || echo non)" oui
  if [ "$x1" != "$RACINE_ATT" ] || [ "$x2" != "$COUCHE_ATT" ]; then   # une couche diffère : entrées relevées avant le retrait
    kc exec -n "$NS" "$P_K" -- bash -c "export LC_ALL=C; b=/w/layout/blobs/sha256; tar --numeric-owner --full-time --utc -tvf \$b/${x1% *}" < /dev/null > "$T/entrees-racine.txt" 2> "$T/entrees.err" || echo "W: entrées de la racine non relevées"
    kc exec -n "$NS" "$P_K" -- bash -c "export LC_ALL=C; b=/w/layout/blobs/sha256; tar -xOf \$b/${x2% *} opt/sbuild/noble-amd64.tar | tar --numeric-owner --full-time --utc -tvf -" < /dev/null > "$T/entrees-chroot.txt" 2>> "$T/entrees.err" || echo "W: entrées du chroot non relevées"
    kc exec -n "$NS" "$P_K" -- bash -c "tar -xOf /w/layout/blobs/sha256/${x1% *} ./var/lib/dpkg/status" < /dev/null > "$T/status-racine.txt" 2>> "$T/entrees.err" || echo "W: status de la racine non relevé"
    pieces; diff_a1
  fi
  echo "## 7. Grafana, TaskRuns, durée"
  for x in $PODS; do
    for _ in 1 2 3 4 5 6 7; do n=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$x\"}[1h]))"); case $n in illisible|0) sleep 15 ;; *) break ;; esac; done
    mesure "RT-12 $x dans Loki ($n lignes)" "$(case $n in illisible|0) echo non ;; *) echo oui ;; esac)" oui
  done
  kc get taskruns,pipelineruns -n "$NS" -o name < /dev/null | sort > "$T/runs-apres.txt"
  mesure "RT-12 TaskRuns et PipelineRuns apparus" "$(comm -13 "$T/runs-avant.txt" "$T/runs-apres.txt" | grep -c . || true)" 0
  d=$((SECONDS - t0))
  mesure "RT-13 durée hors VM sous 20 min ($d s)" "$([ "$d" -lt 1200 ] && echo oui || echo non)" oui
  echo "mémoire disponible de l'hôte, minimum pendant le banc : $(cat "$T/mem-min.txt") Mo"
  [ "$ECARTS" = 0 ]
}

[ "${SEC:-}" = oui ] && { T=$C16/u24-r13-t-sec J=$T.log; [ ! -e "$C16/u24-r13-t-sec" ] || find ~/.cache/supply-chain-poc/16/u24-r13-t-sec -delete; }
if [ "${SEC:-}" != oui ]; then
  [ "${ACCORD:-}" = "Lancer le banc (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire" >&2; exit 1; }
  case $PASSAGE in 1) ;; 2) [ -n "${RAISON:-}" ] || { echo "REFUS : relance sans RAISON" >&2; exit 1; } ;; *) echo "REFUS : une seule relance" >&2; exit 1 ;; esac
  for x in "$J" "$T"; do [ ! -e "$x" ] || { echo "existe déjà : $x" >&2; exit 1; }; done
fi
mkdir -p "$T/anonyme"; echo '{}' > "$T/anonyme/config.json"
trap : TERM INT HUP   # arrêt de l'unité : le shell principal attend le retrait, joué par le sous-shell ; sed et tee l'écrivent
{ trap fermer EXIT; trap 'exit 143' TERM INT HUP
  echo "# u24-r13-t.sh, passage $PASSAGE${RAISON:+ (relance : $RAISON)}, accord « ${ACCORD:-aucun, contrôles locaux} », $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"
  banc; } 2>&1 | (trap '' TERM INT HUP; exec sed -u -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g') \
  | (trap '' TERM INT HUP; exec tee "$J")
exit "${PIPESTATUS[0]}"
