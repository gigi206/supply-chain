#!/usr/bin/env bash
# Chantier d'auto-amorçage, C2 : tâches prefetch-deb et construire-builder rendues avec la graine pour image (prédictions :
# c2-predictions.md, commitées avant ce script ; accord de l'envoi 1 « Lancer les pods (Reco.) », 2026-12-05T22:50:31Z).
#   sec   hôte seul : valeurs lues dans les fichiers ; rendu = fichier signé actuel dont seul .spec.steps[0].image change
#         (annotation de signature retirée) ; C2-1 à C2-6 ; témoin dans un Zot jetable (127.0.0.1:5078, processus local,
#         effacé) : les fichiers signés actuels redonnent les bundles de la liste revue ; pods rendus sans les créer
#   pods  cluster, ACCORD NOMMÉ (ACCORD='<réponse>') : rendu refait (sans le Zot jetable), dry-run serveur des deux pods, puis
#         essai-aa-c2-prefetch (runc) et essai-aa-c2-construire (Kata) l'un après l'autre, commande courte ; imageID, raisons
#         des Events (jamais le MESSAGE), audit de Zot dans Loki (Grafana, compte auditeur) avant et après ; pods retirés à la
#         fin, même en cas d'échec. Rien n'est signé ni écrit dans Zot.
#   repetition  hôte seul, sans la clé : chemin de signer joué sur la paire actuelle (vérification, comparaisons, copie altérée,
#         Zot jetable)
#   signer  hôte, ACCORD NOMMÉ : rendu égal au rendu essayé par les pods (sha256 du journal), deux signatures par la clé des
#         tâches (jamais refaites : reprise du cache), contrôles C2-14 à C2-18, digests prédits dans le Zot jetable, fichiers
#         écrits sous taches/ ; à commiter avant bundles
#   bundles vrai Zot, ACCORD NOMMÉ : fichiers signés et journal de signer suivis par git et égaux à HEAD, digest prédit relu et
#         recalculé, étiquette 16 absente ou déjà sur le digest prédit, quatre poussées par poc-ecriture, relectures anonymes,
#         catalogue, audit dans Loki et disque par Grafana ; aucun appel au cluster, aucun ssh
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/auto-amorcage/c2-taches.sh <étape>
#   (journal : c2-taches-<étape>.log ; refuse de tourner si le journal existe : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61)
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, O, S, P, KUBECONFIG, listee
B=$repo/poc/bricks
T=$HOME/.cache/supply-chain-poc/16/c2
GRAINE_DIR=$O/telechargements/oci/graines/builds/builders/sbuild-debian13
DEPOT_GRAINE=plateforme/graines/sbuild-debian13
RB=$B/07d-deb-go126/rejeu-bloc.sh
C1_LOG=$h/c1-graine.log
PUB=$P/taches.pub
CA=$P/ca-poc.crt
GRAF=https://192.168.161.13:3001
NS=builds
ZJ=127.0.0.1:5078
TACHES="prefetch-deb construire-builder"
declare -A SRC=([prefetch-deb]=06-deb-sbuild/builder/prefetch-deb.signee.yaml [construire-builder]=07d-deb-go126/builder/construire-builder.signee.yaml)
declare -A POD=([prefetch-deb]=essai-aa-c2-prefetch [construire-builder]=essai-aa-c2-construire)
declare -A OUTILS=([prefetch-deb]="/usr/lib/apt/apt-helper sha256sum" [construire-builder]="mmdebstrap tar")
declare -A UID_ATTENDU=([prefetch-deb]=65532 [construire-builder]=0)
declare -A RUNTIME=([prefetch-deb]="" [construire-builder]=kata)
# ressources par défaut de Tekton (08c/politiques/tekton-defauts.yaml, comme V) ; Kata : limites du pod de construction de V
DEFAUTS=$(yq -o=json '.default' "$B/08c-durcissement/politiques/tekton-defauts.yaml")
LIMITES='{"cpu": "2", "memory": "6Gi"}'
ECARTS=0
mkdir -p "$T"

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
kc() { env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl "$@" < /dev/null; }
verifie() { tkn task verify "$1" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo "refusée ($(grep -m1 '^Error' "$T/verif.out" | cut -c1-120))"; }
# comparaison sémantique de builder-go.sh (07d) : JSON trié, annotation de signature exceptée, clés resources valant {} retirées
norme() { yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end
  | walk(if type == "object" and has("resources") and .resources == {} then del(.resources) else . end)'; }
chemins_differents() { # a b : chemins (scalaires) dont la valeur diffère, ou présents d'un seul côté, joints par « . »
  comm -3 <(norme "$1" | jq -c 'paths(scalars) as $p | [$p, getpath($p)]' | sort) <(norme "$2" | jq -c 'paths(scalars) as $p | [$p, getpath($p)]' | sort) \
    | sed 's/^\t//' | jq -r '.[0] | map(tostring) | join(".")' | sort -u | paste -sd' '
}
structure() { norme "$1" | jq -c '[paths] | map(map(tostring) | join(".")) | sort' | sha256sum | cut -c1-16; }

valeurs() { # valeurs lues dans les fichiers, jamais recopiées
  local t l
  echo "## valeurs lues dans les fichiers"
  echo "  $(yq --version) ; $(tkn version | head -1) ; crane $(crane version)"
  l=$(jq -r '.manifests[] | .annotations["org.opencontainers.image.ref.name"] // "" | select(endswith(".att"))' "$GRAINE_DIR/index.json")
  attendu "disposition de G1 : une étiquette .att" "$(grep -c . <<< "$l")" 1
  GD="sha256:$(sed -E 's/^sha256-([0-9a-f]{64})\.att$/\1/' <<< "$l")"
  attendu "disposition de G1 : manifeste de la graine présent dans l'index" "$(jq -r --arg d "$GD" '[.manifests[] | select(.digest == $d)] | length' "$GRAINE_DIR/index.json")" 1
  attendu "disposition de G1 : blob du manifeste conforme" "sha256:$(sha "$GRAINE_DIR/blobs/sha256/${GD#sha256:}")" "$GD"
  GRAINE=$REG/$DEPOT_GRAINE@$GD
  echo "  graine : $GRAINE"
  for t in $TACHES; do
    l=$(grep -o "${SRC[$t]}|tekton/tasks/$t|[0-9a-f]\{64\}|sha256:[0-9a-f]\{64\}" "$RB")
    attendu "$t : une ligne dans les tables F_* du rejeu" "$(grep -c . <<< "$l")" 1
    IFS='|' read -r _ _ SHA_SRC[$t] BUNDLE[$t] <<< "$l"
    echo "  $t : source ${SRC[$t]}, sha256 ${SHA_SRC[$t]:0:12}…, bundle ${BUNDLE[$t]:7:12}…"
    if listee "$REG/tekton/tasks/$t@${BUNDLE[$t]}"; then echo "OK   $t : bundle actuel dans la liste revue (taches.yml)"; else echo "KO   $t : bundle actuel absent de la liste revue" >&2; exit 1; fi
  done
}
declare -A SHA_SRC BUNDLE

rendre() { # C2-1 à C2-4 : rendus dans $T/<tâche>.yaml
  local t s r
  for t in $TACHES; do
    s=$B/${SRC[$t]}; r=$T/$t.yaml
    echo "## $t"
    attendu "C2-1 sha256 de la source (tables F_*)" "$(sha "$s")" "${SHA_SRC[$t]}"
    attendu "C2-1 signature actuelle vérifiée par la clé publique" "$(verifie "$s")" acceptée
    GRAINE=$GRAINE yq '.spec.steps[0].image = strenv(GRAINE) | del(.metadata.annotations."tekton.dev/signature") | del(.metadata.annotations | select(length == 0))' "$s" > "$r"
    attendu "rendu : annotations restantes" "$(yq '.metadata.annotations // {} | length' "$r")" 0
    attendu "C2-2 chemins qui diffèrent entre source et rendu" "$(chemins_differents "$s" "$r")" "spec.steps.0.image"
    attendu "C2-2 structure (ensemble des chemins, sha256 de la liste triée) égale" "$(structure "$r")" "$(structure "$s")"
    echo "     $(norme "$s" | jq '[paths] | length') chemins de chaque côté"
    attendu "C2-3 nombre d'étapes (source, rendu)" "$(yq '.spec.steps | length' "$s") $(yq '.spec.steps | length' "$r")" "1 1"
    attendu "C2-3 script égal au bit près" "$(cmp -s <(yq '.spec.steps[0].script' "$s") <(yq '.spec.steps[0].script' "$r") && echo égal || echo différent)" égal
    attendu "C2-4 occurrences de 7378260c dans le rendu" "$(grep -c 7378260c "$r" || true)" 0
    attendu "C2-4 occurrences de la référence de la graine" "$(grep -cF "$GRAINE" "$r")" 1
    attendu "image de l'étape lue par yq" "$(yq '.spec.steps[0].image' "$r")" "$GRAINE"
    echo "rendu $t : $(wc -l < "$r") lignes, sha256 $(sha "$r")"
  done
}

ZJPID=""
zj_temoin() { # C2-5 : Zot jetable local, fichiers signés actuels poussés, digests comparés aux bundles de la liste revue
  local t d
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/c2/zot -delete
  ! curl -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  trap 'kill $ZJPID 2> /dev/null || true' EXIT
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ, décalage de l'époque 0 : $(date -d @0 +%:z))"
  for t in $TACHES; do
    DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/tekton/tasks/$t:temoin" -f "$B/${SRC[$t]}" > "$T/tkn.out" 2>&1 || cat "$T/tkn.out"
    d=$(DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/tekton/tasks/$t:temoin")
    attendu "C2-5 $t : bundle du fichier signé actuel (liste revue)" "$d" "${BUNDLE[$t]}"
  done
  kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true
  find ~/.cache/supply-chain-poc/16/c2/zot -delete
  echo "Zot jetable arrêté et effacé"
}

pod_json() { # tâche : forme du pod d'essai court dans $T/pod-<tâche>.json (C2-6)
  local t=$1 c
  c='set -eu; echo "id -u : $(id -u)"; for o in '"${OUTILS[$t]}"'; do p=$(command -v "$o" 2> /dev/null || true); if [ -n "$p" ] && [ -x "$p" ]; then echo "outil $o : présent ($p)"; else echo "outil $o : absent"; fi; done'
  jq -n --arg n "${POD[$t]}" --arg t "$t" --arg i "$(yq '.spec.steps[0].image' "$T/$t.yaml")" --arg c "$c" --argjson r "$DEFAUTS" --argjson l "$LIMITES" '
    {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": $t, "essai": "auto-amorcage-c2"}},
     spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
       tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}]}}
    | if $t == "prefetch-deb" then
        .spec += {securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
          containers: [{name: "essai", image: $i, command: ["/bin/sh", "-c", $c], resources: $r,
            securityContext: {runAsUser: 65532, runAsGroup: 65532, runAsNonRoot: true, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}}}]}
      else
        .spec += {runtimeClassName: "kata", securityContext: {seccompProfile: {type: "RuntimeDefault"}},
          containers: [{name: "essai", image: $i, command: ["/bin/sh", "-c", $c], resources: {requests: $l, limits: $l},
            securityContext: {privileged: true, allowPrivilegeEscalation: true, runAsUser: 0, runAsNonRoot: false}}]}
      end' > "$T/pod-$t.json"
  attendu "C2-6 $t : pod rendu (conteneurs, initContainers, volumes, image)" \
    "$(jq -r '[(.spec.containers | length), (.spec.initContainers // [] | length), (.spec.volumes // [] | length), .spec.containers[0].image] | map(tostring) | join(" ")' "$T/pod-$t.json")" "1 0 0 $GRAINE"
}

etape_sec() {
  local t
  valeurs; rendre; zj_temoin
  for t in $TACHES; do pod_json "$t"; done
  echo "sec : conforme ; aucun pod, aucune requête vers Zot ou le cluster"
}

# --- pods (accord de l'envoi 1) ---
loki_compte() { # expression LogQL de compte : nombre (0 si aucune série), « illisible » sinon
  local c
  jq -nc --arg e "$1" --arg t "$(date -u +%s)000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: "loki"}, expr: $e, instant: true, range: false, queryType: "instant", maxLines: 1}]}' > "$T/q.json"
  c=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true)
  [ "$c" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}
audit_graine() { # lignes d'audit qui citent le dépôt de la graine, sur une fenêtre fixe : de 5 min avant C1 à maintenant
  local n=$(( $(date -u +%s) - DEBUT_FENETRE ))
  loki_compte "sum(count_over_time({noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$DEPOT_GRAINE\" [${n}s]))"
}
pod_existe() { [ -n "$(kc get pod -n "$NS" "$1" --ignore-not-found -o name)" ]; }
retirer() { # pods de C2 ; appelé à la sortie, même en cas d'échec
  local t
  for t in $TACHES; do kc delete pod -n "$NS" "${POD[$t]}" --ignore-not-found --wait=true --timeout=300s > /dev/null 2>&1 || echo "W: retrait du pod ${POD[$t]} non confirmé"; done
  echo "retrait à $(date -u +%H:%M:%S) : pods de C2 restants : $(for t in $TACHES; do pod_existe "${POD[$t]}" && printf '%s ' "${POD[$t]}"; done; true)"
}
attendre_fin() { # pod délai(×2 s) : phase finale (Succeeded ou Failed), « délai » sinon
  local r=""
  for _ in $(seq "$2"); do
    r=$(kc get pod -n "$NS" "$1" -o jsonpath='{.status.phase}')
    case $r in Succeeded|Failed) echo "$r"; return ;; esac
    sleep 2
  done
  echo "délai ($r)"
}
raisons() { # pod uid : « Pulling=N Pulled=N|raisons dans l'ordre » (jamais le MESSAGE, rien sur le disque) ; « illisible » sinon
  kc get events -n "$NS" --field-selector "involvedObject.kind=Pod,involvedObject.name=$1,involvedObject.uid=$2" -o json \
    | jq -r '[.items | sort_by(.firstTimestamp // .eventTime) | .[].reason] as $r
      | "Pulling=\([$r[] | select(. == "Pulling")] | length) Pulled=\([$r[] | select(. == "Pulled")] | length)|\($r | join(" "))"' \
    || echo "illisible|illisible"
}

etape_pods() {
  local t p ph x av ap r
  : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"
  echo "accord du propriétaire, recopié : « $ACCORD »"
  valeurs; rendre
  for t in $TACHES; do pod_json "$t"; done
  for t in $TACHES; do ! pod_existe "${POD[$t]}" || { echo "KO   pod ${POD[$t]} déjà présent : rien n'est créé" >&2; exit 1; }; done
  x=$(sed -n '1s/^# c1-graine.sh copie, \([0-9]\{4\}-[0-9-]*T[0-9:]*Z\),.*/\1/p' "$C1_LOG")
  [ -n "$x" ] || { echo "KO   heure du passage de C1 illisible dans ${C1_LOG##*/}" >&2; exit 1; }
  DEBUT_FENETRE=$(( $(date -u -d "$x" +%s) - 300 ))
  echo "fenêtre de l'audit : depuis $(date -u -d @"$DEBUT_FENETRE" +%FT%TZ) (5 min avant le passage de C1)"
  av=$(audit_graine); echo "C2-12 lignes d'audit qui citent $DEPOT_GRAINE, avant : $av"
  [ "$av" != illisible ] && [ "$av" -gt 0 ] 2> /dev/null || { echo "KO   compte d'audit avant les pods : $av (la fenêtre contient les écritures de C1 : 0 ou illisible arrête)" >&2; exit 1; }
  echo "     lecture : compte consigné après C1 : $(sed -n 's/.*puis \([0-9]*\) lignes d.audit de Zot qui citent .*/\1/p' "$h/c1-predictions.md" | head -n 1) (c1-predictions.md)"
  echo "## C2-7 : dry-run serveur"
  for t in $TACHES; do
    attendu "C2-7 ${POD[$t]} admis (dry-run serveur)" "$(kc create --dry-run=server -f "$T/pod-$t.json" -o name 2>&1 | head -n 3 | paste -sd' ')" "pod/${POD[$t]}"
  done
  trap retirer EXIT
  for t in $TACHES; do
    p=${POD[$t]}
    echo "## $p ($t)"
    kc create -f "$T/pod-$t.json" > /dev/null
    echo "pod $p créé à $(date -u +%H:%M:%S)"
    ph=$(attendre_fin "$p" 300)
    echo "pod $p : $ph à $(date -u +%H:%M:%S)"
    kc get pod -n "$NS" "$p" -o json > "$T/pod-$t.etat.json"
    { kc logs -n "$NS" "$p" -c essai 2>&1 || true; } | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' > "$T/$t.log"
    sed 's/^/     /' "$T/$t.log"
    x=$([ "$t" = prefetch-deb ] && echo C2-8 || echo C2-9)
    mesure "$x phase" "$ph" Succeeded
    mesure "$x code de sortie" "$(jq -r '.status.containerStatuses[0].state.terminated.exitCode // "-"' "$T/pod-$t.etat.json")" 0
    mesure "$x id -u" "$(sed -n 's/^id -u : //p' "$T/$t.log")" "${UID_ATTENDU[$t]}"
    mesure "$x outils présents (sur ${OUTILS[$t]})" "$(grep -c ' : présent ' "$T/$t.log" || true) $(grep -c ' : absent$' "$T/$t.log" || true)" "$(wc -w <<< "${OUTILS[$t]}") 0"
    mesure "$x nœud" "$(jq -r '.spec.nodeName' "$T/pod-$t.etat.json")" sc-build
    mesure "$x runtimeClassName" "$(jq -r '.spec.runtimeClassName // ""' "$T/pod-$t.etat.json")" "${RUNTIME[$t]}"
    echo "image du conteneur : $(jq -r '.status.containerStatuses[0].image' "$T/pod-$t.etat.json") ; imageID : $(jq -r '.status.containerStatuses[0].imageID' "$T/pod-$t.etat.json")"
    mesure "C2-10 $p : digest de l'imageID" "$(jq -r '.status.containerStatuses[0].imageID' "$T/pod-$t.etat.json" | sed 's/.*@//')" "$GD"
    r=$(raisons "$p" "$(jq -r '.metadata.uid' "$T/pod-$t.etat.json")"); echo "raisons des Events de $p : ${r#*|}"
    mesure "C2-11 $p : raisons de tirage" "${r%%|*}" "$([ "$t" = prefetch-deb ] && echo 'Pulling=1 Pulled=1' || echo 'Pulling=0 Pulled=1')"
    kc delete pod -n "$NS" "$p" --wait=true --timeout=300s > /dev/null
    echo "pod $p retiré à $(date -u +%H:%M:%S)"
  done
  echo "## C2-12 : audit de Zot après les pods (attente de 90 s)"
  sleep 90
  ap=$(audit_graine); echo "C2-12 lignes d'audit qui citent $DEPOT_GRAINE, après : $ap"
  mesure "C2-12 compte d'audit inchangé (avant, après)" "$av $ap" "$av $av"
  echo "## C2-13 : retrait"
  retirer; trap - EXIT
  mesure "C2-13 pods de C2 restants" "$(for t in $TACHES; do pod_existe "${POD[$t]}" && echo x; done | grep -c x || true)" 0
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

# --- envoi 2 : repetition (rodage sans la clé), signer, bundles (accord « Signer et pousser (Reco.) », 2026-12-05T23:04:18Z) ---
CLE=$S/taches.key   # jamais lue ni affichée par la session : passée à tkn
SIGNEES=$h/taches
J_PODS=$h/c2-taches-pods.log
J_SIGNER=$h/c2-taches-signer.log
ETIQ=16
nettoyer() { # Zot jetable arrêté et effacé, authentification effacée ; appelé à la sortie, même en échec
  [ -z "$ZJPID" ] || { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; }
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/c2/zot -delete
  [ ! -e "$T/auth" ] || find ~/.cache/supply-chain-poc/16/c2/auth -mindepth 1 -delete
}
zj_ouvrir() { # Zot jetable local (127.0.0.1:5078), fermé par nettoyer
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/c2/zot -delete
  ! curl -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ, décalage de l'époque 0 : $(date -d @0 +%:z))"
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/c2/zot -delete; echo "Zot jetable arrêté et effacé"; }
zj_digest() { # fichier dépôt étiquette : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:$3" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2:$3 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:$3"
}
zj_temoin2() { local t; for t in $TACHES; do attendu "C2-5 (rejoué) $t : bundle du fichier signé actuel" "$(zj_digest "$B/${SRC[$t]}" "tekton/tasks/$t" temoin)" "${BUNDLE[$t]}"; done; }
alterer() { sed '0,/set -eu/s//set -e/' "$1" > "$2"; }
controles() { # libellé fichier-signé rendu-attendu source : C2-15 et C2-16
  attendu "C2-15 $1 : signature vérifiée par la clé publique" "$(verifie "$2")" acceptée
  alterer "$2" "$T/alteree.yaml"
  attendu "C2-15 $1 : la copie altérée diffère" "$(cmp -s "$2" "$T/alteree.yaml" && echo non || echo oui)" oui
  attendu "C2-15 $1 : copie altérée (set -eu → set -e)" "$(verifie "$T/alteree.yaml" | sed 's/ .*//')" refusée
  attendu "C2-16 $1 : contenu signé = rendu (chemins qui diffèrent)" "$(chemins_differents "$2" "$3")" ""
  attendu "C2-16 $1 : contenu signé = rendu (JSON normalisé entier, objets vides compris)" "$(cmp -s <(norme "$2") <(norme "$3") && echo égal || echo différent)" égal
  attendu "C2-16 $1 : structure du signé = structure du rendu" "$(structure "$2")" "$(structure "$3")"
  attendu "C2-16 $1 : contenu signé et source (chemins qui diffèrent)" "$(chemins_differents "$2" "$4")" "$([ "$2" = "$4" ] && echo "" || echo spec.steps.0.image)"
}
sha_pods() { sed -n "s/^rendu $1 : [0-9]* lignes, sha256 \([0-9a-f]\{64\}\)\$/\1/p" "$J_PODS"; }
suivi_git() { # fichier : « suivi et égal à HEAD » ou la raison
  git -C "$repo" ls-files --error-unmatch "$1" > /dev/null 2>&1 || { echo "non suivi"; return; }
  git -C "$repo" diff --quiet HEAD -- "$1" && echo "suivi et égal à HEAD" || echo "différent de HEAD"
}

etape_repetition() { # hôte seul, sans la clé privée : chemin de signer joué sur la paire actuelle
  local t s
  valeurs; rendre
  trap nettoyer EXIT
  for t in $TACHES; do
    s=$B/${SRC[$t]}
    yq 'del(.metadata.annotations."tekton.dev/signature") | del(.metadata.annotations | select(length == 0))' "$s" > "$T/$t-actuel.yaml"
    attendu "C2-27 (rodage) $t : sha256 du rendu = journal des pods" "$(sha "$T/$t.yaml")" "$(sha_pods "$t")"
    controles "$t (paire actuelle)" "$s" "$T/$t-actuel.yaml" "$s"
  done
  zj_ouvrir; zj_temoin2
  for t in $TACHES; do
    attendu "C2-17 (rodage) $t : deux poussées, même digest" "$(zj_digest "$B/${SRC[$t]}" "tekton/tasks/$t" a) $(zj_digest "$B/${SRC[$t]}" "tekton/tasks/$t" b)" "${BUNDLE[$t]} ${BUNDLE[$t]}"
  done
  zj_fermer
  echo "repetition : conforme ; aucune signature, aucune requête vers Zot ou le cluster"
}

etape_signer() {
  local t s d a b
  : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"
  echo "accord du propriétaire, recopié : « $ACCORD »"
  test -s "$CLE" || { echo "KO   clé des tâches absente" >&2; exit 1; }
  for t in $TACHES; do [ ! -e "$SIGNEES/$t.signee.yaml" ] || { echo "KO   déjà écrit (jamais refait) : taches/$t.signee.yaml" >&2; exit 1; }; done
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  valeurs; rendre
  trap nettoyer EXIT
  for t in $TACHES; do
    attendu "C2-27 $t : sha256 du rendu = rendu essayé par les pods" "$(sha "$T/$t.yaml")" "$(sha_pods "$t")"
    s=$T/$t-signee.yaml
    if [ -s "$s" ]; then
      echo "C2-14 $t : signature REPRISE (non refaite) du $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
    else
      timeout 120 tkn task sign "$T/$t.yaml" -K "$CLE" -f "$s" < /dev/null > "$T/sign.out" 2>&1 || { sed 's/^/  /' "$T/sign.out" >&2; echo "KO   tkn task sign $t" >&2; exit 1; }
      echo "C2-14 $t : signée à $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
    fi
    controles "$t" "$s" "$T/$t.yaml" "$B/${SRC[$t]}"
  done
  zj_ouvrir; zj_temoin2
  for t in $TACHES; do
    a=$(zj_digest "$T/$t-signee.yaml" "tekton/tasks/$t" a); b=$(zj_digest "$T/$t-signee.yaml" "tekton/tasks/$t" b)
    attendu "C2-17 $t : deux poussées dans le Zot jetable, même digest" "$b" "${a:-vide}"
    echo "BUNDLE PRÉDIT $t : $REG/tekton/tasks/$t@$a"
  done
  zj_fermer
  mkdir -p "$SIGNEES"
  for t in $TACHES; do
    cp "$T/$t-signee.yaml" "$SIGNEES/$t.signee.yaml"
    attendu "C2-18 $t : fichier signé écrit sous taches/" "$(cmp -s "$T/$t-signee.yaml" "$SIGNEES/$t.signee.yaml" && echo oui)" oui
    echo "taches/$t.signee.yaml : sha256 $(sha "$SIGNEES/$t.signee.yaml")"
  done
}

present() { # dépôt:étiquette ou dépôt@digest : digest si présent (anonyme), « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls
  local d
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if d=$(DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA crane digest "$REG_HOTE/$1" < /dev/null 2> "$T/crane.err"); then echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo absent
  else echo "KO   $1 : lecture NON CONCLUANTE, $(grep -v 'falling back on GET' "$T/crane.err" | head -c 160 | tr '\n' ' ')" >&2; exit 1; fi
}
catalogue() { # dépôts triés, lecture anonyme ; arrêt si illisible
  curl -sS --noproxy '*' --cacert "$CA" --max-time 30 "https://$REG_HOTE/v2/_catalog?n=10000" > "$T/catalogue.json" 2> /dev/null || { echo "KO   catalogue illisible" >&2; exit 1; }
  jq -r '.repositories[]' "$T/catalogue.json" | sort
}
graf_prom() { # expression PromQL : réponse dans $T/r.json, code HTTP en sortie (compte auditeur)
  jq -nc --arg e "$1" --arg t "$(date -u +%s)000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: "prometheus"}, expr: $e, instant: true, range: false, queryType: "instant"}]}' > "$T/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true
}
disque() { # « point=valeur » par système de fichiers de sc-stockage (forme de c1-graine.sh)
  local c; c=$(graf_prom 'disque_utilise_ratio')
  [ "$c" = 200 ] || { echo "illisible"; return; }
  jq -r '[.results.A.frames[]? | select((.data.values | length) > 1) | "\(.schema.fields[1].labels.point)=\(.data.values[1][0])"] | if length == 0 then "aucune" else join(" ") end' "$T/r.json"
}
audit_depots() { # lignes d'audit qui citent les deux dépôts de tâches, de DEBUT_FENETRE à maintenant
  local n=$(( $(date -u +%s) - DEBUT_FENETRE ))
  loki_compte "sum(count_over_time({noeud=\"sc-stockage\", source=\"audit-zot\"} |~ \"tekton/tasks/(prefetch-deb|construire-builder)\" [${n}s]))"
}

etape_bundles() {
  local t d1 d2 p av ap dav dap ca n
  : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"
  echo "accord du propriétaire, recopié : « $ACCORD »"
  valeurs; rendre
  trap nettoyer EXIT
  attendu "C2-26 journal de signer" "$(suivi_git "$J_SIGNER")" "suivi et égal à HEAD"
  for t in $TACHES; do
    p=$SIGNEES/$t.signee.yaml
    attendu "C2-26 $t : fichier signé" "$(suivi_git "$p")" "suivi et égal à HEAD"
    attendu "C2-27 $t : sha256 du rendu = rendu essayé par les pods" "$(sha "$T/$t.yaml")" "$(sha_pods "$t")"
    controles "$t" "$p" "$T/$t.yaml" "$B/${SRC[$t]}"
    PREDIT[$t]=$(sed -n "s#^BUNDLE PRÉDIT $t : .*@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_SIGNER")
    attendu "C2-28 $t : digest prédit lu dans le journal de signer" "$(grep -c . <<< "${PREDIT[$t]}")" 1
  done
  zj_ouvrir; zj_temoin2
  for t in $TACHES; do attendu "C2-28 $t : digest recalculé dans le Zot jetable = digest prédit" "$(zj_digest "$SIGNEES/$t.signee.yaml" "tekton/tasks/$t" c)" "${PREDIT[$t]}"; done
  zj_fermer
  echo "## avant les poussées (lectures anonymes de Zot, Grafana)"
  for t in $TACHES; do
    d1=$(present "tekton/tasks/$t:$ETIQ")
    [ "$d1" = absent ] || [ "$d1" = "${PREDIT[$t]}" ] || { echo "KO   tekton/tasks/$t:$ETIQ déjà sur $d1 (attendu : absent ou ${PREDIT[$t]}) ; jamais déplacé" >&2; exit 1; }
    echo "C2-19 tekton/tasks/$t:$ETIQ avant : $d1"
    attendu "C2-21 (avant) tekton/tasks/$t:07d" "$(present "tekton/tasks/$t:07d")" "${BUNDLE[$t]}"
  done
  catalogue > "$T/catalogue-avant"; n=$(grep -c . "$T/catalogue-avant" || true); echo "dépôts au catalogue : $n"
  [ "$n" -gt 0 ] 2> /dev/null || { echo "KO   catalogue vide avant les poussées" >&2; exit 1; }
  DEBUT_FENETRE=$(( $(date -u +%s) - 600 ))
  av=$(audit_depots); echo "C2-23 lignes d'audit qui citent les deux dépôts, avant : $av"
  [ "$av" != illisible ] || { echo "KO   Loki illisible avant les poussées" >&2; exit 1; }
  dav=$(disque); echo "C2-24 disque avant : $dav"
  case $dav in illisible|aucune) echo "KO   disque illisible avant les poussées" >&2; exit 1 ;; esac
  echo "## poussées par poc-ecriture (TZ=$TZ)"
  (umask 077 && mkdir -p "$T/auth/docker")
  auth_zot "$T/auth/docker/config.json"
  for t in $TACHES; do
    d1=$(bundle "$SIGNEES/$t.signee.yaml" "tekton/tasks/$t" "$ETIQ")
    attendu "C2-20 $t : première poussée, digest égal au digest prédit (arrêt fermé sinon)" "$d1" "${PREDIT[$t]}"
    d2=$(bundle "$SIGNEES/$t.signee.yaml" "tekton/tasks/$t" "$ETIQ")
    mesure "C2-20 $t : seconde poussée, même digest" "$d2" "$d1"
    echo "BUNDLE POUSSÉ $t : $REG/tekton/tasks/$t@$d1"
  done
  find ~/.cache/supply-chain-poc/16/c2/auth -mindepth 1 -delete
  attendu "authentification effacée" "$(find "$T/auth" -mindepth 1 | grep -c . || true)" 0
  echo "## après"
  for t in $TACHES; do
    mesure "C2-21 tekton/tasks/$t:$ETIQ (anonyme)" "$(present "tekton/tasks/$t:$ETIQ")" "${PREDIT[$t]}"
    mesure "C2-21 tekton/tasks/$t:07d inchangée" "$(present "tekton/tasks/$t:07d")" "${BUNDLE[$t]}"
    mesure "C2-21 tekton/tasks/$t@${BUNDLE[$t]:7:12}… servi" "$(present "tekton/tasks/$t@${BUNDLE[$t]}")" "${BUNDLE[$t]}"
  done
  catalogue > "$T/catalogue-apres"
  mesure "C2-22 catalogue après non vide" "$([ -s "$T/catalogue-apres" ] && echo oui || echo non)" oui
  mesure "C2-22 dépôts nouveaux au catalogue" "$(comm -13 "$T/catalogue-avant" "$T/catalogue-apres" | grep -c . || true)" 0
  mesure "C2-22 dépôts disparus du catalogue" "$(comm -23 "$T/catalogue-avant" "$T/catalogue-apres" | grep -c . || true)" 0
  for _ in 1 2 3 4 5 6 7; do ap=$(audit_depots); [ "$ap" != illisible ] && [ "$ap" -gt "$av" ] 2> /dev/null && break; sleep 15; done
  echo "C2-23 lignes d'audit qui citent les deux dépôts, après : $ap"
  mesure "C2-23 audit en hausse" "$([ "$ap" != illisible ] && [ "$ap" -gt "$av" ] 2> /dev/null && echo hausse || echo "pas de hausse")" hausse
  dap=$(disque); echo "C2-24 disque après : $dap"
  mesure "C2-24 écart du disque au plus 0,001 (par point)" "$(python3 -I -c '
import sys
a = dict(x.split("=") for x in sys.argv[1].split()); b = dict(x.split("=") for x in sys.argv[2].split())
print("oui" if a.keys() == b.keys() and all(abs(float(b[k]) - float(a[k])) <= 0.001 for k in a) else "non")' "$dav" "$dap" 2> /dev/null || echo illisible)" oui
  mesure "C2-25 taches.yml inchangé (git diff)" "$(git -C "$repo" diff --quiet HEAD -- poc/bricks/08-trust-plane/politique/porte/taches.yml && echo inchangé || echo modifié)" inchangé
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}
declare -A PREDIT

e=${1:?étape : sec, pods, repetition, signer ou bundles}
j=$h/c2-taches-$e.log
[ ! -e "$j" ] || { echo "journal de premier passage présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
case $e in
  sec|pods|repetition|signer|bundles) { echo "# c2-taches.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD)"; "etape_$e"; } 2>&1 \
      | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed "s#$HOME#~#g" | tee "$j" ;;   # échec : pipefail et set -e
  *) echo "étape inconnue : $e" >&2; exit 2 ;;
esac
