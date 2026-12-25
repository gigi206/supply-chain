#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon T, envoi 1 : banc des trois copies noble (ubuntu2404/taches/*.yaml, non signées), pods nus de
# builds, sans TaskRun ni Chains ni signature ni écriture dans Zot. Prédictions T-7 à T-20 : resultats/u24-t-predictions.md, reprises
# par l'additif du 18/12 (40789d8d : 443, deux étiquettes, ConfigMap, portée). Accord : « Banc complet (Reco.) », question
# 2026-12-18T16:34:21Z, réponse 2026-12-18T16:36:20Z (journal de la session) ; reprises NON comprises. Script écrit après l'accord,
# commité, relu, puis lancé. Modèle : d12-t.sh, étape banc.
#   lecture seule : politique prefetch-deb-noble-sortie et ConfigMap ca-snapshot-ubuntu (sha256 de la clé)
#   PVC essai-u24-t (3Gi) ; essai-u24-prefetch (runc, UID 65532, étiquettes tekton.dev/task prefetch-deb et
#   tekton.dev/pipelineTask prefetch-noble, lot monté) ; essai-u24-preparer (runc, Go et Node par digest) ; essai-u24-construire
#   (Kata, privilégié, script entier par exec, puis relevés par un second exec) ; tout retiré à la fin, même en échec
# Valeurs lues dans les fichiers (journaux, listes, scripts de BE1b et L1, pipeline bookworm signée), jamais recopiées.
# Usage (racine du dépôt), hors de l'application Claude pour que le retrait survive à son arrêt :
#   systemd-run --user --wait --collect --unit=u24-t-banc -p TimeoutStopSec=1500 -p WorkingDirectory="$PWD" -E PATH="$PATH" -E DISTRO=rke2 \
#     -E ACCORD="<réponse>" "$(command -v mise)" exec -- bash poc/bricks/16-matrice-complete/u24-t-banc.sh
#   (journal : resultats/u24-t-banc.log ; passage 1 renommé u24-t-banc-passage1.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, O, S, P, KUBECONFIG
B=$repo/poc/bricks
R16=$B/16-matrice-complete
C16=$HOME/.cache/supply-chain-poc/16
W=$C16/u24-t
T=$W/banc
COP_PF=$R16/ubuntu2404/taches/prefetch-deb.yaml
COP_PR=$R16/ubuntu2404/taches/preparer-builder.yaml
COP_CB=$R16/ubuntu2404/taches/construire-builder.yaml
LCH=$R16/ubuntu2404/chroot-noble.txt
LRA=$R16/ubuntu2404/racine-noble.txt
LAM=$R16/ubuntu2404/amorce-noble.txt
RES=$R16/resultats
GRAF=https://${REG_HOTE%:*}:3001
NS=builds
PVC=essai-u24-t
PODS="essai-u24-prefetch essai-u24-preparer essai-u24-construire"
LIMITES='{"cpu": "2", "memory": "6Gi"}'
DEFAUTS=$(yq -o=json '.default' "$B/08c-durcissement/politiques/tekton-defauts.yaml")
ECARTS=0
MEM_AUTRES=5500    # Mo pris par les autres charges de l'hôte en 5 min 17 s le 24/12 (7385 à 1929 Mo, sc-build restée à 3,3 Go)
MEM_MIN=3000       # Mo : seuil de la garde, et marge du seuil de départ
J=$RES/u24-t-banc.log

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
script_de() { yq '.spec.steps[0].script' "$1"; }
une() { [ "$(printf '%s\n' "$2" | grep -c .)" = 1 ] && [ -n "$2" ] || { echo "KO   valeur introuvable ou multiple : $1" >&2; exit 1; }; }

valeurs() { # lues dans les fichiers, jamais recopiées
  local be1b=$R16/u24-be1b.sh
  INSTANTANE=$(sed -n 's/^SNAP=\(https:.*\)$/\1/p' "$be1b"); une instantané "$INSTANTANE"
  SDE=$(sed -n 's/^SDE=\([0-9]*\)$/\1/p' "$be1b"); une SDE "$SDE"
  IR=$(sed -nE 's/^OK   E1 noble : InRelease du miroir égal au relevé : ([0-9a-f]{64})$/\1/p' "$RES/u24-be1-local.log"); une "InRelease noble" "$IR"
  IRS=$(sed -nE 's/^OK   E1 noble-security : InRelease du miroir égal au relevé : ([0-9a-f]{64})$/\1/p' "$RES/u24-be1-local.log"); une "InRelease noble-security" "$IRS"
  INCLURE=$(sed -n 's/^INCLURE_ATTENDU="\(.*\)"$/\1/p' "$R16/u24-l1.sh"); une inclure "$INCLURE"
  GO_ARCHIVE=$(yq '.spec.tasks[] | select(.name == "preparer") | .params[] | select(.name == "go-archive") | .value' "$R16/debian12/pipelines/builder-sbuild.signee.yaml"); une go-archive "$GO_ARCHIVE"
  GO_SHA=$(yq '.spec.tasks[] | select(.name == "preparer") | .params[] | select(.name == "go-sha256") | .value' "$R16/debian12/pipelines/builder-sbuild.signee.yaml"); une go-sha256 "$GO_SHA"
  NODE_ARCHIVE=$(sed -n 's/^NODE_ARCHIVE=\(.*@sha256:[0-9a-f]\{64\}\)$/\1/p' "$RES/u24-node-n4-publier.log"); une node-archive "$NODE_ARCHIVE"
  NODE_SHA=$(sed -nE 's/^OK   Q2 sha256 de la copie = ligne vérifiée : ([0-9a-f]{64})$/\1/p' "$RES/u24-node-n4-publier.log"); une node-sha256 "$NODE_SHA"
  NODE_BIN=$(sed -nE 's/^- Le binaire extrait `bin\/node` : [0-9 ]+ octets, sha256 `([0-9a-f]{64})`.*/\1/p' "$RES/u24-node-forme-question.md"); une node-bin-sha256 "$NODE_BIN"
  CA_SHA=$(sed -nE 's/^OK   LOT-3 sha256 du lot : ([0-9a-f]{64})$/\1/p' "$RES/u24-t-lot.log"); une ca-sha256 "$CA_SHA"
  A1=$(sed -nE 's/^  a1\.tar : [0-9]+ octets, sha256 ([0-9a-f]{64})$/\1/p' "$RES/u24-be1b.log" | sort -u); une "témoin a1 de BE1b" "$A1"
  A1_TAILLE=$(sed -nE 's/^  a1\.tar : ([0-9]+) octets, sha256 [0-9a-f]{64}$/\1/p' "$RES/u24-be1b.log" | sort -u); une "taille de a1" "$A1_TAILLE"
  AMORCE_IMG=$(sed -n 's/^UBUNTU_AMORCE=\(.*@sha256:[0-9a-f]\{64\}\)$/\1/p' "$RES/u24-i-publier.log"); une "image de l'amorce" "$AMORCE_IMG"
  OUTILS_IMG=$(yq '.spec.steps[0].image' "$COP_PR")
  attendu "image de prefetch-deb = amorce de I" "$(yq '.spec.steps[0].image' "$COP_PF")" "$AMORCE_IMG"
  attendu "image de construire-builder = amorce de I" "$(yq '.spec.steps[0].image' "$COP_CB")" "$AMORCE_IMG"
  # LISTE : union des trois listes (sha256 taille chemin), dans l'ordre des chemins ; AMORCE : chemins de l'amorce
  LISTE=$(awk '!v[$6]++ {print $4, $5, $6}' "$LRA" "$LCH" "$LAM" | sort -k3,3)
  AMORCE=$(awk '{print $6}' "$LAM" | paste -sd' ')
  N_UNION=$(grep -c . <<< "$LISTE")
  O_UNION=$(awk '{s += $2} END {print s}' <<< "$LISTE")
  echo "valeurs : instantané $INSTANTANE ; InRelease ${IR:0:12}… et ${IRS:0:12}… ; union $N_UNION chemins, $O_UNION octets ; amorce $(wc -w <<< "$AMORCE") paquets ; SDE $SDE"
  echo "  Go ${GO_ARCHIVE#*@} (${GO_SHA:0:12}…) ; Node ${NODE_ARCHIVE#*@} (${NODE_SHA:0:12}…, bin/node ${NODE_BIN:0:12}…) ; lot ${CA_SHA:0:12}… ; témoin a1 ${A1:0:12}… ($A1_TAILLE octets)"
}
rendre() { # scripts rendus : variables de Tekton remplacées par les chemins que Tekton donne
  script_de "$COP_PF" | sed -e 's#\$(workspaces\.sortie\.path)#/workspace/sortie#g' \
    -e 's#\$(results\.INSTANTANE_ARTIFACT_INPUTS\.path)#/resultats/INSTANTANE_ARTIFACT_INPUTS#g' \
    -e 's#\$(results\.INSTANTANE_SECURITE_ARTIFACT_INPUTS\.path)#/resultats/INSTANTANE_SECURITE_ARTIFACT_INPUTS#g' > "$T/prefetch.sh"
  script_de "$COP_PR" | sed -e 's#\$(workspaces\.sortie\.path)#/workspace/sortie#g' \
    -e 's#\$(results\.GO_ARCHIVE_ARTIFACT_INPUTS\.path)#/resultats/GO_ARCHIVE_ARTIFACT_INPUTS#g' \
    -e 's#\$(results\.NODE_ARCHIVE_ARTIFACT_INPUTS\.path)#/resultats/NODE_ARCHIVE_ARTIFACT_INPUTS#g' > "$T/preparer.sh"
  script_de "$COP_CB" | sed -e 's#\$(workspaces\.entrees\.path)#/workspace/entrees#g' -e 's#\$(workspaces\.go\.path)#/workspace/go#g' \
    -e 's#\$(workspaces\.node\.path)#/workspace/node#g' -e 's#\$(workspaces\.sortie\.path)#/workspace/sortie#g' \
    -e 's#\$(results\.DIGEST_CONSTRUIT\.path)#/resultats/DIGEST_CONSTRUIT#g' > "$T/construire.sh"
  local f
  for f in prefetch preparer construire; do
    attendu "$f.sh : variables de Tekton restantes" "$(grep -c '\$(\(params\|workspaces\|results\|context\)\.' "$T/$f.sh" || true)" 0
  done
  attendu "syntaxes (dash, dash, bash)" "$(dash -n "$T/prefetch.sh" && dash -n "$T/preparer.sh" && bash -n "$T/construire.sh" && echo OK)" OK
  jq -n --arg i "$INSTANTANE" --arg r "$IR" --arg rs "$IRS" --arg l "$LISTE" --arg c "$CA_SHA" \
    '[{name: "INSTANTANE", value: $i}, {name: "INRELEASE", value: $r}, {name: "INSTANTANE_SECURITE", value: $i}, {name: "INRELEASE_SECURITE", value: $rs},
      {name: "LISTE", value: $l}, {name: "CA_SHA256", value: $c}, {name: "HOME", value: "/tmp"}]' > "$T/env-prefetch.json"
  jq -n --arg a "$GO_ARCHIVE" --arg s "$GO_SHA" --arg na "$NODE_ARCHIVE" --arg ns "$NODE_SHA" \
    '[{name: "GO_ARCHIVE", value: $a}, {name: "GO_SHA256", value: $s}, {name: "NODE_ARCHIVE", value: $na}, {name: "NODE_SHA256", value: $ns}]' > "$T/env-preparer.json"
  jq -n --arg i "$INSTANTANE" --arg r "$IR" --arg rs "$IRS" --arg l "$LISTE" --arg a "$AMORCE" --arg d "$SDE" --arg c "$INCLURE" \
    --arg g "$GO_SHA" --arg n "$NODE_SHA" --arg nb "$NODE_BIN" \
    '[{name: "INSTANTANE", value: $i}, {name: "INRELEASE", value: $r}, {name: "INRELEASE_SECURITE", value: $rs}, {name: "LISTE", value: $l},
      {name: "AMORCE_PAQUETS", value: $a}, {name: "SDE", value: $d}, {name: "INCLURE", value: $c}, {name: "GO_SHA256", value: $g},
      {name: "NODE_SHA256", value: $n}, {name: "NODE_BIN_SHA256", value: $nb}]' > "$T/env-construire.json"
  attendu "paramètres vides ou absents" "$(jq -s '[.[][] | select(.value == "" or .value == "null")] | length' "$T"/env-*.json)" 0
  attendu "variables d'environnement des copies = celles du banc" \
    "$(for f in "$COP_PF:prefetch" "$COP_PR:preparer" "$COP_CB:construire"; do yq '.spec.steps[0].env[].name' "${f%%:*}" | sort | paste -sd' '; done | paste -sd'|')" \
    "$(for f in prefetch preparer construire; do jq -r '.[].name' "$T/env-$f.json" | sort | paste -sd' '; done | paste -sd'|')"
}

# ---------------------------------------------------------------- cluster
loki() { # requête LogQL de compte sur une heure, par Grafana (compte auditeur) ; « illisible » sinon
  local t body
  t=$(date -u +%s)000
  body=$(jq -nc --arg q "$1" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
    | curl -q -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
    | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo "illisible"
}
loki_pod() { local n=0; for _ in 1 2 3 4 5 6 7; do n=$(loki "sum(count_over_time({espace=\"builds\", pod=\"$1\"}[1h]))"); [ "$n" != illisible ] && [ "$n" -gt 0 ] 2> /dev/null && break; sleep 15; done; echo "$n"; }
pod_existe() { [ -n "$(kubectl get pod -n "$NS" "$1" --ignore-not-found -o name < /dev/null)" ]; }
retirer() {
  local p
  for p in $PODS; do kubectl delete pod -n "$NS" "$p" --ignore-not-found --wait=true --timeout=300s < /dev/null > /dev/null 2>&1 || echo "W: retrait du pod $p non confirmé"; done
  kubectl delete pvc -n "$NS" "$PVC" --ignore-not-found --wait=true --timeout=300s < /dev/null > /dev/null 2>&1 || echo "W: retrait du PVC non confirmé"
  echo "retrait à $(date -u +%H:%M:%S) : pods restants du banc $(for p in $PODS; do pod_existe "$p" && printf '%s ' "$p"; done; true); PVC $(kubectl get pvc -n "$NS" "$PVC" --ignore-not-found -o name < /dev/null | grep -c . || true)"
}
base_pod() { # nom tâche [pipelineTask]
  jq -n --arg n "$1" --arg t "$2" --arg pt "${3:-}" '{apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds",
      labels: ({"tekton.dev/task": $t, "essai": "u24-t"} + (if $pt == "" then {} else {"tekton.dev/pipelineTask": $pt} end))},
    spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
      tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}]}}'
}
attendre_fin() { local r=""; for _ in $(seq "$2"); do r=$(kubectl get pod -n "$NS" "$1" --ignore-not-found -o jsonpath='{.status.phase}' < /dev/null); case $r in Succeeded|Failed) echo "$r"; return ;; esac; [ -n "$r" ] || pod_existe "$1" || { echo "pod absent"; return; }; sleep 2; done; echo "délai ($r)"; }
journaux() {
  local p=$1 c k; shift
  for c in "$@"; do
    k=$(kubectl get pod -n "$NS" "$p" -o json < /dev/null 2> /dev/null | jq -r --arg c "$c" '[.status.initContainerStatuses[]?, .status.containerStatuses[]?] | map(select(.name == $c)) | .[0].state.terminated.exitCode // "-"' 2> /dev/null || echo "?")
    echo "### $p/$c (code $k)"
    { kubectl logs -n "$NS" "$p" -c "$c" < /dev/null 2>&1 || true; } | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed 's/^/     /'
  done
}
json_prefetch() {
  base_pod essai-u24-prefetch prefetch-deb prefetch-noble | jq --arg i "$AMORCE_IMG" --rawfile s "$T/prefetch.sh" --slurpfile e "$T/env-prefetch.json" --arg c "$PVC" --argjson r "$DEFAUTS" '
    {runAsUser: 65532, runAsGroup: 65532, runAsNonRoot: true, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}} as $sc
    | [{name: "tmp", mountPath: "/tmp"}, {name: "ca-ubuntu", mountPath: "/etc/ca-ubuntu", readOnly: true},
       {name: "sortie", mountPath: "/workspace/sortie"}, {name: "resultats", mountPath: "/resultats"}] as $vm
    | .spec += {securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "tmp", emptyDir: {}}, {name: "ca-ubuntu", configMap: {name: "ca-snapshot-ubuntu"}},
        {name: "sortie", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}],
      initContainers: [{name: "dns", image: $i, securityContext: $sc, resources: $r,
          command: ["/bin/sh", "-c", "for i in 1 2 3 4 5 6; do if getent hosts snapshot.ubuntu.com > /dev/null; then echo \"DNS de snapshot.ubuntu.com résolu à l essai $i\"; exit 0; fi; sleep 5; done; echo \"DNS de snapshot.ubuntu.com non résolu après 6 essais\"; exit 1"]},
        {name: "prefetch", image: $i, command: ["/bin/sh", "-c", $s], env: $e[0], securityContext: $sc, volumeMounts: $vm, resources: $r}],
      containers: [{name: "resultat", image: $i, securityContext: $sc, volumeMounts: $vm, resources: $r,
        command: ["/bin/sh", "-c", "set -eu; for f in /resultats/*; do echo \"résultat ${f##*/} : $(cat \"$f\")\"; done; cd /workspace/sortie/miroir; echo \"arbre : $(find . -type f | wc -l) fichiers ; .deb sous pool/main : $(find pool/main -name \"*.deb\" | wc -l), sous pool/universe : $(find pool/universe -name \"*.deb\" | wc -l) ; Packages non compressés ou Translation : $(find dists \\( -name Packages -o -name \"Translation*\" \\) | wc -l)\""]}]}'
}
json_preparer() {
  base_pod essai-u24-preparer preparer-builder | jq --arg i "$OUTILS_IMG" --rawfile s "$T/preparer.sh" --slurpfile e "$T/env-preparer.json" --arg c "$PVC" --argjson r "$DEFAUTS" '
    {runAsUser: 65532, runAsNonRoot: true, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}} as $sc
    | [{name: "ca-poc", mountPath: "/etc/ca-poc", readOnly: true}, {name: "tmp", mountPath: "/tmp"},
       {name: "sortie", mountPath: "/workspace/sortie"}, {name: "resultats", mountPath: "/resultats"}] as $vm
    | .spec += {securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "ca-poc", configMap: {name: "ca-poc"}}, {name: "tmp", emptyDir: {}}, {name: "sortie", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}],
      initContainers: [{name: "tirer", image: $i, command: ["/busybox/sh", "-c", $s], env: $e[0], securityContext: $sc, volumeMounts: $vm, resources: $r}],
      containers: [{name: "resultat", image: $i, securityContext: $sc, volumeMounts: $vm, resources: $r,
        command: ["/busybox/sh", "-c", "set -eu; for f in /resultats/*; do echo \"résultat ${f##*/} : $(cat \"$f\")\"; done; cd /workspace/sortie; for f in go/* node/*; do echo \"$f : $(wc -c < \"$f\") octets, sha256 $(sha256sum \"$f\" | cut -c1-64)\"; done"]}]}'
}
json_construire() {
  base_pod essai-u24-construire construire-builder | jq --arg i "$AMORCE_IMG" --slurpfile e "$T/env-construire.json" --arg c "$PVC" --argjson l "$LIMITES" '
    {privileged: true, allowPrivilegeEscalation: true, runAsUser: 0, runAsNonRoot: false} as $sc
    | .spec += {runtimeClassName: "kata", securityContext: {seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "4Gi"}},
        {name: "pvc", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}],
      containers: [{name: "essai", image: $i, command: ["sleep", "3600"], env: $e[0], securityContext: $sc,
        resources: {requests: $l, limits: $l},
        volumeMounts: [{name: "w", mountPath: "/w"},
          {name: "pvc", mountPath: "/workspace/entrees", subPath: "miroir", readOnly: true},
          {name: "pvc", mountPath: "/workspace/go", subPath: "go", readOnly: true},
          {name: "pvc", mountPath: "/workspace/node", subPath: "node", readOnly: true},
          {name: "pvc", mountPath: "/workspace/sortie", subPath: "image"}, {name: "resultats", mountPath: "/resultats"}]}]}'
}
pod_court() { # nom fichier-json conteneurs… : création, fin, journaux dans $T/<nom>.log ; phase renvoyée dans $PHASE
  kubectl create -f "$T/$2" < /dev/null > /dev/null
  echo "## pod $1 créé à $(date -u +%H:%M:%S)"
  PHASE=$(attendre_fin "$1" 600)
  echo "pod $1 : $PHASE à $(date -u +%H:%M:%S), sur $(kubectl get pod -n "$NS" "$1" -o jsonpath='{.spec.nodeName}, runtimeClassName « {.spec.runtimeClassName} »' < /dev/null)"
  local n=$1; shift 2
  journaux "$n" "$@" | tee "$T/$n.log"
}
triplets() { # fichier status de dpkg : « paquet version arch » des paquets installés
  awk 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; a = ""; st = ""
         for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10)
           if ($i ~ /^Architecture: /) a = substr($i, 15); if ($i ~ /^Status: /) st = substr($i, 9) }
         if (st == "install ok installed") print n, v, a}' "$1" | sort -u
}
liste_tar() { # relevé par entrée d'une liste tar -tv --full-time : type+mode, propriétaire, taille, date, nom, cible
  awk '{p = $1; o = $2; z = $3; d = $4 " " $5; n = ""; for (i = 6; i <= NF; i++) n = n (i > 6 ? " " : "") $i; print p, o, z, d, n}' "$1" | sort -k5
}

depouiller() { # dossier : relevés du second exec (releves.txt) confrontés aux listes, au sources.list attendu et à a1 de BE1b
  local x=$1
  sed -n '1,/^=== passwd$/p' "$x/releves.txt" | sed '$d' > "$x/status-racine"
  sed -n '/^=== status du chroot$/,/^=== sources.list$/p' "$x/releves.txt" | sed '1d;$d' > "$x/status-chroot"
  triplets "$x/status-racine" > "$x/racine.txt"; triplets "$x/status-chroot" > "$x/chroot.txt"
  comm -3 "$x/racine.txt" <(awk '{print $1, $2, $3}' "$LRA" | sort -u) | head -n 20 | sed 's/^/  diff racine | /'
  mesure "T-12 racine bâtie égale à racine-noble.txt (différence symétrique, installés)" "$(comm -3 "$x/racine.txt" <(awk '{print $1, $2, $3}' "$LRA" | sort -u) | wc -l) $(wc -l < "$x/racine.txt")" "0 $(wc -l < "$LRA")"
  mesure "T-12 utilisateur constructeur (UID 1000)" "$(sed -n '/^=== passwd$/,/^=== status du chroot$/p' "$x/releves.txt" | grep -cx 'constructeur:1000' || true)" 1
  comm -3 "$x/chroot.txt" <(awk '{print $1, $2, $3}' "$LCH" | sort -u) | head -n 20 | sed 's/^/  diff chroot | /'
  mesure "T-15 chroot égal à chroot-noble.txt (différence symétrique, installés)" "$(comm -3 "$x/chroot.txt" <(awk '{print $1, $2, $3}' "$LCH" | sort -u) | wc -l) $(wc -l < "$x/chroot.txt")" "0 $(wc -l < "$LCH")"
  mesure "T-15 sources.list du chroot (deux lignes, https)" "$(sed -n '/^=== sources.list$/,/^=== entrées$/p' "$x/releves.txt" | sed '1d;$d' | paste -sd'|')" \
    "deb [check-valid-until=no] $INSTANTANE noble main universe|deb [check-valid-until=no] $INSTANTANE noble-security main universe"
  sed -n '/^=== entrées$/,/^=== mm-chroot.log, lignes W:$/p' "$x/releves.txt" | sed '1d;$d' > "$x/entrees-pod.txt"
  mesure "T-15 /usr fusionné (./bin, ./lib, ./sbin en liens vers usr/)" "$(grep -cE '^l[rwx-]{9} 0/0 +0 [0-9-]+ [0-9:]+ \./(bin|lib|sbin) -> usr/(bin|lib|sbin)$' "$x/entrees-pod.txt" || true)" 3
  mesure "T-15 lignes W: dans le journal de mmdebstrap (chroot)" "$(tail -n 1 "$x/releves.txt")" 0
  # relevé par entrée contre a1 de BE1b (cache 16/u24-be1b), hors Go et Node ajoutés
  tar --numeric-owner --full-time --utc -tvf "$C16/u24-be1b/tars/a1.tar" > "$x/entrees-a1.txt"
  liste_tar "$x/entrees-a1.txt" > "$x/a1.rel"
  if [ -s "$x/entrees-pod.txt" ]; then
    { grep -vE ' \./usr/local/(go(/|$)|bin/node$)' "$x/entrees-pod.txt" || true; } | liste_tar /dev/stdin > "$x/pod.rel"
    diff "$x/a1.rel" "$x/pod.rel" | grep '^[<>]' | head -n 20 | sed 's/^/  entrée | /' || true
    mesure "T-14 relevé par entrée égal à a1 de BE1b (hors Go et Node)" "$(diff "$x/a1.rel" "$x/pod.rel" | grep -c '^[<>]' || true)" 0
  else
    echo "ÉCART T-14 relevé par entrée du pod vide"; ECARTS=$((ECARTS + 1))
  fi
}

mem_dispo() { awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo; }
mem_vm() { # Mo que les VM en marche peuvent encore prendre : somme des (alloué - RSS) des qemu
  local p a u t=0
  for p in $(pgrep -f '^/usr/bin/qemu-system'); do
    a=$(tr '\0' ' ' < "/proc/$p/cmdline" | sed -nE 's/.* -m size=([0-9]+)k .*/\1/p'); u=$(awk '/^VmRSS:/ {print $2}' "/proc/$p/status")
    [ -n "$a" ] && [ -n "$u" ] || { echo illisible; return; }
    [ "$a" -gt "$u" ] && t=$((t + (a - u) / 1024))
  done
  echo "$t"
}
garde() { # passage 3 : mémoire de l'hôte toutes les 2 s ; sous MEM_MIN Mo, retrait des pods du banc (le script échoue puis retire tout)
  local m min=999999 agi=non
  while :; do
    m=$(mem_dispo); [ "$m" -lt "$min" ] && { min=$m; echo "$min" > "$T/mem-min.txt"; }
    if [ "$m" -lt "$MEM_MIN" ] && [ "$agi" = non ]; then
      agi=oui; echo "GARDE $(date -u +%H:%M:%S) : $m Mo disponibles sur l'hôte (seuil $MEM_MIN), retrait des pods du banc"
      # shellcheck disable=SC2086
      kubectl delete pod -n "$NS" $PODS --ignore-not-found --wait=false < /dev/null || true
    fi
    sleep 2
  done
}

etape_banc() {
  local p x=$T/construire l rc=0 m l1 l2 dbt t0 f n
  [ -s "$W/sec-ok" ] || { echo "KO   étape sec non tenue (marqueur sec-ok absent) : rien n'est créé" >&2; exit 1; }
  attendu "copies jugées par sec (sha256 du marqueur)" "$(cut -d' ' -f2,3,4 "$W/sec-ok")" "$(sha "$COP_PF") $(sha "$COP_PR") $(sha "$COP_CB")"
  echo "étape sec tenue à $(cut -d' ' -f1 "$W/sec-ok")"
  # passage 3 : au passage 2 (24/12), lancé avec 4206 Mo disponibles, le noyau a tué l'application, puis la VM sc-confiance
  local dispo vm seuil; dispo=$(mem_dispo); vm=$(mem_vm)
  case $vm in ''|*[!0-9]*) echo "KO   mémoire des VM illisible : rien n'est créé" >&2; exit 1 ;; esac
  seuil=$((vm + MEM_AUTRES + MEM_MIN))
  echo "mémoire de l'hôte : $dispo Mo disponibles ; seuil $seuil Mo = croissance possible des VM $vm + autres charges $MEM_AUTRES + marge $MEM_MIN"
  [ "$dispo" -ge "$seuil" ] || { echo "KO   mémoire de l'hôte sous le seuil : rien n'est créé" >&2; exit 1; }
  valeurs
  rendre > "$T/rendre.log"; echo "rendu : $(grep -c '^OK' "$T/rendre.log") contrôles OK"
  echo "## lecture seule : politique noble et ConfigMap du lot"
  kubectl get ciliumnetworkpolicy -n "$NS" prefetch-deb-noble-sortie -o json < /dev/null \
    | jq -c '{selecteur: .spec.endpointSelector, sorties: [.spec.egress[]? | {vers: (.toCIDRSet // .toCIDR // .toFQDNs // .toEndpoints // .toEntities), ports: [.toPorts[]?.ports[]? | "\(.port)/\(.protocol)"]}]}' \
    || { echo "KO   politique prefetch-deb-noble-sortie illisible : rien n'est créé" >&2; exit 1; }
  attendu "ConfigMap ca-snapshot-ubuntu : sha256 de la clé ca-certificates.crt" \
    "$(kubectl get configmap -n "$NS" ca-snapshot-ubuntu -o json < /dev/null | jq -j '.data["ca-certificates.crt"]' | sha256sum | cut -c1-64)" "$CA_SHA"
  for p in $PODS; do ! pod_existe "$p" || { echo "KO   pod $p déjà présent : rien n'est créé" >&2; exit 1; }; done
  [ -z "$(kubectl get pvc -n "$NS" "$PVC" --ignore-not-found -o name < /dev/null)" ] || { echo "KO   PVC $PVC déjà présent" >&2; exit 1; }
  json_prefetch > "$T/pod-prefetch.json"; json_preparer > "$T/pod-preparer.json"; json_construire > "$T/pod-construire.json"
  jq -n --arg n "$PVC" '{apiVersion: "v1", kind: "PersistentVolumeClaim", metadata: {name: $n, namespace: "builds", labels: {"essai": "u24-t"}},
    spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "3Gi"}}}}' > "$T/pvc.json"
  for f in pvc pod-prefetch pod-preparer pod-construire; do
    kubectl create --dry-run=server -f "$T/$f.json" < /dev/null > "$T/dry.out" 2>&1 \
      && echo "OK   T-7 admission (dry-run serveur) : $(jq -r .metadata.name "$T/$f.json")" \
      || { echo "KO   T-7 admission refusée (rien n'est créé) : $(jq -r .metadata.name "$T/$f.json") : $(head -c 400 "$T/dry.out")" >&2; exit 1; }
  done
  kubectl get taskruns,pipelineruns -n "$NS" -o name < /dev/null | sort > "$T/runs-avant.txt"
  t0=$(date +%s)
  garde & GARDE=$!
  trap 'kill "$GARDE" 2> /dev/null || true; retirer' EXIT
  trap 'exit 143' TERM INT HUP
  kubectl create -f "$T/pvc.json" < /dev/null > /dev/null
  echo "PVC $PVC créé à $(date -u +%H:%M:%S) (3Gi, classe par défaut)"
  pod_court essai-u24-prefetch pod-prefetch.json dns prefetch resultat
  l=$T/essai-u24-prefetch.log
  # attente du DNS propre au banc (premier initContainer, hors de la copie) : plus d'un essai = la Task n'a pas cette attente,
  # à décider avant la signature (aléa gaierror du passage 2 des témoins de la 08c)
  mesure "T-8 DNS de snapshot.ubuntu.com résolu au premier essai (attente du banc)" "$(grep -c 'DNS de snapshot.ubuntu.com résolu à l essai 1$' "$l" || true)" 1
  attendu "T-8 prefetch : phase" "$PHASE" Succeeded
  mesure "T-8 prefetch : lot monté vérifié (sha256 affiché)" "$(grep -c "lot de certificats sha256 $CA_SHA\$" "$l" || true)" 1
  mesure "T-8 prefetch : paquets et octets" "$(sed -n 's/^ *miroir : \([0-9]*\) paquets, \([0-9]*\) octets, en .*/\1 \2/p' "$l" | head -n 1)" "$N_UNION $O_UNION"
  mesure "T-8 prefetch : index lus (InRelease)" "$(grep -cE '^ *index noble(-security)?/(main|universe)/binary-amd64/Packages\.xz : ' "$l" || true)" 4
  mesure "T-8 prefetch : arbre (fichiers ; .deb sous main, sous universe ; non compressés)" "$(sed -n 's/^ *arbre : \([0-9]*\) fichiers ; .deb sous pool\/main : \([0-9]*\), sous pool\/universe : \([0-9]*\) ; Packages non compressés ou Translation : \([0-9]*\)$/\1 \2+\3 \4/p' "$l")" \
    "$((N_UNION + 10)) $(awk '$3 ~ /^pool\/main\//' <<< "$LISTE" | grep -c .)+$(awk '$3 ~ /^pool\/universe\//' <<< "$LISTE" | grep -c .) 0"
  mesure "T-8 résultats d'instantané (deux, en https)" "$(grep -cE '^ *résultat INSTANTANE(_SECURITE)?_ARTIFACT_INPUTS : [{]"uri":"https://snapshot[.]ubuntu[.]com/ubuntu/[0-9TZ]+/dists/noble(-security)?/InRelease","digest":"sha256:[0-9a-f]{64}"[}]$' "$l" || true)" 2
  [ "$PHASE" = Succeeded ] || exit 1
  pod_court essai-u24-preparer pod-preparer.json tirer resultat
  l=$T/essai-u24-preparer.log
  attendu "T-9 preparer : phase" "$PHASE" Succeeded
  mesure "T-9 archive Go (sha256 fixé)" "$(grep -c "go/go1\.26\.11\.linux-amd64\.tar\.gz : [0-9]* octets, sha256 $GO_SHA\$" "$l" || true)" 1
  mesure "T-9 archive Node (sha256 fixé)" "$(grep -c "node/node-v[0-9.]*-linux-x64\.tar\.xz : [0-9]* octets, sha256 $NODE_SHA\$" "$l" || true)" 1
  mesure "T-9 résultats GO et NODE (uri oci, digest du manifeste)" "$(grep -cE '^ *résultat (GO|NODE)_ARCHIVE_ARTIFACT_INPUTS : [{]"uri":"oci://sc-stockage[.]poc[.]test:5000/entrees/builders/(go|node)","digest":"sha256:[0-9a-f]{64}"[}]$' "$l" || true)" 2
  # construction : script entier par exec, sortie recopiée sur celle du conteneur pour Loki (comme d12-t)
  mkdir -p "$x"
  kubectl create -f "$T/pod-construire.json" < /dev/null > /dev/null
  echo "## pod essai-u24-construire créé à $(date -u +%H:%M:%S)"
  kubectl wait -n "$NS" pod/essai-u24-construire --for=condition=Ready --timeout=900s < /dev/null > /dev/null || { echo "KO   pod essai-u24-construire non prêt" >&2; exit 1; }
  echo "pod prêt à $(date -u +%H:%M:%S) sur $(kubectl get pod -n "$NS" essai-u24-construire -o jsonpath='{.spec.nodeName}, runtimeClassName {.spec.runtimeClassName}' < /dev/null)"
  kubectl exec -i -n "$NS" essai-u24-construire -- sh -c 'cat > /tmp/construire.sh' < "$T/construire.sh"
  # passage 2 : entrée d'un exec sans -i sous Kata, par la même forme que celle du script (mesure qui manquait au passage 1)
  echo "entrée d'un exec sans -i : $(kubectl exec -n "$NS" essai-u24-construire -- sh -c 'echo "$(readlink /proc/self/fd/0) ; $(ls -l /proc/self/fd/0 | cut -c1-10) ; processus 1 : $(readlink /proc/1/fd/0)"' < /dev/null 2>&1 | head -n 1)"
  attendu "script copié (sha256)" "$(kubectl exec -n "$NS" essai-u24-construire -- sha256sum /tmp/construire.sh < /dev/null | cut -c1-64)" "$(sha "$T/construire.sh")"
  echo "### script de construire-builder (copie) dans le pod, de $(date -u +%H:%M:%S)"
  timeout 1500 kubectl exec -n "$NS" essai-u24-construire -- bash -c 'bash /tmp/construire.sh 2>&1 | tee -a /proc/1/fd/1; exit ${PIPESTATUS[0]}' < /dev/null > "$x/construire.log" 2>&1 || rc=$?
  echo "à $(date -u +%H:%M:%S), code $rc"
  if [ "$rc" != 0 ]; then # passage 2 : diagnostic avant tout retrait (au passage 1, apt-amorce.log est parti avec le pod)
    kubectl exec -n "$NS" essai-u24-construire -- bash -c 'export LC_ALL=C
      echo "=== processus (pid, état, entrée, commande)"
      for d in /proc/[0-9]*; do c=$(tr "\0" " " < "$d/cmdline" 2> /dev/null | cut -c1-160); [ -n "$c" ] || continue
        echo "${d#/proc/} $(awk "{print \$3}" "$d/stat" 2> /dev/null) $(readlink "$d/fd/0" 2> /dev/null) $c"; done
      echo "=== fin de /w/apt-amorce.log"; tail -n 60 /w/apt-amorce.log 2> /dev/null || echo absent
      for f in /w/mm-*.log; do [ -e "$f" ] || continue; echo "=== fin de $f"; tail -n 40 "$f"; done
      echo "=== /w"; ls -la /w' < /dev/null 2>&1 | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' > "$x/diagnostic.txt" || true
    echo "### diagnostic (code $rc), avant retrait"; head -n 250 "$x/diagnostic.txt" | sed 's/^/     /'
  fi
  sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' "$x/construire.log" | sed 's/^/     /'
  l=$x/construire.log
  m=$(kubectl exec -n "$NS" essai-u24-construire -- cat /resultats/DIGEST_CONSTRUIT < /dev/null 2> /dev/null || true)
  echo "manifeste construit : ${m:-aucun}"
  mesure "T-10 témoins réseau en échec" "$(grep -c '^témoin .* : échec, code [0-9]* (attendu)$' "$l" || true)" 4
  mesure "T-10 workspace entrees en écriture refusée" "$(grep -c ', écriture refusée$' "$l" || true)" 1
  mesure "T-10 miroir revérifié" "$(grep -c "^miroir revérifié : InRelease $IR et $IRS, 4 index, $N_UNION paquets\$" "$l" || true)" 1
  mesure "T-10 archives Go et Node revérifiées" "$(grep -cE '^archive (Go|Node) revérifiée : ' "$l" || true)" 2
  mesure "T-11 amorce installée hors ligne" "$(grep -cE "^apt-get install hors ligne de $(wc -w <<< "$AMORCE") paquets : rc 0 .* ; mmdebstrap 1\.4\.3\$" "$l" || true)" 1
  mesure "T-12 mmdebstrap racine : code 0" "$(grep -c '^mmdebstrap racine : rc 0 ' "$l" || true)" 1
  mesure "T-13 mmdebstrap chroot : code 0" "$(grep -c '^mmdebstrap chroot : rc 0 ' "$l" || true)" 1
  mesure "T-13 lignes « skipping output/dev as requested »" "$(sed -n 's/^lignes « skipping output\/dev as requested » : //p' "$l")" 1
  mesure "T-13 ./dev du chroot vide" "$(grep -c '^\./dev du chroot : dossier présent, 0 entrée dessous$' "$l" || true)" 1
  mesure "T-13 points de montage non retirés (W:)" "$(grep -c 'points de montage du miroir non retirés' "$l" || true)" 0
  mesure "T-14 chroot sans Go ni Node = a1 de BE1b" "$(sed -n 's/^chroot sans Go amont : sha256 \([0-9a-f]*\), \([0-9]*\) octets$/\1 \2/p' "$l")" "$A1 $A1_TAILLE"
  mesure "T-16 Go ajouté" "$(grep -c 'go version go1\.26\.11 linux/amd64' "$l" || true)" 1
  mesure "T-16 bin/node ajouté (sha256 fixé)" "$(grep -c "^chroot avec Go et Node amont : .* ; bin/node sha256 $NODE_BIN, non exécuté\$" "$l" || true)" 1
  n=$(sed -n 's/^pic du tmpfs \/w : \([0-9]*\) Mo .*/\1/p' "$l")
  mesure "T-17 pic du tmpfs sous 4 Gi" "$([ -n "$n" ] && [ "$n" -lt 4096 ] && echo oui || echo "non ($n)")" oui
  echo "### relevés par un second exec : racine, chroot intérieur (status, sources.list, /usr, entrées)"
  l1=$(sed -n 's/^couche racine sha256:\([0-9a-f]*\) ([0-9]* octets) ; couche du chroot sha256:[0-9a-f]* .*/\1/p' "$l")
  l2=$(sed -n 's/^couche racine sha256:[0-9a-f]* ([0-9]* octets) ; couche du chroot sha256:\([0-9a-f]*\) .*/\1/p' "$l")
  if [ -n "$l1" ] && [ -n "$l2" ]; then
    kubectl exec -n "$NS" essai-u24-construire -- bash -c "export LC_ALL=C; b=/w/layout/blobs/sha256
      tar -xOf \$b/$l1 ./var/lib/dpkg/status; echo '=== passwd'; tar -xOf \$b/$l1 ./etc/passwd | cut -d: -f1,3
      echo '=== status du chroot'; tar -xOf \$b/$l2 opt/sbuild/noble-amd64.tar | tar -xOf - ./var/lib/dpkg/status
      echo '=== sources.list'; tar -xOf \$b/$l2 opt/sbuild/noble-amd64.tar | tar -xOf - ./etc/apt/sources.list
      echo '=== entrées'; tar -xOf \$b/$l2 opt/sbuild/noble-amd64.tar | tar --numeric-owner --full-time --utc -tvf -
      echo '=== mm-chroot.log, lignes W:'; grep -c '^ *W:' /w/mm-chroot.log || true" < /dev/null > "$x/releves.txt" 2> "$x/releves.err" \
      || echo "W: relevés en échec : $(head -c 300 "$x/releves.err")"
    depouiller "$x"
  else
    echo "ÉCART couches absentes du journal : relevés non faits"; ECARTS=$((ECARTS + 1))
  fi
  echo "T-16 (relevés, non prédits) : $(grep -E '^(chroot avec Go amont|chroot avec Go et Node amont|couche racine sha256|image.tar|pic du tmpfs)' "$l" | paste -sd'|' | sed 's/|/\n  /g')"
  dbt=$(loki_pod essai-u24-construire)
  kubectl exec -n "$NS" essai-u24-construire -- rm -f /workspace/sortie/image.tar < /dev/null 2> /dev/null && echo "image.tar effacé du PVC" || echo "W: image.tar non effacé"
  kubectl delete pod -n "$NS" essai-u24-construire --wait=true --timeout=300s < /dev/null > /dev/null && echo "pod essai-u24-construire retiré à $(date -u +%H:%M:%S)"
  echo "## T-18 Loki par Grafana (comptes sur une heure)"
  mesure "T-18 lignes de essai-u24-construire (au moins une)" "$([ "$dbt" != illisible ] && [ "$dbt" -gt 0 ] 2> /dev/null && echo "au moins une" || echo "$dbt")" "au moins une"
  for p in essai-u24-prefetch essai-u24-preparer; do
    mesure "T-18 lignes de $p (au moins une)" "$(n=$(loki_pod "$p"); [ "$n" != illisible ] && [ "$n" -gt 0 ] 2> /dev/null && echo "au moins une" || echo "$n")" "au moins une"
  done
  kubectl get taskruns,pipelineruns -n "$NS" -o name < /dev/null | sort > "$T/runs-apres.txt"
  mesure "T-19 TaskRuns et PipelineRuns apparus pendant le banc" "$(comm -13 "$T/runs-avant.txt" "$T/runs-apres.txt" | grep -c . || true)" 0
  kill "$GARDE" 2> /dev/null || true
  retirer; trap - EXIT TERM INT HUP
  echo "mémoire disponible de l'hôte, minimum pendant le banc : $(cat "$T/mem-min.txt") Mo"
  mesure "T-19 pods et PVC du banc restants" "$(for p in $PODS; do pod_existe "$p" && echo "$p"; done | grep -c . || true) $(kubectl get pvc -n "$NS" "$PVC" --ignore-not-found -o name < /dev/null | grep -c . || true)" "0 0"
  mesure "T-20 durée du banc sous 20 min, tirages compris ($(( $(date +%s) - t0 )) s)" "$([ $(( $(date +%s) - t0 )) -lt 1200 ] && echo oui || echo non)" oui
  mesure "script de construction : code" "$rc" 0
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

# passage 1 : « Banc complet (Reco.) », reprises non comprises, donc plus admis ; passage 2 : « Relance (Reco.) », consommé le 24/12
# (tué par manque de mémoire de l'hôte) ; passage 3 : réponse à la question suivante
case ${ACCORD:-} in "Relance gardée (Reco.)"|"Gardée, reprises incl.") ;; *) echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1 ;; esac
[ ! -e "$J" ] || { echo "journal de premier passage présent : $J ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
[ ! -e "$T" ] || { echo "existe déjà : $T" >&2; exit 1; }
mkdir -p "$T"
trap : TERM INT HUP   # arrêt de l'unité : le shell principal attend le retrait, joué par le sous-shell ; sed et tee l'écrivent
{ echo "# u24-t-banc.sh, accord « $ACCORD », $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"
  etape_banc
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"; } 2>&1 | (trap '' TERM INT HUP; exec sed -u -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g') \
  | (trap '' TERM INT HUP; exec tee "$J")
exit "${PIPESTATUS[0]}"
