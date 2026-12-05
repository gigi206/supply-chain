#!/usr/bin/env bash
# Chantier d'auto-amorçage, jalon V : viabilité de la graine sbuild-debian13@627a3614 (prédictions : v-predictions.md, écrites et
# commitées avant ce script ; accord « V, V0 si écart (Reco.) », 2026-12-05T20:34:11Z).
#   prealables  hôte seul : scripts des trois tâches lus dans leurs fichiers signés, paramètres lus dans la pipeline signée de la
#               07d (yq), rendus sans variable de Tekton restante, syntaxe vérifiée ; relevé des membres des couches de la graine
#               (v-releve.py) ; valeurs attendues lues dans les journaux et la disposition gardée par G1
#   banc        cluster : PVC essai-aa-v (2Gi) ; pods nus de builds, sans TaskRun ni Chains :
#                 essai-aa-prefetch  runc, image = graine, script de prefetch-deb, écrit miroir/ (sortie : prefetch-deb-sortie)
#                 essai-aa-preparer  runc, image de la tâche, script de preparer-builder, écrit go/ (Zot en lecture anonyme)
#                 essai-aa-v         Kata, privilégié, root, image = graine, script de construire-builder de la 07d en entier,
#                                    miroir/ et go/ en lecture seule ; avant le retrait : journaux de /w, relevé des membres
#                                    des couches et dpkg/status rapatriés (sha256 comparé à celui du pod), compte Loki
#                 essai-aa-v0        idem avec l'amorce pour image, SEULEMENT si essai-aa-v ne produit pas le manifeste attendu
#                                    après la revérification du miroir, et pas après le 09/12/2026 (date UTC)
#               prefetch et preparer gardés (terminés) jusqu'à la lecture de leurs lignes dans Loki par Grafana (compte
#               auditeur) ; pods et PVC retirés à la fin, même en cas d'échec. Corrigé après la relecture du conseiller (après
#               53d383ee, avant le banc).
# Arrêt fermé si prefetch ou preparer échoue : rien n'est repris. Rien n'est signé ni écrit dans Zot ; aucune VM n'est touchée.
# Passage 1 (20:45:51Z) arrêté à l'admission (limites-obligatoires) : ressources par défaut de Tekton posées sur prefetch et
# preparer ; puis, après la relecture du conseiller (après 871187a1) : admission de toutes les formes de pods vérifiée par
# dry-run serveur avant toute création, sortie de la construction sur le PVC (sous-chemin image, comme la pipeline, image.tar
# effacé avant le retrait), mode banc-reprises N (reprises bornées aux arrêts avant la construction de essai-aa-v).
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/auto-amorcage/v-banc.sh <étape>
#   étapes : prealables, banc, banc-reprises 0|1|2
#   (journal : v-banc-<étape>.log ; refuse de tourner si le journal existe : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../../08-trust-plane
. "$here/commun.sh"   # repo, REG, O, S, P, KUBECONFIG
T=$HOME/.cache/supply-chain-poc/16/auto-amorcage/v
GRAINE_DIR=$O/telechargements/oci/graines/builds/builders/sbuild-debian13
RJ_LOG=$repo/poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log
PF_Y=$repo/poc/bricks/06-deb-sbuild/builder/prefetch-deb.signee.yaml
PR_Y=$repo/poc/bricks/07d-deb-go126/builder/preparer-builder.signee.yaml
CB_Y=$repo/poc/bricks/07d-deb-go126/builder/construire-builder.signee.yaml
PI_Y=$repo/poc/bricks/07d-deb-go126/builder/builder-sbuild.signee.yaml
GRAF=https://192.168.161.13:3001
NS=builds
PVC=essai-aa-v
PODS="essai-aa-prefetch essai-aa-preparer essai-aa-v essai-aa-v0"
LIMITES='{"cpu": "2", "memory": "6Gi"}'
# ressources que Tekton pose aux conteneurs sans ressources (config-defaults, 08c/politiques/tekton-defauts.yaml), lues dans le
# fichier : prefetch et preparer n'en déclarent pas ; la politique limites-obligatoires de la 08c refuse un pod sans limites
DEFAUTS=$(yq -o=json '.default' "$repo/poc/bricks/08c-durcissement/politiques/tekton-defauts.yaml")
ECARTS=0
mkdir -p "$T"

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
script_de() { yq '.spec.steps[0].script' "$1"; }
param() { yq ".spec.tasks[] | select(.name == \"$1\") | .params[] | select(.name == \"$2\") | .value" "$PI_Y"; }
loki() { # requête LogQL de compte sur une heure, par Grafana (compte auditeur, 17/j9-pod.sh) ; « illisible » sinon
  local t=$(date -u +%s)000 body
  body=$(jq -nc --arg q "$1" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
    | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
    | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo "illisible"
}

valeurs() { # valeurs lues dans les fichiers, jamais recopiées
  GR=$(sed -n 's/^OK   E6 digest publié : sha256:\([0-9a-f]\{64\}\)$/\1/p' "$RJ_LOG" | head -n 1)
  GRAINE=$REG/builds/builders/sbuild-debian13@sha256:$GR
  AMORCE=$(yq '.spec.steps[0].image' "$CB_Y")
  OUTILS_IMG=$(yq '.spec.steps[0].image' "$PR_Y")
  SANS_GO=$(sed -n 's/^ *chroot sans Go amont : sha256 \([0-9a-f]\{64\}\), [0-9]* octets$/\1/p' "$RJ_LOG" | tail -n 1)
  AVEC_GO=$(sed -n 's/^ *chroot avec Go amont : sha256 \([0-9a-f]\{64\}\), \([0-9]*\) octets ;.*/\1 \2/p' "$RJ_LOG" | tail -n 1)
  for v in GR AMORCE OUTILS_IMG SANS_GO AVEC_GO; do [ -n "${!v}" ] && [ "${!v}" != null ] || { echo "KO   valeur vide : $v" >&2; exit 1; }; done
  # couches attendues : celles du manifeste de la graine gardée par G1 (digest recalculé)
  attendu "manifeste de la graine gardée (sha256 recalculé)" "$(sha "$GRAINE_DIR/blobs/sha256/$GR")" "$GR"
  L1=$(jq -r '.layers[0].digest | sub("sha256:"; "")' "$GRAINE_DIR/blobs/sha256/$GR"); S1=$(jq -r '.layers[0].size' "$GRAINE_DIR/blobs/sha256/$GR")
  L2=$(jq -r '.layers[1].digest | sub("sha256:"; "")' "$GRAINE_DIR/blobs/sha256/$GR"); S2=$(jq -r '.layers[1].size' "$GRAINE_DIR/blobs/sha256/$GR")
}

rendre() { # scripts rendus dans $T : variables de Tekton remplacées par les chemins que Tekton donne
  local f
  for f in "$PF_Y" "$PR_Y" "$CB_Y"; do attendu "${f##*/} : une seule étape" "$(yq '.spec.steps | length' "$f")" 1; done
  script_de "$PF_Y" | sed -e 's#\$(workspaces\.sortie\.path)#/workspace/sortie#g' \
    -e 's#\$(results\.INSTANTANE_ARTIFACT_INPUTS\.path)#/resultats/INSTANTANE_ARTIFACT_INPUTS#g' > "$T/prefetch.sh"
  script_de "$PR_Y" | sed -e 's#\$(workspaces\.sortie\.path)#/workspace/sortie#g' \
    -e 's#\$(results\.GO_ARCHIVE_ARTIFACT_INPUTS\.path)#/resultats/GO_ARCHIVE_ARTIFACT_INPUTS#g' > "$T/preparer.sh"
  script_de "$CB_Y" | sed -e 's#\$(workspaces\.entrees\.path)#/workspace/entrees#g' -e 's#\$(workspaces\.go\.path)#/workspace/go#g' \
    -e 's#\$(workspaces\.sortie\.path)#/workspace/sortie#g' -e 's#\$(results\.DIGEST_CONSTRUIT\.path)#/resultats/DIGEST_CONSTRUIT#g' > "$T/construire.sh"
  for f in prefetch preparer construire; do
    attendu "$f.sh : variables de Tekton restantes" "$(grep -c '\$(\(params\|workspaces\|results\|context\)\.' "$T/$f.sh" || true)" 0
  done
  attendu "prefetch.sh : syntaxe sh" "$(sh -n "$T/prefetch.sh" 2>&1 && echo OK)" OK
  attendu "preparer.sh : syntaxe sh" "$(sh -n "$T/preparer.sh" 2>&1 && echo OK)" OK
  attendu "construire.sh : syntaxe bash" "$(bash -n "$T/construire.sh" 2>&1 && echo OK)" OK
  # paramètres de la pipeline signée (yq) en fichiers JSON d'env
  jq -n --arg i "$(param prefetch instantane)" --arg r "$(param prefetch inrelease)" --arg l "$(param prefetch liste)" \
    '[{name: "INSTANTANE", value: $i}, {name: "INRELEASE", value: $r}, {name: "LISTE", value: $l}, {name: "HOME", value: "/tmp"}]' > "$T/env-prefetch.json"
  jq -n --arg a "$(param preparer go-archive)" --arg s "$(param preparer go-sha256)" \
    '[{name: "GO_ARCHIVE", value: $a}, {name: "GO_SHA256", value: $s}]' > "$T/env-preparer.json"
  jq -n --arg i "$(param construire instantane)" --arg r "$(param construire inrelease)" --arg l "$(param construire liste)" \
    --arg a "$(param construire amorce)" --arg d "$(param construire sde)" --arg c "$(param construire inclure)" --arg g "$(param construire go-sha256)" \
    '[{name: "INSTANTANE", value: $i}, {name: "INRELEASE", value: $r}, {name: "LISTE", value: $l}, {name: "AMORCE_PAQUETS", value: $a},
      {name: "SDE", value: $d}, {name: "INCLURE", value: $c}, {name: "GO_SHA256", value: $g}]' > "$T/env-construire.json"
  attendu "paramètres vides ou absents" "$(jq -s '[.[][] | select(.value == "" or .value == "null")] | length' "$T"/env-*.json)" 0
  attendu "liste du prefetch = liste de construire" "$(param prefetch liste | sha256sum | cut -c1-64)" "$(param construire liste | sha256sum | cut -c1-64)"
  attendu "paquets de la liste" "$(param construire liste | grep -c .)" 199
  attendu "paquets de l'amorce" "$(param construire amorce | wc -w)" 20
  attendu "sha256 de l'archive Go : preparer = construire" "$(param preparer go-sha256)" "$(param construire go-sha256)"
  echo "fichiers signés lus : $(for f in "$PF_Y" "$PR_Y" "$CB_Y" "$PI_Y"; do printf '%s %s ; ' "${f##*/}" "$(sha "$f" | cut -c1-12)"; done)"
  echo "scripts rendus : $(for f in prefetch preparer construire; do printf '%s.sh %s ; ' "$f" "$(sha "$T/$f.sh" | cut -c1-12)"; done)"
}

etape_prealables() {
  valeurs
  echo "graine : $GRAINE ; amorce : $AMORCE ; image de preparer : $OUTILS_IMG"
  echo "attendu : couche racine $L1 ($S1 octets) ; chroot sans Go $SANS_GO ; chroot avec Go ${AVEC_GO% *} (${AVEC_GO#* } octets) ; couche du chroot $L2 ($S2 octets) ; manifeste $GR"
  rendre
  python3 -I "$h/v-releve.py" --status "$T/graine" layout "$GRAINE_DIR" "$GR" > "$T/releve-graine.tsv"
  echo "dpkg/status de la graine : racine $(sha "$T/graine/status-racine" | cut -c1-12) ; intérieur $(sha "$T/graine/status-intérieur" | cut -c1-12)"
  attendu "relevé de la graine : en-tête" "$(head -n 1 "$T/releve-graine.tsv" | cut -d' ' -f3)" "$GR"
  echo "relevé des couches de la graine : $(grep -vc '^#' "$T/releve-graine.tsv") membres ($(cut -f1 "$T/releve-graine.tsv" | grep -v '^#' | sort | uniq -c | awk '{printf "%s %s ; ", $2, $1}'))sha256 $(sha "$T/releve-graine.tsv")"
}

pod_existe() { [ -n "$(kubectl get pod -n "$NS" "$1" --ignore-not-found -o name < /dev/null)" ]; }
retirer() { # pods et PVC du banc ; appelé à la sortie, même en cas d'échec
  local p
  for p in $PODS; do kubectl delete pod -n "$NS" "$p" --ignore-not-found --wait=true --timeout=300s < /dev/null > /dev/null 2>&1 || echo "W: retrait du pod $p non confirmé"; done
  kubectl delete pvc -n "$NS" "$PVC" --ignore-not-found --wait=true --timeout=300s < /dev/null > /dev/null 2>&1 || echo "W: retrait du PVC non confirmé"
  echo "retrait à $(date -u +%H:%M:%S) : pods restants du banc $(for p in $PODS; do pod_existe "$p" && printf '%s ' "$p"; done; true); PVC $(kubectl get pvc -n "$NS" "$PVC" --ignore-not-found -o name < /dev/null | grep -c . || true)"
}
base_pod() { # nom étiquette-tâche : squelette commun (zone build, compte build, sans jeton)
  jq -n --arg n "$1" --arg t "$2" '{apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": $t, "essai": "auto-amorcage-v"}},
    spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
      tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}]}}'
}
attendre_fin() { # pod délai : phase finale (Succeeded ou Failed), « délai » sinon
  local r=""
  for _ in $(seq "$2"); do
    r=$(kubectl get pod -n "$NS" "$1" -o jsonpath='{.status.phase}' < /dev/null)
    case $r in Succeeded|Failed) echo "$r"; return ;; esac
    sleep 2
  done
  echo "délai ($r)"
}
journaux() { # pod conteneur… : journaux (lignes jeton/token masquées) et code de sortie ; ne fait jamais échouer le script
  local p=$1 c k; shift
  for c in "$@"; do
    k=$(kubectl get pod -n "$NS" "$p" -o json < /dev/null 2> /dev/null | jq -r --arg c "$c" '[.status.initContainerStatuses[]?, .status.containerStatuses[]?] | map(select(.name == $c)) | .[0].state.terminated.exitCode // "-"' 2> /dev/null || echo "?")
    echo "### $p/$c (code $k)"
    { kubectl logs -n "$NS" "$p" -c "$c" < /dev/null 2>&1 || true; } | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed 's/^/     /'
  done
}
loki_pod() { # pod : compte de lignes dans Loki, réessayé toutes les 15 s jusqu'à 90 s
  local n=0
  for _ in 1 2 3 4 5 6 7; do
    n=$(loki "sum(count_over_time({espace=\"builds\", pod=\"$1\"}[1h]))")
    [ "$n" != illisible ] && [ "$n" -gt 0 ] 2> /dev/null && break
    sleep 15
  done
  echo "$n"
}
rapatrier() { # pod chemin-pod fichier-hôte : copie par exec, sha256 et taille comparés à ceux calculés dans le pod
  local sp np sh nh
  sp=$(kubectl exec -n "$NS" "$1" -- sha256sum "$2" < /dev/null 2> /dev/null | cut -c1-64 || true)
  np=$(kubectl exec -n "$NS" "$1" -- stat -c %s "$2" < /dev/null 2> /dev/null || true)
  [ -n "$sp" ] || { echo "     $2 : absent du pod"; return 0; }
  kubectl exec -n "$NS" "$1" -- cat "$2" < /dev/null > "$3" 2> /dev/null || true
  sh=$(sha "$3"); nh=$(stat -c %s "$3")
  mesure "transfert de $2" "$nh $sh" "$np $sp"
}

json_prefetch() { # forme du pod de prefetch dans $T/pod-prefetch.json
  local p=essai-aa-prefetch
  base_pod "$p" prefetch-deb | jq --arg i "$GRAINE" --rawfile s "$T/prefetch.sh" --slurpfile e "$T/env-prefetch.json" --arg c "$PVC" --argjson r "$DEFAUTS" '
    {runAsUser: 65532, runAsGroup: 65532, runAsNonRoot: true, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}} as $sc
    | [{name: "tmp", mountPath: "/tmp"}, {name: "sortie", mountPath: "/workspace/sortie"}, {name: "resultats", mountPath: "/resultats"}] as $vm
    | .spec += {securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "tmp", emptyDir: {}}, {name: "sortie", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}],
      initContainers: [{name: "prefetch", image: $i, command: ["/bin/sh", "-c", $s], env: $e[0], securityContext: $sc, volumeMounts: $vm, resources: $r}],
      containers: [{name: "resultat", image: $i, securityContext: $sc, volumeMounts: $vm, resources: $r,
        command: ["/bin/sh", "-c", "set -eu; echo \"résultat INSTANTANE_ARTIFACT_INPUTS : $(cat /resultats/INSTANTANE_ARTIFACT_INPUTS)\"; cd /workspace/sortie/miroir; echo \"miroir : $(find . -type f | wc -l) fichiers, $(du -sb . | cut -f1) octets\""]}]}' > "$T/pod-prefetch.json"
}

json_preparer() { # forme du pod de preparer dans $T/pod-preparer.json
  local p=essai-aa-preparer
  base_pod "$p" preparer-builder | jq --arg i "$OUTILS_IMG" --rawfile s "$T/preparer.sh" --slurpfile e "$T/env-preparer.json" --arg c "$PVC" --argjson r "$DEFAUTS" '
    {runAsUser: 65532, runAsNonRoot: true, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}} as $sc
    | [{name: "ca-poc", mountPath: "/etc/ca-poc", readOnly: true}, {name: "tmp", mountPath: "/tmp"},
       {name: "sortie", mountPath: "/workspace/sortie"}, {name: "resultats", mountPath: "/resultats"}] as $vm
    | .spec += {securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "ca-poc", configMap: {name: "ca-poc"}}, {name: "tmp", emptyDir: {}}, {name: "sortie", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}],
      initContainers: [{name: "tirer", image: $i, command: ["/busybox/sh", "-c", $s], env: $e[0], securityContext: $sc, volumeMounts: $vm, resources: $r}],
      containers: [{name: "resultat", image: $i, securityContext: $sc, volumeMounts: $vm, resources: $r,
        command: ["/busybox/sh", "-c", "set -eu; echo \"résultat GO_ARCHIVE_ARTIFACT_INPUTS : $(cat /resultats/GO_ARCHIVE_ARTIFACT_INPUTS)\"; cd /workspace/sortie/go; for f in *; do echo \"go/$f : $(wc -c < \"$f\") octets, sha256 $(sha256sum \"$f\" | cut -c1-64)\"; done"]}]}' > "$T/pod-preparer.json"
}

json_construire() { # nom image fichier : forme du pod de construction ; sortie sur le PVC, sous-chemin image, comme la pipeline
  local p=$1
  base_pod "$p" construire-builder | jq --arg i "$2" --slurpfile e "$T/env-construire.json" --arg c "$PVC" --argjson l "$LIMITES" '
    {privileged: true, allowPrivilegeEscalation: true, runAsUser: 0, runAsNonRoot: false} as $sc
    | .spec += {runtimeClassName: "kata", securityContext: {seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "4Gi"}},
        {name: "pvc", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}],
      containers: [{name: "essai", image: $i, command: ["sleep", "3600"], env: $e[0], securityContext: $sc,
        resources: {requests: $l, limits: $l},
        volumeMounts: [{name: "w", mountPath: "/w"},
          {name: "pvc", mountPath: "/workspace/entrees", subPath: "miroir", readOnly: true},
          {name: "pvc", mountPath: "/workspace/go", subPath: "go", readOnly: true},
          {name: "pvc", mountPath: "/workspace/sortie", subPath: "image"}, {name: "resultats", mountPath: "/resultats"}]}]}' > "$3"
}

pod_prefetch() {
  local p=essai-aa-prefetch r
  json_prefetch
  kubectl create -f "$T/pod-prefetch.json" < /dev/null > /dev/null
  echo "## pod $p créé à $(date -u +%H:%M:%S) (image graine, runc, étiquette tekton.dev/task=prefetch-deb)"
  r=$(attendre_fin "$p" 450)
  [ "${r#délai}" = "$r" ] || echo "PVC : $(kubectl get pvc -n "$NS" "$PVC" -o jsonpath='{.status.phase}' < /dev/null)"
  echo "pod $p : $r à $(date -u +%H:%M:%S), sur $(kubectl get pod -n "$NS" "$p" -o jsonpath='{.spec.nodeName}, runtimeClassName « {.spec.runtimeClassName} »' < /dev/null)"
  journaux "$p" prefetch resultat | tee "$T/prefetch.log"
  attendu "V2 prefetch dans la graine : phase" "$r" Succeeded
  attendu "V2 paquets téléchargés" "$(sed -n 's/^ *miroir : \([0-9]*\) paquets,.*/\1/p' "$T/prefetch.log" | head -n 1)" 199
}

pod_preparer() {
  local p=essai-aa-preparer r
  json_preparer
  kubectl create -f "$T/pod-preparer.json" < /dev/null > /dev/null
  echo "## pod $p créé à $(date -u +%H:%M:%S) (image de la tâche, runc, étiquette tekton.dev/task=preparer-builder)"
  r=$(attendre_fin "$p" 450)
  echo "pod $p : $r à $(date -u +%H:%M:%S), sur $(kubectl get pod -n "$NS" "$p" -o jsonpath='{.spec.nodeName}' < /dev/null)"
  journaux "$p" tirer resultat | tee "$T/preparer.log"
  attendu "V3 preparer : phase" "$r" Succeeded
  attendu "V3 archive Go dans go/" "$(sed -n 's/^ *go\/go[0-9.]*\.linux-amd64\.tar\.gz : [0-9]* octets, sha256 \([0-9a-f]*\)$/\1/p' "$T/preparer.log")" "$(param construire go-sha256)"
}

pod_construire() { # nom image : script de construire-builder en entier ; manifeste dans $T/<nom>/manifeste (vide si arrêt) ;
  # journaux de /w, relevé des couches et dpkg/status rapatriés (sha256 contrôlé) et compte Loki lu avant le retrait
  local p=$1 x=$T/$1 rc=0 m f
  rm -rf "$x"; mkdir -p "$x"
  json_construire "$p" "$2" "$x/pod.json"
  kubectl create -f "$x/pod.json" < /dev/null > /dev/null
  echo "## pod $p créé à $(date -u +%H:%M:%S) (image ${2##*/}, Kata, étiquette tekton.dev/task=construire-builder)"
  kubectl wait -n "$NS" "pod/$p" --for=condition=Ready --timeout=900s < /dev/null > /dev/null \
    || { kubectl get pod -n "$NS" "$p" -o json < /dev/null | jq -r '.status | [.phase, (.containerStatuses[]?.state | keys[0]), (.containerStatuses[]?.state.waiting.reason // "")] | join(" ")' >&2; echo "KO   pod $p non prêt" >&2; exit 1; }
  echo "pod prêt à $(date -u +%H:%M:%S) sur $(kubectl get pod -n "$NS" "$p" -o jsonpath='{.spec.nodeName}, runtimeClassName {.spec.runtimeClassName}' < /dev/null)"
  kubectl exec -i -n "$NS" "$p" -- sh -c 'cat > /tmp/construire.sh' < "$T/construire.sh"
  attendu "$p : script copié (sha256)" "$(kubectl exec -n "$NS" "$p" -- sha256sum /tmp/construire.sh < /dev/null | cut -c1-64)" "$(sha "$T/construire.sh")"
  kubectl exec -i -n "$NS" "$p" -- sh -c 'cat > /tmp/v-releve.py' < "$h/v-releve.py"
  attendu "$p : v-releve.py copié (sha256)" "$(kubectl exec -n "$NS" "$p" -- sha256sum /tmp/v-releve.py < /dev/null | cut -c1-64)" "$(sha "$h/v-releve.py")"
  echo "### script de construire-builder dans le pod, de $(date -u +%H:%M:%S)"
  # sortie recopiée sur celle du conteneur (/proc/1/fd/1) pour entrer dans Loki ; code = celui du script, pas celui de tee
  timeout 1500 kubectl exec -n "$NS" "$p" -- bash -c 'bash /tmp/construire.sh 2>&1 | tee -a /proc/1/fd/1; exit ${PIPESTATUS[0]}' < /dev/null > "$x/construire.log" 2>&1 || rc=$?
  echo "à $(date -u +%H:%M:%S), code $rc"
  sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' "$x/construire.log" | sed 's/^/     /'
  m=$(kubectl exec -n "$NS" "$p" -- cat /resultats/DIGEST_CONSTRUIT < /dev/null 2> /dev/null | sed -n 's/^sha256:\([0-9a-f]\{64\}\)$/\1/p' || true)
  printf '%s' "$m" > "$x/manifeste"
  # journaux complets de /w (la tâche n'en affiche que des extraits), hors git
  echo "### rapatriés dans le cache de l'hôte (hors git)"
  for f in apt-amorce.log mm-racine.log mm-chroot.log; do rapatrier "$p" "/w/$f" "$x/$f"; done
  # relevé des membres des couches et dpkg/status, écrits dans le pod puis rapatriés (python3 de l'image ; l'amorce ne l'a
  # qu'après l'apt-get install)
  if kubectl exec -n "$NS" "$p" -- test -s /w/layout/index.json < /dev/null 2> /dev/null; then
    kubectl exec -n "$NS" "$p" -- sh -c 'python3 -I /tmp/v-releve.py --status /w/rel layout /w/layout > /w/rel-releve.tsv' < /dev/null 2> "$x/releve.err" || echo "W: relevé des couches en échec : $(head -c 300 "$x/releve.err")"
  else
    kubectl exec -n "$NS" "$p" -- sh -c 'python3 -I /tmp/v-releve.py --status /w/rel brut racine=/w/racine.tar intérieur=/w/chroot.tar intérieur=/w/cc/opt/sbuild/trixie-amd64.tar > /w/rel-releve.tsv' < /dev/null 2> "$x/releve.err" || echo "W: relevé brut en échec : $(head -c 300 "$x/releve.err")"
  fi
  rapatrier "$p" /w/rel-releve.tsv "$x/releve.tsv"
  rapatrier "$p" /w/rel/status-racine "$x/status-racine"
  rapatrier "$p" /w/rel/status-intérieur "$x/status-intérieur"
  echo "relevé de $p : $(grep -vc '^#' "$x/releve.tsv" 2> /dev/null || true) membres"
  printf '%s' "$(loki_pod "$p")" > "$x/loki"
  kubectl exec -n "$NS" "$p" -- rm -f /workspace/sortie/image.tar < /dev/null 2> /dev/null && echo "image.tar effacé du PVC (sous-chemin image)" || echo "W: image.tar non effacé"
  echo "lignes de $p dans Loki avant le retrait : $(cat "$x/loki")"
  kubectl delete pod -n "$NS" "$p" --wait=true --timeout=300s < /dev/null > /dev/null && echo "pod $p retiré à $(date -u +%H:%M:%S)"
}

lire_construire() { # nom : mesures V4 à V12 sur le journal, le relevé et dpkg/status
  local x=$T/$1 l=$T/$1/construire.log d c
  mesure "$1 V4 témoins réseau en échec (attendus)" "$(grep -c '^témoin .* : échec, code [0-9]* (attendu)$' "$l" || true)" 4
  mesure "$1 V4 miroir revérifié" "$(grep -o 'miroir revérifié : InRelease [0-9a-f]*, 2 index, [0-9]* paquets' "$l" | sed 's/InRelease [0-9a-f]*/InRelease (sha256 de la pipeline)/')" "miroir revérifié : InRelease (sha256 de la pipeline), 2 index, 199 paquets"
  mesure "$1 V4 archive Go revérifiée" "$(sed -n 's/^archive Go revérifiée : .*, sha256 \([0-9a-f]*\)$/\1/p' "$l")" "$(param construire go-sha256)"
  mesure "$1 V5 apt-get install hors ligne" "$(grep -o '[0-9]* upgraded, [0-9]* newly installed' "$l" | head -n 1)" "0 upgraded, 0 newly installed"
  mesure "$1 V6 lignes « gpg --version failed » (journal de la tâche et journaux de mmdebstrap)" "$(cat "$l" "$x"/mm-*.log 2> /dev/null | grep -c 'gpg --version failed' || true)" 0
  mesure "$1 V6 mmdebstrap racine et chroot : code 0" "$(grep -c '^mmdebstrap \(racine\|chroot\) : rc 0 ' "$l" || true)" 2
  mesure "$1 V7 couche racine" "$(sed -n 's/^mmdebstrap racine : rc 0 en [0-9]* s, \([0-9]*\) octets, sha256 \([0-9a-f]*\)$/\2 \1/p' "$l")" "$L1 $S1"
  mesure "$1 V8 chroot sans Go" "$(sed -n 's/^chroot sans Go amont : sha256 \([0-9a-f]*\),.*/\1/p' "$l")" "$SANS_GO"
  mesure "$1 V8 chroot avec Go" "$(sed -n 's/^chroot avec Go amont : sha256 \([0-9a-f]*\), \([0-9]*\) octets ;.*/\1 \2/p' "$l")" "$AVEC_GO"
  mesure "$1 V8 couche du chroot" "$(sed -n 's/^couche racine sha256:[0-9a-f]* ([0-9]* octets) ; couche du chroot sha256:\([0-9a-f]*\) (\([0-9]*\) octets).*/\1 \2/p' "$l")" "$L2 $S2"
  mesure "$1 V9 manifeste" "$(cat "$x/manifeste")" "$GR"
  # V10 : relevé des membres comparé à celui de la graine (lignes sans l'en-tête, triées), puis dpkg/status paquet par paquet
  d=$(diff <(grep -v '^#' "$T/releve-graine.tsv" | sort) <(grep -v '^#' "$x/releve.tsv" 2> /dev/null | sort) > "$x/releve.diff"; grep -c '^[<>]' "$x/releve.diff" || true)
  mesure "$1 V10 lignes du relevé différentes de la graine" "$d" 0
  if [ "$d" != 0 ]; then
    echo "     membres différents (nom seulement, 40 au plus ; détail dans le cache de l'hôte, hors git) :"
    grep '^[<>]' "$x/releve.diff" | awk -F'\t' '{print $1 "\t" $2 "\t" $3}' | sort -u -k2 | head -n 40 | sed 's/^/       /'
    echo "     par couche : $(grep '^[<>]' "$x/releve.diff" | cut -f1 | sed 's/^[<>] //' | sort | uniq -c | awk '{printf "%s %s ; ", $2, $1}')"
    [ "$(cat "$x/manifeste")" != "$GR" ] || echo "     LECTURE : manifeste égal et relevé différent : l'outil de relevé ou le transfert est en cause, pas l'image"
  fi
  for c in racine intérieur; do
    if [ -s "$x/status-$c" ]; then
      echo "     dpkg/status $c, graine puis $1 : $(python3 -I "$h/v-releve.py" status-diff "$T/graine/status-$c" "$x/status-$c" | head -n 1)"
      python3 -I "$h/v-releve.py" status-diff "$T/graine/status-$c" "$x/status-$c" | tail -n +2 | sed 's/^/     /'
    else
      echo "     dpkg/status $c : absent de $1"
    fi
  done
  c=$(cat "$x/loki")
  mesure "$1 V12 lignes dans Loki (au moins une)" "$([ "$c" != illisible ] && [ "$c" -gt 0 ] 2> /dev/null && echo "au moins une" || echo "$c")" "au moins une"
}

etape_banc() {
  local p v0=non e0 ev
  valeurs
  [ -s "$T/releve-graine.tsv" ] && [ -s "$T/graine/status-racine" ] && [ -s "$T/construire.sh" ] || { echo "KO   lancer d'abord prealables" >&2; exit 1; }
  rendre > "$T/rendre.log"   # rendu refait (même contrôle), pour que le banc joue les scripts du commit en cours
  echo "rendu refait : $(grep -c '^OK' "$T/rendre.log") contrôles OK"
  for p in $PODS; do ! pod_existe "$p" || { echo "KO   pod $p déjà présent : rien n'est créé" >&2; exit 1; }; done
  [ -z "$(kubectl get pvc -n "$NS" "$PVC" --ignore-not-found -o name < /dev/null)" ] || { echo "KO   PVC $PVC déjà présent : rien n'est créé" >&2; exit 1; }
  attendu "ressources par défaut de Tekton lues (limites cpu et mémoire)" "$(jq -r '[.limits.cpu, .limits.memory] | map(select(. != null)) | length' <<< "$DEFAUTS")" 2
  json_prefetch; json_preparer; mkdir -p "$T/formes"
  json_construire essai-aa-v "$GRAINE" "$T/formes/essai-aa-v.json"; json_construire essai-aa-v0 "$AMORCE" "$T/formes/essai-aa-v0.json"
  for f in "$T/pod-prefetch.json" "$T/pod-preparer.json" "$T/formes/essai-aa-v.json" "$T/formes/essai-aa-v0.json"; do
    kubectl create --dry-run=server -f "$f" < /dev/null > "$T/dry.out" 2>&1 \
      && echo "OK   admission (dry-run serveur) : $(jq -r .metadata.name "$f")" \
      || { echo "KO   admission refusée (dry-run serveur, rien n'est créé) : $(jq -r .metadata.name "$f") : $(head -c 400 "$T/dry.out")" >&2; exit 1; }
  done
  kubectl get taskruns,pipelineruns -n "$NS" -o name < /dev/null | sort > "$T/runs-avant.txt"
  trap retirer EXIT
  jq -n --arg n "$PVC" '{apiVersion: "v1", kind: "PersistentVolumeClaim", metadata: {name: $n, namespace: "builds", labels: {"essai": "auto-amorcage-v"}},
    spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "2Gi"}}}}' | kubectl create -f - > /dev/null
  echo "PVC $PVC créé à $(date -u +%H:%M:%S) (2Gi, classe par défaut)"
  pod_prefetch
  pod_preparer
  echo "PVC : $(kubectl get pvc -n "$NS" "$PVC" -o jsonpath='{.status.phase}, {.spec.storageClassName}, {.status.capacity.storage}' < /dev/null) ; pods prefetch et preparer gardés (terminés) jusqu'à la lecture de Loki"
  pod_construire essai-aa-v "$GRAINE"
  e0=$ECARTS
  lire_construire essai-aa-v
  ev=$((ECARTS - e0))
  # V0 (accord « V, V0 si écart ») : seulement si V ne donne pas le manifeste attendu ET que son script a passé la revérification
  # du miroir ; refusé après le 09/12/2026 (date UTC)
  if [ "$(cat "$T/essai-aa-v/manifeste")" = "$GR" ]; then
    echo "## V produit le manifeste attendu : V0 non joué"
  elif ! grep -q '^miroir revérifié : ' "$T/essai-aa-v/construire.log"; then
    echo "## V s'est arrêté avant la revérification du miroir : arrêt fermé, V0 non joué"
  elif [ "$(date -u +%Y%m%d)" -gt 20261209 ]; then
    echo "## date UTC après le 09/12/2026 : V0 interdit, non joué"
  else
    v0=oui
    echo "## V ne produit pas le manifeste attendu après la revérification du miroir : V0 joué"
    pod_construire essai-aa-v0 "$AMORCE"
    lire_construire essai-aa-v0
  fi
  echo "## Loki par Grafana (comptes de lignes sur une heure, sélecteur espace=\"builds\" et nom du pod), pods prefetch et preparer encore présents"
  for p in essai-aa-prefetch essai-aa-preparer; do
    mesure "V12 lignes de $p dans Loki (au moins une)" "$(n=$(loki_pod "$p"); [ "$n" != illisible ] && [ "$n" -gt 0 ] 2> /dev/null && echo "au moins une" || echo "$n")" "au moins une"
  done
  kubectl get taskruns,pipelineruns -n "$NS" -o name < /dev/null | sort > "$T/runs-apres.txt"
  echo "TaskRuns et PipelineRuns apparus pendant le banc : $(comm -13 "$T/runs-avant.txt" "$T/runs-apres.txt" | paste -sd' ' | sed 's/^$/aucun/')"
  mesure "V13 TaskRuns et PipelineRuns du banc (nom essai-aa)" "$(comm -13 "$T/runs-avant.txt" "$T/runs-apres.txt" | grep -c 'essai-aa' || true)" 0
  echo "écarts : $ECARTS (mesures de V : $ev ; V0 joué : $v0)"
  [ "$ECARTS" = 0 ]
}

e=${1:-}
case $e in
  prealables|banc)
    j=$h/v-banc-$e.log
    [ ! -e "$j" ] || { echo "journal de premier passage présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
    { echo "# v-banc.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"
      "etape_$e"
      echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"; } 2>&1 | sed "s#$HOME#~#g" | tee "$j"
    exit "${PIPESTATUS[0]}" ;;
  banc-reprises)
    # banc, puis au plus N reprises (accord du propriétaire), seulement si le passage s'est arrêté AVANT le démarrage du script
    # de construction de essai-aa-v, sur un refus d'admission ou un pod non prêt ; jamais après un résultat de V. Chaque reprise
    # rejoue le prefetch. Le journal de chaque passage arrêté est renommé en -passageK.log (K libre suivant).
    n=${2:-}; case $n in [0-2]) ;; *) echo "usage : $0 banc-reprises 0|1|2" >&2; exit 2 ;; esac
    j=$h/v-banc-banc.log
    for ((i = 0; i <= n; i++)); do
      rc=0; bash "$0" banc || rc=$?
      [ $rc != 0 ] || exit 0
      [ -e "$j" ] || exit "$rc"
      if grep -q '^### script de construire-builder dans le pod' "$j" \
         || grep -q "KO   admission refusée (dry-run" "$j" \
         || ! grep -qE "denied the request|KO   pod essai-aa-[a-z0-9]* non prêt" "$j"; then
        echo "arrêt sans reprise : code $rc (script de construction démarré, ou arrêt d'une autre nature)"; exit "$rc"
      fi
      k=2; while [ -e "$h/v-banc-banc-passage$k.log" ]; do k=$((k + 1)); done
      mv "$j" "$h/v-banc-banc-passage$k.log"
      [ $i -lt "$n" ] && echo "reprise $((i + 1)) sur $n après un arrêt avant la construction (journal v-banc-banc-passage$k.log)" \
        || { echo "reprises épuisées (journal v-banc-banc-passage$k.log)"; exit "$rc"; }
    done ;;
  *) echo "usage : $0 prealables|banc|banc-reprises N" >&2; exit 2 ;;
esac
