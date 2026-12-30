#!/usr/bin/env bash
# Brique 21, étape C, premier envoi : prefetch de caddy dans la plateforme, puis pods d'essai des deux tâches neuves, avant toute
# signature de celles-ci. Prédictions C1-1 à C1-9 : resultats/c1-predictions.md (121fefcc). Accord : « Oui », 2026-12-29T21:42:09Z,
# reprises après erreur comprises. Fonctions reprises telles quelles de 16-matrice-complete/u24-p.sh (extraites, pas recopiées).
#   sec          hôte seul : fonctions extraites, pipeline rendue, pods et volume rendus ; rien d'autre
#   signer       hôte seul : tkn pipeline sign (clé des tâches lue par tkn seul), contrôles, fichier signé à commiter ensuite
#   vm-demarrer  seuils de l'hôte, puis virsh pour les trois VM (toutes éteintes exigées) ; attente de 600 s au plus
#   alloy        ssh et sudo sur sc-stockage : Alloy relancé (redemarrer.sh), événements Kubernetes de nouveau transmis
#   reprise      OpenBao descellé et contrôlé ; pods de la TSA et de Chains recréés ; témoin ; un passage d'horodatage
#   publier      vrai Zot, poc-ecriture : tekton/pipelines/prefetch-caddy:21
#   prefetch     un PipelineRun ; fermeture comparée à celle de l'hôte ; provenance et horodatage
#   essai        dry-run, un volume et deux pods l'un après l'autre (labels des vraies tâches) ; image ramenée sur l'hôte, SBOM
#   grafana      journaux des pods et audit de Zot, lus à travers Grafana
#   nettoyage    suppression des deux pods et du volume d'essai, par uid relevé à la création ; le PipelineRun est gardé
# Second envoi (prédictions C2-1 à C2-6 : resultats/c2-predictions.md, b127e220 ; accord « Oui », 2026-12-29T22:29:32Z, reprises comprises) :
#   temoin-caddy     hôte seul, sans clé : contrôles et prédiction de bundle joués sur une tâche déjà publiée
#   signer-caddy     hôte seul : les deux tâches (fichiers égaux à ceux essayés en pod exigés), puis la pipeline caddy ; trois signatures
#   publier-caddy    vrai Zot, poc-ecriture : les trois sous l'étiquette 21, autres étiquettes relues inchangées
#   construire       un PipelineRun (Kata pour la construction) ; image, provenance, horodatage
#   grafana-caddy    journaux des trois pods, événements et audit de Zot, lus à travers Grafana
#   vm-demarrer, alloy, reprise et vm-arreter : les mêmes, avec PASSAGE=2
# Reconstruction depuis la déclaration approuvée (« Oui », 2026-12-30T13:28:55Z ; resultats/d6-reconstruction-predictions.md) :
#   construire-sec   hôte seul : ce que « construire » lancerait, lu dans applications/caddy.json ; rien n'est créé
#   construire       depuis cette date, dépôt, commit et recette viennent de la déclaration, plus de ce script ; PASSAGE=2 -> c2-caddy-2
#   vm-arreter   arrêt ACPI des seules VM démarrées par vm-demarrer ; jamais de destroy ; le réseau reste actif
# Usage (racine du dépôt) : ACCORD='…' DISTRO=rke2 mise exec -- bash poc/bricks/21-applications/caddy-plateforme.sh <étape>
#   journal : resultats/caddy-plateforme-<étape>.log, refusé s'il existe ; reprise : PASSAGE=N (l'essai prend ce numéro)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau
[[ ${PASSAGE:-1} =~ ^[0-9]+$ ]] || { echo "PASSAGE : chiffres seulement" >&2; exit 2; }
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"
RES=$h/resultats
P16=$h/../16-matrice-complete/u24-p.sh
REDEM=$here/redemarrer.sh
C21=$HOME/.cache/supply-chain-poc/21
T=$C21/c1/$1-${PASSAGE:-1}      # travail de l'étape ; jamais effacé par ce script
TV=$C21/c1-vm                   # marqueur des VM démarrées
G=$C21/c1/garde                 # valeurs passées d'une étape à l'autre
CA=$P/ca-poc.crt; PUB=$P/taches.pub; CLE=$S/taches.key   # la clé n'est jamais lue ni affichée : passée à tkn
CLE_CHAINS=$here/resultats/chains-cle-publique.pem
GRAF=https://${REG_HOTE%:*}:3001
NS=builds; NET=supply-chain-poc; VMS="sc-stockage sc-confiance sc-build"
MEM_AUTRES=5500 MEM_MIN=3000 DISQUE_SEUIL=15360 ECARTS=0
BESOIN_MO=1400                  # sc-build, prefetch : fermeture 191 Mo écrite plusieurs fois, marge (essai : voir l'étape)
VERSION=v2.11.9 COMMIT=0d98caea58f794f88e709b1bef2880996a471bca
SOURCE=https://sc-stockage.poc.test:3000/workspace/caddy.git
DEPOT=builds/fermetures/caddy D_PIPE=tekton/pipelines/prefetch-caddy ETIQ=21
IMAGE_HOTE=sha256:df740531e3808c91a6e6314b4d8d386dff4ce0a205b5df25f3f57718ebd73c54
SIGNEE=$h/pipelines/prefetch-caddy.signee.yaml
PR=c1-prefetch-caddy-${PASSAGE:-1}
POD_P=c1-essai-preparer-${PASSAGE:-1} POD_C=c1-essai-construire-${PASSAGE:-1} PVC=c1-essai-${PASSAGE:-1}
R_PF=$(sed -n 's/^PF=\$REG\/\(.*\)$/\1/p' "$h/../07d-deb-go126/fermeture-go.sh")
R_PG=tekton/tasks/prefetch-gomod@$(sed -n 's/^    - ref: \(sha256:5e7e5662[0-9a-f]*\)$/\1/p' "$here/politique/porte/taches.yml")
R_BU=$(sed -n 's/^BUILDER=\${BUILDER:-\$REG\/\([^}]*\)}.*/\1/p' "$here/construction.sh")
IMG_PG=$(yq '.spec.steps[0].image' "$here/politique/taches/prefetch-gomod.signee.yaml")
IMG_PF=$(yq '.spec.steps[0].image' "$here/politique/taches/publier-fermeture.signee.yaml")
IMG_BK=$(yq '.spec.steps[0].image' "$here/politique/taches/construire-image.signee.yaml")
PIPE_B=$(sed -n 's/^BUNDLE POUSSÉ builder-sbuild : //p' "$h/../16-matrice-complete/resultats/u24-r13-t2-bundles-pipeline.log")   # témoin de Zot, lu par manque
IMAGES=("$IMG_PG" "$IMG_PF" "$IMG_BK")

extraire() { # fichier fonctions… : définitions extraites de u24-p.sh ; la liste d'images de disque_build est la nôtre
  python3 -I - "$P16" "$@" <<'PY'
import sys
t = open(sys.argv[1], encoding='utf-8').read()
o = open(sys.argv[2], 'w', encoding='utf-8')
for n in sys.argv[3:]:
    assert t.count('\n' + n + '() {') == 1, n
    i = t.index('\n' + n + '() {') + 1
    l = t[i:t.index('\n', i)]
    s = l if l.split(' #')[0].rstrip().endswith('}') or l.endswith('}') else t[i:t.index('\n}\n', i) + 2]
    if n == 'disque_build':
        a = 'for i in "$AMORCE" "$OUTILS_H"; do'
        assert s.count(a) == 1
        s = s.replace(a, 'for i in "${IMAGES[@]}"; do')
    o.write(s + '\n')
PY
}
FONCTIONS="attendu mesure sha kc suivi_git sans_ecart verifie norme egal anon present couches enveloppes referrers etiquettes graf nombre ratio audit v vm_active net_actif mem_dispo home_libre etat_vm mem_vm seuils pod_pret manque prets recreer disque_build jeunesse fin_pr"

accord() { [ -n "${ACCORD:-}" ] || { echo "KO   accord absent (ACCORD='…')" >&2; exit 1; }; echo "accord du propriétaire, recopié : « $ACCORD »"; }
garder() { mkdir -p "$G"; printf '%s\n' "$2" > "$G/$1"; }
lire() { [ -s "$G/$1" ] || { echo "KO   valeur $1 absente : étape précédente non faite" >&2; exit 1; }; cat "$G/$1"; }
zj() { # fichier [dépôt] : digest du bundle dans un Zot jetable de l'hôte (127.0.0.1), poussé deux fois
  local p a b f=$1 d=$T/zot D_PIPE=${2:-$D_PIPE}
  ! curl -q -s --max-time 2 http://127.0.0.1:5078/v2/ > /dev/null 2>&1 || { echo "KO   port 5078 pris" >&2; exit 1; }
  mkdir -p "$d/data" "$T/vide"
  jq --arg d "$d/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$h/../03-deps-closure/zot-config.json" > "$d/config.json"
  zot serve "$d/config.json" > "$d/zot.log" 2>&1 & p=$!
  for _ in $(seq 30); do curl -q -fsS http://127.0.0.1:5078/v2/ > /dev/null 2>&1 && break; sleep 1; done
  for x in a b; do DOCKER_CONFIG=$T/vide tkn bundle push "127.0.0.1:5078/$D_PIPE:$x" -f "$f" > "$T/tkn-$x.out" 2>&1 || true; done
  a=$(DOCKER_CONFIG=$T/vide crane digest --insecure "127.0.0.1:5078/$D_PIPE:a" 2> /dev/null || true); b=$(DOCKER_CONFIG=$T/vide crane digest --insecure "127.0.0.1:5078/$D_PIPE:b" 2> /dev/null || true)
  kill "$p"; wait "$p" 2> /dev/null || true
  [ -n "$a" ] && [ "$a" = "$b" ] || { echo "KO   bundle : « $a » et « $b »" >&2; exit 1; }
  echo "$a"
}
rendre() { # pipeline et tâches rendues dans $T ; valeurs lues dans les fichiers suivis
  local x
  for x in "$REG/$R_PF" "$REG/$R_PG" "$REG/$R_BU" "$IMG_PG" "$IMG_PF" "$IMG_BK" "$PIPE_B"; do
    attendu "référence épinglée ${x#"$REG"/}" "$(grep -cE "^$REG/[a-z0-9/-]+@sha256:[0-9a-f]{64}$" <<< "$x")" 1; done
  sed -e "s#@PREFETCH_TACHE@#$REG/$R_PG#" -e "s#@PUBLIER_FERMETURE@#$REG/$R_PF#" -e "s#@DEPOT_FERMETURE@#$REG/$DEPOT#" "$h/pipelines/prefetch-caddy.yaml" | sed -n '/^apiVersion/,$p' > "$T/pipeline.yaml"
  attendu "pipeline : variables restantes" "$(grep -cE '@[A-Z_]+@' "$T/pipeline.yaml" || true)" 0
  for x in preparer-entrees construire-image; do
    attendu "$x : modèle suivi" "$(suivi_git "$h/taches/$x.yaml")" "suivi et égal à HEAD"
    cp "$C21/c-rendu/$x.yaml" "$T/$x.yaml"   # caddy-taches.sh rendre, passage 3
    yq -o=json . "$T/$x.yaml" > "$T/$x.json"
    # le rendu gardé vient bien du modèle : mêmes lignes, sauf celles qui portaient une variable
    attendu "$x : lignes du modèle sans variable, toutes dans le rendu" "$(grep -vE '@[A-Z_]+@' "$h/taches/$x.yaml" | grep -vxFf "$T/$x.yaml" | grep -c . || true)" 0
  done
}
pr_json() { # bundle : PipelineRun, podTemplate du gabarit sample-app
  jq -n --arg n "$PR" --arg b "$1" --arg c "$COMMIT" --arg u "$SOURCE" '
    {nodeSelector: {zone: "build"}, tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
      securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}}} as $z
    | {apiVersion: "tekton.dev/v1", kind: "PipelineRun", metadata: {name: $n, namespace: "builds"},
      spec: {pipelineRef: {resolver: "bundles", params: [{name: "bundle", value: $b}, {name: "name", value: "prefetch-caddy"}, {name: "kind", value: "pipeline"}]},
        params: [{name: "commit", value: $c}, {name: "depot", value: $u}],
        workspaces: [{name: "sortie", volumeClaimTemplate: {spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "1Gi"}}}}}],
        taskRunTemplate: {serviceAccountName: "build", podTemplate: $z}}}' > "$T/pr.json"
}
script_de() { # tâche étape : script de la tâche, chemins de Tekton remplacés
  jq -r --arg n "$2" '.spec.steps[] | select(.name == $n) | .script' "$T/$1.json" \
    | sed -e 's#$(workspaces.\([a-z]*\).path)#/workspace/\1#g' -e 's#$(results.\([A-Z_-]*\).path)#/tekton/results/\1#g'
}
# Enveloppes des scripts : $0 est le script de la tâche, joué tel quel. Kubernetes laisse inchangées les formes $(…) qui ne nomment pas
# une variable du conteneur. L'enveloppe de construction relève la mémoire de l'invité, essaie le réseau, puis attend la copie de l'image.
SONDE='if nc -z -w 5 "$ZOT_IP" 5000 2> /dev/null; then echo "ESSAI réseau ouvert"; else echo "ESSAI réseau fermé"; fi'
ENV_P='"$1" -c "$0"; c=$?; for f in /tekton/results/*; do echo "ESSAI résultat ${f##*/} $(cat "$f")"; done; echo "ESSAI code $c"; exit $c'
ENV_C='( m=999999999; while :; do a=$(awk "/^MemAvailable:/ {print \$2}" /proc/meminfo); [ "$a" -ge "$m" ] || { m=$a; echo "$m" > /tmp/mem-min; }; sleep 1; done ) & s=$!
"$1" -c "$0"; c=$?; kill $s
echo "ESSAI mémoire de l invité : $(awk "/^MemTotal:/ {print \$2}" /proc/meminfo) kB en tout, au moins $(cat /tmp/mem-min) kB disponibles (relevé chaque seconde)"
echo "ESSAI arrêts faute de mémoire $(sed -n "s/^oom_kill //p" /proc/vmstat)"
echo "ESSAI pic du conteneur $(cat /sys/fs/cgroup/memory.peak 2> /dev/null || echo illisible)"
'"$SONDE"'
for f in /tekton/results/*; do echo "ESSAI résultat ${f##*/} $(cat "$f")"; done
echo "ESSAI code $c"
i=0; while [ ! -e /tmp/sortir ] && [ "$i" -lt 900 ]; do sleep 1; i=$((i + 1)); done
exit $c'
pods_json() { # fermeture : volume et deux pods d'essai
  local z='{nodeSelector: {zone: "build"}, tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}], restartPolicy: "Never",
    serviceAccountName: "build", automountServiceAccountToken: false, securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}}}'
  jq -n --arg n "$PVC" '{apiVersion: "v1", kind: "PersistentVolumeClaim", metadata: {name: $n, namespace: "builds"},
    spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "1Gi"}}}}' > "$T/pvc.json"
  jq -n --arg n "$POD_P" --arg v "$PVC" --slurpfile t "$T/preparer-entrees.json" --arg s1 "$(script_de preparer-entrees sources)" --arg s2 "$(script_de preparer-entrees entrees)" \
    --arg w "$ENV_P" --arg sonde "$SONDE" --arg ip "${REG_HOTE%:*}" --arg f "$1" --arg b "$REG/$R_BU" --arg c "$COMMIT" --arg u "$SOURCE" --arg ver "$VERSION" "$z"' as $z | $t[0].spec as $k
    | [{name: "ca-poc", mountPath: "/etc/ca-poc", readOnly: true}, {name: "w", mountPath: "/workspace/sortie"}, {name: "r", mountPath: "/tekton/results"}] as $m
    | ($k.stepTemplate.securityContext) as $sc
    | {limits: {cpu: "1", memory: "512Mi"}, requests: {cpu: "50m", memory: "64Mi"}} as $lim   # valeurs que Tekton donne en service (08c, tekton-defauts.yaml)
    | {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": "preparer-entrees"}},
      spec: ($z + {volumes: ($k.volumes + [{name: "w", persistentVolumeClaim: {claimName: $v}}, {name: "r", emptyDir: {}}]),
        initContainers: [{name: "sources", image: $k.steps[0].image, command: ["/bin/sh", "-c", ($w | sub("; exit \\$c$"; "; " + $sonde + "; exit $c")), $s1, "/bin/sh"], securityContext: $sc, resources: $lim, volumeMounts: $m,
          env: [{name: "DEPOT", value: $u}, {name: "COMMIT", value: $c}, {name: "VERSION", value: $ver}, {name: "ZOT_IP", value: $ip}]}],
        containers: [{name: "entrees", image: $k.steps[1].image, command: ["/busybox/sh", "-c", $w, $s2, "/busybox/sh"], securityContext: $sc, resources: $lim, volumeMounts: $m,
          env: [{name: "FERMETURE", value: $f}, {name: "BUILDER", value: $b}]}]})}' > "$T/pod-preparer.json"
  jq -n --arg n "$POD_C" --arg v "$PVC" --slurpfile t "$T/construire-image.json" --arg s "$(script_de construire-image construire)" --arg w "$ENV_C" --arg ver "$VERSION" \
    --arg ip "${REG_HOTE%:*}" "$z"' as $z | $t[0].spec as $k
    | {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": "construire-image"}},
      spec: ($z + {runtimeClassName: "kata", volumes: ($k.volumes + [{name: "w", persistentVolumeClaim: {claimName: $v}}, {name: "r", emptyDir: {}}]),
        containers: [{name: "construire", image: $k.steps[0].image, command: ["/bin/sh", "-c", $w, $s, "/bin/sh"], securityContext: $k.steps[0].securityContext,
          resources: $k.steps[0].resources, env: [{name: "VERSION", value: $ver}, {name: "ZOT_IP", value: $ip}],
          volumeMounts: ($k.steps[0].volumeMounts + [{name: "w", mountPath: "/workspace/entrees", subPath: "entrees", readOnly: true},
            {name: "w", mountPath: "/workspace/sortie", subPath: "image"}, {name: "r", mountPath: "/tekton/results"}])}]})}' > "$T/pod-construire.json"
  local x
  for x in preparer construire; do
    attendu "pod $x : variables de Tekton restantes" "$(grep -cE '\$\((params|workspaces|results)\.' "$T/pod-$x.json" || true)" 0
    attendu "pod $x : aucun double dollar (réécrit par Kubernetes)" "$(grep -c '\$\$' "$T/pod-$x.json" || true)" 0
  done
}

etape_sec() {
  local x
  rendre
  for x in $FONCTIONS; do attendu "fonction $x" "$(declare -F "$x")" "$x"; done
  pr_json "$REG/$D_PIPE@sha256:$(printf '0%.0s' {1..64})"
  pods_json "$REG/$DEPOT@sha256:$(printf '0%.0s' {1..64})"
  jq -c '{nom: .metadata.name, params: .spec.params}' "$T/pr.json"
  for x in preparer construire; do jq -c '{nom: .metadata.name, labels: .metadata.labels, kata: .spec.runtimeClassName, montages: [.spec.containers[0].volumeMounts[] | .mountPath], privilegie: .spec.containers[0].securityContext.privileged}' "$T/pod-$x.json"; done
  echo "bundle avant signature (relevé) : $(zj "$T/pipeline.yaml")"
}
etape_signer() {
  accord; rendre
  [ -s "$CLE" ] || { echo "KO   clé des tâches absente" >&2; exit 1; }
  if [ ! -s "$SIGNEE" ]; then
    timeout 120 tkn pipeline sign "$T/pipeline.yaml" -K "$CLE" -f "$T/signee.yaml" < /dev/null > "$T/sign.out" 2>&1 || { echo "KO   tkn pipeline sign" >&2; exit 1; }
    attendu "signature vérifiée avant écriture" "$(verifie "$T/signee.yaml")" acceptée
    cp "$T/signee.yaml" "$SIGNEE"; echo "signée à $(date -u +%FT%TZ)"
  else echo "signature reprise, non refaite"; fi
  attendu "signature vérifiée par la clé publique des tâches" "$(verifie "$SIGNEE")" acceptée
  sed "s#$DEPOT#builds/fermetures/autre#" "$SIGNEE" > "$T/alteree.yaml"
  attendu "copie altérée (dépôt de sortie) refusée" "$(verifie "$T/alteree.yaml" | sed 's/ .*//')" refusée
  attendu "contenu signé = modèle rendu" "$(egal norme "$SIGNEE" "$T/pipeline.yaml")" égal
  echo "BUNDLE PRÉDIT : $REG/$D_PIPE@$(zj "$SIGNEE")"
}
etape_vm_demarrer() {
  local x m d t0 s=0 ok2=0
  accord
  [ ! -e "$TV" ] || { echo "KO   21/c1-vm existe déjà" >&2; exit 1; }
  echo "avant : $(etat_vm)"
  for x in $VMS; do
    ! vm_active "$x" || { echo "KO   $x déjà allumée, pas par ce script : rien n'est touché" >&2; exit 1; }
    m=$(v dominfo "$x" | awk '/^Max memory:/ {print int($3 / 1024)}'); s=$((s + m))
  done
  seuils "$s"
  mkdir -p "$TV"; : > "$TV/vm-demarrees"; d=$(date -u +%s); t0=$SECONDS
  net_actif || { v net-start "$NET" > /dev/null; echo "réseau $NET démarré"; }
  for x in $VMS; do echo "$x" >> "$TV/vm-demarrees"; v start "$x" > /dev/null; echo "$x : démarrée à $(date -u +%FT%TZ)"; done
  while [ $((SECONDS - t0)) -lt 600 ]; do
    m=$(manque "$d")
    if [ -z "$m" ]; then ok2=$((ok2 + 1)); [ "$ok2" -lt 2 ] || break; else ok2=0; fi
    echo "  $((SECONDS - t0)) s : ${m:-tout répond}"; sleep 15
  done
  [ "$ok2" -ge 2 ] || { echo "KO   après $((SECONDS - t0)) s, ne répond pas : $m" >&2; exit 1; }
  echo "OK   API, nœuds, webhooks, Zot, disque et Loki répondent : $((SECONDS - t0)) s"; echo "après : $(etat_vm)"
}
etape_alloy() {
  local d n
  accord
  attendu "redemarrer.sh" "$(suivi_git "$REDEM")" "suivi et égal à HEAD"
  sed -n '/^# debut-b1$/,/^# fin-b1$/p' "$REDEM" > "$T/alloy.sh"
  attendu "fonctions extraites de redemarrer.sh" "$(grep -c -E '^alloy_(debut|evenements)\(\) ' "$T/alloy.sh")" 2
  . "$T/alloy.sh"
  d=$(date -u +%s)
  if alloy_evenements; then n=oui; else n=non; fi
  attendu "Alloy relancé, événements transmis" "$n" oui
  for _ in $(seq 18); do n=$(nombre loki "sum(count_over_time({source=\"evenements-k8s\"}[$(( $(date -u +%s) - d + 5 ))s]))"); [ "$n" != illisible ] && [ "$n" -gt 0 ] && break; sleep 10; done
  attendu "événements lus dans Loki par Grafana ($n)" "$([ "$n" != illisible ] && [ "$n" -gt 0 ] && echo oui || echo non)" oui
}
SEL_TSA=app=timestamp-authority
SEL_CHAINS=app.kubernetes.io/part-of=tekton-chains,app.kubernetes.io/component=controller
bao_pret() { kc get pod -n openbao openbao-0 -o json | jq -r '[.status.conditions[]? | select(.type == "Ready") | .status] | join("")'; }
etape_reprise() {
  local o tsa ch d t n i
  accord
  export RESULTATS=$RES/caddy-plateforme-reprise${PASSAGE:+-passage$PASSAGE}
  [ ! -e "$RESULTATS" ] || { echo "KO   $RESULTATS existe déjà" >&2; exit 1; }
  mkdir -p "$RESULTATS"
  echo "avant : openbao-0 prêt=$(bao_pret) ; TSA $(prets tsa "$SEL_TSA") ; Chains $(prets tekton-chains "$SEL_CHAINS")"
  d=$(date -u +%FT%TZ)
  mise run confiance:openbao -- deverrouiller controle
  recreer tsa "$SEL_TSA" timestamp-authority
  recreer tekton-chains "$SEL_CHAINS" tekton-chains-controller
  tsa=$(prets tsa "$SEL_TSA"); ch=$(prets tekton-chains "$SEL_CHAINS")
  attendu "pods de la TSA et de Chains nés après le descellement ($d)" "$([[ ! ${tsa#* } < $d && ! ${ch#* } < $d ]] && echo oui || echo non)" oui
  for _ in $(seq 15); do o=$(bao_pret); [ "$o" = True ] && break; sleep 2; done
  attendu "openbao-0 prêt" "$o" True
  attendu "TSA et Chains prêtes" "${tsa%% *} ${ch%% *}" "1/1 1/1"
  mise run confiance:tsa -- temoin
  attendu "témoin de la TSA : OK, KO" "$(grep -c '^OK ' "$RESULTATS/tsa-temoin.log" || true) $(grep -c '^KO' "$RESULTATS/tsa-temoin.log" || true)" "4 0"
  attendu "empreinte de la clé chains relue" "$(grep -c 'clé publique identique (empreinte 815d0fbe' "$RESULTATS/openbao-controle.log" || true)" 1
  t=$(date -u +%FT%TZ); passage_ok horodatage horodatage "$t"
  for i in "$R_PG" "$R_PF" "$R_BU" "${IMG_PG#"$REG"/}" "${IMG_PF#"$REG"/}" "${IMG_BK#"$REG"/}"; do attendu "servi par Zot : ${i%@*}" "$(present "$i")" "${i#*@}"; done
  attendu "RuntimeClass kata" "$(kc get runtimeclass kata -o jsonpath='{.handler}')" kata
  attendu "construction-sans-sortie : sélecteur, types, sorties" "$(kc get networkpolicy -n "$NS" construction-sans-sortie -o json | jq -c '[.spec.podSelector.matchLabels["tekton.dev/task"], .spec.policyTypes, (.spec.egress // [])]')" '["construire-image",["Ingress","Egress"],[]]'
  attendu "prefetch-sortie : sélecteur" "$(kc get ciliumnetworkpolicy -n "$NS" prefetch-sortie -o json | jq -r '.spec.endpointSelector.matchLabels | tostring')" '{"tekton.dev/task":"prefetch-gomod"}'
}
etape_publier() {
  local bp d1 d2
  accord
  attendu "pipeline signée" "$(suivi_git "$SIGNEE")" "suivi et égal à HEAD"
  attendu "signature" "$(verifie "$SIGNEE")" acceptée
  bp=$(zj "$SIGNEE")
  etiquettes "$D_PIPE" "$T/avant"
  attendu "étiquettes de $D_PIPE avant" "$(grep -c . "$T/avant" || true)" 0
  trap ': > "$T/auth/docker/config.json"' EXIT   # identifiant effacé même après un échec
  (umask 077 && mkdir -p "$T/auth/docker"); auth_zot "$T/auth/docker/config.json"
  d1=$(bundle "$SIGNEE" "$D_PIPE" "$ETIQ"); d2=$(bundle "$SIGNEE" "$D_PIPE" "$ETIQ")
  : > "$T/auth/docker/config.json"   # identifiant effacé
  attendu "bundle poussé = digest calculé sur l'hôte" "$d1" "$bp"
  mesure "seconde poussée, même digest" "$d2" "$d1"
  mesure "relu en anonyme par étiquette" "$(present "$D_PIPE:$ETIQ")" "$d1"
  garder bundle "$REG/$D_PIPE@$d1"; echo "BUNDLE POUSSÉ : $REG/$D_PIPE@$d1"
}
gardes() { # place de sc-build, ancienneté du réseau, mémoire de l'hôte ; attend au plus dix minutes
  local j
  disque_build
  for _ in $(seq 60); do j=$(jeunesse); [ "$j" != "non prêt" ] && [ "$j" -ge 300 ] && break; sleep 10; done
  attendu "sc-build, Cilium et CoreDNS prêts depuis 300 s ($j s)" "$([ "$j" != "non prêt" ] && [ "$j" -ge 300 ] && echo oui || echo non)" oui
  seuils 0
}
somme() { (cd "$1" && find . -type f ! -name bom.json -print0 | sort -z | xargs -0 sha256sum); }
etape_prefetch() {
  local r uid d t p x hb
  accord; rendre; pr_json "$(lire bundle)"
  attendu "$PR absent" "$(kc get pipelinerun -n "$NS" "$PR" --ignore-not-found -o name)" ""
  kc create --dry-run=server -f "$T/pr.json" > /dev/null || { echo "KO   dry-run serveur refusé" >&2; exit 1; }; echo "OK   dry-run serveur admis"
  gardes
  kc create -f "$T/pr.json" > /dev/null
  set +e
  uid=$(kc get pipelinerun -n "$NS" "$PR" -o jsonpath='{.metadata.uid}'); echo "$PR créé à $(date -u +%FT%TZ), uid $uid"
  r=$(fin_pr)
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do
    p=$(kc get taskrun -n "$NS" "$t" -o jsonpath='{.status.podName}'); echo "$p" >> "$T/pods"
    kc logs -n "$NS" "$p" --all-containers > "$T/$t.log" 2>&1
    echo "### $t, pod $p"; grep -vE '^\s*$|INFO (Downloading|Retrieving)' "$T/$t.log" | tail -8 | cut -c1-260 | sed 's/^/     /'
  done
  mesure "C1-1 $PR" "$r" "True|Succeeded"
  [ "$ECARTS" = 0 ] || { echo "KO   prefetch en échec : arrêt" >&2; exit 1; }
  echo "  durée : $(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '(.status.completionTime | fromdate) - (.status.startTime | fromdate)') s"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '.status.results[]? | select(.name == "IMAGE_DIGEST") | .value')
  echo "FERMETURE : $REG/$DEPOT@$d"; garder fermeture "$REG/$DEPOT@$d"; garder pods-prefetch "$(paste -sd' ' "$T/pods")"
  mkdir -p "$T/f"; anon oras pull --no-tty --ca-file "$CA" -o "$T/f" "$REG_HOTE/$DEPOT@$d" > /dev/null
  somme "$T/f" > "$T/plateforme.sommes"; somme "$C21/caddy/fermeture" > "$T/hote.sommes"
  mesure "C1-2 fermeture de la plateforme et de l'hôte : fichiers" "$(grep -c . "$T/plateforme.sommes")" "$(grep -c . "$T/hote.sommes")"
  mesure "C1-2 fichiers différents" "$(diff "$T/hote.sommes" "$T/plateforme.sommes" | grep -c '^[<>]')" 0
  diff "$T/hote.sommes" "$T/plateforme.sommes" | head -8 | cut -c1-200
  mesure "C1-4 PipelineRun signé par Chains" "$(signe pipelinerun "$PR")" true
  for _ in $(seq 24); do [ "$(couches "$DEPOT" "$d" att)" -ge 2 ] 2> /dev/null && break; sleep 5; done
  mesure "C1-4 enveloppes vérifiées par la clé de Chains" "$(enveloppes "$CLE_CHAINS" "$DEPOT@$d" "$T/prov.jsonl")" 2
  jq -c --arg u "$uid" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/prov.jsonl" > "$T/prov.json"
  mesure "C1-4 enveloppe de ce PipelineRun" "$(grep -c . "$T/prov.json")" 1
  mesure "C1-4 sujet" "$(jq -r '[.subject[] | .name + "@sha256:" + .digest.sha256] | join(" ")' "$T/prov.json")" "$REG/$DEPOT@$d"
  mesure "C1-4 source et commit" "$(jq -r --arg u "git+$SOURCE" '[.predicate.buildDefinition.resolvedDependencies[] | select(.uri == $u) | .digest.sha1] | unique | join(" ")' "$T/prov.json")" "$COMMIT"
  for x in "${R_PG#*:}" "${R_PF#*:}" "${IMG_PG##*:}" "$(lire bundle | sed 's/.*://')"; do
    mesure "C1-4 dépendance ${x:0:8}" "$(jq --arg d "$x" '[.predicate.buildDefinition.resolvedDependencies[] | select((.digest.sha256 // "") == $d)] | length > 0' "$T/prov.json")" true; done
  for _ in $(seq 24); do hb=$(referrers "$d"); [ "$hb" != illisible ] && [ "$hb" -ge 2 ] && break; sleep 15; done
  mesure "C1-4 horodatages" "$hb" 2
}
attendre_pod() { # pod secondes motif : fin du pod, ou motif au journal ; phase en sortie
  local i=0 f=""
  while [ "$i" -lt "$2" ]; do
    f=$(kc get pod -n "$NS" "$1" -o jsonpath='{.status.phase}')
    case $f in Succeeded|Failed) break ;; esac
    [ -z "$3" ] || [ "$(kc logs -n "$NS" "$1" 2> /dev/null | grep -c "$3" || true)" = 0 ] || { f=attente; break; }
    sleep 3; i=$((i + 3))
  done
  echo "$f"
}
lue() { sed -n "s/^ESSAI $1 //p" "$2" | tail -1; }
etape_essai() {
  local f x m img b
  accord; rendre; pods_json "$(lire fermeture)"
  for x in preparer-entrees construire-image; do echo "TÂCHE ESSAYÉE $x : sha256 $(sha "$T/$x.yaml") (fichier à signer tel quel au second envoi)"; done
  for x in "pod/$POD_P" "pod/$POD_C" "pvc/$PVC"; do attendu "$x absent" "$(kc get -n "$NS" "$x" --ignore-not-found -o name)" ""; done
  for x in pvc pod-preparer pod-construire; do kc create --dry-run=server -f "$T/$x.json" > /dev/null || { echo "KO   dry-run serveur refusé : $x, rien n'est créé" >&2; exit 1; }; echo "OK   dry-run serveur : $x"; done
  BESOIN_MO=500   # entrées 271 Mo, image 18 Mo, clone 49 Mo, marge ; BuildKit écrit en mémoire. Seuil de place inchangé
  gardes
  kc create -f "$T/pvc.json" > /dev/null; garder "uid-pvc-${PASSAGE:-1}" "$PVC $(kc get pvc -n "$NS" "$PVC" -o jsonpath='{.metadata.uid}')"
  kc create -f "$T/pod-preparer.json" > /dev/null; garder "uid-preparer-${PASSAGE:-1}" "$POD_P $(kc get pod -n "$NS" "$POD_P" -o jsonpath='{.metadata.uid}')"
  echo "$POD_P créé à $(date -u +%FT%TZ)"
  f=$(attendre_pod "$POD_P" 600 "")
  kc logs -n "$NS" "$POD_P" -c sources > "$T/sources.log" 2>&1 || true; kc logs -n "$NS" "$POD_P" -c entrees > "$T/entrees.log" 2>&1 || true
  cut -c1-260 "$T/sources.log" "$T/entrees.log" | sed 's/^/     /'
  attendu "C1-5 preparer-entrees" "$f" Succeeded
  mesure "C1-9 témoin : la même sonde, dans la même image, joint Zot depuis preparer-entrees" "$(lue réseau "$T/sources.log")" ouvert
  attendu "C1-5 version acceptée" "$(grep -c "^version $VERSION : tag sur le commit construit$" "$T/sources.log")" 1
  attendu "entrées déclarées à Chains : fermeture" "$(lue 'résultat FERMETURE_ARTIFACT_INPUTS' "$T/entrees.log" | jq -r '.uri + "@" + .digest')" "oci://$(lire fermeture)"
  attendu "entrées déclarées à Chains : image de build" "$(lue 'résultat BUILDER_ARTIFACT_INPUTS' "$T/entrees.log" | jq -r '.uri + "@" + .digest')" "oci://$REG/$R_BU"
  kc create -f "$T/pod-construire.json" > /dev/null; garder "uid-construire-${PASSAGE:-1}" "$POD_C $(kc get pod -n "$NS" "$POD_C" -o jsonpath='{.metadata.uid}')"
  echo "$POD_C créé à $(date -u +%FT%TZ)"
  f=$(attendre_pod "$POD_C" 1500 '^ESSAI code ')
  kc logs -n "$NS" "$POD_C" > "$T/construire.log" 2>&1 || true
  kc get pod -n "$NS" "$POD_C" -o json | jq -r '"pod sur \(.spec.nodeName), runtimeClassName \(.spec.runtimeClassName), phase \(.status.phase), état \(.status.containerStatuses[0].state | tostring | .[0:200])"'
  grep -E '^(invité|entrees|construction|ESSAI)|ERROR|error:|killed|No space' "$T/construire.log" | cut -c1-260 | sed 's/^/     /'
  attendu "C1-6 construire-image : code" "$(lue code "$T/construire.log")" 0
  mesure "C1-6 arrêts faute de mémoire" "$(lue 'arrêts faute de mémoire' "$T/construire.log")" 0
  mesure "C1-9 réseau du pod de construction" "$(lue réseau "$T/construire.log")" fermé
  img=$(lue 'résultat DIGEST_CONSTRUIT' "$T/construire.log")
  mesure "C1-7 image" "$img" "$IMAGE_HOTE"
  m=$(kc exec -n "$NS" "$POD_C" -- sha256sum /workspace/sortie/image.tar | cut -c1-64)
  kc exec -n "$NS" "$POD_C" -- cat /workspace/sortie/image.tar > "$T/image.tar"
  kc exec -n "$NS" "$POD_C" -- touch /tmp/sortir
  attendu "image ramenée : sha256" "$(sha "$T/image.tar")" "$m"
  mkdir -p "$T/oci" "$T/maison"; tar -C "$T/oci" -xf "$T/image.tar"
  attendu "image ramenée : digest de l'index" "$(jq -r '.manifests[0].digest' "$T/oci/index.json")" "$img"
  b=$T/oci/blobs/sha256
  mesure "C1-8 binaire" "$(tar -xzOf "$b/$(jq -r '.layers[0].digest[7:]' "$b/${img#sha256:}")" caddy | sha256sum | cut -c1-8)" dbc6eaec
  unshare -rn env -i PATH=/usr/bin:/bin HOME="$T/maison" SYFT_CHECK_FOR_APP_UPDATE=false "$(mise which syft)" scan "oci-dir:$T/oci" -o "cyclonedx-json=$T/sbom.cdx" -q
  mesure "version de caddy dans le SBOM" "$(jq -r '[.components[] | select(.name == "github.com/caddyserver/caddy/v2") | .version] | join(",")' "$T/sbom.cdx")" "$VERSION"
  mesure "fin du pod après la copie" "$(attendre_pod "$POD_C" 60 "")" Succeeded
}
etape_grafana() {
  local p n
  accord; sleep 60
  for p in $(lire pods-prefetch) $(cat "$G"/*uid-preparer-* "$G"/*uid-construire-* | cut -d' ' -f1); do
    n=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$p\"}[3h]))"); mesure "journal de $p dans Loki ($n lignes)" "$([ "$n" != illisible ] && [ "$n" -gt 0 ] && echo oui || echo non)" oui
  done
  DEBUT_FENETRE=$(( $(date -u +%s) - 10800 )); n=$(audit); mesure "audit de Zot sur $DEPOT ($n lignes)" "$([ "$n" != illisible ] && [ "$n" -gt 0 ] && echo oui || echo non)" oui
  n=$(nombre loki "sum(count_over_time({source=\"evenements-k8s\"} |= \"$PR\" [3h]))"); mesure "événements du prefetch ($n lignes)" "$([ "$n" != illisible ] && [ "$n" -gt 0 ] && echo oui || echo non)" oui
}
etape_nettoyage() {
  local x k n u
  accord
  for x in "$G"/uid-preparer-* "$G"/uid-construire-* "$G"/uid-pvc-*; do   # tous les passages ; les volumes en dernier
    [ -s "$x" ] || continue
    k=pod; [[ ${x##*/} != uid-pvc-* ]] || k=pvc
    read -r n u < "$x"
    case $n in c1-essai-*) ;; *) echo "KO   nom inattendu : $n" >&2; exit 1 ;; esac
    attendu "$k $n : uid relevé à la création" "$(kc get "$k" -n "$NS" "$n" -o jsonpath='{.metadata.uid}')" "$u"
    kc delete "$k" -n "$NS" "$n" --wait=true --timeout=120s > /dev/null
    attendu "$k $n supprimé" "$(kc get "$k" -n "$NS" "$n" --ignore-not-found -o name)" ""
    mv "$x" "$G/retire-${x##*/}"
  done
  echo "gardé : $(kc get pipelinerun -n "$NS" -o name | grep -F c1-prefetch-caddy | paste -sd' ')"
}
# --- second envoi ---
declare -A FSHA=([preparer-entrees]=b6aaa016d57649cd76aeaf2abad662f495d83817202cfc8a02e38b9a56b3e84c [construire-image]=7dc649bfefb318ea8fabed0b0c8709eab1591c4b37f9cb235cce70770e2784ac)   # caddy-plateforme-essai-passage3.log
FERMETURE=$REG/$DEPOT@sha256:175d4bc4b07fe7aaeb39644a263dbaa4f659072296c4180de0a37be50094b15a   # caddy-plateforme-prefetch.log
IMAGE=$REG/builds/caddy PRC=c2-caddy-${PASSAGE:-1}
R_PI=tekton/tasks/publier-image@$(sed -n 's/^    - ref: \(sha256:d21931f3[0-9a-f]*\)$/\1/p' "$here/politique/porte/taches.yml")
signee() { case $1 in caddy) echo "$h/pipelines/caddy.signee.yaml" ;; *) echo "$h/taches/$1.signee.yaml" ;; esac; }
depot_de() { case $1 in caddy) echo tekton/pipelines/caddy ;; *) echo "tekton/tasks/$1" ;; esac; }
verifiec() { local k=task; [ "$1" != caddy ] || k=pipeline; tkn "$k" verify "$2" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo refusée; }
signer_un() { # nom fichier-rendu motif-altéré remplacement : signature (jamais refaite), contrôles, bundle prédit gardé
  local k=task s b; s=$(signee "$1"); [ "$1" != caddy ] || k=pipeline
  if [ ! -s "$s" ]; then
    timeout 120 tkn "$k" sign "$2" -K "$CLE" -f "$T/$1.signee.yaml" < /dev/null > "$T/sign.out" 2>&1 || { echo "KO   tkn $k sign $1" >&2; exit 1; }
    attendu "$1 : signature vérifiée avant écriture" "$(verifiec "$1" "$T/$1.signee.yaml")" acceptée
    cp "$T/$1.signee.yaml" "$s"; echo "$1 : signé à $(date -u +%FT%TZ)"
  else echo "$1 : signature reprise, non refaite"; fi
  attendu "$1 : signature vérifiée par la clé publique des tâches" "$(verifiec "$1" "$s")" acceptée
  sed "s#$3#$4#" "$s" > "$T/$1.alteree.yaml"
  attendu "$1 : la copie altérée diffère" "$(cmp -s "$s" "$T/$1.alteree.yaml" && echo non || echo oui)" oui
  attendu "$1 : copie altérée refusée" "$(verifiec "$1" "$T/$1.alteree.yaml")" refusée
  attendu "$1 : contenu signé = fichier essayé ou rendu" "$(egal norme "$s" "$2")" égal
  b=$(zj "$s" "$(depot_de "$1")"); garder "predit-$1" "$b"; echo "BUNDLE PRÉDIT $1 : $REG/$(depot_de "$1")@$b"
}
rendre_caddy() { # pipeline caddy, avec les bundles prédits des deux tâches
  sed -e "s#@PREPARER@#$REG/tekton/tasks/preparer-entrees@$(lire predit-preparer-entrees)#" -e "s#@CONSTRUIRE@#$REG/tekton/tasks/construire-image@$(lire predit-construire-image)#" \
    -e "s#@PUBLIER@#$REG/$R_PI#" -e "s#@FERMETURE@#$FERMETURE#" -e "s#@BUILDER@#$REG/$R_BU#" -e "s#@IMAGE@#$IMAGE#" -e "s#@VERSION@#$VERSION#" "$h/pipelines/caddy.yaml" | sed -n '/^apiVersion/,$p' > "$T/caddy.yaml"
  attendu "pipeline caddy : variables restantes" "$(grep -cE '@[A-Z_]+@' "$T/caddy.yaml" || true)" 0
  attendu "pipeline caddy : références par digest" "$(grep -cE "value: $REG/[a-z0-9/-]+@sha256:[0-9a-f]{64}$" "$T/caddy.yaml")" 5
}
etape_temoin_caddy() { # sans clé : les contrôles de signer-caddy, joués sur une tâche déjà signée et publiée (prefetch-deb de noble)
  local d=$h/../16-matrice-complete/ubuntu2404/taches a
  a=$(sed -n 's/^BUNDLE POUSSÉ prefetch-deb : .*@//p' "$h/../16-matrice-complete/resultats/u24-t2-bundles-taches.log")
  attendu "témoin : signature" "$(verifiec tache "$d/prefetch-deb.signee.yaml")" acceptée
  attendu "témoin : contenu signé = copie" "$(egal norme "$d/prefetch-deb.signee.yaml" "$d/prefetch-deb.yaml")" égal
  attendu "témoin : bundle recalculé = bundle publié" "$(zj "$d/prefetch-deb.signee.yaml" tekton/tasks/prefetch-deb)" "$a"
}
etape_signer_caddy() {
  local x
  accord; rendre
  for x in preparer-entrees construire-image; do attendu "C2-1 $x : fichier essayé en pod" "$(sha "$T/$x.yaml")" "${FSHA[$x]}"; done
  signer_un preparer-entrees "$T/preparer-entrees.yaml" 'sur un autre commit' 'sur ce commit'
  signer_un construire-image "$T/construire-image.yaml" 'nobadger,nomysql,nopgx' 'nobadger'
  rendre_caddy
  signer_un caddy "$T/caddy.yaml" "$VERSION" v2.4.0
}
pousser_un() { # nom : deux poussées sous l'étiquette, digest prédit exigé, autres étiquettes inchangées
  local d p s a b; d=$(depot_de "$1"); p=$(lire "predit-$1"); s=$(signee "$1")
  attendu "$1 : fichier signé" "$(suivi_git "$s")" "suivi et égal à HEAD"
  etiquettes "$d" "$T/$1.avant"; sed "s#^#  $d : #" "$T/$1.avant"
  attendu "C2-2 $d:$ETIQ absente" "$(grep -c "^$ETIQ " "$T/$1.avant" || true)" 0
  a=$(bundle "$s" "$d" "$ETIQ"); attendu "$1 : bundle poussé = digest prédit" "$a" "$p"
  b=$(bundle "$s" "$d" "$ETIQ"); mesure "$1 : seconde poussée, même digest" "$b" "$a"
  etiquettes "$d" "$T/$1.apres"
  mesure "C2-2 $d : étiquettes = avant + $ETIQ" "$(cmp -s <({ cat "$T/$1.avant"; echo "$ETIQ $a"; } | sort) "$T/$1.apres" && echo égal || echo différent)" égal
  echo "BUNDLE POUSSÉ $1 : $REG/$d@$a"
}
etape_publier_caddy() {
  local x
  accord
  trap ': > "$T/auth/docker/config.json"' EXIT   # identifiant effacé même après un échec
  (umask 077 && mkdir -p "$T/auth/docker"); auth_zot "$T/auth/docker/config.json"
  for x in preparer-entrees construire-image caddy; do pousser_un "$x"; done
  : > "$T/auth/docker/config.json"
}
declaree() { # dépôt, commit et recette : lus dans la déclaration approuvée (version enregistrée dans git), jamais dans ce script
  local s r p
  unset SOURCE COMMIT
  cd "$repo"
  s=$(python3 -I "$h/applications.py" source caddy) || { echo "KO   déclaration de caddy refusée ou absente" >&2; exit 1; }
  r=$(python3 -I "$h/applications.py" recette caddy image) || { echo "KO   recette de caddy refusée ou absente" >&2; exit 1; }
  SOURCE=$(jq -r '.git.url' <<< "$s"); COMMIT=$(jq -r '.git.revision' <<< "$s")
  echo "déclaration : applications/caddy.json, sha256 $(sha "$h/applications/caddy.json"), enregistrée par $(git log -1 --format='%h le %cI' -- "$h/applications/caddy.json")"
  echo "source déclarée : $SOURCE@$COMMIT ; recette déclarée : construire-image@$r"
  p=$(signee caddy)
  attendu "pipeline caddy : fichier signé" "$(suivi_git "$p")" "suivi et égal à HEAD"
  attendu "pipeline caddy : signature vérifiée par la clé publique des tâches" "$(verifiec caddy "$p")" acceptée
  attendu "pipeline caddy : bundle recalculé = bundle publié" "$(zj "$p" tekton/pipelines/caddy)" "$(sed -n 's/^BUNDLE POUSSÉ caddy : .*@//p' "$RES/caddy-plateforme-publier-caddy.log")"
  attendu "pipeline caddy : bundle gardé = bundle publié" "$(lire predit-caddy)" "$(sed -n 's/^BUNDLE POUSSÉ caddy : .*@//p' "$RES/caddy-plateforme-publier-caddy.log")"
  attendu "tâche de construction de la pipeline = recette déclarée" \
    "$(yq '.spec.tasks[] | select(.name == "construire") | .taskRef.params[] | select(.name == "bundle") | .value' "$p")" "$REG/tekton/tasks/construire-image@$r"
  attendu "dépôt de publication de la pipeline" "$(yq '.spec.tasks[] | select(.name == "publier") | .params[] | select(.name == "image") | .value' "$p")" "$IMAGE"
  BU=$(yq '.spec.tasks[] | select(.name == "preparer") | .params[] | select(.name == "builder") | .value' "$p")   # image de build : celle de la pipeline signée
  attendu "image de build de la pipeline, épinglée" "$(grep -cE "^$REG/[a-z0-9/-]+@sha256:[0-9a-f]{64}$" <<< "$BU")" 1
}
pr_caddy() { # PipelineRun de caddy dans $T/pr-caddy.json, depuis SOURCE et COMMIT
  PR=$PRC; pr_json "$REG/tekton/pipelines/caddy@$(lire predit-caddy)"
  jq '(.spec.pipelineRef.params[] | select(.name == "name") | .value) = "caddy"
    | .spec.taskRunSpecs = [{pipelineTaskName: "construire", podTemplate: (.spec.taskRunTemplate.podTemplate + {runtimeClassName: "kata"})}]' "$T/pr.json" > "$T/pr-caddy.json"
  jq -c '.spec | {pipelineRef: [.pipelineRef.params[].value], params, kata: .taskRunSpecs[0].podTemplate.runtimeClassName}' "$T/pr-caddy.json"
}
etape_construire_sec() { declaree; pr_caddy; echo "$PRC : rendu, rien de créé"; }
etape_construire() {
  local r uid d t p x hb n a0 u1
  accord; declaree
  attendu "bundle de la pipeline servi" "$(present "tekton/pipelines/caddy:$ETIQ")" "$(lire predit-caddy)"
  attendu "publier-image servie" "$(present "$R_PI")" "${R_PI#*@}"
  attendu "fermeture servie" "$(present "${FERMETURE#"$REG"/}")" "${FERMETURE#*@}"
  echo "builds/caddy@${IMAGE_HOTE:7:8} avant : $(present "builds/caddy@$IMAGE_HOTE")"
  a0=$(couches builds/caddy "$IMAGE_HOTE" att); echo "couches .att avant : $a0"   # constructions précédentes de la même image
  pr_caddy
  attendu "$PRC absent" "$(kc get pipelinerun -n "$NS" "$PRC" --ignore-not-found -o name)" ""
  kc create --dry-run=server -f "$T/pr-caddy.json" > /dev/null || { echo "KO   dry-run serveur refusé" >&2; exit 1; }; echo "OK   dry-run serveur admis"
  BESOIN_MO=600; IMAGES=("$IMG_PF" "$(yq '.spec.steps[0].image' "$(signee construire-image)")"); gardes
  kc create -f "$T/pr-caddy.json" > /dev/null
  set +e
  uid=$(kc get pipelinerun -n "$NS" "$PRC" -o jsonpath='{.metadata.uid}'); echo "$PRC créé à $(date -u +%FT%TZ), uid $uid"
  r=$(fin_pr); mesure "C2-3 $PRC" "$r" "True|Succeeded"
  : > "$T/pods"
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PRC" -o jsonpath='{.items[*].metadata.name}'); do
    p=$(kc get taskrun -n "$NS" "$t" -o jsonpath='{.status.podName}'); echo "$p" >> "$T/pods"
    kc logs -n "$NS" "$p" --all-containers > "$T/$t.log" 2>&1
    echo "### $t : $(kc get taskrun -n "$NS" "$t" -o json | jq -r '"\(.status.conditions[0].reason), \((.status.completionTime // "1970-01-01T00:00:00Z" | fromdate) - (.status.startTime | fromdate)) s"'), runtimeClassName « $(kc get pod -n "$NS" "$p" -o jsonpath='{.spec.runtimeClassName}') »"
    grep -E '^(version|git version|fermeture|invité|entrees|construction|publiée)|ERROR|error|no space' "$T/$t.log" | grep -v fsverity | tail -8 | cut -c1-260 | sed 's/^/     /'
    [ "$t" != "$PRC-construire" ] || mesure "C2-3 construction sous Kata" "$(kc get pod -n "$NS" "$p" -o jsonpath='{.spec.runtimeClassName}')" kata
  done
  [ "$ECARTS" = 0 ] || { echo "KO   construction en échec : arrêt" >&2; exit 1; }
  garder pods-caddy "$(paste -sd' ' "$T/pods")"; garder pr-caddy "$PRC"
  d=$(kc get pipelinerun -n "$NS" "$PRC" -o json | jq -r '.status.results[]? | select(.name == "IMAGE_DIGEST") | .value')
  mesure "C2-4 image publiée" "$d" "$IMAGE_HOTE"; echo "IMAGE : $IMAGE@$d"
  mesure "C2-4 image relue en anonyme" "$(present "builds/caddy@$d")" "$d"
  mesure "C2-5 PipelineRun signé par Chains" "$(signe pipelinerun "$PRC")" true
  for _ in $(seq 24); do [ "$(couches builds/caddy "$d" att)" -ge $((a0 + 2)) ] 2> /dev/null && break; sleep 5; done
  n=$(couches builds/caddy "$d" att); echo "couches .att : $n ; .sig : $(couches builds/caddy "$d" sig)"
  mesure "deux couches .att de plus, aucune perdue" "$n" "$((a0 + 2))"
  mesure "C2-5 enveloppes toutes vérifiées par la clé de Chains" "$(enveloppes "$CLE_CHAINS" "builds/caddy@$d" "$T/prov.jsonl")" "$n"
  mesure "C2-5 clé des tâches refusée" "$(enveloppes "$PUB" "builds/caddy@$d" "$T/autre.jsonl")" refusée
  jq -c --arg u "$uid" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/prov.jsonl" > "$T/prov.json"
  mesure "C2-5 enveloppe de ce PipelineRun" "$(grep -c . "$T/prov.json")" 1
  mesure "C2-5 sujet" "$(jq -r '[.subject[] | .name + "@sha256:" + .digest.sha256] | join(" ")' "$T/prov.json")" "$IMAGE@$d"
  if [ "$PRC" != c2-caddy-1 ]; then
    u1=$(sed -n 's/^c2-caddy-1 créé à [^ ]*, uid \([0-9a-f-]\{36\}\)$/\1/p' "$RES/caddy-plateforme-construire.log")
    mesure "provenance de c2-caddy-1 toujours en place" "$(jq -r --arg u "$u1" 'select(.predicate.runDetails.metadata.invocationId == $u) | .predicate.runDetails.metadata.invocationId' "$T/prov.jsonl")" "$u1"
    mesure "construction commencée après l'enregistrement de la déclaration" "$(jq -r --argjson d "$(git log -1 --format=%ct -- "$h/applications/caddy.json")" '(.predicate.runDetails.metadata.startedOn | fromdate) > $d' "$T/prov.json")" true
  fi
  dep() { jq -r --arg u "$1" '[.predicate.buildDefinition.resolvedDependencies[] | select(.uri == $u) | .digest | to_entries[] | .key + ":" + .value] | unique | join(" ")' "$T/prov.json"; }
  mesure "C2-5 source et commit" "$(dep "git+$SOURCE")" "sha1:$COMMIT"
  mesure "C2-5 fermeture" "$(dep "oci://${FERMETURE%@*}")" "${FERMETURE#*@}"
  mesure "C2-5 image de build" "$(dep "oci://${BU%@*}")" "${BU#*@}"
  mesure "C2-5 pipeline" "$(dep "$REG/tekton/pipelines/caddy")" "$(lire predit-caddy)"
  for x in preparer-entrees construire-image; do mesure "C2-5 tâche $x" "$(dep "$REG/tekton/tasks/$x")" "$(lire "predit-$x")"; done
  mesure "C2-5 tâche publier-image" "$(dep "$REG/${R_PI%@*}")" "${R_PI#*@}"
  mesure "C2-5 Kata dans le TaskRun signé" "$(jq -r '.predicate.buildDefinition.resolvedDependencies[] | select(.name == "pipelineTask" and .content) | .content | @base64d | fromjson
    | select(.metadata.labels["tekton.dev/pipelineTask"] == "construire") | .spec.podTemplate.runtimeClassName // "-"' "$T/prov.json")" kata
  for _ in $(seq 24); do hb=$(referrers "$d"); [ "$hb" != illisible ] && [ "$hb" -ge "$n" ] && break; sleep 15; done
  mesure "C2-5 horodatages, au moins autant que d'attestations ($hb pour $n)" "$([[ $hb =~ ^[0-9]+$ ]] && [ "$hb" -ge "$n" ] && echo oui || echo non)" oui
}
etape_grafana_caddy() {
  local p n
  accord; sleep 60
  for p in $(lire pods-caddy); do n=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$p\"}[3h]))"); mesure "journal de $p dans Loki ($n lignes)" "$([ "$n" != illisible ] && [ "$n" -gt 0 ] && echo oui || echo non)" oui; done
  DEPOT=builds/caddy; DEBUT_FENETRE=$(( $(date -u +%s) - 10800 )); n=$(audit); mesure "audit de Zot sur $DEPOT ($n lignes)" "$([ "$n" != illisible ] && [ "$n" -gt 0 ] && echo oui || echo non)" oui
  p=$(lire pr-caddy); n=$(nombre loki "sum(count_over_time({source=\"evenements-k8s\"} |= \"$p\" [3h]))"); mesure "événements de $p ($n lignes)" "$([ "$n" != illisible ] && [ "$n" -gt 0 ] && echo oui || echo non)" oui
}
etape_vm_arreter() {
  local x t0=$SECONDS l
  accord
  l=$(paste -sd' ' "$TV/vm-demarrees"); echo "avant : $(etat_vm)"
  for x in $l; do ! vm_active "$x" || { v shutdown "$x" > /dev/null; echo "$x : arrêt demandé à $(date -u +%FT%TZ)"; }; done
  for x in $l; do while vm_active "$x" && [ $((SECONDS - t0)) -lt 600 ]; do sleep 3; done; mesure "$x" "$(vm_active "$x" && echo allumée || echo éteinte)" éteinte; done
  echo "après : $(etat_vm) ; $((SECONDS - t0)) s"
  mv "$TV" "$C21/c1-vm-arretees-$(date -u +%Y%m%dT%H%M%SZ)"
}

e=${1:-}
case $e in sec|signer|vm-demarrer|alloy|reprise|publier|prefetch|essai|grafana|nettoyage|vm-arreter|temoin-caddy|signer-caddy|publier-caddy|construire-sec|construire|grafana-caddy) ;; *) echo "étape inconnue" >&2; exit 2 ;; esac
j=$RES/caddy-plateforme-$e${PASSAGE:+-passage$PASSAGE}.log
[ ! -e "$j" ] && [ ! -e "$T" ] || { echo "journal ou dossier de travail déjà présent : $j ; PASSAGE=N pour une reprise" >&2; exit 1; }
mkdir -p "$T/anonyme"; echo '{}' > "$T/anonyme/config.json"
extraire "$T/fonctions.sh" $FONCTIONS
. "$T/fonctions.sh"
{ set -e
  echo "# caddy-plateforme.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_${e//-/_}"; sans_ecart "la fin"; echo "# fin de l'étape $e : $(date -u +%FT%TZ)"; } 2>&1 | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" \
  | sed -u "s#${REG_HOTE%:*}#[adresse du registre]#g" | sed -u -E 's#192\.168\.[0-9]+\.[0-9]+#[adresse privée]#g' | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
exit "${PIPESTATUS[0]}"
