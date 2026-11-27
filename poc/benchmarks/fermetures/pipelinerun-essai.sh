#!/usr/bin/env bash
# Fermetures sans Hermeto (branche claude/argo-l3, 27/11/2026) : PipelineRun d'essai de la pipeline prefetch-sample-app signée,
# tirée de son bundle tekton/pipelines/prefetch-sample-app:sans-hermeto (sha256:5820e5e7, poussé le 27/11 par bundle-pipeline.sh,
# accord « J'autorise (Recommandé) »). Ordre décidé par le propriétaire (17164cdf) : pipeline, PipelineRun d'essai, puis liste
# revue sur la branche principale, chacun sur accord. Le run est rendu comme pr_f2 de la brique 03 (prefetch.sh l. 271 à 279) :
# gabarit sample-app en service (declencheurs), bundle remplacé, paramètres commit et depot, workspace sortie en volumeClaimTemplate
# de 1Gi, taskRunSpecs ôté. Nom hors du motif des lanceurs (<gabarit>-<commit>), aucun label ajouté, jamais de purge : arrêt si le
# nom existe. Rien n'est signé ici, aucune clé ni aucun mot de passe n'est lu ; la liste revue n'est pas touchée.
# Écrivains définitifs dans Zot pendant un essai (relevé du 27/11) : publier-fermeture (poc-fermetures, builds/fermetures/essai),
# Chains (poc-build, tags .sig et .att de la fermeture), le CronJob horodatage (poc-horodatage, horodatage/bundles, PREFIXES=builds).
#   releve      lecture seule : contenu signé dans Zot (bundles, couche de la pipeline vérifiée par taches.pub, images des tâches,
#               ConfigMap du code), commit dans Forgejo, nom libre, admission et vérification (tekton-references, VerificationPolicy,
#               drapeaux, VAP des contrôleurs, politiques de pods sur les volumes), Chains et OpenBao, sujets RBAC des runs, lecteurs de
#               la liste par le contenu, route de la porte (trusted_tasks), pipelines de construction en service, lanceurs et
#               horodatage, exportateur des KPI déployé, état de builds/fermetures/essai et de horodatage/bundles, précédent f2
#               (conditions, labels des pods, .sig, .att, provenance, horodatage, audit de Zot), activité du cluster
#   repetition  le relevé, puis le PipelineRun rendu et jugé en --dry-run=server (webhooks de Tekton et de Kyverno), avec un témoin
#               refusé (bundle par tag, compté par Kyverno) ; rien n'est créé. Le dry-run ne couvre ni la résolution des bundles, ni la
#               vérification par Trusted Resources, ni l'admission des pods, ni Chains, ni l'horodatage ; les contrôles d'après sur Zot
#               et Loki (apres_zot) sont répétés en lecture seule sur f2 (deux runs, fermeture 74c265e7)
#   essai       SUR ACCORD NOMMÉ du propriétaire (ACCORD, recopié au journal) : la répétition dans le même passage, puis, si elle
#               tient (0 écart), garde (nom libre, aucune signature ni horodatage de la fermeture prévue), création, attente de la
#               fin (900 s), contrôles d'après : run et TaskRuns, TrustedResourcesVerified, résultats, Chains, provenance vérifiée,
#               horodatage, audit de Zot dans Loki, objets en service inchangés, ce qui reste dans builds (rien n'est nettoyé)
# Usage (dossier fermetures) : [ACCORD='<réponse>'] bash pipelinerun-essai.sh releve|repetition|essai   (journal : lanceur du brouillon)
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
O=$HOME/.cache/supply-chain-poc/08
P=$O/pki
PUB_TACHES=$P/taches.pub
REG_HOTE=192.168.161.13:5000                  # Zot depuis le poste (commun.sh l. 11)
REG=sc-stockage.poc.test:5000                 # Zot depuis les nœuds et les pods
SSH_OPTS=(-i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10)
M=claude/focused-fermi-ul5y20
TAG=sans-hermeto
NOM_RUN=sans-hermeto-prefetch-1
RENDU=f45e5d8d73ea03df                        # empreinte (jq -S) du PipelineRun rendu, objet de l'accord (pipelinerun-essai-repetition-1)
IMAGES_DEPS="oci://sc-stockage.poc.test:5000/plateforme/outils-horodatage@sha256:c7bebae2bd33e57792988b8ba215536dd9360a9871ec0bdf807ee94d4c1f4ca0 oci://sc-stockage.poc.test:5000/plateforme/outils-prefetch@sha256:68e0ae705de5a8f993f168d8252b3218d7d3ed76e704cf24d4414006aea7b8cc"
DEPOT_PIPELINE=tekton/pipelines/prefetch-sample-app
BUNDLE=sha256:5820e5e7db551158a41b22cc39c32fd7924a9bdbe6724b5f0ef78aee621e4597
TACHE_PREFETCH=sha256:cdcd0efbf44da8221d4689fff8decdda8feafa44d2920a4dc43aa33ae004e550
TACHE_PUBLIER=sha256:da8ba68af547e706d5d7b7ecff44b534d21b95f2dab44106556c6ba56b88660e
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f   # TETE_J2 (prefetch.sh l. 48), tête de main mesurée le 27/11
DEPOT_GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
DEPOT_FERMETURE=builds/fermetures/essai
FERMETURE=sha256:51a822e62ef19c9ab476f3de6ce50651c8837afe004e7537fc1f286151491235   # pod d'essai 2 (26/11), même code et même commit
CONFIGMAP=fermer-49f060449a                   # code 2c396824, monté par prefetch-gomod v3
PVC_POD=essai-prefetch-gomod-sortie           # PVC des pods d'essai, gardé, non lu par le run
F2_RUN=f2-prefetch-1
F2_FERMETURE=sha256:74c265e703fb1ab823b64ac7d62c31c73b5e426895a15d54c57670bdfbffbcdd
BUNDLE_F2=sha256:17aff5814716d6eedbecc620389298dce057168980362a0e77d7c99398528a7e
TACHE_F2_PREFETCH=sha256:5e7e5662e6e9bdc306e30b41300f1253e52c3cc5f5323d61380d4d265111cd0c
TACHE_F2_PUBLIER=sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135
BUILDER_ID=https://supply-chain.example/builders/tekton-chains@v1
TAGS_AVANT="tekton/tasks/prefetch-gomod:f2|sha256:5e7e5662e6e9bdc306e30b41300f1253e52c3cc5f5323d61380d4d265111cd0c
tekton/tasks/prefetch-gomod:s4b|sha256:170bef538a89e585326a64618a443460e88d663b2d3a761b535daf531bafa00f
tekton/tasks/prefetch-gomod:sans-hermeto|$TACHE_PREFETCH
tekton/tasks/publier-fermeture:f2|sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135
tekton/tasks/publier-fermeture:sans-hermeto|$TACHE_PUBLIER
tekton/pipelines/prefetch-sample-app:f2|sha256:17aff5814716d6eedbecc620389298dce057168980362a0e77d7c99398528a7e
tekton/pipelines/prefetch-sample-app:sans-hermeto|$BUNDLE"
# sujets des liaisons RBAC qui donnent un droit sur pipelineruns ou taskruns (pipelinerun-essai-sonde-1)
SUJETS="Group:-/operateurs Group:-/system:masters ServiceAccount:declencheurs/el-forgejo ServiceAccount:declencheurs/rattrapage ServiceAccount:declencheurs/rattrapage-deb ServiceAccount:kube-system/generic-garbage-collector ServiceAccount:kube-system/namespace-controller ServiceAccount:kube-system/resourcequota-controller ServiceAccount:kyverno/kyverno-admission-controller ServiceAccount:kyverno/kyverno-background-controller ServiceAccount:kyverno/kyverno-reports-controller ServiceAccount:tekton-chains/tekton-chains-controller ServiceAccount:tekton-pipelines/tekton-events-controller ServiceAccount:tekton-pipelines/tekton-pipelines-controller User:-/system:kube-controller-manager"
CHAINS_ATTENDU="artifacts.oci.format=simplesigning artifacts.oci.signer=kms artifacts.oci.storage=oci artifacts.pipelinerun.enable-deep-inspection=true artifacts.pipelinerun.format=slsa/v2alpha4 artifacts.pipelinerun.signer=kms artifacts.pipelinerun.storage=oci artifacts.taskrun.format=slsa/v2alpha4 artifacts.taskrun.signer=kms artifacts.taskrun.storage=oci builddefinition.buildtype=https://tekton.dev/chains/v2/slsa-tekton builder.id=$BUILDER_ID storage.oci.encoding-format=dsse transparency.enabled=false"
KPI=/usr/local/lib/kpi/metrics_exporter.py
KPI_SHA=fc0b8e0dc63bdb4f                      # exportateur déployé (genre() corrigé, 26/11), relu par pipelinerun-essai-sonde-5
LIBRE_MIN=2147483648                          # octets libres sur / de sc-build (PVC local-path du run)
DEPUIS=2026-11-27T09:00:00Z

N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; echo "## bilan : $N cas, $KO écart(s)"; exit 1; }
k() { kubectl "$@" < /dev/null; }
anonyme() { DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$P/ca-poc.crt "$@" < /dev/null; }
s() { ssh "${SSH_OPTS[@]}" "poc@$1" "$2" < /dev/null; }
digest_de() { # référence : digest (lecture anonyme) ; « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls (bundle-pipeline.sh)
  local rc=0
  anonyme crane digest "$REG_HOTE/$1" > "$W/crane.out" 2> "$W/crane.err" || rc=$?
  if [ "$rc" = 0 ]; then cat "$W/crane.out"
  elif grep -qE 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$W/crane.err"; then echo absent
  else echo "non concluant : $(grep -v 'falling back on GET' "$W/crane.err" | head -c 160 | tr '\n' ' ')"; fi
}
couche() { # dépôt@digest dossier : unique couche d'un bundle, dépliée (relire de pipeline.sh) ; nombre de couches
  local l
  rm -rf "$2" && mkdir -p "$2"
  anonyme crane manifest "$REG_HOTE/$1" > "$2.manifeste" || { echo illisible; return; }
  l=$(jq -r 'if (.layers | length) == 1 then .layers[0].digest else "couches" end' "$2.manifeste")
  anonyme crane blob "$REG_HOTE/${1%@*}@$l" > "$2.couche" && tar -xzf "$2.couche" -C "$2" 2> /dev/null
  jq '.layers | length' "$2.manifeste"
}
porte_hash() { k get cm -n porte porte -o json | jq -j '.data["taches.yml"]' | sha256sum | cut -c1-16; }
liste() { k get cm -n porte porte -o json | jq -j '.data["taches.yml"]'; }
runs_depuis() { # instant : PipelineRuns de builds créés depuis, label de déclencheur et gestionnaires (bundle-pipeline.sh)
  k get pipelinerun -n builds -o json --show-managed-fields | jq -r --arg t "$1" '[.items[] | select(.metadata.creationTimestamp >= $t)
    | "\(.metadata.name) (\(.metadata.creationTimestamp), \(.status.conditions[0].reason // "-"), déclencheur \(.metadata.labels["poc.test/declencheur"] // "-"), gestionnaires \([.metadata.managedFields[]? | select(.subresource == null) | .manager] | unique | join(",")), pipeline \(.metadata.labels["tekton.dev/pipeline"] // "-"))"]
    | if length == 0 then "aucun" else join(" ; ") end'
}
taskruns_en_cours() { k get taskrun -n builds -o json | jq -r '[.items[] | select((.status.completionTime // "") == "") | .metadata.name] | if length == 0 then "aucune" else join(",") end'; }
audit_zot() { # motif debut(epoch) [fin(epoch)] : écritures du journal d'audit de Zot dans Loki, client de contrôle de la 19b
  local fin=()
  [ -n "${3:-}" ] && fin=(--data-urlencode "end=$3")
  curl -sS --cacert "$P/ca-poc.crt" --cert "$P/controle.crt" --key "$O/secrets/controle.key" -G \
    "https://192.168.161.13:3100/loki/api/v1/query_range" --data-urlencode "query={source=\"audit-zot\"} |= \"$1\"" \
    --data-urlencode "start=$2" "${fin[@]}" --data-urlencode "limit=1000" < /dev/null \
    | jq -r '.data.result[]?.values[]? | .[1] | fromjson? | select(.action != "GET" and .action != "HEAD") | "\(.time) \(.subject) \(.action) \(.object | sub("/blobs/uploads/[^?]*"; "/blobs/uploads/…")) \(.status)"' | sort
}
resume_audit() { # lignes d'audit : « n écriture(s) ; sujets ; PUT de manifeste par sujet »
  echo "$(grep -c . <<< "$1") écriture(s) ; sujets $(awk 'NF {print $2}' <<< "$1" | sort -u | paste -sd' ' -) ; PUT de manifeste $(grep ' PUT .*/manifests/' <<< "$1" | awk '{print $2}' | sort | uniq -c | awk '{print $2 "=" $1}' | paste -sd' ' -)"
}
etiquettes() { anonyme crane ls "$REG_HOTE/horodatage/bundles" 2> /dev/null | grep -c "^${1#sha256:}-"; }
tags_sig_att() { anonyme crane ls "$REG_HOTE/$1" 2> /dev/null | grep -cE "^sha256-${2#sha256:}\.(sig|att)$"; }
couches_de() { anonyme crane manifest "$REG_HOTE/$1:sha256-${2#sha256:}.$3" 2> /dev/null | jq '.layers | length' 2> /dev/null || echo absent; }
enonces() { # dépôt digest : un énoncé par couche du .att (JSON par ligne), sans vérification
  anonyme crane manifest "$REG_HOTE/$1:sha256-${2#sha256:}.att" | jq -r '.layers[].digest' | while read -r c; do
    anonyme crane blob "$REG_HOTE/$1@$c" | jq -c '.payload | @base64d | fromjson'
  done
}
deps() { # énoncé (JSON) : dépendances résolues, une par ligne « nom uri digest »
  jq -r '.predicate.buildDefinition.resolvedDependencies[] | "\(.name // "-") \(.uri // "-") \(.digest // {} | to_entries | map(.key + ":" + .value) | join(","))"' <<< "$1" | sort
}
prom() { s 192.168.161.13 "curl -s -G http://127.0.0.1:9090/api/v1/query --data-urlencode 'query=$1'"; }   # Prometheus (observabilite.sh l. 191)
alertes() { prom ALERTS | jq -r '.data.result[]? | select(.metric.alertstate == "firing") | .metric.alertname' | sort -u; }
refus_kyverno() { prom 'sum(kyverno_admission_requests_total{request_allowed="false"})' | jq -r '.data.result[0].value[1] // "-"'; }   # dry-run compris (sonde 8)
invocation() { jq -r '.predicate.runDetails.metadata.invocationID // .predicate.runDetails.metadata.invocationId // "-"' <<< "$1"; }
enonce_de() { # fichier uid : énoncé dont l'invocation est uid (un énoncé de TaskRun cite aussi l'uid de son PipelineRun : relevé 1)
  jq -c --arg u "$2" 'select((.predicate.runDetails.metadata.invocationID // .predicate.runDetails.metadata.invocationId) == $u)' "$1" | head -1
}

releve() {
  local x b l o t u n e j
  echo "# relevé avant le PipelineRun d'essai, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
  echo "## outils du poste"
  for o in kubectl crane cosign tkn jq curl; do echo "     $o : $(command -v "$o" || echo ABSENT)"; done
  echo "     cosign : $(cosign version 2>&1 | grep -m1 GitVersion | tr -s ' ')"
  echo "## contenu signé dans Zot (lecture anonyme)"
  while IFS='|' read -r l x; do attendu "tag en service : $l" "$(digest_de "$l")" "$x"; done <<< "$TAGS_AVANT"
  n=$(couche "$DEPOT_PIPELINE@$BUNDLE" "$W/pipeline")
  attendu "bundle de la pipeline : couches, fichier" "$n $(ls "$W/pipeline" | paste -sd' ' -)" "1 prefetch-sample-app"
  attendu "couche de la pipeline vérifiée par taches.pub (tkn pipeline verify)" "$(tkn pipeline verify "$W/pipeline/prefetch-sample-app" -K "$PUB_TACHES" < /dev/null > "$W/verif.out" 2>&1 && echo acceptée || echo refusée)" acceptée
  attendu "tâches épinglées par la pipeline" "$(grep -oE 'tekton/tasks/[a-z-]+@sha256:[0-9a-f]{12}' "$W/pipeline/prefetch-sample-app" | sort | paste -sd' ' -)" "tekton/tasks/prefetch-gomod@${TACHE_PREFETCH:0:19} tekton/tasks/publier-fermeture@${TACHE_PUBLIER:0:19}"
  attendu "dépôt de la fermeture fixé par la pipeline" "$(grep -oE "$REG/builds/fermetures/[a-z0-9-]+" "$W/pipeline/prefetch-sample-app" | sort -u)" "$REG/$DEPOT_FERMETURE"
  couche "tekton/tasks/prefetch-gomod@$TACHE_PREFETCH" "$W/t1" > /dev/null
  couche "tekton/tasks/publier-fermeture@$TACHE_PUBLIER" "$W/t2" > /dev/null
  attendu "ConfigMap du code citée par prefetch-gomod v3" "$(grep -c "$CONFIGMAP" "$W"/t1/* | awk -F: '{s += $NF} END {print (s > 0) ? "citée" : "absente"}')" citée
  cat "$W"/t1/* "$W"/t2/* | grep -oE "$REG/[a-z0-9/._-]+@sha256:[0-9a-f]{64}" | sort -u > "$W/images.txt"
  echo "     images citées par les deux tâches : $(grep -c . "$W/images.txt")"
  while read -r x; do
    e=${x##*@}
    attendu "image d'une tâche présente dans Zot : ${x#$REG/}" "$(digest_de "${x#$REG/}")" "$e"
  done < "$W/images.txt"
  attendu "ConfigMap builds/$CONFIGMAP : immuable" "$(k get cm -n builds "$CONFIGMAP" -o jsonpath='{.immutable}')" true
  echo "     ConfigMap builds/$CONFIGMAP : resourceVersion $(k get cm -n builds "$CONFIGMAP" -o jsonpath='{.metadata.resourceVersion}') ; PVC $PVC_POD : uid $(k get pvc -n builds "$PVC_POD" -o jsonpath='{.metadata.uid}')"
  echo "## Forgejo (lecture anonyme)"
  attendu "commit $COMMIT dans workspace/sample-app" "$(curl -s -o /dev/null -w '%{http_code}' --cacert "$P/ca-poc.crt" "https://192.168.161.13:3000/api/v1/repos/workspace/sample-app/git/commits/$COMMIT")" 200
  echo "     tête de main : $(curl -s --cacert "$P/ca-poc.crt" https://192.168.161.13:3000/api/v1/repos/workspace/sample-app/branches/main | jq -r '.commit.id // "-"')"

  echo "## nom du run et runs qui citent le bundle"
  attendu "PipelineRun $NOM_RUN" "$(k get pipelinerun -n builds "$NOM_RUN" -o name 2> /dev/null | grep -c .)" 0
  attendu "nom hors du motif des lanceurs (sample-app ou sample-app-deb, puis commit)" "$(grep -cE '^(sample-app|sample-app-deb)-[0-9a-f]{40}$' <<< "$NOM_RUN")" 0
  attendu "PipelineRuns qui citent ${BUNDLE:7:12} ou le tag $TAG de la pipeline" "$(k get pipelineruns -n builds -o json | jq --arg d "${BUNDLE#sha256:}" --arg t "prefetch-sample-app:$TAG" '[.items[] | select(tostring | contains($d) or contains($t))] | length')" 0

  echo "## admission et vérification (objets déployés)"
  attendu "tekton-references : actions, ressources" "$(k get validatingpolicies.policies.kyverno.io tekton-references -o json | jq -r '"\(.spec.validationActions | join(",")) \([.spec.matchConstraints.resourceRules[].resources[]] | sort | join(","))"')" "Deny pipelineruns,taskruns"
  attendu "VerificationPolicy builds/taches-plateforme : mode, motif" "$(k get verificationpolicies.tekton.dev -n builds taches-plateforme -o json | jq -r '"\(.spec.mode) \([.spec.resources[].pattern] | join(" "))"')" 'enforce sc-stockage\.poc\.test:5000/tekton/(tasks|pipelines)/[a-z0-9-]+'
  attendu "clé de taches-plateforme = taches.pub" "$(k get verificationpolicies.tekton.dev -n builds taches-plateforme -o json | jq -r '.spec.authorities[0].key.data' | openssl pkey -pubin -outform DER 2> /dev/null | sha256sum | cut -c1-16)" "$(openssl pkey -pubin -in "$PUB_TACHES" -outform DER 2> /dev/null | sha256sum | cut -c1-16)"
  attendu "VerificationPolicies (toutes)" "$(k get verificationpolicies.tekton.dev -A -o name | grep -c .)" 1
  attendu "drapeaux de Pipelines" "$(k get cm -n tekton-pipelines feature-flags -o json | jq -r '"\(.data["trusted-resources-verification-no-match-policy"]) \(.data["disable-inline-spec"])"')" "fail pipeline,pipelinerun,taskrun"
  attendu "VAP tekton-controleurs-builds : validations" "$(k get validatingadmissionpolicies tekton-controleurs-builds -o json | jq -r '[.spec.validations[].expression] | join(" ; ")')" "request.namespace == 'builds'"
  attendu "politiques de pods dont une expression cite volume ou configMap" "$(k get validatingpolicies.policies.kyverno.io -o json | jq -r '[.items[] | select([.spec.matchConstraints.resourceRules[]?.resources[]?] | index("pods")) | select([(.spec.validations // [])[], (.spec.variables // [])[] | .expression] | any(test("volume|configMap"))) | .metadata.name] | join(",")')" "pods-isolation,zone-build"
  echo "     (pods-isolation : aucun hostPath ; zone-build : aucun jeton de compte projeté ; un volume ConfigMap n'est refusé par aucune, prédit par lecture)"
  echo "## Chains et OpenBao"
  attendu "réglage de Chains (hors signers.*)" "$(k get cm -n tekton-chains chains-config -o json | jq -r '.data | to_entries | map(select(.key | startswith("signers.") | not)) | map("\(.key)=\(.value)") | sort | join(" ")')" "$CHAINS_ATTENDU"
  attendu "OpenBao prêt" "$(k get pods -n openbao -o json | jq -r '[.items[].status.containerStatuses[]?.ready] | all')" true
  attendu "dernier PipelineRun de builds signé par Chains" "$(k get pipelineruns -n builds -o json | jq -r '.items | sort_by(.metadata.creationTimestamp) | .[-1].metadata.annotations["chains.tekton.dev/signed"] // "-"')" true

  echo "## qui agit sur les runs : sujets RBAC (pipelineruns, taskruns)"
  k get clusterroles,roles -A -o json > "$W/roles.json"
  k get clusterrolebindings,rolebindings -A -o json > "$W/liaisons.json"
  attendu "sujets des liaisons" "$(jq -r --slurpfile r "$W/roles.json" '
    [$r[0].items[] | select(any(.rules[]?; ((.apiGroups // []) | any(. == "tekton.dev" or . == "*"))
      and ((.resources // []) | any(. == "pipelineruns" or . == "taskruns" or . == "*"))))] as $roles
    | .items[] | . as $x | select(any($roles[]; .kind == $x.roleRef.kind and .metadata.name == $x.roleRef.name
        and (.kind == "ClusterRole" or .metadata.namespace == $x.metadata.namespace)))
    | $x.subjects[]? | "\(.kind):\(.namespace // "-")/\(.name)"' "$W/liaisons.json" | sort -u | paste -sd' ' -)" "$SUJETS"
  echo "     (création : el-forgejo, rattrapage, rattrapage-deb, contrôleurs de Pipelines et de Chains, system:masters ; lecture : Kyverno, événements, operateurs)"
  echo "## lecteurs de la liste, mesurés par le contenu : digests de taches.yml cités par les objets du cluster"
  liste | grep -oE 'sha256:[0-9a-f]{64}' | sort -u > "$W/digests.txt"
  echo "     digests dans taches.yml : $(wc -l < "$W/digests.txt") ; empreinte $(porte_hash)"
  x=""
  for t in configmaps validatingpolicies.policies.kyverno.io imagevalidatingpolicies.policies.kyverno.io validatingadmissionpolicies triggertemplates.triggers.tekton.dev eventlisteners.triggers.tekton.dev cronjobs jobs deployments statefulsets daemonsets pipelines.tekton.dev tasks.tekton.dev verificationpolicies.tekton.dev; do
    x="$x $(k get "$t" -A -o json 2> /dev/null | jq -c '.items[]' | grep -Ff "$W/digests.txt" | jq -r '"\(.metadata.namespace // "-")/\(.metadata.name)"')"
  done
  attendu "objets (hors runs et pods) citant un digest de la liste" "$(tr ' ' '\n' <<< "$x" | grep . | sort -u | paste -sd' ' -)" porte/porte
  attendu "données de la porte : trusted_task_rules (route des règles)" "$(liste | grep -c trusted_task_rules) $(k get cm -n porte porte -o json | jq -r '[.data[]] | join("\n")' | grep -c trusted_task_rules)" "0 0"
  echo "     trusted_tasks dans la ConfigMap porte : $(k get cm -n porte porte -o json | jq -r '[.data[]] | join("\n")' | grep -c trusted_tasks) occurrence(s) : route héritée de untrusted_task_refs (porte.rego l. 170, trusted.rego de conforma/policy l. 107 à 112)"
  for x in "$BUNDLE" "$TACHE_PREFETCH" "$TACHE_PUBLIER"; do
    attendu "${x:7:12} dans la liste déployée, puis dans celle de $M" "$(liste | grep -c "${x#sha256:}") $(git show "$M:poc/bricks/08-trust-plane/politique/porte/taches.yml" | grep -c "${x#sha256:}")" "0 0"
  done
  echo "     Jobs de l'espace porte : $(k get jobs -n porte -o name | grep -c .) ; liaisons qui donnent create sur jobs (batch), hors system: : $(jq -r --slurpfile r "$W/roles.json" '[$r[0].items[] | select(any(.rules[]?; ((.apiGroups // []) | any(. == "batch" or . == "*")) and ((.resources // []) | any(. == "jobs" or . == "*")) and ((.verbs // []) | any(. == "create" or . == "*"))))] as $roles | .items[] | . as $x | select($x.metadata.name | test("^system:") | not) | select(any($roles[]; .kind == $x.roleRef.kind and .metadata.name == $x.roleRef.name and (.kind == "ClusterRole" or .metadata.namespace == $x.metadata.namespace))) | $x.metadata.name' "$W/liaisons.json" | sort -u | paste -sd' ' -)"
  echo "## pipelines de construction en service : fermetures épinglées (bundle relu)"
  for t in $(k get triggertemplates -n declencheurs -o jsonpath='{.items[*].metadata.name}'); do
    b=$(k get triggertemplate -n declencheurs "$t" -o json | jq -r '.spec.resourcetemplates[0].spec.pipelineRef.params[] | select(.name == "bundle") | .value')
    couche "${b#$REG/}" "$W/c-$t" > /dev/null
    echo "     $t -> ${b##*/} : $(cat "$W/c-$t"/* 2> /dev/null | grep -oE 'builds/fermetures/[a-z0-9-]+@sha256:[0-9a-f]{12}' | sort -u | paste -sd' ' -)"
    attendu "$t : $DEPOT_FERMETURE cité" "$(cat "$W/c-$t"/* 2> /dev/null | grep -c "$DEPOT_FERMETURE")" 0
  done

  echo "## lanceurs et réconciliations du service"
  k get cronjobs -A -o json | jq -r '.items[] | "     \(.metadata.namespace)/\(.metadata.name) : \(.spec.schedule), suspendu \(.spec.suspend // false), dernier \(.status.lastScheduleTime // "-")"'
  attendu "rattrapage et rattrapage-deb : gabarits lus (Role)" "$(k get role -n declencheurs rattrapage rattrapage-deb -o json | jq -r '[.items[].rules[].resourceNames[]?] | sort | join(",")')" "sample-app,sample-app-deb"
  attendu "horodatage : PREFIXES, DEPOT" "$(k get cronjob -n horodatage horodatage -o json | jq -r '[.spec.jobTemplate.spec.template.spec.containers[].env[]? | select(.name == "PREFIXES" or .name == "DEPOT") | .value] | join(" ")')" "builds $REG/horodatage/bundles"
  j=$(k get jobs -n horodatage -o json | jq -r '[.items[] | select((.status.succeeded // 0) > 0)] | sort_by(.metadata.creationTimestamp) | .[-1].metadata.name // ""')
  echo "     dernier passage réussi ($j) : $(k logs -n horodatage "job/$j" -c horodater 2>&1 | grep '^FIN' | cut -c1-200)"
  echo "## exportateur des KPI déployé (sc-stockage, kpi.timer)"
  attendu "empreinte de $KPI" "$(s 192.168.161.13 "sha256sum '$KPI'" | cut -c1-16)" "$KPI_SHA"
  x=$(s 192.168.161.13 "systemctl cat kpi.service" | grep -oE 'PRODUITS=[a-z0-9 -]+' | head -1)
  echo "     $x"
  attendu "PRODUITS lu dans kpi.service" "$([ -n "$x" ] && echo lu || echo absent)" lu
  attendu "dépôts lus par l'exportateur (PRODUITS) : fermetures ou essai" "$(grep -cE 'fermetures|essai' <<< "$x")" 0
  attendu "lectures de tags et de manifestes de l'exportateur hors builds/{nom} et de ses familles" "$(s 192.168.161.13 "grep -nE 'lire\\(f\"' '$KPI'" | grep -vE 'lire\(f"(\{depot\}|builds/\{nom\})/' | grep -c .)" 0
  echo "## Zot : $DEPOT_FERMETURE et horodatage/bundles (lecture anonyme)"
  attendu "tags de $DEPOT_FERMETURE" "$(anonyme crane ls "$REG_HOTE/$DEPOT_FERMETURE" 2>&1 | paste -sd' ' -)" chains
  attendu "fermeture prévue présente (pod d'essai 2)" "$(digest_de "$DEPOT_FERMETURE@$FERMETURE")" "$FERMETURE"
  attendu "tags .sig/.att de ${FERMETURE:7:12}" "$(tags_sig_att "$DEPOT_FERMETURE" "$FERMETURE")" 0
  attendu "étiquettes de ${FERMETURE:7:12} dans horodatage/bundles" "$(etiquettes "$FERMETURE")" 0
  echo "     étiquettes de horodatage/bundles en tout : $(anonyme crane ls "$REG_HOTE/horodatage/bundles" | grep -c .)"
  echo "## précédent f2 ($F2_RUN et f2-prefetch-2, 23/11, même gabarit, fermeture ${F2_FERMETURE:7:12})"
  for t in $F2_RUN f2-prefetch-2; do
    attendu "$t : conditions" "$(k get pipelinerun -n builds "$t" -o json | jq -r '[.status.conditions[] | "\(.type)=\(.status)"] | join(" ")')" "Succeeded=True TrustedResourcesVerified=True"
    attendu "$t : TaskRuns (tâche du pod, conditions)" "$(for u in $(k get taskrun -n builds -l "tekton.dev/pipelineRun=$t" -o jsonpath='{.items[*].metadata.name}'); do
      echo "$(k get pod -n builds "$(k get taskrun -n builds "$u" -o jsonpath='{.status.podName}')" -o jsonpath='{.metadata.labels.tekton\.dev/task}'):$(k get taskrun -n builds "$u" -o json | jq -r '[.status.conditions[] | "\(.type)=\(.status)"] | join(",")')"; done | sort | paste -sd' ' -)" \
      "prefetch-gomod:Succeeded=True,TrustedResourcesVerified=True publier-fermeture:Succeeded=True,TrustedResourcesVerified=True"
  done
  attendu "fermeture f2 : tags .sig/.att, couches de .sig, couches de .att, étiquettes d'horodatage" "$(tags_sig_att builds/fermetures/sample-app "$F2_FERMETURE") $(couches_de builds/fermetures/sample-app "$F2_FERMETURE" sig) $(couches_de builds/fermetures/sample-app "$F2_FERMETURE" att) $(etiquettes "$F2_FERMETURE")" "2 1 4 4"
  enonces builds/fermetures/sample-app "$F2_FERMETURE" > "$W/f2-enonces.jsonl"
  u=$(k get pipelinerun -n builds "$F2_RUN" -o jsonpath='{.metadata.uid}')
  t=$(k get taskrun -n builds "$F2_RUN-publier" -o jsonpath='{.metadata.uid}')
  attendu "énoncés de $F2_RUN dans .att (PipelineRun, TaskRun publier)" "$(while read -r x; do invocation "$x"; done < "$W/f2-enonces.jsonl" | grep -cE "^($u|$t)$")" 2
  x=$(enonce_de "$W/f2-enonces.jsonl" "$u")
  echo "     provenance de $F2_RUN : sujet $(jq -r '.subject | map("\(.name)@sha256:\(.digest.sha256[0:12])") | join(",")' <<< "$x"), buildType $(jq -r '.predicate.buildDefinition.buildType' <<< "$x"), builder $(jq -r '.predicate.runDetails.builder.id' <<< "$x")"
  deps "$x" | sed -E 's/(sha256:|sha1:)([0-9a-f]{12})[0-9a-f]+/\1\2…/g; s/^/       /'
  x=$(enonce_de "$W/f2-enonces.jsonl" "$t")
  echo "     provenance du TaskRun $F2_RUN-publier : sujet $(jq -r '.subject | map("\(.name)@sha256:\(.digest.sha256[0:12])") | join(",")' <<< "$x"), buildType $(jq -r '.predicate.buildDefinition.buildType' <<< "$x")"
  deps "$x" | sed -E 's/(sha256:|sha1:)([0-9a-f]{12})[0-9a-f]+/\1\2…/g; s/^/       /'
  # fenêtres en secondes depuis l'époque (date -d « …Z +12 min » peut lire +12 comme un fuseau : relevé 1)
  b=$(k get pipelinerun -n builds "$F2_RUN" -o jsonpath='{.metadata.creationTimestamp}'); e=$(date -u -d "$b" +%s)
  echo "     $F2_RUN : créé $b, fini $(k get pipelinerun -n builds "$F2_RUN" -o jsonpath='{.status.completionTime}') ; f2-prefetch-2 : créé $(k get pipelinerun -n builds f2-prefetch-2 -o jsonpath='{.metadata.creationTimestamp}'), fini $(k get pipelinerun -n builds f2-prefetch-2 -o jsonpath='{.status.completionTime}')"
  # Loki date une ligne à son arrivée : le 23/11, l'audit de ces écritures est arrivé 41 min après (pipelinerun-essai-sonde-7).
  # Requête sur un jour d'arrivée, puis filtre sur le champ time de l'audit, de la création de f2-prefetch-1 à 2 min après la fin de f2-prefetch-2.
  l=$(date -u -d "@$(( $(date -u -d "$(k get pipelinerun -n builds f2-prefetch-2 -o jsonpath='{.status.completionTime}')" +%s) + 120 ))" +%FT%T)
  x=$(audit_zot "/v2/builds/fermetures/sample-app/" "$((e - 60))" "$((e + 86400))" | awk -v d="${b%Z}" -v f="$l" '$1 >= d && $1 <= f')
  echo "     audit de Zot, /v2/builds/fermetures/sample-app/, écritures datées de $b à $l : $(resume_audit "$x")"
  grep ' PUT .*/manifests/' <<< "$x" | sed -E 's/(sha256[:-][0-9a-f]{12})[0-9a-f]{52}/\1…/g; s/^/       /'
  x=$(audit_zot "/v2/horodatage/bundles/manifests/${F2_FERMETURE#sha256:}" "$((e - 60))" "$((e + 3600))")
  echo "     audit de Zot, PUT des bundles d'horodatage de la fermeture f2, dans l'heure qui suit la création de $F2_RUN : $(resume_audit "$x")"
  sed -E 's/([0-9a-f]{12})[0-9a-f]{52}/\1…/g; s/^/       /' <<< "$x"
  echo "## place sur sc-build (PVC local-path du run) et classe par défaut"
  x=$(s 192.168.161.12 'df -B1 --output=avail / | tail -n 1' | tr -d ' ')
  echo "     octets libres sur / de sc-build : $x (seuil $LIBRE_MIN)"
  attendu "place sur sc-build" "$([ "${x:-0}" -ge "$LIBRE_MIN" ] 2> /dev/null && echo suffisante || echo insuffisante)" suffisante
  attendu "classe de stockage par défaut" "$(k get storageclass -o json | jq -r '[.items[] | select(.metadata.annotations["storageclass.kubernetes.io/is-default-class"] == "true") | "\(.metadata.name) \(.reclaimPolicy)"] | join(",")')" "local-path Delete"
  echo "## alertes (Prometheus de sc-stockage)"
  attendu "alertes en cours de Chains (A2) ou des refus Kyverno (A5)" "$(alertes | grep -cE '^(Chains|KyvernoRefus)')" 0
  echo "     alertes en cours : $(alertes | paste -sd' ' - | sed 's/^$/aucune/') ; refus d'admission de Kyverno (compteur, dry-run compris) : $(refus_kyverno)"
  echo "## activité du cluster"
  echo "     PipelineRuns de builds créés depuis $DEPUIS : $(runs_depuis "$DEPUIS")"
  echo "     TaskRuns non terminés : $(taskruns_en_cours)"
  x=$(audit_zot "/v2/$DEPOT_FERMETURE/" "$(date -u -d 2026-11-26T21:00:00Z +%s)")
  echo "     audit de Zot, /v2/$DEPOT_FERMETURE/ depuis le 26/11 21:00 UTC : $(resume_audit "$x")"
  echo "## bilan du relevé : $N cas, $KO écart(s)"
}

rendre() { # $W/pr.json : PipelineRun rendu depuis le gabarit sample-app en service, comme pr_f2 (prefetch.sh l. 271 à 279)
  k get triggertemplate -n declencheurs sample-app -o json | jq --arg n "$NOM_RUN" --arg b "$REG/$DEPOT_PIPELINE@$BUNDLE" \
    --arg c "$COMMIT" --arg u "$DEPOT_GIT" '.spec.resourcetemplates[0] | .metadata.name = $n
      | .spec.pipelineRef.params |= map(if .name == "bundle" then .value = $b elif .name == "name" then .value = "prefetch-sample-app" else . end)
      | .spec.params |= map(if .name == "commit" then .value = $c elif .name == "depot" then .value = $u else . end)
      | .spec.workspaces = [{name: "sortie", volumeClaimTemplate: {spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "1Gi"}}}}}]
      | del(.spec.taskRunSpecs)' > "$W/pr.json"
}

repetition() {
  echo "## PipelineRun rendu (gabarit sample-app en service)"
  rendre
  attendu "empreinte de l'objet rendu (jq -S), objet de l'accord" "$(jq -S . "$W/pr.json" | sha256sum | cut -c1-16)" "$RENDU"
  jq -c '{name: .metadata.name, labels: (.metadata.labels // {}), pipelineRef: .spec.pipelineRef, params: .spec.params, compte: .spec.taskRunTemplate.serviceAccountName, gabarit: .spec.taskRunTemplate.podTemplate, workspaces: .spec.workspaces}' "$W/pr.json" | sed -E 's/(sha256:[0-9a-f]{12})[0-9a-f]{52}/\1…/g; s/^/     /'
  attendu "rendu : nom, labels, taskRunSpecs, variables restantes" "$(jq -r '"\(.metadata.name) \(.metadata.labels // {} | length) \(.spec | has("taskRunSpecs"))"' "$W/pr.json") $(grep -c 'tt\.params' "$W/pr.json")" "$NOM_RUN 0 false 0"
  attendu "rendu : pipelineRef" "$(jq -r '[.spec.pipelineRef.resolver, (.spec.pipelineRef.params[] | "\(.name)=\(.value)")] | join(" ")' "$W/pr.json")" "bundles bundle=$REG/$DEPOT_PIPELINE@$BUNDLE name=prefetch-sample-app kind=pipeline"
  attendu "rendu : paramètres" "$(jq -r '[.spec.params[] | "\(.name)=\(.value)"] | join(" ")' "$W/pr.json")" "commit=$COMMIT depot=$DEPOT_GIT"
  attendu "rendu : compte, nœud" "$(jq -r '"\(.spec.taskRunTemplate.serviceAccountName) \(.spec.taskRunTemplate.podTemplate.nodeSelector.zone) \(.spec.taskRunTemplate.podTemplate | has("runtimeClassName"))"' "$W/pr.json")" "build build false"
  echo "## admission en --dry-run=server (webhooks de Tekton et de Kyverno ; rien n'est créé)"
  attendu "PipelineRun rendu admis" "$(k create --dry-run=server -f "$W/pr.json" -o name 2> "$W/dry.err" || head -c 300 "$W/dry.err")" "pipelinerun.tekton.dev/$NOM_RUN"
  jq --arg b "$REG/$DEPOT_PIPELINE:$TAG" '.spec.pipelineRef.params |= map(if .name == "bundle" then .value = $b else . end)' "$W/pr.json" > "$W/temoin.json"
  k create --dry-run=server -f "$W/temoin.json" -o name > "$W/temoin.out" 2> "$W/temoin.err"
  attendu "témoin (bundle par tag) refusé par tekton-references" "$(grep -c 'tekton-references' "$W/temoin.err") $(grep -c 'référence obligatoire' "$W/temoin.err") $(grep -c . "$W/temoin.out")" "1 1 0"
  echo "     refus : $(grep -o 'tekton-references.*' "$W/temoin.err" | cut -c1-200)"
  attendu "PipelineRun $NOM_RUN après le dry-run" "$(k get pipelinerun -n builds "$NOM_RUN" -o name 2> /dev/null | grep -c .)" 0
  echo "     non couvert par le dry-run : résolution des bundles, vérification par Trusted Resources, admission des pods, Chains, horodatage"
  # contrôles d'après de l'essai, répétés en lecture seule sur f2 (deux runs, même fermeture) : relecture du conseiller
  local u1 p1 u2 p2 fin
  u1=$(k get pipelinerun -n builds "$F2_RUN" -o jsonpath='{.metadata.uid}'); p1=$(k get taskrun -n builds "$F2_RUN-publier" -o jsonpath='{.metadata.uid}')
  u2=$(k get pipelinerun -n builds f2-prefetch-2 -o jsonpath='{.metadata.uid}'); p2=$(k get taskrun -n builds f2-prefetch-2-publier -o jsonpath='{.metadata.uid}')
  fin=$(date -u -d "@$(( $(date -u -d "$(k get pipelinerun -n builds f2-prefetch-2 -o jsonpath='{.status.completionTime}')" +%s) + 120 ))" +%FT%TZ)
  echo "## contrôles d'après, répétés sur f2 ($F2_RUN et f2-prefetch-2, fermeture ${F2_FERMETURE:7:12}, lecture seule)"
  apres_zot builds/fermetures/sample-app "$F2_FERMETURE" "$u1 $p1 $u2 $p2" "$BUNDLE_F2" "$TACHE_F2_PREFETCH" "$TACHE_F2_PUBLIER" "2 1 4" 4 \
    "poc-build:sha256-F.att=4 poc-build:sha256-F.sig=1 poc-fermetures:sha256:F=2" "$(k get pipelinerun -n builds "$F2_RUN" -o jsonpath='{.metadata.creationTimestamp}')" "$fin"
}

apres_zot() { # dépôt digest « uids (run d'abord) » pipeline tâche-prefetch tâche-publier « tags couches-sig couches-att » horodatages
  #             « PUT attendus » début [fin] : Chains, provenance, horodatage et audit de Zot, communs à l'essai et à leur répétition
  #             sur f2. Fenêtre d'audit sur le champ time (Loki date une ligne à son arrivée : sonde 7) ; sans fin, aucune borne
  local depot=$1 d=$2 uids=$3 pl=$4 tp=$5 tb=$6 couches=$7 nh=$8 puts=$9 debut=${10} fin=${11:-} x y n nput e0 e1=""
  n=$(wc -w <<< "$uids"); nput=$(tr ' ' '\n' <<< "$puts" | awk -F= '{s += $NF} END {print s}')
  attendu "$depot@${d:7:12} : tags .sig/.att, couches de .sig, couches de .att" "$(tags_sig_att "$depot" "$d") $(couches_de "$depot" "$d" sig) $(couches_de "$depot" "$d" att)" "$couches"
  k get cm -n porte porte -o json | jq -j '.data["chains.pub"]' > "$W/chains.pub"
  anonyme cosign verify-attestation --key "$W/chains.pub" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$P/ca-poc.crt" \
    "$REG_HOTE/$depot@$d" > "$W/att.json" 2> "$W/cosign.err"
  attendu "enveloppes vérifiées par la clé de Chains (cosign verify-attestation, clé de porte/porte)" "$(grep -c . "$W/att.json")" "$n"
  jq -c '.payload | @base64d | fromjson' "$W/att.json" > "$W/enonces.jsonl"
  attendu "invocations des énoncés vérifiés" "$(while read -r x; do invocation "$x"; done < "$W/enonces.jsonl" | sort | paste -sd' ' -)" "$(tr ' ' '\n' <<< "$uids" | sort | paste -sd' ' -)"
  x=$(enonce_de "$W/enonces.jsonl" "${uids%% *}")
  attendu "provenance du run : sujet" "$(jq -r '.subject | map("\(.name)@sha256:\(.digest.sha256)") | join(",")' <<< "$x")" "$REG/$depot@$d"
  attendu "provenance du run : buildType, builder" "$(jq -r '"\(.predicate.buildDefinition.buildType) \(.predicate.runDetails.builder.id)"' <<< "$x")" "https://tekton.dev/chains/v2/slsa-tekton $BUILDER_ID"
  deps "$x" > "$W/deps.txt"; sed -E 's/(sha256:|sha1:)([0-9a-f]{12})[0-9a-f]+/\1\2…/g; s/^/       /' "$W/deps.txt"
  attendu "provenance du run : source" "$(awk -v u="git+$DEPOT_GIT" '$2 == u {print $3}' "$W/deps.txt" | sort -u)" "sha1:$COMMIT"
  attendu "provenance du run : tâches (pipelineTask)" "$(awk '$1 ~ /^pipelineTask/ {print $2 "@" $3}' "$W/deps.txt" | sort -u | paste -sd' ' -)" "$REG/tekton/tasks/prefetch-gomod@$tp $REG/tekton/tasks/publier-fermeture@$tb"
  attendu "provenance du run : pipeline" "$(awk '$1 == "pipeline" {print $2 "@" $3}' "$W/deps.txt" | sort -u)" "$REG/$DEPOT_PIPELINE@$pl"
  attendu "provenance du run : images des étapes" "$(awk '$1 == "-" {print $2 "@" $3}' "$W/deps.txt" | sort -u | paste -sd' ' -)" "$IMAGES_DEPS"
  attendu "provenance du run : dépendances en tout" "$(grep -c . "$W/deps.txt")" 6
  attendu "étiquettes de ${d:7:12} dans horodatage/bundles (lues à $(date -u +%T))" "$(etiquettes "$d")" "$nh"
  e0=$(( $(date -u -d "$debut" +%s) - 60 )); [ -n "$fin" ] && e1=$(( $(date -u -d "$fin" +%s) + 86400 ))
  echo "     audit de Zot, écritures datées de $debut à ${fin:-maintenant} (attente : 60 s au plus)"
  for _ in $(seq 12); do
    x=$(audit_zot "/v2/$depot/" "$e0" "$e1" | awk -v a="${debut%Z}" -v b="${fin%Z}" '$1 >= a && (b == "" || $1 <= b)')
    [ "$(grep -c ' PUT .*/manifests/' <<< "$x")" -ge "$nput" ] && break; sleep 5
  done
  echo "     /v2/$depot/ (lu à $(date -u +%T)) : $(resume_audit "$x")"
  grep ' PUT .*/manifests/' <<< "$x" | sed -E 's/(sha256[:-][0-9a-f]{12})[0-9a-f]{52}/\1…/g; s/^/       /'
  attendu "sujets des écritures sur $depot" "$(awk 'NF {print $2}' <<< "$x" | sort -u | paste -sd' ' -)" "poc-build poc-fermetures"
  attendu "PUT de manifeste (sujet:objet=nombre, F = ${d:7:12})" "$(grep ' PUT .*/manifests/' <<< "$x" | awk '{sub(".*/manifests/", "", $4); print $2 ":" $4}' | sed "s/${d#sha256:}/F/" | sort | uniq -c | awk '{print $2 "=" $1}' | paste -sd' ' -)" "$puts"
  for _ in $(seq 12); do
    y=$(audit_zot "/v2/horodatage/bundles/manifests/${d#sha256:}" "$e0" "$e1" | awk -v a="${debut%Z}" -v b="${fin%Z}" '$1 >= a && (b == "" || $1 <= b)')
    [ "$(grep -c ' PUT ' <<< "$y")" -ge "$nh" ] && break; sleep 5
  done
  attendu "PUT des bundles d'horodatage de ${d:7:12} (sujet=nombre, lu à $(date -u +%T))" "$(grep ' PUT ' <<< "$y" | awk '{print $2}' | sort | uniq -c | awk '{print $2 "=" $1}' | paste -sd' ' -)" "poc-horodatage=$nh"
}

essai() {
  local t0 c0 d h0 uid st x u_pub e cm pvc
  : "${ACCORD:?accord nommé du propriétaire requis}"
  echo "accord du propriétaire (verbatim) : « $ACCORD »"
  releve
  repetition
  echo "## avant la création : $N cas, $KO écart(s)"
  [ "$KO" = 0 ] || arret "écart avant la création : rien n'est créé"
  echo "## garde juste avant la création"
  [ "$(k get pipelinerun -n builds "$NOM_RUN" -o name 2> /dev/null | grep -c .)" = 0 ] || arret "$NOM_RUN existe : rien n'est créé"
  [ "$(tags_sig_att "$DEPOT_FERMETURE" "$FERMETURE")" = 0 ] || arret ".sig ou .att de ${FERMETURE:7:12} déjà présent : attribution impossible, rien n'est créé"
  [ "$(etiquettes "$FERMETURE")" = 0 ] || arret "horodatage de ${FERMETURE:7:12} déjà présent : rien n'est créé"
  h0=$(porte_hash); cm=$(k get cm -n builds "$CONFIGMAP" -o jsonpath='{.metadata.resourceVersion}'); pvc=$(k get pvc -n builds "$PVC_POD" -o jsonpath='{.metadata.uid}')
  echo "     libre ; taches.yml $h0 ; TaskRuns non terminés : $(taskruns_en_cours)"
  t0=$(date -u +%FT%TZ)
  echo "## création ($t0)"
  uid=$(k create -f "$W/pr.json" -o jsonpath='{.metadata.uid}') || arret "création refusée"
  c0=$(k get pipelinerun -n builds "$NOM_RUN" -o jsonpath='{.metadata.creationTimestamp}')
  echo "     $NOM_RUN créé, uid $uid, creationTimestamp $c0 (serveur d'API)"
  st=""
  for _ in $(seq 450); do
    st=$(k get pipelinerun -n builds "$NOM_RUN" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}')
    [ -n "$st" ] && [ "$st" != Unknown ] && break; sleep 2
  done
  echo "     fin lue à $(date -u +%FT%TZ)"
  k get pipelinerun -n builds "$NOM_RUN" -o json > "$W/run.json"
  echo "## run et TaskRuns"
  attendu "$NOM_RUN : conditions" "$(jq -r '[.status.conditions[] | "\(.type)=\(.status)"] | join(" ")' "$W/run.json")" "Succeeded=True TrustedResourcesVerified=True"
  echo "     raison : $(jq -r '.status.conditions[] | select(.type == "Succeeded") | "\(.reason) : \(.message | .[0:200])"' "$W/run.json") ; début $(jq -r .status.startTime "$W/run.json"), fin $(jq -r .status.completionTime "$W/run.json")"
  attendu "TaskRuns (tâche du pod, conditions)" "$(for u in $(k get taskrun -n builds -l "tekton.dev/pipelineRun=$NOM_RUN" -o jsonpath='{.items[*].metadata.name}'); do
    echo "$(k get pod -n builds "$(k get taskrun -n builds "$u" -o jsonpath='{.status.podName}')" -o jsonpath='{.metadata.labels.tekton\.dev/task}'):$(k get taskrun -n builds "$u" -o json | jq -r '[.status.conditions[] | "\(.type)=\(.status)"] | join(",")')"; done | sort | paste -sd' ' -)" \
    "prefetch-gomod:Succeeded=True,TrustedResourcesVerified=True publier-fermeture:Succeeded=True,TrustedResourcesVerified=True"
  for u in $(k get taskrun -n builds -l "tekton.dev/pipelineRun=$NOM_RUN" -o jsonpath='{.items[*].metadata.name}'); do
    x=$(k get taskrun -n builds "$u" -o jsonpath='{.status.podName}')
    echo "     TaskRun $u : pod $x sur $(k get pod -n builds "$x" -o jsonpath='{.spec.nodeName}'), $(k get taskrun -n builds "$u" -o json | jq -r '"\(.status.startTime) -> \(.status.completionTime)"')"
    k logs -n builds "$x" --all-containers 2>&1 | grep -vE '^\s*$' | tail -4 | cut -c1-200 | sed 's/^/          /'
  done
  attendu "résultats du run" "$(jq -r '[.status.results[] | "\(.name)=\(.value)"] | sort | join(" ")' "$W/run.json")" "IMAGE_DIGEST=$FERMETURE IMAGE_URL=$REG/$DEPOT_FERMETURE"
  # contrôles d'après sur le digest RENDU par le run (relecture du conseiller : si PR4 n'est pas tenue, un autre manifeste est
  # écrit, signé et horodaté, et c'est lui qu'il faut journaliser) ; sautés si le run n'a pas réussi ou ne rend pas de digest
  d=$(jq -r '.status.results[]? | select(.name == "IMAGE_DIGEST") | .value' "$W/run.json")
  if [ "$st" != True ] || ! grep -qE '^sha256:[0-9a-f]{64}$' <<< "$d"; then
    echo "     run non réussi ou sans digest ($st, « $d ») : contrôles de Chains, d'horodatage et d'audit sautés"; d=""
  else
    [ "$d" = "$FERMETURE" ] || echo "     digest rendu ${d:7:12} différent du prévu ${FERMETURE:7:12} : les contrôles portent sur le digest rendu"
    echo "## Chains"
    u_pub=$(k get taskrun -n builds "$NOM_RUN-publier" -o jsonpath='{.metadata.uid}')
    for _ in $(seq 90); do
      x=$(for o in "pipelinerun/$NOM_RUN" "taskrun/$NOM_RUN-prefetch" "taskrun/$NOM_RUN-publier"; do k get -n builds "$o" -o jsonpath='{.metadata.annotations.chains\.tekton\.dev/signed}'; echo; done | paste -sd' ' -)
      [ "$x" = "true true true" ] && break; sleep 2
    done
    attendu "annotations signed (run, prefetch, publier)" "$x" "true true true"
    for _ in $(seq 30); do [ "$(tags_sig_att "$DEPOT_FERMETURE" "$d")" = 2 ] && [ "$(couches_de "$DEPOT_FERMETURE" "$d" att)" = 2 ] && break; sleep 2; done
    echo "## horodatage (CronJob, chaque minute ; attente : 5 min au plus)"
    for _ in $(seq 60); do [ "$(etiquettes "$d")" -ge 2 ] && break; sleep 5; done
    echo "## Zot et Loki : contrôles communs avec la répétition sur f2"
    apres_zot "$DEPOT_FERMETURE" "$d" "$uid $u_pub" "$BUNDLE" "$TACHE_PREFETCH" "$TACHE_PUBLIER" "2 1 2" 2 \
      "poc-build:sha256-F.att=2 poc-build:sha256-F.sig=1 poc-fermetures:sha256:F=1" "$c0"
  fi
  echo "## objets en service inchangés"
  while IFS='|' read -r l e; do attendu "tag en service : $l" "$(digest_de "$l")" "$e"; done <<< "$TAGS_AVANT"
  attendu "taches.yml déployé inchangé" "$(porte_hash)" "$h0"
  attendu "ConfigMap $CONFIGMAP inchangée (resourceVersion)" "$(k get cm -n builds "$CONFIGMAP" -o jsonpath='{.metadata.resourceVersion}')" "$cm"
  attendu "PVC $PVC_POD inchangé (uid)" "$(k get pvc -n builds "$PVC_POD" -o jsonpath='{.metadata.uid}')" "$pvc"
  attendu "tags de $DEPOT_FERMETURE" "$(anonyme crane ls "$REG_HOTE/$DEPOT_FERMETURE" 2>&1 | sort | paste -sd' ' -)" "$([ -n "$d" ] && echo "chains sha256-${d#sha256:}.att sha256-${d#sha256:}.sig" || echo chains)"
  attendu "alertes de Chains en cours (A2)" "$(alertes | grep -c '^Chains')" 0
  echo "     alertes en cours : $(alertes | paste -sd' ' - | sed 's/^$/aucune/') ; refus d'admission de Kyverno (compteur) : $(refus_kyverno)"
  echo "## activité du cluster et ce qui reste dans builds (rien n'est nettoyé)"
  # borne : l'heure de création lue sur le serveur d'API, pas celle du poste (relecture du conseiller)
  echo "     PipelineRuns de builds créés depuis $c0 : $(runs_depuis "$c0")"
  attendu "PipelineRuns de builds créés depuis $c0 (noms)" "$(k get pipelinerun -n builds -o json | jq -r --arg t "$c0" '[.items[] | select(.metadata.creationTimestamp >= $t) | .metadata.name] | join(" ")')" "$NOM_RUN"
  echo "     TaskRuns non terminés : $(taskruns_en_cours)"
  echo "     TaskRuns du run : $(k get taskrun -n builds -l "tekton.dev/pipelineRun=$NOM_RUN" -o jsonpath='{.items[*].metadata.name}')"
  echo "     pods du run : $(k get pods -n builds -l "tekton.dev/pipelineRun=$NOM_RUN" -o json | jq -r '[.items[] | "\(.metadata.name) (\(.status.phase))"] | join(", ")')"
  echo "     PVC du run : $(k get pvc -n builds -o json | jq -r --arg n "$NOM_RUN" '[.items[] | select(any(.metadata.ownerReferences[]?; .kind == "PipelineRun" and .name == $n)) | "\(.metadata.name) (\(.spec.storageClassName), \(.status.phase))"] | join(", ")')"
  echo "## bilan : $N cas, $KO écart(s)"
  [ "$KO" = 0 ]
}

case ${1:-} in
  releve|repetition|essai)
    W=$HOME/.cache/supply-chain-argo-l3/pipelinerun-essai-$1
    test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
    mkdir -p "$W/anonyme" && chmod 700 "$W" && echo '{}' > "$W/anonyme/config.json"
    ( trap 'find "$W" -delete 2> /dev/null' EXIT
      case $1 in
        releve) releve; [ "$KO" = 0 ] ;;
        repetition) releve; repetition; echo "## bilan : $N cas, $KO écart(s) (répétition : rien n'est créé)"; [ "$KO" = 0 ] ;;
        essai) essai ;;
      esac ) 2>&1 | sed "s#$HOME#~#g"
    rc=${PIPESTATUS[0]}
    find "$W" -delete 2> /dev/null
    exit "$rc" ;;
  *) sed -n '2,28p' "$0"; exit 2 ;;
esac
