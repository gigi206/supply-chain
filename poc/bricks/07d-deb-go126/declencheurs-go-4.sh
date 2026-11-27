#!/usr/bin/env bash
# Brique 07d, révision 1.0.0-4 (27/11/2026), pas R6 : COPIE de declencheurs-go.sh, qui reste figé. Bascule des déclencheurs de la
# pipeline 1.0.0-3 (517161f1, deb 734e2abd, en service depuis l'étape 7) vers celle de la 1.0.0-4 (8ca3739a, deb 17cc214b). Les
# variables PIPE06 et A gardent leur nom mais désignent ce qui est EN SERVICE (1.0.0-3) ; PIPEGO et B, la 1.0.0-4. Hachés courts des
# libellés décalés d'un cran ; PipelineRun de référence s6-07d-deb4-1 ; tag :07d-4 ; enveloppes du deb en service : 6 (rattrapage de
# l'étape 7) ; dossier 07d/declencheurs-go-4 ; journaux declencheurs-go-4-<étape>.log. Le reste (étapes, gardes horaires) inchangé.
# Brique 07d, étape 7 de la carte, partie déclencheurs : les deux chemins de déclenchement du deb (Trigger sample-app-deb-push de
# l'EventListener forgejo, CronJob rattrapage-deb) passent de la pipeline de la 06 (ed471138, deb 60f25f5c) à celle de la 07d
# (517161f1, deb 734e2abd, construction-go-bundle_pipeline.log). Les deux lisent le seul TriggerTemplate declencheurs/sample-app-deb,
# qui ne passe que commit et depot : seule la valeur du bundle change. Écrit à sec le 27/11/2026. Modèle : s4d3.sh de la 06
# (rendre, pr_rendu, temoin, chemin, etape_chemins), non modifié ; declencheur.yaml de la 06 rendu tel quel, et seul son document
# TriggerTemplate est appliqué (le fichier porte aussi le CronJob avec suspend: true et le RBAC, qui ne sont pas touchés).
#   sec          LECTURE (API en lecture et dry-run serveur, Zot et Forgejo en anonyme ; ni ssh ni écriture) : gabarit en service ;
#                rendu avec ed471138 = gabarit en service (témoin) ; rendu avec 517161f1 : une seule ligne de spec change ;
#                kubectl diff côté serveur ; PipelineRun rendu admis à blanc au nom de el-forgejo et de rattrapage-deb, sous un
#                autre nom (le PipelineRun en service porte celui de la tête), spec = s6-07d-deb-1, et = PipelineRun en service
#                au bundle près ; bundle 517161f1 dans Zot ; rattrapage-deb ; enveloppes de Chains comptées
#   gabarit      CLUSTER, ACCORD NOMMÉ : TriggerTemplate seul appliqué côté serveur (gestionnaire kubectl, comme s4d3.sh
#                deployer) ; objet en service sauvé avant ($T/avant.json) ; le PipelineRun de la tête reste : le rattrapage
#                répond PRESENT et rien n'est construit
#   reconstruire CLUSTER, ZOT, VM, ACCORD NOMMÉ : CronJob rattrapage-deb suspendu (course avec la purge : purger_pr de la 08),
#                PipelineRun sample-app-deb-<tête> archivé puis purgé avec ses TaskRuns, CronJob repris ; le rattrapage le recrée
#                depuis le gabarit neuf ; publier-image et Chains écrivent dans le vrai Zot (builds/sample-app-deb) ; créations
#                lues dans l'audit de l'API (ssh et sudo sur sc-confiance, audit_api de la 08) ; refusé de 23:00 à 08:00 UTC
#                (garde 23:30 de signes-go.sh, mesure M1b de 00:01, avec 30 min de marge pour la construction)
#   reprendre    CLUSTER, ACCORD NOMMÉ : CronJob rattrapage-deb repris (seulement si reconstruire s'est arrêté en le laissant
#                suspendu)
#   retour       CLUSTER, ACCORD NOMMÉ, au choix du propriétaire : gabarit de $T/avant.json reposé de la même façon. Après
#                reconstruire, le PipelineRun de la tête resterait celui de 517161f1.
# Arrêt sans re-pointer : si l'artefact reconstruit n'est pas 734e2abd, l'étape s'arrête (KO) et rien d'autre n'est touché.
# Le rejeu de zéro (s4d3.sh, rejeu.sh) garde ed471138 et 60f25f5c jusqu'à la clôture (décision « Variante dans la 07d »).
# Prédictions : resultats/declencheurs-go-predictions.md, commitées avant tout lancement.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/07d-deb-go126/declencheurs-go.sh <étape>
#   (journal : resultats/declencheurs-go-<étape>[-n].log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, P, IP, sur, purger_pr, audit_api, signe
R=$h/resultats
D06=$h/../06-deb-sbuild/deb
T=$HOME/.cache/supply-chain-poc/07d/declencheurs-go-4
mkdir -p "$T"

PIPE06=$REG/tekton/pipelines/sample-app-deb@sha256:517161f10f779091f26f010b62b007e7472ac5ebd4339c26ad1fd2835e2b3e9b   # EN SERVICE : pipeline 1.0.0-3 (étape 7 ; nom gardé)
PIPEGO=$REG/tekton/pipelines/sample-app-deb@sha256:8ca3739a22dcf7d9f10f505cb872738b917e6a6ae7f99025e44b95712c7d34af   # 1.0.0-4 (construction-go-4-bundle_pipeline.log)
RATTRAPAGE_IMG=$REG/plateforme/rattrapage@sha256:c3992728ff77d2d7b412626ab2c34de8d84154bb384aae572042b9aabe0e3c03       # politique.sh (08), RATTRAPAGE_DIGEST
A=734e2abd6ea8db3c937776b58d139a56307b94396dac78ef1e89f87887bf6b97   # EN SERVICE : deb 1.0.0-3 (nom gardé)
B=17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6   # deb 1.0.0-4 (construction-go-4-pipeline.log)
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f                       # tête de main de workspace/sample-app (TETE_J2 de la 08)
DEPOT_GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
PR_DEB=sample-app-deb-$COMMIT
TEMOIN=sample-app-deb-07d-temoin
EL=system:serviceaccount:declencheurs:el-forgejo
RD=system:serviceaccount:declencheurs:rattrapage-deb
ECARTS=0

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
accord() { [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }; echo "accord du propriétaire, recopié : « $ACCORD »"; }
court() { sed -E 's/sha256:([0-9a-f]{12})[0-9a-f]*/sha256:\1…/g'; }
ecarts() { echo "écarts : $ECARTS"; [ "$ECARTS" = 0 ]; }

rendre() { # bundle préfixe : declencheur.yaml de la 06 rendu comme rendre() de s4d3.sh (<préfixe>.yaml, objets <préfixe>.json),
  # puis son seul document TriggerTemplate (<préfixe>-tt.json)
  sed -e "s#@PIPELINE@#$1#" -e "s#@RATTRAPAGE@#$RATTRAPAGE_IMG#" "$D06/declencheur.yaml" > "$2.yaml"
  ! grep -n '@[A-Z_]*@' "$2.yaml" | grep -v '^[0-9]*:#' || { echo "KO   variable non rendue" >&2; exit 1; }
  kubectl create --dry-run=client -o json -f "$2.yaml" < /dev/null | jq -s '[.[] | if .kind == "List" then .items[] else . end]' > "$2.json"
  jq '.[] | select(.kind == "TriggerTemplate")' "$2.json" > "$2-tt.json"
}
tt_service() { kubectl get triggertemplate -n declencheurs sample-app-deb -o json --show-managed-fields < /dev/null; }   # managedFields : masqués sans ce drapeau (sec du 27/11)
bundle_tt() { jq -r '.spec.resourcetemplates[0].spec.pipelineRef.params[] | select(.name == "bundle") | .value' "$1"; }
bundle_pr() { jq -r '.spec.pipelineRef.params[] | select(.name == "bundle") | .value' "$1"; }
diff_spec() { diff <(jq -S .spec "$1") <(jq -S .spec "$2") || true; }   # a b : diff des specs (vide si égales)
changees() { grep -c '^[<>]' <<< "$1" || true; }                        # sortie de diff_spec : lignes changées
une_ligne() { # libellé a b : seule la ligne du bundle change, 517161f1 → 8ca3739a (a porte 517161f1, b 8ca3739a)
  local d; d=$(diff_spec "$2" "$3")
  sed 's/^/     /' <<< "$d" | court
  mesure "$1 : lignes changées, retirée (517161f1), ajoutée (8ca3739a)" \
    "$(changees "$d") $(grep '^<' <<< "$d" | grep -c "${PIPE06#*@}" || true) $(grep '^>' <<< "$d" | grep -c "${PIPEGO#*@}" || true)" "2 1 1"
}
pr_rendu() { # gabarit nom destination : PipelineRun du gabarit pour la tête de main, comme pr_rendu() de s4d3.sh
  jq --arg c "$COMMIT" --arg u "$DEPOT_GIT" --arg n "$2" '.spec.resourcetemplates[0]
    | walk(if type == "string" then gsub("\\$\\(tt.params.commit\\)"; $c) | gsub("\\$\\(tt.params.depot\\)"; $u) else . end)
    | .metadata.name = $n' "$1" > "$3"
  ! grep -q '\$(tt\.' "$3" || { echo "KO   variable du gabarit non remplacée" >&2; exit 1; }
}
temoin() { # libellé compte fichier sortie : création admise en dry-run serveur sous l'identité du compte (rien n'est créé)
  kubectl create --as "$2" --dry-run=server -o json -f "$3" < /dev/null > "$4" 2> "$T/temoin.err" \
    && echo "OK   $1 : admis à blanc" || { echo "KO   $1 : refusé ($(tr '\n' ' ' < "$T/temoin.err" | cut -c1-260))" >&2; exit 1; }
}
envel() { # digest : enveloppes attachées à builds/sample-app-deb@sha256:<digest> (lecture anonyme)
  cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/builds/sample-app-deb@sha256:$1" 2>/dev/null < /dev/null | grep -c . || true; }
tete() { curl -fsS --cacert "$P/ca-poc.crt" https://192.168.161.13:3000/api/v1/repos/workspace/sample-app/branches/main < /dev/null | jq -r .commit.id; }
en_cours() { kubectl get pipelineruns -n builds -o json < /dev/null | jq '[.items[] | select((.status.conditions[0].status // "Unknown") == "Unknown")] | length'; }
suspendu() { kubectl get cronjob -n declencheurs rattrapage-deb -o jsonpath='{.spec.suspend}' < /dev/null; }
passages() { # instant : passages terminés de rattrapage-deb créés après l'instant, du plus ancien au plus récent
  kubectl get jobs -n declencheurs -o json < /dev/null | jq -r --arg t "$1" '[.items[] | select(any(.metadata.ownerReferences[]?;
    .kind == "CronJob" and .name == "rattrapage-deb") and .metadata.creationTimestamp > $t
    and ((.status.succeeded // 0) + (.status.failed // 0)) > 0)] | sort_by(.metadata.creationTimestamp) | .[].metadata.name'; }
actifs() { kubectl get jobs -n declencheurs -o json < /dev/null | jq '[.items[] | select(any(.metadata.ownerReferences[]?;
    .kind == "CronJob" and .name == "rattrapage-deb") and (.status.active // 0) > 0)] | length'; }
journal() { # job : journal d'un passage (réussi exigé)
  kubectl logs -n declencheurs "job/$1" < /dev/null 2>&1 | sed "s/^/  $1 /"
  [ "$(kubectl get job -n declencheurs "$1" -o jsonpath='{.status.succeeded}' < /dev/null)" = 1 ] || { echo "KO   passage $1 en échec" >&2; exit 1; }
}
premier_passage() { # instant : attend (150 s) le premier passage terminé après l'instant ; son nom
  local j=""
  for _ in $(seq 75); do j=$(passages "$1" | head -1); [ -n "$j" ] && break; sleep 2; done
  [ -n "$j" ] || { echo "KO   aucun passage de rattrapage-deb terminé depuis $1" >&2; exit 1; }
  echo "$j"
}
creations() { # instant nom : créations du PipelineRun dans l'audit de l'API depuis l'instant (creations() de politique.sh)
  audit_api "$2" | jq -r --arg d "$1" --arg n "$2" 'select(.stageTimestamp[0:19] >= ($d[0:19])
    and .verb == "create" and .objectRef.resource == "pipelineruns" and .objectRef.namespace == "builds"
    and .objectRef.name == $n) | "\(.user.username | sub("system:serviceaccount:"; "")) \(.responseStatus.code)"' | sort | uniq -c | sed 's/^ *//'
}
origine() { kubectl get pipelinerun -n builds "$1" -o json < /dev/null | jq -r '.metadata.labels // {} | if .["poc.test/declencheur"] then "rattrapage"
    elif .["triggers.tekton.dev/eventlistener"] then "EventListener \(.["triggers.tekton.dev/eventlistener"])" else "inconnue" end'; }
fin_pr() { # nom : attend la fin (3600 s au plus) ; « statut|raison »
  local st=""
  for _ in $(seq 1800); do
    st=$(kubectl get pipelinerun -n builds "$1" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}' < /dev/null 2>/dev/null || true)
    [ -n "$st" ] && [ "$st" != Unknown ] && break; sleep 2
  done
  kubectl get pipelinerun -n builds "$1" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}|{.status.conditions[?(@.type=="Succeeded")].reason}' < /dev/null
}
suivant() { local j=$1 k=2; while [ -e "$j" ]; do j=${1%.*}-$k.${1##*.}; k=$((k + 1)); done; echo "$j"; }   # nom libre, jamais réécrit

etape_sec() {
  local j
  echo "## gabarit en service"
  tt_service > "$T/tt-service.json"
  attendu "S1 bundle du gabarit en service" "$(bundle_tt "$T/tt-service.json")" "$PIPE06"
  echo "     generation $(jq -r .metadata.generation "$T/tt-service.json"), gestionnaires $(jq -r '[.metadata.managedFields[].manager] | join(",")' "$T/tt-service.json")"
  attendu "S1 Trigger sample-app-deb-push : gabarit" "$(kubectl get triggers.triggers.tekton.dev -n declencheurs sample-app-deb-push -o jsonpath='{.spec.template.ref}' < /dev/null)" sample-app-deb
  attendu "S1 CronJob rattrapage-deb : GABARIT" "$(kubectl get cronjob -n declencheurs rattrapage-deb -o json < /dev/null | jq -r '.spec.jobTemplate.spec.template.spec.containers[0].env[] | select(.name == "GABARIT") | .value')" declencheurs/sample-app-deb
  echo "## témoin : declencheur.yaml de la 06 rendu avec 517161f1"
  rendre "$PIPE06" "$T/temoin"
  mesure "S2 spec rendue = spec en service (lignes changées)" "$(changees "$(diff_spec "$T/temoin-tt.json" "$T/tt-service.json")")" 0
  mesure "S2 étiquettes et annotations rendues = en service" "$(jq -c '.metadata | {labels, annotations}' "$T/temoin-tt.json")" "$(jq -c '.metadata | {labels, annotations}' "$T/tt-service.json")"
  mesure "S2 image du CronJob rendu = image en service" "$(jq -r '.[] | select(.kind == "CronJob") | .spec.jobTemplate.spec.template.spec.containers[0].image' "$T/temoin.json")" \
    "$(kubectl get cronjob -n declencheurs rattrapage-deb -o jsonpath='{.spec.jobTemplate.spec.template.spec.containers[0].image}' < /dev/null)"
  echo "## gabarit de la 07d : declencheur.yaml de la 06 rendu avec 8ca3739a"
  rendre "$PIPEGO" "$T/07d"
  une_ligne "S3 gabarit rendu face au gabarit en service" "$T/tt-service.json" "$T/07d-tt.json"
  echo "## S4 kubectl diff côté serveur (gestionnaire kubectl ; rien n'est écrit)"
  kubectl diff --server-side --field-manager=kubectl -f "$T/07d-tt.json" < /dev/null > "$T/kdiff" 2>&1 || true
  grep -E '^[-+] ' "$T/kdiff" | court | sed 's/^/     /'
  mesure "S4 lignes changées hors generation, retirée (517161f1), ajoutée (8ca3739a)" \
    "$(grep -E '^[-+] ' "$T/kdiff" | grep -vc 'generation:' || true) $(grep -E '^- ' "$T/kdiff" | grep -c "${PIPE06#*@}" || true) $(grep -E '^\+ ' "$T/kdiff" | grep -c "${PIPEGO#*@}" || true)" "2 1 1"
  mesure "S4 erreurs de kubectl diff" "$(grep -ciE '^error|conflict' "$T/kdiff" || true)" 0
  echo "## PipelineRun du gabarit de la 07d, à blanc, sous le nom $TEMOIN"
  kubectl get pipelinerun -n builds "$PR_DEB" -o json < /dev/null > "$T/service-pr.json"
  kubectl get pipelinerun -n builds s6-07d-deb4-1 -o json < /dev/null > "$T/s6-07d-deb4-1.json"
  attendu "S5 $PR_DEB en service : bundle" "$(bundle_pr "$T/service-pr.json")" "$PIPE06"
  echo "     $PR_DEB : UID $(jq -r .metadata.uid "$T/service-pr.json"), créé à $(jq -r .metadata.creationTimestamp "$T/service-pr.json"), $(jq -r '.status.conditions[0].reason' "$T/service-pr.json"), origine $(origine "$PR_DEB")"
  attendu "S5 s6-07d-deb4-1 : bundle" "$(bundle_pr "$T/s6-07d-deb4-1.json")" "$PIPEGO"
  attendu "S5 $TEMOIN absent avant" "$(kubectl get pipelinerun -n builds "$TEMOIN" -o name --ignore-not-found < /dev/null)" ""
  pr_rendu "$T/07d-tt.json" "$TEMOIN" "$T/pr-temoin.json"
  for c in "el-forgejo|$EL" "rattrapage-deb|$RD"; do
    temoin "S5 au nom de ${c%%|*}" "${c#*|}" "$T/pr-temoin.json" "$T/temoin-${c%%|*}.json"
    mesure "S5 ${c%%|*} : spec admise = spec de s6-07d-deb4-1 (lignes changées)" "$(changees "$(diff_spec "$T/s6-07d-deb4-1.json" "$T/temoin-${c%%|*}.json")")" 0
    une_ligne "S5 ${c%%|*} : spec admise face à $PR_DEB en service" "$T/service-pr.json" "$T/temoin-${c%%|*}.json"
  done
  attendu "S5 $TEMOIN absent après" "$(kubectl get pipelinerun -n builds "$TEMOIN" -o name --ignore-not-found < /dev/null)" ""
  echo "## Zot, Forgejo, rattrapage, Chains"
  mesure "S6 bundle de la pipeline 07d au tag 07d" "$(SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/tekton/pipelines/sample-app-deb:07d-4" < /dev/null)" "${PIPEGO#*@}"
  mesure "S7 tête de main dans Forgejo" "$(tete)" "$COMMIT"
  mesure "S7 CronJob rattrapage-deb suspendu" "$(suspendu)" false
  j=$(passages "$(date -u -d '-5 min' +%FT%TZ)" | tail -1)
  [ -n "$j" ] || { echo "KO   aucun passage de rattrapage-deb depuis 5 min" >&2; exit 1; }
  journal "$j"
  mesure "S7 dernier passage ($j) : PRESENT" "$(kubectl logs -n declencheurs "job/$j" < /dev/null | grep -c "^PRESENT|builds/$PR_DEB$" || true)" 1
  mesure "S8 PipelineRuns en cours dans builds" "$(en_cours)" 0
  mesure "S9 enveloppes de Chains sur le deb 07d ($B)" "$(envel "$B")" 4
  mesure "S9 enveloppes de Chains sur le deb en service 1.0.0-3 ($A)" "$(envel "$A")" 6
  echo "heure : $(date -u +%FT%TZ) (reconstruire refusé de 23:00 à 08:00 UTC)"
  ecarts
}

etape_gabarit() {
  local g0 u0 t0 j
  accord
  tt_service > "$T/tt-avant-gabarit.json"
  attendu "G0 bundle du gabarit en service" "$(bundle_tt "$T/tt-avant-gabarit.json")" "$PIPE06"
  jq 'del(.metadata.resourceVersion, .metadata.uid, .metadata.creationTimestamp, .metadata.generation, .metadata.managedFields, .status)' \
    "$T/tt-avant-gabarit.json" > "$T/avant-rendu.json"
  if [ -e "$T/avant.json" ]; then attendu "G0 avant.json déjà sauvé = objet en service" "$(cmp -s "$T/avant.json" "$T/avant-rendu.json" && echo égal || echo différent)" égal
  else cp "$T/avant-rendu.json" "$T/avant.json"; echo "OK   G0 objet en service sauvé : $T/avant.json (sha256 $(sha256sum < "$T/avant.json" | cut -c1-12)…)"; fi
  g0=$(jq -r .metadata.generation "$T/tt-avant-gabarit.json")
  u0=$(kubectl get pipelinerun -n builds "$PR_DEB" -o jsonpath='{.metadata.uid}' < /dev/null)
  rendre "$PIPEGO" "$T/07d"
  une_ligne "G0 gabarit rendu face au gabarit en service" "$T/tt-avant-gabarit.json" "$T/07d-tt.json"
  [ "$ECARTS" = 0 ] || { echo "KO   rendu non conforme : rien n'est appliqué" >&2; exit 1; }
  t0=$(date -u +%FT%TZ)
  echo "## application côté serveur à $t0"
  kubectl apply --server-side --field-manager=kubectl -f "$T/07d-tt.json" < /dev/null
  tt_service > "$T/tt-apres-gabarit.json"
  mesure "G1 bundle du gabarit en service" "$(bundle_tt "$T/tt-apres-gabarit.json")" "$PIPEGO"
  mesure "G1 generation" "$(jq -r .metadata.generation "$T/tt-apres-gabarit.json")" "$((g0 + 1))"
  mesure "G1 gestionnaires" "$(jq -r '[.metadata.managedFields[].manager] | join(",")' "$T/tt-apres-gabarit.json")" kubectl
  une_ligne "G1 gabarit en service face à avant.json" "$T/avant.json" "$T/tt-apres-gabarit.json"
  mesure "G1 étiquettes et annotations inchangées" "$(jq -c '.metadata | {labels, annotations}' "$T/tt-apres-gabarit.json")" "$(jq -c '.metadata | {labels, annotations}' "$T/avant.json")"
  mesure "G2 Trigger sample-app-deb-push : gabarit" "$(kubectl get triggers.triggers.tekton.dev -n declencheurs sample-app-deb-push -o jsonpath='{.spec.template.ref}' < /dev/null)" sample-app-deb
  j=$(premier_passage "$t0")
  journal "$j"
  mesure "G3 passage $j : PRESENT, aucune création" "$(kubectl logs -n declencheurs "job/$j" < /dev/null | grep -c "^PRESENT|builds/$PR_DEB$" || true) $(kubectl logs -n declencheurs "job/$j" < /dev/null | grep -c '^CREE' || true)" "1 0"
  mesure "G3 $PR_DEB : même UID" "$(kubectl get pipelinerun -n builds "$PR_DEB" -o jsonpath='{.metadata.uid}' < /dev/null)" "$u0"
  mesure "G3 PipelineRuns de builds créés depuis $t0" "$(kubectl get pipelineruns -n builds -o json < /dev/null | jq --arg t "$t0" '[.items[] | select(.metadata.creationTimestamp >= $t)] | length')" 0
  ecarts
}

SUSPENDU=0
etape_reconstruire() {
  local hm e0 a0 ar t0 j st u n
  accord
  hm=$(date -u +%H%M)
  [ "$hm" -ge 0800 ] && [ "$hm" -lt 2300 ] || { echo "KO   $(date -u +%H:%M:%S) UTC : reconstruire refusé de 23:00 à 08:00 UTC" >&2; exit 1; }
  echo "## départ"
  attendu "R0 bundle du gabarit en service" "$(bundle_tt <(tt_service))" "$PIPEGO"
  attendu "R0 PipelineRuns en cours dans builds" "$(en_cours)" 0
  attendu "R0 CronJob rattrapage-deb suspendu" "$(suspendu)" false
  attendu "R0 tête de main dans Forgejo" "$(tete)" "$COMMIT"
  kubectl get pipelinerun -n builds "$PR_DEB" -o json < /dev/null > "$T/ancien.json"
  attendu "R0 $PR_DEB : bundle" "$(bundle_pr "$T/ancien.json")" "$PIPE06"
  e0=$(envel "$B"); a0=$(envel "$A")
  echo "enveloppes de Chains : $B $e0, $A $a0"
  ar=$(suivant "$R/declencheurs-go-4-ancien-pr.json")
  jq '{name: .metadata.name, uid: .metadata.uid, creationTimestamp: .metadata.creationTimestamp, labels: .metadata.labels,
      signe: .metadata.annotations["chains.tekton.dev/signed"], spec: .spec, conditions: .status.conditions, results: .status.results,
      taskruns: [.status.childReferences[]? | {name, pipelineTaskName}]}' "$T/ancien.json" > "$ar"
  ! grep -qiE 'jeton|token' "$ar" || { echo "KO   motif jeton|token dans l'archive : arrêt avant toute purge" >&2; exit 1; }
  echo "OK   R0 $PR_DEB archivé : ${ar##*/} (UID $(jq -r .uid "$ar"), $(jq -r '.results | map(.name + "=" + .value) | join(" ")' "$ar" | court))"
  echo "## suspension, purge"
  trap '[ "$SUSPENDU" = 0 ] || echo "KO   CronJob rattrapage-deb laissé suspendu : étape reprendre, sur accord"' EXIT
  kubectl patch cronjob -n declencheurs rattrapage-deb --type merge -p '{"spec":{"suspend":true}}' < /dev/null > /dev/null
  SUSPENDU=1
  attendu "R1 CronJob rattrapage-deb suspendu" "$(suspendu)" true
  for _ in $(seq 65); do [ "$(actifs)" = 0 ] && break; sleep 2; done
  attendu "R1 passages actifs de rattrapage-deb" "$(actifs)" 0
  purger_pr "$PR_DEB" < /dev/null
  attendu "R1 $PR_DEB purgé" "$(kubectl get pipelinerun -n builds "$PR_DEB" -o name --ignore-not-found < /dev/null)" ""
  attendu "R1 TaskRuns restants de $PR_DEB" "$(kubectl get taskrun -n builds -l "tekton.dev/pipelineRun=$PR_DEB" -o name < /dev/null | grep -c . || true)" 0
  echo "     pods restants de $PR_DEB : $(kubectl get pods -n builds -l "tekton.dev/pipelineRun=$PR_DEB" -o name < /dev/null | grep -c . || true)"
  t0=$(date -u +%FT%TZ)
  kubectl patch cronjob -n declencheurs rattrapage-deb --type merge -p '{"spec":{"suspend":false}}' < /dev/null > /dev/null
  SUSPENDU=0
  attendu "R2 CronJob rattrapage-deb repris à $t0" "$(suspendu)" false
  echo "## reconstruction par le rattrapage"
  for _ in $(seq 180); do kubectl get pipelinerun -n builds "$PR_DEB" < /dev/null > /dev/null 2>&1 && break; sleep 1; done
  attendu "R2 $PR_DEB recréé" "$(kubectl get pipelinerun -n builds "$PR_DEB" -o name --ignore-not-found < /dev/null)" "pipelinerun.tekton.dev/$PR_DEB"
  u=$(kubectl get pipelinerun -n builds "$PR_DEB" -o jsonpath='{.metadata.uid}' < /dev/null)
  echo "     créé à $(kubectl get pipelinerun -n builds "$PR_DEB" -o jsonpath='{.metadata.creationTimestamp}' < /dev/null), UID $u"
  mesure "R2 UID différent de l'ancien" "$([ "$u" != "$(jq -r .uid "$ar")" ] && echo oui || echo non)" oui
  mesure "R2 origine (étiquettes)" "$(origine "$PR_DEB")" rattrapage
  j=$(premier_passage "$t0")
  journal "$j"
  mesure "R2 passage $j : CREE" "$(kubectl logs -n declencheurs "job/$j" < /dev/null | grep -c "^CREE|builds/$PR_DEB|commit $COMMIT|depot $DEPOT_GIT$" || true)" 1
  st=$(fin_pr "$PR_DEB")
  echo "fin à $(date -u +%H:%M:%S) : $st"
  kubectl get pipelinerun -n builds "$PR_DEB" -o json < /dev/null > "$T/neuf.json"
  mesure "R3 PipelineRun" "$st" "True|Succeeded"
  mesure "R3 bundle" "$(bundle_pr "$T/neuf.json")" "$PIPEGO"
  mesure "R3 spec = spec de s6-07d-deb4-1 (lignes changées)" "$(changees "$(diff_spec <(kubectl get pipelinerun -n builds s6-07d-deb4-1 -o json < /dev/null) "$T/neuf.json")")" 0
  kubectl get taskrun -n builds -l "tekton.dev/pipelineRun=$PR_DEB" -o json < /dev/null \
    | jq -r '.items[] | "\(.metadata.labels["tekton.dev/pipelineTask"])|\(.metadata.name)|\(.status.conditions[0].reason)"' | sort > "$T/taskruns"
  sed 's/^/     TaskRun /' "$T/taskruns"
  mesure "R3 TaskRuns réussis" "$(awk -F'|' '$3 == "Succeeded"' "$T/taskruns" | wc -l)/$(wc -l < "$T/taskruns")" 3/3
  kubectl get pods -n builds -l "tekton.dev/pipelineRun=$PR_DEB,app.kubernetes.io/component!=affinity-assistant" -o json < /dev/null \
    | jq -r '.items[] | "\(.metadata.labels["tekton.dev/pipelineTask"])|\(.spec.nodeName)|\(.spec.runtimeClassName // "-")"' | sort > "$T/pods"
  mesure "R3 pods (tâche|nœud|runtime)" "$(paste -sd' ' "$T/pods")" "construire|sc-build|kata preparer|sc-build|- publier|sc-build|-"
  attendu "R3 artefact (arrêt sans re-pointer s'il diffère)" "$(jq -r '.status.results | map(.name + "=" + .value) | sort | join(" ")' "$T/neuf.json")" \
    "IMAGE_DIGEST=sha256:$B IMAGE_URL=$REG/builds/sample-app-deb"
  mesure "R4 PipelineRun signé par Chains" "$(signe pipelinerun "$PR_DEB" < /dev/null)" true
  for n in $(cut -d'|' -f2 "$T/taskruns"); do echo "     TaskRun $n signé=$(signe taskrun "$n" < /dev/null)"; done
  echo "## audit de l'API (ssh et sudo sur sc-confiance)"
  mesure "R4 créations de $PR_DEB depuis $t0" "$(creations "$t0" "$PR_DEB" | paste -sd, -)" "1 declencheurs:rattrapage-deb 201"
  echo "## fin"
  for _ in $(seq 30); do [ "$(envel "$B")" -ge $((e0 + 2)) ] && break; sleep 2; done
  mesure "R5 enveloppes de Chains sur le deb 07d" "$e0 → $(envel "$B")" "$e0 → $((e0 + 2))"
  mesure "R5 enveloppes de Chains sur le deb 06" "$a0 → $(envel "$A")" "$a0 → $a0"
  j=$(premier_passage "$(date -u +%FT%TZ)")
  journal "$j"
  mesure "R5 passage suivant $j : PRESENT" "$(kubectl logs -n declencheurs "job/$j" < /dev/null | grep -c "^PRESENT|builds/$PR_DEB$" || true)" 1
  mesure "R5 CronJob rattrapage-deb suspendu" "$(suspendu)" false
  ecarts
}

etape_reprendre() {
  accord
  echo "avant : suspend=$(suspendu)"
  kubectl patch cronjob -n declencheurs rattrapage-deb --type merge -p '{"spec":{"suspend":false}}' < /dev/null > /dev/null
  attendu "CronJob rattrapage-deb suspendu" "$(suspendu)" false
}

etape_retour() {
  accord
  [ -s "$T/avant.json" ] || { echo "KO   $T/avant.json absent (étape gabarit)" >&2; exit 1; }
  attendu "bundle de avant.json" "$(bundle_tt "$T/avant.json")" "$PIPE06"
  kubectl apply --server-side --field-manager=kubectl -f "$T/avant.json" < /dev/null
  mesure "bundle du gabarit en service" "$(bundle_tt <(tt_service))" "$PIPE06"
  ecarts
}

for e in "$@"; do
  j=$(suivant "$R/declencheurs-go-4-$e.log")
  case $e in
    sec|gabarit|reconstruire|reprendre|retour)
      { echo "# declencheurs-go-4.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), journal ${j##*/}"; "etape_$e"; } 2>&1 \
        | sed -uE 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | tee "$j"
      rc=${PIPESTATUS[0]}; sed -i "s#$HOME#~#g" "$j"; [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
