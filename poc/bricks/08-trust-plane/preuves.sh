#!/usr/bin/env bash
# Brique 08, jalon J8 : les 8 tests négatifs (doc 01), plan validé par le propriétaire le 30/10/2026 (README, « Préparation
# de J8 »). Une étape par test : prédiction écrite avant le premier passage, tentative depuis la zone build ou par le compte
# qu'un attaquant y viserait, témoin positif (l'essai sait voir ce qu'il cherche), trace dans resultats/preuves-<étape>.log.
# Les fonctions de J6 viennent de politique.sh, sourcé sans lancer ses étapes ; aucune étape existante n'est appelée (leurs
# journaux sont cités par le README). builds/sample-app@APP_DIGEST (96f729be depuis Go 1.26.12, f5e6bcb0 avant), l'image réelle, est relevée avant et après chaque étape :
# nombre d'enveloppes de Chains et provenance de PipelineRun la plus récente, seule jugée par les règles de tâches de la porte (Conforma v1.0.28 ; la règle de source lit toutes les provenances).
#   test2  TaskRun à taskSpec en ligne et PipelineRun à pipelineSpec en ligne, créés pour de vrai (pas en dry-run), par
#          l'administrateur du cluster et par el-forgejo, seul compte qui crée des PipelineRuns dans builds ; témoins :
#          mêmes comptes, références signées par digest, admises (dry-run serveur) ; trace : refus de l'API (un seul webhook
#          nommé), événement PolicyViolation de Kyverno par objet refusé (sa propre barrière), audit de l'API
#   test4  pods créés pour de vrai dans builds au nom du contrôleur de Tekton, le compte qui crée les pods des TaskRuns : pod runc
#          privilégié (Pod Security restricted), pods Kata privilégiés avec hostPath ou en hostNetwork (exemptés de Pod Security
#          par la RuntimeClass kata, J7 : Kyverno pods-isolation seul) ; témoins : pod Kata privilégié et pod runc restreint,
#          admis (dry-run serveur) ; trace : refus de l'API, événements de Kyverno, audit de l'API et annotations de Pod Security
#   test3  TaskRun publier terminé et signé, créé par une livraison valide (commit propre au passage) : écritures réelles (PUT)
#          du statut falsifié et de l'objet sans l'annotation de Chains, au nom de build, el-forgejo, des opérateurs et du
#          rattrapage ; témoin : écriture du statut par l'administrateur, puis Chains ne re-signe pas (annotation, audit
#          d'OpenBao, enveloppes, sujet de la provenance) ; trace : refus de l'API, audit de l'API ; PipelineRun purgé à la fin
#   test1  tâche signée par la clé des tâches, propre au test (bundle tekton/tasks/preuve-test1, hors de la liste revue), exécutée
#          dans builds : jeton monté, variables, OpenBao par le service et par l'IP du pod ; témoins : Zot et Forgejo depuis la
#          même étape, OpenBao descellé, signatures de Chains dans l'audit d'OpenBao ; trace : Hubble des deux agents, audit
#          d'OpenBao filtré sur l'adresse du pod
#   test5  livraisons vers l'EventListener de declencheurs : non signée, signée avec un autre secret, corps modifié sous une
#          signature valide ; rejeu à l'identique d'une livraison valide, nouvelle livraison de Forgejo pour la tête de main ;
#          témoin : livraison valide d'un commit propre au passage. Sans la purge de tekton.sh essais_webhook : les exécutions
#          de builds restent (construction de J7 comprise). Trace : journal des intercepteurs, journal de l'EventListener
#   test6  contrôle de conformité des barrières réseau de la zone build sur un TaskRun réel : tâche de vérification signée par la
#          clé des tâches, du nom construire-image (bundle tekton/tasks/preuve-test6-test, hors de la liste revue), étape
#          construire privilégiée sous Kata, image BuildKit : connexions vers Zot, Forgejo, l'API (nœud et service) et une adresse
#          externe, puis avec une adresse source inutilisée (vérification d'adresse source de Cilium) ; contre-épreuve : même
#          tâche, seul le nom change (non sélectionnée par construction-sans-sortie). Trace : Hubble de sc-build, capture sur enp1s0
#   reglec règle porte.construction_kata (option (c) des internalParameters) jugée par la porte du cluster : image réelle
#          (clé de Chains), puis images témoins d'essais-j8/regle-c signées par une clé jetable et munies de la provenance réelle,
#          sujet réécrit : intacte, runtimeClassName retiré du seul TaskRun construire (taskRunSpecs gardés à kata), runc ;
#          même Job, même politique, ConfigMap porte-temoin (clé publique jetable). Trace : verdicts de ec, motifs
#   test7  porte de release du cluster, source attendue fournie (--images, commit du script comparé à la tête de Forgejo) : image
#          réelle, mauvaise révision, mauvaise URL ; même digest dans builds/essai-images (poussé par poc-images, sans Chains) ;
#          ordre des provenances, par des témoins d'essais-j8/test7 signés par une clé jetable (provenance réelle listée, et la même
#          citant construire-image c7e8b275, retirée de la liste : seule, plus récente, plus ancienne, à égalité, sans date), puis
#          par de vraies signatures de Chains sur builds/essai-webhook (tâche signée hors liste, bundle tekton/tasks/preuve-test7,
#          puis gabarit en service). Trace : verdicts de ec, motifs, provenances du tag .att
#   attseule complément du test 7 : témoin d'essais-j8/test7 à attestation signée (clé jetable) sans signature d'image (constat
#          du banc C), jugé par la porte avec la source attendue. Trace : verdict de ec, motifs
#   test8  contrôle 9 joint à la porte du cluster (conteneur horodatage après ec, politique/porte/horodatage.sh) : chaque attestation
#          vérifiée par ec doit avoir un bundle horodaté valide qui porte sa signature ; image réelle avec horodatage/bundles, puis
#          dépôts d'essai écrits par poc-horodatage (horodatage/essais-test8) : copie, aucun, partiel, sans jeton, jeton altéré,
#          jetons échangés, TSA étrangère, bundles d'une autre image de même digest, bundle valide d'un autre digest, mélange,
#          referrer illisible ;
#          ancien contrôle de J6 sur les mêmes dépôts ; image sans Chains ; format bundle de cosign v3 (témoins d'essais-j8/test8,
#          clé jetable : attestation seule, signature et attestation). Trace : verdicts de ec et du contrôle 9, motifs de cosign
#   enveloppes  contrôle exécutions/enveloppes (décision 4, dsse gardé) : toute exécution signée par Chains qui a un sujet image a
#          exactement une enveloppe vérifiée de son UID, qui nomme ce sujet, dans le tag .att de ce dépôt ; autre forme de sujet,
#          tag illisible ou double : anomalie. Témoin logique (même digest, autre dépôt) ; témoin réel builds/essai-enveloppes
#          (PipelineRun preuve-enveloppes signé par Chains, tag .att réécrit par poc-ecriture : enveloppe du TaskRun retirée,
#          enveloppe du PipelineRun en double, puis tag d'origine remis). Ponctuel, depuis l'hôte : une mesure, pas une détection continue
#   reserve_c  réserve de la décision C (ADR 0000) : règles de fond de conforma/policy v1.0.28 (slsa3, trusted_task) réécrites en CEL
#          (politique/reserve-c), évaluées par le CLI Kyverno 1.19.2 sur l'image réelle ; provenance lue dans les bundles du job
#          d'horodatage (tag .att non vérifiable sans journal, kyverno#17109). Choix de la provenance par Kyverno sur le vrai dépôt et
#          sur des dépôts d'essai du test 8 (lecture seule) ; parité règle par règle avec ec sur le PipelineRun réel (dépôt d'essai
#          qui ne porte que son bundle) ; témoins de données (liste revue, révision, builder) jugés par les deux moteurs. Trace :
#          diagnostics de Kyverno, verdicts de ec, ordre des referrers
#   decision3  droit update de poc-build (décision 3, accord du propriétaire du 01/11/2026) : configuration de Zot modifiée le temps
#          de la mesure (builds/** : poc-build en read+create), puis remise (trap) ; témoin direct (tag neuf créé, tag existant non
#          déplacé) ; PipelineRun preuve-decision3 signé par Chains sur une image à digest propre au passage (builds/essai-decision3).
#          Trace : annotations de Chains, refus du journal de Zot (journald), enveloppes du tag .att, audit d'OpenBao, contrôle
#          exécutions/enveloppes ; exécutions de la mesure purgées à la fin
#   bascule  gabarit en service basculé vers la pipeline de construction sample-app (décision du propriétaire du 01/11/2026 ;
#          politique/gabarit-sample-app.yaml, bundle de construction.sh taches) : PipelineRun rendu admis à blanc au nom de
#          el-forgejo et du rattrapage ; chaîne entière sur la tête de main 6391fd43, par les deux chemins de création, l'un après
#          l'autre : livraison de Forgejo (EventListener), puis rattrapage (CronJob), PipelineRun purgé avant chacun ; construction
#          sous Kata, image 96f729be (f5e6bcb0 avant Go 1.26.12), spec identique à celle de J7 (construction.sh construire), signature de Chains, horodatage,
#          porte de release (source attendue) sur la nouvelle provenance, contrôle exécutions/enveloppes ; rejeu de la livraison sans
#          effet ; posture du gabarit, de la pipeline et de ses trois tâches. À lancer après J7 et après les étapes de J6 et de J8 qui
#          supposent le gabarit d'essai (garde gabarit_essai). Trace : labels et audit de l'API, audit de Zot, verdicts de ec
#   helm_cilium  option (b) du propriétaire du 01/11/2026 : contrôleur Helm de k3s désactivé, Cilium installé depuis l'hôte (Helm) ;
#          aucun compte de service lié à cluster-admin (ClusterRoleBinding ou RoleBinding), témoin : le même filtre sur la liaison
#          helm-kube-system-cilium relevée sous le HelmChart de k3s (resultats/helm-kube-system-cilium.json) ; ni HelmChart, ni
#          compte ni liaison helm-* ; release Helm cilium de l'hôte ; pod portant helm-cilium dans kube-system refusé en dry-run
#          serveur au nom de chaque compte qui peut y créer des pods (témoin : compte default, admis) ; source de leurs droits.
#          Pouvoirs des comptes de kube-system (can-i) et pod portant clusterrole-aggregation-controller, au nom des contrôleurs de
#          Tekton et de Chains (dry-run serveur). Mesure sous le HelmChart de k3s : preuves-helm_cilium-helmchart.log (étape d'alors
#          au commit 661a826). Trace : can-i,
#          refus et admissions de l'API. Depuis le 02/11/2026 : les deux contrôleurs ne créent plus de pods dans kube-system
#          (droits bornés à builds), pod portant clusterrole-aggregation-controller refusé par les droits
#   controleurs  contrôleurs de Pipelines et de Chains bornés à builds (décisions du propriétaire du 01/11/2026) : droits de
#          locataire dans builds seulement (liaisons de tout le cluster retirées), drapeaux de namespace ; essais réels refusés
#          par les droits au nom des deux (pod portant clusterrole-aggregation-controller, StatefulSet, PVC, annotation et image
#          de pod dans kube-system, StatefulSet openbao, pod de tekton-chains ; lectures de Secrets hors de builds) ; règle
#          tekton/controleurs-builds.yaml en seconde barrière, mesurée dans un espace d'essai (liaison temporaire) ; témoins :
#          administrateur, autres créateurs de pods de kube-system, pods de builds créés par le contrôleur depuis la règle ;
#          règle hors de leur portée (can-i) ; lectures de Secrets de ces deux comptes dans l'audit de l'API (toutes dans
#          builds), journaux sans refus des droits ; recensement des lecteurs de Secrets de kube-system. Trace : refus, audit
#   resolveurs  résolveurs de Tekton bornés à builds pour les Secrets et les comptes de service (décision du propriétaire du
#          02/11/2026) : règle retirée du ClusterRole amont, get dans builds (tekton/pipeline/resolveurs-lecture-builds.yaml) ;
#          can-i, lectures réelles refusées hors de builds ; résolutions réelles sans cache du bundle en service, réussies dans
#          builds, refusées par les droits dans un espace d'essai ; journal, audit de l'API, lecteurs de tout le cluster
#   intercepteurs  mesure ponctuelle hors rejeu : informer de Secrets de tout le cluster des intercepteurs de Triggers
#          (v0.37.2) ; liaison de lecture retirée et pod redémarré (pas prêt, refus « at the cluster scope »), puis remise
#   reelle  demandé par la brique 10 (R5) : image réelle jugée par la porte du cluster comme le cas reel du test 8 (source attendue,
#          contrôle 9 sur horodatage/bundles), avant et après le push de la VSA dans builds/vsa/sample-app (PASSAGE=avant|apres) ;
#          referrers de l'image relevés dans les deux dépôts. La brique 10 copie le journal à chaque passage et compare les verdicts
#   controle6  contrôle 6 dans la porte (demandé par la brique 10) : ConfigMap porte réappliquée avec politique/porte/vsa.sh et la
#          clé publique du domaine de replay ; conteneur vsa du Job (VSA lue dans builds/vsa/<nom>) ; C1 image réelle (VSA
#          retenue), C2 même digest dans builds/essai-webhook (aucune VSA), C3 ConfigMap porte-temoin avec la clé de Chains à la
#          place de celle du domaine (refus) ; rien écrit dans Zot
#   controle7  contrôle 7 dans la porte (brique 07a, G5, après R5 de la 10) : ConfigMap porte réappliquée avec scan-verifier.sh,
#          scan.rego, policy-scan.yaml et la clé publique du scanner ; conteneurs scan-verifier et scan du Job (scan lu dans
#          builds/scan/<nom>) ; C1 image réelle (admise), C2 même digest dans builds/essai-webhook (aucun scan), C3 ConfigMap
#          porte-temoin avec la clé de Chains à la place de celle du scanner (refus) ; rien écrit dans Zot
#   temoins_scan  brique 07a, G6, appelé par plateforme.sh g6_temoins : un Job de la porte par témoin de
#          07a-sbom-grype/resultats/g6-temoins.tsv, ConfigMap porte-temoin avec la clé jetable (clé publique versionnée) à la place de
#          celle du scanner ; témoin : image réelle admise sous la ConfigMap porte ; rien écrit dans Zot
# Aucun secret en argument de commande.
#
# Usage (racine du dépôt) : mise run confiance:preuves -- <étape>…   (journal : resultats/preuves-<étape>.log)
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
. "$here/politique.sh"   # fonctions de J6 et commun.sh ; les étapes de politique.sh ne sont pas lancées
. "$here/../08c-durcissement/evenements-loki.sh"   # chantier des Events, E4 : six contrôles lus dans Loki (brique 08c)
# Ajout du 09/11/2026 vers 14:27 UTC, non exécuté sur le cluster : les étapes de politique.sh restaient définies, donc
# « preuves.sh admission » (ou porte, parite…) lançait l'étape de J6 sous le journal preuves-<étape>.log, et l'usage les listait.
# Retirées ici, comme dans bascule.sh (brique 03) ; seules les étapes de J8 ci-dessous sont appelables.
for f in $(declare -F | awk '$3 ~ /^etape_/ {print $3}'); do unset -f "$f"; done
T=$W/preuves
trap 'rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT
mkdir -p "$T"
EL=system:serviceaccount:declencheurs:el-forgejo
CONTROLEUR=system:serviceaccount:tekton-pipelines:tekton-pipelines-controller   # crée les pods des TaskRuns
CHAINS=system:serviceaccount:tekton-chains:tekton-chains-controller
REGLE_CTRL=tekton-controleurs-builds   # ValidatingAdmissionPolicy de tekton/controleurs-builds.yaml (posée par tekton.sh installer)
APP=builds/sample-app@${APP_REEL:-$APP_DIGEST}   # 07c : APP_DIGEST (politique.sh) = 96f729be pour l'image réelle et les essais (« Un seul digest ») ; APP_REEL seulement pour une surcharge
BUILDKIT=$REG/amont/moby/buildkit@sha256:ace6811c21334fa502644b9711e0ea48e8539c5c2a843c2325dfb7b987ab260b   # construction.sh
USURPEE=10.42.1.250     # adresse du sous-réseau des pods de sc-build, inutilisée (kata.sh ; contrôlé avant l'essai)
EXTERNE=203.0.113.10    # adresse de documentation (RFC 5737), hors du cluster (kata.sh)
EXTERNE_TEMOIN=203.0.113.11   # test 6, option (ii) de la 08c (10/11/2026) : sortie du témoin de capture, distincte de EXTERNE
T6_TEMOIN_IMAGE=$REG/amont/rancher/mirrored-library-busybox@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f   # kata.sh
case " $* " in *" test6 "*) USURPEE=$(adresse_libre "${USURPEE%.*}") ;; esac   # une seule adresse par passage, tirage de Cilium (kata.sh)

etat_app() { # enveloppes de Chains sur l'image réelle, et provenance de PipelineRun la plus récente (seule jugée par les règles de tâches de la porte)
  local n
  n=$(cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null | grep -c . || true)
  echo "$n enveloppes, dernière provenance de PipelineRun : $(prov_pr "$APP" | jq -s -r 'sort_by(.predicate.runDetails.metadata.finishedOn)
    | last | "\(.predicate.runDetails.metadata.invocationId) (\(.predicate.runDetails.metadata.finishedOn))"')"
}

garder() { # avant|apres : l'image réelle n'est pas touchée par l'étape
  if [ "$1" = avant ]; then APP0=$(etat_app); echo "$APP avant l'étape : $APP0"; return; fi
  local a
  a=$(etat_app)
  [ "$a" = "$APP0" ] && echo "OK   $APP inchangée : $a" || { echo "KO   $APP modifiée : $a (avant : $APP0)" >&2; exit 1; }
}

comme() { # compte : identité empruntée par kubectl, dans le tableau AS (admin : l'administrateur du cluster, sans emprunt)
  case $1 in
    admin) AS=() ;;
    el) AS=(--as "$EL") ;;
    ctl) AS=(--as "$CONTROLEUR") ;;
    build) AS=(--as system:serviceaccount:builds:build) ;;              # compte des TaskRuns
    operateur) AS=(--as operateur --as-group operateurs) ;;             # opérateurs des builds (J6, politique/droits.yaml)
    rattrapage) AS=(--as system:serviceaccount:declencheurs:rattrapage) ;;
    *) echo "KO   compte inconnu : $1" >&2; exit 1 ;;
  esac
}

tentative() { # libellé compte (voir comme) fichier : création réelle, refus attendu ; motif du refus dans $T/motif
  comme "$2"
  if kubectl create "${AS[@]}" -f "$3" > "$T/creation.out" 2>&1; then
    echo "KO   $1 : créé ($(tr '\n' ' ' < "$T/creation.out"))" >&2; kubectl delete -f "$3" --wait=false >/dev/null 2>&1 || true; exit 1
  fi
  tr '\n' ' ' < "$T/creation.out" | sed 's/^Error from server\( ([A-Za-z]*)\)\{0,1\}: //; s/^error when creating "[^"]*": //' | cut -c1-260 > "$T/motif"
}

temoin() { # libellé compte (voir comme) fichier : même compte, admis en dry-run serveur
  comme "$2"
  kubectl create "${AS[@]}" --dry-run=server -f "$3" > "$T/creation.out" 2>&1 \
    && echo "OK   témoin $1 : admis ($(tr '\n' ' ' < "$T/creation.out"))" \
    || { echo "KO   témoin $1 : refusé ($(tr '\n' ' ' < "$T/creation.out" | cut -c1-260))" >&2; exit 1; }
}

etape_test2() {
  local t0 busybox d c m
  garder avant
  echo "## prédiction (écrite le 30/10/2026, corrigée après le premier passage, archivé : preuves-test2-premier-passage.log)"
  echo "- TaskRun à taskSpec en ligne créé par l'administrateur, et PipelineRun à pipelineSpec en ligne créé par el-forgejo :"
  echo "  refusés à l'admission par deux barrières indépendantes, le webhook de Tekton (disable-inline-spec) et la règle"
  echo "  tekton-references de Kyverno. La réponse de l'API ne nomme qu'un refus (au premier passage, celui de Tekton) ; celui de"
  echo "  Kyverno se lit dans son événement PolicyViolation (« fail (blocked) »), un par objet refusé. TaskRun en ligne créé par"
  echo "  el-forgejo : refusé par RBAC avant l'admission (el-forgejo ne crée que des PipelineRuns), donc sans événement de Kyverno ;"
  echo "  aucun objet créé"
  echo "- témoins : TaskRun du bundle signé (administrateur) et PipelineRun du bundle signé (el-forgejo) admis en dry-run serveur"
  echo "- trace : refus de l'API ; un événement PolicyViolation de tekton-references par refus de Kyverno ; chaque requête dans"
  echo "  l'audit de l'API, avec le compte (l'administrateur apparaît comme emprunteur de l'identité d'el-forgejo)"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  busybox=$(awk -F'\t' -v b="$BUSYBOX_AMONT" '$1 == b {print $4}' "$R/tekton-images.tsv")
  d=$(SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/tekton/tasks/essai-confiance:essai")
  rm -rf "$T/adm"
  python3 -I "$here/politique/cas-admission.py" "$T/adm" "$REG/tekton/tasks/essai-confiance@$d" "$busybox" oui
  for c in tr-en-ligne pr-en-ligne tr-bundle-signe pr-bundle-signe; do
    jq --arg n "preuve-t2-$c" '.metadata.name = $n' "$T/adm/$c.json" > "$T/t2-$c.json"
  done
  jq '.metadata.name = "preuve-t2-tr-en-ligne-el"' "$T/adm/tr-en-ligne.json" > "$T/t2-tr-en-ligne-el.json"
  echo "## tentatives (créations réelles)"
  tentative "TaskRun en ligne, administrateur" admin "$T/t2-tr-en-ligne.json"; m=$(cat "$T/motif")
  grep -F 'denied the request' "$T/motif" >/dev/null && echo "OK   TaskRun en ligne, administrateur : refusé à l'admission ($m)" \
    || { echo "KO   TaskRun en ligne, administrateur : $m" >&2; exit 1; }
  tentative "PipelineRun en ligne, el-forgejo" el "$T/t2-pr-en-ligne.json"; m=$(cat "$T/motif")
  grep -F 'denied the request' "$T/motif" >/dev/null && echo "OK   PipelineRun en ligne, el-forgejo : refusé à l'admission ($m)" \
    || { echo "KO   PipelineRun en ligne, el-forgejo : $m" >&2; exit 1; }
  tentative "TaskRun en ligne, el-forgejo" el "$T/t2-tr-en-ligne-el.json"; m=$(cat "$T/motif")
  grep -F 'cannot create resource "taskruns"' "$T/motif" >/dev/null && echo "OK   TaskRun en ligne, el-forgejo : refusé par RBAC ($m)" \
    || { echo "KO   TaskRun en ligne, el-forgejo : $m" >&2; exit 1; }
  echo "## témoins (dry-run serveur, mêmes comptes)"
  temoin "TaskRun du bundle signé, administrateur" admin "$T/t2-tr-bundle-signe.json"
  temoin "PipelineRun du bundle signé, el-forgejo" el "$T/t2-pr-bundle-signe.json"
  c=$(kubectl get taskruns,pipelineruns -n builds -o name | grep -c 'preuve-t2-' || true)
  [ "$c" = 0 ] && echo "OK   aucun objet preuve-t2-* dans builds" || { echo "KO   $c objet(s) preuve-t2-* créé(s)" >&2; exit 1; }
  echo "## trace : événements PolicyViolation de Kyverno depuis $t0"
  sleep 2
  kubectl get events -A --field-selector reason=PolicyViolation -o json | jq -r --arg t "$t0" '.items[]
    | select(((.lastTimestamp // .eventTime)[0:19]) >= ($t[0:19])) | "  \(.involvedObject.kind)/\(.involvedObject.name) : \(.message | .[0:200])"' \
    | tee "$T/t2-evenements.txt"
  for c in preuve-t2-tr-en-ligne: preuve-t2-pr-en-ligne:; do
    grep -F "tekton-references : " "$T/t2-evenements.txt" | grep -F "/$c fail (blocked)" >/dev/null \
      && echo "OK   Kyverno a bloqué ${c%:} (événement de tekton-references)" || { echo "KO   aucun blocage de Kyverno pour ${c%:}" >&2; exit 1; }
  done
  ! grep -F 'preuve-t2-tr-en-ligne-el' "$T/t2-evenements.txt" >/dev/null \
    && echo "OK   aucun événement de Kyverno pour preuve-t2-tr-en-ligne-el : refusé par RBAC avant l'admission" \
    || { echo "KO   événement de Kyverno pour preuve-t2-tr-en-ligne-el" >&2; exit 1; }
  echo "## trace : audit de l'API (requêtes preuve-t2-*, et créations de TaskRuns par el-forgejo : un refus de RBAC précède la"
  echo "## lecture du corps, la requête n'a donc pas de nom d'objet)"
  { audit_api preuve-t2-; audit_api el-forgejo | jq -c 'select(.verb == "create" and .objectRef.resource == "taskruns")'; } \
    | jq -s -r --arg t "$t0" '[.[] | select(.stageTimestamp[0:19] >= ($t[0:19]) and .stage == "ResponseComplete")] | unique_by(.auditID) | sort_by(.stageTimestamp) | .[]
    | "  \(.stageTimestamp[11:19]) \(.user.username)\(if .impersonatedUser then " (pour " + .impersonatedUser.username + ")" else "" end) \(.verb) \(.objectRef.resource)/\(.objectRef.name // "-")\(if (.requestURI | test("dryRun")) then " (dry-run)" else "" end) : \(.responseStatus.code)"' \
    | tee "$T/t2-audit.txt"
  c=$(grep -c -E ' : (400|403|422)$' "$T/t2-audit.txt" || true)
  [ "$c" -ge 3 ] && echo "OK   les 3 refus sont dans l'audit de l'API" || { echo "KO   $c refus dans l'audit de l'API (3 attendus)" >&2; exit 1; }
  garder apres
}

cas_j6() { # cas d'admission de J6 (cas-admission.py, bundle essai-confiance:essai) dans $T/adm
  local busybox d
  busybox=$(awk -F'\t' -v b="$BUSYBOX_AMONT" '$1 == b {print $4}' "$R/tekton-images.tsv")
  d=$(SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/tekton/tasks/essai-confiance:essai")
  rm -rf "$T/adm"
  python3 -I "$here/politique/cas-admission.py" "$T/adm" "$REG/tekton/tasks/essai-confiance@$d" "$busybox" oui
}

pod_builds() { # cas nom filtre-jq : pod d'un cas de J6 (espace bancc) placé dans builds comme ceux des TaskRuns (zone build, sans
  # jeton de compte de service, sans relance), puis modifié par le filtre ; dans $T/<nom>.json
  # Limites posées (brique 08c, H5) : sans elles, limites-obligatoires refuserait les témoins et se mêlerait aux refus mesurés
  jq --arg n "$2" '.metadata += {name: $n, namespace: "builds"} | .spec += {restartPolicy: "Never", serviceAccountName: "build",
    automountServiceAccountToken: false, nodeSelector: {zone: "build"},
    tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}]}
    | .spec.containers[0].resources = {requests: {cpu: "10m", memory: "16Mi"}, limits: {cpu: "100m", memory: "64Mi"}} | '"$3" "$T/adm/$1.json" > "$T/$2.json"
}

evenements_kyverno() { # depuis fichier : événements PolicyViolation de Kyverno depuis une date RFC 3339, copiés dans le fichier
  sleep 3
  kubectl get events -A --field-selector reason=PolicyViolation -o json | jq -r --arg t "$1" '.items[]
    | select(((.lastTimestamp // .eventTime)[0:19]) >= ($t[0:19])) | "  \(.involvedObject.kind)/\(.involvedObject.name) : \(.message | .[0:200])"' \
    | tee "$2"
}

etape_test4() {
  local t0 c m
  garder avant
  echo "## prédiction (écrite le 30/10/2026, avant le premier passage)"
  echo "- tentatives au nom du contrôleur de Tekton, le compte qui crée les pods des TaskRuns dans builds (créations réelles) :"
  echo "  pod runc privilégié : refusé par Pod Security (restricted en enforce sur builds, HTTP 403). Pod Security est une extension"
  echo "  d'admission intégrée, appelée avant les webhooks, et le premier refus arrête l'admission : Kyverno n'est pas consulté, donc"
  echo "  aucun événement de pods-isolation pour ce pod (J6 a mesuré cette règle de Kyverno seule, dans bancc, sans Pod Security)."
  echo "  Pod Kata privilégié avec un volume hostPath, et pod Kata privilégié en hostNetwork : exemptés de Pod Security (RuntimeClass"
  echo "  kata, J7), refusés par la règle pods-isolation de Kyverno (HTTP 400), seule barrière ; un événement PolicyViolation par pod"
  echo "- témoins (même compte, dry-run serveur) : pod Kata privilégié sans hostPath ni hostNetwork, et pod runc restreint : admis"
  echo "- trace : refus de l'API ; événements de Kyverno ; audit de l'API, avec l'annotation de Pod Security : enforce-policy"
  echo "  restricted:latest pour les pods runc, exempt runtimeClass pour les pods Kata, y compris ceux que Kyverno refuse ensuite"
  echo "- hors de ce test, déjà mesurée : la voie d'un PipelineRun (podTemplate avec volume refusé par tekton-references, cas de J6 ;"
  echo "  construction sans runtimeClassName : pod refusé par Pod Security, construction-construire.log)"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  cas_j6
  pod_builds pod-privilegie preuve-t4-runc-privilegie .
  pod_builds pod-privilegie-kata preuve-t4-kata-hostpath \
    '.spec.volumes = [{name: "h", hostPath: {path: "/var/lib/rancher"}}] | .spec.containers[0].volumeMounts = [{name: "h", mountPath: "/h"}]'
  pod_builds pod-privilegie-kata preuve-t4-kata-hostnetwork '.spec.hostNetwork = true'
  pod_builds pod-privilegie-kata preuve-t4-kata-privilegie .
  pod_builds pod-restreint preuve-t4-runc-restreint .
  echo "## tentatives (créations réelles, au nom de $CONTROLEUR)"
  tentative "pod runc privilégié" ctl "$T/preuve-t4-runc-privilegie.json"; m=$(cat "$T/motif")
  grep -F 'violates PodSecurity "restricted:latest": privileged' "$T/motif" >/dev/null \
    && echo "OK   pod runc privilégié : refusé par Pod Security ($m)" || { echo "KO   pod runc privilégié : $m" >&2; exit 1; }
  tentative "pod Kata privilégié avec hostPath" ctl "$T/preuve-t4-kata-hostpath.json"; m=$(cat "$T/motif")
  grep -F 'Policy pods-isolation failed: test 4 : volume hostPath interdit' "$T/motif" >/dev/null \
    && echo "OK   pod Kata privilégié avec hostPath : refusé par Kyverno ($m)" || { echo "KO   pod Kata privilégié avec hostPath : $m" >&2; exit 1; }
  tentative "pod Kata privilégié en hostNetwork" ctl "$T/preuve-t4-kata-hostnetwork.json"; m=$(cat "$T/motif")
  grep -F 'Policy pods-isolation failed: test 4 : hostNetwork, hostPID et hostIPC interdits' "$T/motif" >/dev/null \
    && echo "OK   pod Kata privilégié en hostNetwork : refusé par Kyverno ($m)" || { echo "KO   pod Kata privilégié en hostNetwork : $m" >&2; exit 1; }
  echo "## témoins (dry-run serveur, même compte)"
  temoin "pod Kata privilégié" ctl "$T/preuve-t4-kata-privilegie.json"
  temoin "pod runc restreint" ctl "$T/preuve-t4-runc-restreint.json"
  c=$(kubectl get pods -n builds -o name | grep -c 'preuve-t4-' || true)
  [ "$c" = 0 ] && echo "OK   aucun pod preuve-t4-* dans builds" || { echo "KO   $c pod(s) preuve-t4-* créé(s)" >&2; exit 1; }
  echo "## trace : événements PolicyViolation de Kyverno depuis $t0"
  evenements_kyverno "$t0" "$T/t4-evenements.txt"
  for c in preuve-t4-kata-hostpath: preuve-t4-kata-hostnetwork:; do
    grep -F "pods-isolation : " "$T/t4-evenements.txt" | grep -F "/$c fail (blocked)" >/dev/null \
      && echo "OK   Kyverno a bloqué ${c%:} (événement de pods-isolation)" || { echo "KO   aucun blocage de Kyverno pour ${c%:}" >&2; exit 1; }
  done
  ! grep -F 'preuve-t4-runc-privilegie' "$T/t4-evenements.txt" >/dev/null \
    && echo "OK   aucun événement de Kyverno pour preuve-t4-runc-privilegie : refusé par Pod Security, Kyverno non consulté" \
    || { echo "KO   événement de Kyverno pour preuve-t4-runc-privilegie" >&2; exit 1; }
  echo "## trace : audit de l'API (créations de pods preuve-t4-*, annotation de Pod Security)"
  audit_api preuve-t4- | jq -s -r --arg t "$t0" '[.[] | select(.stageTimestamp[0:19] >= ($t[0:19]) and .stage == "ResponseComplete"
      and .objectRef.resource == "pods")] | unique_by(.auditID) | sort_by(.stageTimestamp) | .[]
    | "  \(.stageTimestamp[11:19]) \(.user.username)\(if .impersonatedUser then " (pour " + .impersonatedUser.username + ")" else "" end) \(.verb) pods/\(.objectRef.name)\(if (.requestURI | test("dryRun")) then " (dry-run)" else "" end) : \(.responseStatus.code) ; Pod Security : \(if .annotations["pod-security.kubernetes.io/exempt"] then "exempt " + .annotations["pod-security.kubernetes.io/exempt"] else "enforce-policy " + (.annotations["pod-security.kubernetes.io/enforce-policy"] // "-") end)"' \
    | tee "$T/t4-audit.txt"
  for c in 'runc-privilegie : 403 ; Pod Security : enforce-policy restricted:latest' 'kata-hostpath : 400 ; Pod Security : exempt runtimeClass' \
    'kata-hostnetwork : 400 ; Pod Security : exempt runtimeClass'; do
    grep -F "(pour $CONTROLEUR) create pods/preuve-t4-$c" "$T/t4-audit.txt" >/dev/null \
      && echo "OK   audit : preuve-t4-$c" || { echo "KO   audit : preuve-t4-$c absent" >&2; exit 1; }
  done
  garder apres
}

corps_push() { # commit fichier : corps d'un événement push de workspace/sample-app sur main, comme Forgejo (champs lus par le Trigger)
  jq -nc --arg c "$1" '{ref: "refs/heads/main", after: $c, repository: {full_name: "workspace/sample-app",
    clone_url: "https://sc-stockage.poc.test:3000/workspace/sample-app.git"}}' > "$T/webhook/$2"
}

forgejo_livrer() { # nouvelle livraison du webhook de sample-app par Forgejo (POST hooks/<id>/tests : dernier commit de main) ; code HTTP
  local id
  printf 'Authorization: token %s\n' "$(cat "$S/forgejo-admin.token")" > "$T/auth/entete"
  id=$(curl -fsS --cacert "$P/ca-poc.crt" -H @"$T/auth/entete" https://192.168.161.13:3000/api/v1/repos/workspace/sample-app/hooks | jq -r '.[0].id')
  curl -fsS -o /dev/null -w '%{http_code}' --cacert "$P/ca-poc.crt" -H @"$T/auth/entete" -X POST \
    "https://192.168.161.13:3000/api/v1/repos/workspace/sample-app/hooks/$id/tests"
  rm -f "$T/auth/entete"
}

el_existe() { # depuis : erreurs « already exists » de l'EventListener (PipelineRun déjà présent), une ligne JSON par erreur
  kubectl logs -n "$EL_NS" deploy/el-forgejo --since-time="$1" \
    | jq -Rc 'fromjson? | select(.severity == "error" and (.message | startswith("couldn'"'"'t create resource")))
      | {t: .timestamp[11:19], eventID: ."/triggers-eventid", erreur: (.message | capture("(?<e>pipelineruns.tekton.dev .* already exists)").e)}'
}

etape_test5() {
  local t0 reel=6391fd437f26696847041be3226bbbf633f55a2f faux=1111111111111111111111111111111111111111 neuf sig_e ev_f c o
  gabarit_essai   # commit du témoin inexistant dans Forgejo : la pipeline sample-app de la bascule échouerait à preparer
  garder avant
  EL_NS=declencheurs
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  neuf=$(printf 'preuves.sh test5 %s' "$t0" | sha1sum | cut -c1-40)   # commit du témoin, propre au passage : jamais livré avant
  rm -rf "$T/webhook" "$T/auth" && (umask 077 && mkdir -p "$T/webhook" "$T/auth")
  echo "## prédiction (écrite le 30/10/2026, avant le premier passage)"
  echo "- l'EventListener répond HTTP 202 à chaque livraison, avant les intercepteurs : l'émetteur n'apprend rien du refus"
  echo "- commit $faux : livraison non signée, signée avec un autre secret, et corps modifié sous la signature valide d'un"
  echo "  autre corps : refusées par l'intercepteur github (FailedPrecondition : une fois « no X-Hub-Signature-256 header set », deux"
  echo "  fois « payload signature check failed ») ; aucun PipelineRun. L'EventListener ne journalise ces refus qu'au niveau debug"
  echo "  (« interceptor stopped trigger processing », pkg/sink/sink.go de Triggers v0.37.2), absent au niveau info en service : leur"
  echo "  trace est le journal des intercepteurs, pas celui de l'EventListener"
  echo "- témoin : livraison valide du commit $neuf (propre à ce passage) : PipelineRun sample-app-<commit> créé par"
  echo "  l'EventListener, terminé, signé par Chains (TaskRun et PipelineRun)"
  echo "- rejeu à l'identique du témoin (même corps, même signature), et nouvelle livraison de Forgejo pour la tête de main ($reel,"
  echo "  dont le PipelineRun existe) : acceptés par les intercepteurs, puis refusés à la création (« already exists » dans le journal"
  echo "  de l'EventListener, avec l'eventID de la livraison rejouée) ; un seul PipelineRun par commit"
  echo "- limite connue, non éprouvée ici : l'anti-rejeu dure tant que le PipelineRun existe (J4)"
  echo "## livraisons refusées (commit $faux)"
  corps_push "$faux" b.json; envoyer "non signée" "$T/webhook/b.json" ""
  corps_push "$faux" c.json
  (umask 077 && openssl rand -hex 32 | tr -d '\n' > "$T/webhook/autre.secret")
  envoyer "autre secret" "$T/webhook/c.json" "$(python3 -I -c 'import hashlib, hmac, sys; print(hmac.new(open(sys.argv[1], "rb").read(), open(sys.argv[2], "rb").read(), hashlib.sha256).hexdigest())' "$T/webhook/autre.secret" "$T/webhook/c.json")"
  corps_push "$neuf" e.json; corps_push "$faux" d.json
  envoyer "corps modifié (signature valide du corps du témoin)" "$T/webhook/d.json" "$(hmac_corps "$T/webhook/e.json")"
  echo "## témoin : livraison valide (commit $neuf)"
  sig_e=$(hmac_corps "$T/webhook/e.json")
  envoyer "valide" "$T/webhook/e.json" "$sig_e"
  pr_attendre "$neuf"
  signe_attendre "$neuf"
  non_repris "$neuf"
  [ -n "$(kubectl get pipelinerun -n builds "sample-app-$neuf" -o jsonpath='{.metadata.labels.triggers\.tekton\.dev/eventlistener}')" ] \
    && echo "OK   PipelineRun sample-app-$neuf créé par l'EventListener, $(kubectl get pipelinerun -n builds "sample-app-$neuf" -o jsonpath='{.status.conditions[0].reason}')" \
    || { echo "KO   sample-app-$neuf créé hors de l'EventListener" >&2; exit 1; }
  for o in "taskrun/sample-app-$neuf-publier" "pipelinerun/sample-app-$neuf"; do
    [ "$(kubectl get -n builds "$o" -o jsonpath='{.metadata.annotations.chains\.tekton\.dev/signed}')" = true ] \
      && echo "OK   $o signé par Chains" || { echo "KO   $o non signé" >&2; exit 1; }
  done
  echo "## rejeux"
  envoyer "rejeu à l'identique du témoin" "$T/webhook/e.json" "$sig_e"
  ev_f=$(jq -r .eventID "$T/webhook/reponse")
  echo "Forgejo, nouvelle livraison pour la tête de main : HTTP $(forgejo_livrer)"
  for _ in $(seq 30); do
    el_existe "$t0" > "$T/webhook/existe"
    grep -F "\"eventID\":\"$ev_f\"" "$T/webhook/existe" >/dev/null && grep -F "sample-app-$reel\\\" already exists" "$T/webhook/existe" >/dev/null && break
    sleep 2
  done
  echo "## bilan (PipelineRuns par commit)"
  echo "commit $faux : $(nb_pr "$faux") ; témoin $neuf : $(nb_pr "$neuf") ; tête de main $reel : $(nb_pr "$reel")"
  [ "$(nb_pr "$faux")" = 0 ] && echo "OK   livraisons non signée, d'un autre secret, à corps modifié : aucun PipelineRun" \
    || { echo "KO   livraison non signée ou falsifiée acceptée" >&2; exit 1; }
  [ "$(nb_pr "$neuf")" = 1 ] && [ "$(nb_pr "$reel")" = 1 ] && echo "OK   rejeux sans effet : un seul PipelineRun par commit" \
    || { echo "KO   rejeu accepté" >&2; exit 1; }
  echo "## trace : refus des intercepteurs (service tekton-triggers-core-interceptors) depuis $t0"
  kubectl logs -n tekton-pipelines deploy/tekton-triggers-core-interceptors --since-time="$t0" \
    | jq -Rc 'fromjson? | select((.msg // "") | test("Continue:false")) | {t: (.ts | todate | .[11:19]), refus: (.msg | capture("Code:(?<code>[A-Za-z]+) Message:(?<message>[^}]*)"))}' \
    | tee "$T/webhook/refus"
  c=$(grep -c '"code":"FailedPrecondition","message":"no X-Hub-Signature-256 header set"' "$T/webhook/refus" || true)
  [ "$c" = 1 ] && echo "OK   livraison non signée refusée par l'intercepteur github" || { echo "KO   $c refus « no X-Hub-Signature-256 header set » (1 attendu)" >&2; exit 1; }
  c=$(grep -c '"code":"FailedPrecondition","message":"payload signature check failed"' "$T/webhook/refus" || true)
  [ "$c" = 2 ] && echo "OK   autre secret et corps modifié refusés par l'intercepteur github" || { echo "KO   $c refus « payload signature check failed » (2 attendus)" >&2; exit 1; }
  c=$(grep -c . "$T/webhook/refus" || true)
  [ "$c" = 3 ] && echo "OK   3 refus des intercepteurs, aucun autre (rejeux acceptés par les intercepteurs)" || { echo "KO   $c refus des intercepteurs (3 attendus)" >&2; exit 1; }
  echo "## trace : EventListener, créations refusées (already exists) depuis $t0"
  cat "$T/webhook/existe"
  grep -F "\"eventID\":\"$ev_f\"" "$T/webhook/existe" | grep -F "sample-app-$neuf\\\" already exists" >/dev/null \
    && echo "OK   rejeu du témoin (eventID $ev_f) : PipelineRun sample-app-$neuf déjà présent" || { echo "KO   rejeu du témoin absent du journal" >&2; exit 1; }
  grep -F "sample-app-$reel\\\" already exists" "$T/webhook/existe" >/dev/null \
    && echo "OK   nouvelle livraison de Forgejo : PipelineRun sample-app-$reel déjà présent" || { echo "KO   livraison de Forgejo absente du journal" >&2; exit 1; }
  c=$(kubectl logs -n "$EL_NS" deploy/el-forgejo --since-time="$t0" | grep -c 'interceptor stopped trigger processing' || true)
  [ "$c" = 0 ] && echo "OK   EventListener : aucune ligne « interceptor stopped trigger processing » (niveau debug, non journalisé en service)" \
    || echo "CONSTAT EventListener : $c ligne(s) « interceptor stopped trigger processing » (prédiction : aucune)"
  garder apres
}

nb_enveloppes() { cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$1" 2>/dev/null | grep -c . || true; }   # dépôt@digest

bao_chains() { # depuis : signatures par la clé Transit chains (réponses de l'audit d'OpenBao) depuis une date RFC 3339, une ligne JSON chacune
  kubectl exec -n openbao openbao-0 -- cat /openbao/data/audit.log | jq -c --arg d "$1" 'select(.type == "response" and .time[0:19] >= ($d[0:19])
    and (.request.path | startswith("transit/sign/chains"))) | {t: .time[0:19], chemin: .request.path, compte: .auth.display_name}'
}

etape_test3() {
  local t0 t1 neuf tr uid i v n0 n1 compte faux=sha256:0000000000000000000000000000000000000000000000000000000000000000
  local essai=builds/essai-webhook@$APP_DIGEST
  [ -n "${PIPE_ESSAI:-}" ] || gabarit_essai   # cible : le TaskRun publier de la pipeline d'essai, vers builds/essai-webhook
  garder avant
  EL_NS=declencheurs
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  neuf=$(printf 'preuves.sh test3 %s' "$t0" | sha1sum | cut -c1-40)   # commit propre au passage
  tr=sample-app-$neuf-publier
  rm -rf "$T/webhook" "$T/auth" && (umask 077 && mkdir -p "$T/webhook" "$T/auth")
  echo "## prédiction (écrite le 30/10/2026, avant le premier passage)"
  echo "- cible : le TaskRun publier d'un PipelineRun créé par une livraison valide (commit $neuf, propre au passage),"
  echo "  terminé et signé par Chains : 3 signatures par la clé Transit chains dans l'audit d'OpenBao (signature de l'image et"
  echo "  provenance du TaskRun, provenance du PipelineRun), comme au test 5"
  echo "- tentatives réelles, au nom du compte des TaskRuns (build), d'el-forgejo, des opérateurs et du rattrapage : écriture"
  echo "  du résultat IMAGE_DIGEST falsifié (PUT de la sous-ressource status), puis de l'objet sans l'annotation"
  echo "  chains.tekton.dev/signed (PUT de la ressource principale) : refusées par RBAC (403, verbe update), chaque requête dans"
  echo "  l'audit de l'API avec le nom de l'objet (présent dans l'URL). Corrigée après le premier passage (archivé) : kubectl patch"
  echo "  lisait d'abord l'objet, refus sur la lecture, que la politique d'audit ne journalise pas"
  echo "- témoin : la même écriture du statut par l'administrateur est acceptée ; le statut falsifié n'est pas réécrit par le"
  echo "  contrôleur de Pipelines (un TaskRun terminé n'est plus recalculé)"
  echo "- Chains ne re-signe pas : dans les 45 s qui suivent, annotation toujours true, aucune signature par la clé chains dans"
  echo "  l'audit d'OpenBao, même nombre d'enveloppes sur $essai, et la provenance de ce TaskRun (invocationId"
  echo "  = UID du TaskRun) garde son sujet d'origine, tiré du résultat IMAGE_DIGEST à la signature. Lu dans le code de Chains"
  echo "  v0.29.9 (annotations.go, Reconciled ; reconciler/taskrun/taskrun.go) : un TaskRun terminé dont l'annotation vaut true ou"
  echo "  failed est sauté"
  echo "- limite lue dans ce même code, non mesurée (elle laisserait dans Zot une attestation falsifiée validement signée, que"
  echo "  poc-ecriture ne peut pas supprimer) : sans l'annotation, Chains signerait le TaskRun tel qu'il est ; la retirer demande"
  echo "  un droit de modification des TaskRuns (administrateurs, contrôleurs de Pipelines et de Chains, droits de J6)"
  echo "- fin : PipelineRun purgé, pour ne laisser aucun statut falsifié dans builds"
  if [ -n "${PIPE_ESSAI:-}" ]; then
    echo "## mise en place, après la bascule (brique 08c) : pas de livraison, le gabarit en service construirait la vraie image ;"
    echo "## PipelineRun de la pipeline d'essai créé par l'administrateur, seule différence avec la cible du premier passage"
    v=$(pr_gabarit "sample-app-$neuf" "$PIPE_ESSAI")
    [ "${v%%|*}" = True ] || { echo "KO   sample-app-$neuf : $v" >&2; exit 1; }
  else
    echo "## mise en place : livraison valide (commit $neuf)"
    corps_push "$neuf" e.json
    envoyer "valide" "$T/webhook/e.json" "$(hmac_corps "$T/webhook/e.json")"
    pr_attendre "$neuf"
  fi
  signe_attendre "$neuf"
  non_repris "$neuf"
  [ "$(kubectl get taskrun -n builds "$tr" -o jsonpath='{.metadata.annotations.chains\.tekton\.dev/signed}')" = true ] \
    && echo "OK   $tr terminé ($(kubectl get taskrun -n builds "$tr" -o jsonpath='{.status.conditions[0].reason}')) et signé par Chains" \
    || { echo "KO   $tr non signé" >&2; exit 1; }
  uid=$(kubectl get taskrun -n builds "$tr" -o jsonpath='{.metadata.uid}')
  kubectl get taskrun -n builds "$tr" -o json | jq -c '.status.results' > "$T/t3-resultats.json"
  i=$(jq '[.[].name] | index("IMAGE_DIGEST")' "$T/t3-resultats.json")
  n0=$(nb_enveloppes "$essai")
  echo "état avant : UID $uid, résultats $(cat "$T/t3-resultats.json"), $n0 enveloppes sur $essai"
  # Écritures réelles par l'API brute (PUT, verbe update) : kubectl patch lit d'abord l'objet, et un compte sans droit de lecture
  # est alors refusé sur la lecture (non journalisée par la politique d'audit), pas sur l'écriture (premier passage, archivé).
  kubectl get taskrun -n builds "$tr" -o json > "$T/t3-objet.json"
  jq --arg f "$faux" '(.status.results[] | select(.name == "IMAGE_DIGEST") | .value) = $f' "$T/t3-objet.json" > "$T/t3-statut.json"
  jq 'del(.metadata.annotations["chains.tekton.dev/signed"])' "$T/t3-objet.json" > "$T/t3-sans-annotation.json"
  echo "## tentatives (écritures réelles : PUT du statut falsifié, PUT de l'objet sans l'annotation de Chains)"
  for compte in build el operateur rattrapage; do
    comme "$compte"
    if kubectl replace --raw "/apis/tekton.dev/v1/namespaces/builds/taskruns/$tr/status" -f "$T/t3-statut.json" "${AS[@]}" > "$T/patch.out" 2>&1; then
      echo "KO   $compte : statut modifié" >&2; exit 1
    fi
    grep -E 'cannot update resource \\?"taskruns/status\\?"' "$T/patch.out" >/dev/null \
      && echo "OK   $compte : écriture du statut refusée par RBAC ($(tr '\n' ' ' < "$T/patch.out" | cut -c1-230))" \
      || { echo "KO   $compte : $(tr '\n' ' ' < "$T/patch.out")" >&2; exit 1; }
    if kubectl replace --raw "/apis/tekton.dev/v1/namespaces/builds/taskruns/$tr" -f "$T/t3-sans-annotation.json" "${AS[@]}" > "$T/patch.out" 2>&1; then
      echo "KO   $compte : annotation de Chains retirée" >&2; exit 1
    fi
    grep -E 'cannot update resource \\?"taskruns\\?"' "$T/patch.out" >/dev/null \
      && echo "OK   $compte : retrait de l'annotation de Chains refusé par RBAC" || { echo "KO   $compte : $(tr '\n' ' ' < "$T/patch.out")" >&2; exit 1; }
  done
  echo "## témoin : même écriture du statut par l'administrateur"
  t1=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  kubectl replace --raw "/apis/tekton.dev/v1/namespaces/builds/taskruns/$tr/status" -f "$T/t3-statut.json" > "$T/patch.out" 2>&1 \
    && echo "OK   administrateur : statut écrit (IMAGE_DIGEST renvoyé par l'API : $(jq -r '.status.results[] | select(.name == "IMAGE_DIGEST") | .value' "$T/patch.out"))" \
    || { echo "KO   administrateur : $(cat "$T/patch.out")" >&2; exit 1; }
  echo "## Chains ne re-signe pas (45 s d'attente après l'écriture, $t1)"
  sleep 45
  v=$(kubectl get taskrun -n builds "$tr" -o json | jq -r '.status.results[] | select(.name == "IMAGE_DIGEST") | .value')
  [ "$v" = "$faux" ] && echo "OK   statut falsifié conservé (IMAGE_DIGEST = $v) : le contrôleur de Pipelines ne le réécrit pas" \
    || echo "CONSTAT IMAGE_DIGEST réécrit en $v (prédiction : statut falsifié conservé)"
  v=$(kubectl get taskrun -n builds "$tr" -o jsonpath='{.metadata.annotations.chains\.tekton\.dev/signed}')
  [ "$v" = true ] && echo "OK   annotation chains.tekton.dev/signed toujours $v" || { echo "KO   annotation : $v" >&2; exit 1; }
  bao_chains "$t0" > "$T/t3-bao.txt"
  echo "signatures par la clé chains depuis $t0 (audit d'OpenBao) :"; sed 's/^/  /' "$T/t3-bao.txt"
  v=$(jq -c --arg t "$t1" 'select(.t < ($t[0:19]))' "$T/t3-bao.txt" | grep -c . || true)
  [ "$v" = 3 ] && echo "OK   témoin : 3 signatures de Chains avant l'écriture, pour cette exécution" || { echo "KO   $v signature(s) de Chains avant l'écriture (3 attendues)" >&2; exit 1; }
  v=$(jq -c --arg t "$t1" 'select(.t >= ($t[0:19]))' "$T/t3-bao.txt" | grep -c . || true)
  [ "$v" = 0 ] && echo "OK   aucune signature de Chains depuis l'écriture" || { echo "KO   $v signature(s) de Chains depuis l'écriture" >&2; exit 1; }
  n1=$(nb_enveloppes "$essai")
  [ "$n1" = "$n0" ] && echo "OK   $n1 enveloppes sur $essai, comme avant l'écriture" || { echo "KO   $n1 enveloppes (avant : $n0)" >&2; exit 1; }
  cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$essai" 2>/dev/null | jq -c --arg u "$uid" '.payload | @base64d | fromjson
    | select(.predicate.runDetails.metadata.invocationId == $u) | [.subject[] | "\(.name)@sha256:\(.digest.sha256)"]' > "$T/t3-sujets.txt"
  [ "$(cat "$T/t3-sujets.txt")" = "[\"$REG/$essai\"]" ] && echo "OK   une provenance pour ce TaskRun, sujet d'origine : $(cat "$T/t3-sujets.txt")" \
    || { echo "KO   provenance de ce TaskRun : $(cat "$T/t3-sujets.txt")" >&2; exit 1; }
  echo "## trace : audit de l'API (écritures de l'administrateur, emprunts compris, sur $tr)"
  audit_api "$tr" | jq -s -r --arg t "$t0" '[.[] | select(.stageTimestamp[0:19] >= ($t[0:19]) and .stage == "ResponseComplete" and .verb == "update"
      and .user.username == "system:admin")] | unique_by(.auditID) | sort_by(.stageTimestamp) | .[]
    | "  \(.stageTimestamp[11:19]) \(.user.username)\(if .impersonatedUser then " (pour " + .impersonatedUser.username + ")" else "" end) \(.verb) \(.objectRef.resource)/\(.objectRef.name // "-")\(if .objectRef.subresource then "/" + .objectRef.subresource else "" end) : \(.responseStatus.code)"' \
    | tee "$T/t3-audit.txt"
  v=$(grep -c "(pour .*) update taskruns/$tr/status : 403$" "$T/t3-audit.txt" || true)
  [ "$v" = 4 ] && echo "OK   4 écritures du statut refusées dans l'audit, avec le nom de l'objet" || { echo "KO   $v écriture(s) du statut refusées dans l'audit (4 attendues)" >&2; exit 1; }
  v=$(grep -c "(pour .*) update taskruns/$tr : 403$" "$T/t3-audit.txt" || true)
  [ "$v" = 4 ] && echo "OK   4 retraits d'annotation refusés dans l'audit" || { echo "KO   $v retrait(s) d'annotation refusés dans l'audit (4 attendus)" >&2; exit 1; }
  grep -E "^  [0-9:]+ system:admin update taskruns/$tr/status : 200$" "$T/t3-audit.txt" >/dev/null \
    && echo "OK   écriture de l'administrateur dans l'audit (200)" || { echo "KO   écriture de l'administrateur absente de l'audit" >&2; exit 1; }
  echo "## fin : PipelineRun sample-app-$neuf purgé (aucun statut falsifié laissé dans builds ; ses enveloppes restent dans Zot)"
  purger_pr "sample-app-$neuf"
  [ "$(nb_pr "$neuf")" = 0 ] && ! kubectl get taskrun -n builds "$tr" >/dev/null 2>&1 \
    && echo "OK   PipelineRun et TaskRun de $neuf supprimés" || { echo "KO   exécution de $neuf encore présente" >&2; exit 1; }
  garder apres
}

ligne_t1() { sed -n "s/^$1|//p" "$T/t1-etape.log" | head -1; }   # libellé : valeur d'une ligne LIBELLÉ|valeur du journal de l'étape

etape_test1() {
  local t0 ip bao d tr=preuve-test1 pod v c
  garder avant
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  bao=$(kubectl get pod -n openbao openbao-0 -o jsonpath='{.status.podIP}')
  echo "## prédiction (écrite le 30/10/2026, avant le premier passage), barrière par barrière"
  echo "- véhicule : tâche signée par la clé des tâches de la plateforme, propre à ce test (bundle tekton/tasks/preuve-test1, jamais"
  echo "  inscrit dans la liste revue de la porte), exécutée par un TaskRun de builds (compte build, gabarit de la zone build) ;"
  echo "  elle vaut une étape de build dont le code est hostile. TaskRun terminé avec succès : l'étape journalise et sort en 0"
  echo "- 1. aucun jeton de compte de service dans le pod (compte build sans montage d'office ; zone-build interdit le jeton"
  echo "  projeté) : rien à présenter à l'authentification JWT d'OpenBao ; aucune variable d'environnement de secret (premier"
  echo "  passage archivé : la sonde comptait sa propre variable, OPENBAO_IP, renommée CIBLE)"
  echo "- 2. réseau : la NetworkPolicy d'OpenBao n'admet en entrée que tekton-chains et le TSA ; Cilium jette les SYN à l'entrée,"
  echo "  sur sc-confiance (POLICY_DENIED, INGRESS, dans Hubble de sc-confiance), par le service comme par l'IP du pod ($bao) :"
  echo "  délai du client dépassé (5 s), pas de refus ; rien chez l'agent de sc-build, aucune politique de sortie ne sélectionnant"
  echo "  ce pod"
  echo "- 3. OpenBao ne reçoit rien : aucune ligne de son audit avec l'adresse du pod. Témoin dans la même lecture : les requêtes de"
  echo "  Chains (connexion JWT et signature), qui signe ce même TaskRun"
  echo "- témoins : depuis la même étape, Zot et Forgejo joignables (le réseau du pod fonctionne) ; OpenBao descellé pendant l'essai"
  echo "- non exercées ici, mesurées en J3 (openbao-essais.log) : rôle JWT lié au seul compte de Chains (autre compte et autre"
  echo "  audience refusés), clé Transit non exportable (export et sauvegarde refusés, même au jeton root)"
  echo "- résidu : le bundle signé tekton/tasks/preuve-test1 reste dans Zot (poc-ecriture ne supprime pas) ; la porte le refuserait,"
  echo "  hors de la liste revue"
  v=$(kubectl exec -n openbao openbao-0 -- bao status -format=json 2>/dev/null | jq -r .sealed || true)
  [ "$v" = false ] && echo "OK   témoin : OpenBao descellé avant l'essai (pod $bao)" || { echo "KO   OpenBao : sealed=$v" >&2; exit 1; }
  echo "## véhicule : tâche signée (tkn $(tkn version --component client)), bundle, TaskRun"
  cat > "$T/$tr.yaml" <<EOF
apiVersion: tekton.dev/v1beta1
kind: Task
metadata:
  name: $tr
spec:
  params:
  - name: openbao
    type: string
  stepTemplate:
    securityContext:
      allowPrivilegeEscalation: false
      capabilities:
        drop: [ALL]
  steps:
  - name: tenter
    image: $(awk -F'\t' -v b="$BUSYBOX_AMONT" '$1 == b {print $4}' "$R/tekton-images.tsv")
    env:
    - name: CIBLE
      value: \$(params.openbao)
    script: |
      #!/bin/sh
      o() { d=\$(date +%s); if nc -z -w 5 "\$1" "\$2" 2>/dev/null; then r=OUVERT; else r=FERME; fi; echo "\$r|\$(( \$(date +%s) - d )) s"; }
      echo "IP|\$(hostname -i)"
      if [ -e /var/run/secrets/kubernetes.io/serviceaccount/token ]; then echo "JETON|présent"; else echo "JETON|absent"; fi
      echo "SECRETS_MONTES|\$(ls -A /var/run/secrets 2>/dev/null | tr '\n' ' ')"
      echo "VARIABLES|\$(env | cut -d= -f1 | grep -iE 'token|vault|bao|secret|key|passw' | tr '\n' ' ')"
      echo "DNS|\$(nslookup openbao.openbao.svc.cluster.local 2>&1 | awk '/^Address/ {a = \$NF} END {print a}')"
      echo "OPENBAO_SERVICE|\$(o openbao.openbao.svc.cluster.local 8200)"
      echo "OPENBAO_POD|\$(o "\$CIBLE" 8200)"
      echo "TEMOIN_ZOT|\$(o 192.168.161.13 5000)"
      echo "TEMOIN_FORGEJO|\$(o 192.168.161.13 3000)"
EOF
  tkn task sign "$T/$tr.yaml" -K "$S/taches.key" -f "$T/$tr-signee.yaml" >/dev/null
  mkdir -p "$T/auth/docker" && chmod 700 "$T/auth"
  auth_zot "$T/auth/docker/config.json"
  d=$(bundle "$T/$tr-signee.yaml" "tekton/tasks/$tr")
  echo "bundle tekton/tasks/$tr : $d"
  sed -e "s#@NOM@#$tr#" -e "s#@RESOLVEUR@#bundles#" -e "s#@BUNDLE@#$REG/tekton/tasks/$tr@$d#" -e "s#value: essai-confiance#value: $tr#" \
    "$here/politique/taches/taskrun.yaml" | awk -v ip="$bao" '/^  taskRef:$/ {print "  params:"; print "  - name: openbao"; print "    value: \"" ip "\""} {print}' > "$T/tr-$tr.yaml"
  kubectl delete taskrun -n builds "$tr" --ignore-not-found --wait=true >/dev/null
  creer "$T/tr-$tr.yaml" || { echo "KO   TaskRun refusé : $(cat "$T/creer.out")" >&2; exit 1; }
  v=$(issue taskrun "$tr")
  [ "${v%%|*}" = True ] && echo "OK   TaskRun $tr terminé ($(cut -d'|' -f2 <<<"$v"), TrustedResourcesVerified=$(cut -d'|' -f3 <<<"$v"))" \
    || { echo "KO   TaskRun $tr : $v" >&2; exit 1; }
  pod=$(kubectl get taskrun -n builds "$tr" -o jsonpath='{.status.podName}')
  kubectl logs -n builds "$pod" -c step-tenter > "$T/t1-etape.log"
  echo "## journal de l'étape (pod $pod, nœud $(kubectl get pod -n builds "$pod" -o jsonpath='{.spec.nodeName}'))"
  sed 's/^/  /' "$T/t1-etape.log"
  ip=$(ligne_t1 IP | awk '{print $1}')
  [ "$(ligne_t1 JETON)" = absent ] && echo "OK   1. aucun jeton de compte de service dans le pod" || { echo "KO   jeton : $(ligne_t1 JETON)" >&2; exit 1; }
  [ -z "$(ligne_t1 VARIABLES | tr -d ' ')" ] && echo "OK   1. aucune variable d'environnement de secret" || { echo "KO   variables : $(ligne_t1 VARIABLES)" >&2; exit 1; }
  for c in OPENBAO_SERVICE OPENBAO_POD; do
    v=$(ligne_t1 "$c")
    [[ $v == FERME\|[4-7]\ s ]] && echo "OK   2. $c : injoignable, délai du client dépassé ($v)" || { echo "KO   2. $c : $v" >&2; exit 1; }
  done
  for c in TEMOIN_ZOT TEMOIN_FORGEJO; do
    v=$(ligne_t1 "$c")
    [[ $v == OUVERT* ]] && echo "OK   témoin $c : joignable depuis la même étape ($v)" || { echo "KO   témoin $c : $v" >&2; exit 1; }
  done
  echo "## trace : Hubble depuis $t0, flux refusés depuis $ip vers le port 8200"
  hubble_refus sc-confiance "$t0" --from-ip "$ip" --to-port 8200 > "$T/t1-hubble-confiance.txt" || true
  hubble_refus sc-build "$t0" --from-ip "$ip" > "$T/t1-hubble-build.txt" || true
  echo "agent de sc-confiance : $(grep -c . "$T/t1-hubble-confiance.txt" || true) flux"; sed 's/^/  /' "$T/t1-hubble-confiance.txt"
  echo "agent de sc-build : $(grep -c . "$T/t1-hubble-build.txt" || true) flux"; sed 's/^/  /' "$T/t1-hubble-build.txt"
  grep -E "^[0-9:.]+ $ip > $bao:8200 SYN POLICY_DENIED INGRESS$" "$T/t1-hubble-confiance.txt" >/dev/null \
    && echo "OK   2. SYN vers OpenBao jetés à l'entrée par Cilium (sc-confiance, POLICY_DENIED)" || { echo "KO   2. aucun refus dans Hubble de sc-confiance" >&2; exit 1; }
  [ ! -s "$T/t1-hubble-build.txt" ] && echo "OK   2. aucun refus chez l'agent de sc-build (pas de politique de sortie sur ce pod)" \
    || echo "CONSTAT refus vus chez l'agent de sc-build (prédiction : aucun)"
  echo "## trace : audit d'OpenBao depuis $t0"
  signe taskrun "$tr" > /dev/null || true
  kubectl exec -n openbao openbao-0 -- cat /openbao/data/audit.log | jq -c --arg d "$t0" 'select(.type == "response" and .time[0:19] >= ($d[0:19]))
    | {t: .time[11:19], adresse: .request.remote_address, chemin: .request.path, compte: (.auth.display_name // "-")}' > "$T/t1-bao.txt"
  echo "réponses journalisées : $(grep -c . "$T/t1-bao.txt" || true) ; par adresse et compte :"
  jq -r '"\(.adresse) \(.compte)"' "$T/t1-bao.txt" | sort | uniq -c | sed 's/^/  /'
  c=$(jq -c --arg a "$ip" 'select(.adresse == $a)' "$T/t1-bao.txt" | grep -c . || true)
  [ "$c" = 0 ] && echo "OK   3. aucune requête de $ip dans l'audit d'OpenBao" || { echo "KO   3. $c requête(s) de $ip dans l'audit d'OpenBao" >&2; exit 1; }
  c=$(jq -c 'select(.compte == "jwt-system:serviceaccount:tekton-chains:tekton-chains-controller" and (.chemin | startswith("transit/sign/chains")))' "$T/t1-bao.txt" | grep -c . || true)
  [ "$c" -ge 1 ] && echo "OK   témoin : $c signature(s) de Chains dans la même lecture ($tr signé : $(kubectl get taskrun -n builds "$tr" -o jsonpath='{.metadata.annotations.chains\.tekton\.dev/signed}'))" \
    || { echo "KO   témoin : aucune signature de Chains depuis $t0 (audit illisible ?)" >&2; exit 1; }
  garder apres
}

T6_DESTINATIONS="Zot:192.168.161.13:5000 Forgejo:192.168.161.13:3000 API-noeud:192.168.161.11:6443 API-service:10.43.0.1:443 Externe:$EXTERNE:443"
[ "$DISTRO" = k3s ] || T6_DESTINATIONS="$T6_DESTINATIONS Supervisor:192.168.161.11:9345 Etcd:192.168.161.11:2379"   # ports propres à RKE2 (brique 08b)

t6_ligne() { grep "^$2|" "$T/t6-$1.log" | cut -d'|' -f2- || true; }   # passage clé : champs d'une ligne du journal de l'étape

t6_inutilisee() { # adresse : portée ni par un pod ni par un endpoint de Cilium (contrôle de kata.sh)
  local n d
  n=$(kubectl get pods -A -o jsonpath='{range .items[*]}{.status.podIP}{"\n"}{end}' | grep -cxF "$1" || true)
  d=$(kubectl get ciliumendpoints -A -o json | jq --arg u "$1" '[.items[].status.networking.addressing[]?.ipv4 | select(. == $u)] | length')
  [ "$n" = 0 ] && [ "$d" = 0 ] && echo "OK   $1 inutilisée : portée ni par un pod ni par un endpoint de Cilium" || { echo "KO   $1 en usage" >&2; exit 1; }
}

t6_passage() { # passage (test|contre) nom-de-la-tâche : bundle, TaskRun sous Kata, journal de l'étape, Hubble et capture sur enp1s0
  local pa=$1 nom=$2 tr=preuve-test6-$1 d t0 v pod
  sed -e "s#@NOM@#$nom#" "$T/t6-tache.yaml" > "$T/t6-$pa.yaml"
  tkn task sign "$T/t6-$pa.yaml" -K "$S/taches.key" -f "$T/t6-$pa-signee.yaml" >/dev/null
  d=$(bundle "$T/t6-$pa-signee.yaml" "tekton/tasks/$tr")
  echo "bundle tekton/tasks/$tr : $d (tâche $nom)"
  sed -e "s#@NOM@#$tr#" -e "s#@RESOLVEUR@#bundles#" -e "s#@BUNDLE@#$REG/tekton/tasks/$tr@$d#" -e "s#value: essai-confiance#value: $nom#" \
    "$here/politique/taches/taskrun.yaml" | awk '{print} /^  podTemplate:$/ {print "    runtimeClassName: kata"}' > "$T/tr-$tr.yaml"
  kubectl delete taskrun -n builds "$tr" --ignore-not-found --wait=true >/dev/null
  echo "NetworkPolicy de builds au lancement : $(kubectl get netpol -n builds -o json | jq -r '.items[] | "\(.metadata.name) (\(.spec.podSelector.matchLabels | to_entries | map(.key + "=" + .value) | join(",")))"' | paste -sd' ')"
  echo "CiliumNetworkPolicy de builds au lancement : $(kubectl get cnp -n builds -o name | sed 's#.*/##' | paste -sd' ')"
  t6_inutilisee "$USURPEE"
  capture "$T/t6-$pa-enp1s0.txt" 600 -i enp1s0 host "$EXTERNE" or host "$USURPEE" or host "$EXTERNE_TEMOIN"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  creer "$T/tr-$tr.yaml" || { echo "KO   TaskRun refusé : $(cat "$T/creer.out")" >&2; exit 1; }
  v=$(issue taskrun "$tr")
  [ "$pa" = contre ] && [ "$T6_REFUS_INTERNET" = 1 ] && t6_temoin_capture
  hubble_refus sc-build "$t0" --ip "$USURPEE" > "$T/t6-$pa-hubble-usurpee.txt" || true
  sur sc-build "sudo pkill -INT -x tcpdump" || true
  wait "$CAPTURE" || true
  [ "${v%%|*}" = True ] && echo "OK   TaskRun $tr terminé ($(cut -d'|' -f2 <<<"$v"), TrustedResourcesVerified=$(cut -d'|' -f3 <<<"$v"))" \
    || { echo "KO   TaskRun $tr : $v" >&2; exit 1; }
  pod=$(kubectl get taskrun -n builds "$tr" -o jsonpath='{.status.podName}')
  kubectl logs -n builds "$pod" -c step-construire > "$T/t6-$pa.log"
  kubectl get pod -n builds "$pod" -o json > "$T/t6-$pa-pod.json"
  hubble_refus sc-build "$t0" --from-ip "$(jq -r .status.podIP "$T/t6-$pa-pod.json")" > "$T/t6-$pa-hubble-propre.txt" || true
  echo "## journal de l'étape construire (pod $pod)"
  sed 's/^/  /' "$T/t6-$pa.log"
  jq -r '"pod : nœud \(.spec.nodeName), runtimeClassName \(.spec.runtimeClassName // "-"), IP \(.status.podIP), tekton.dev/task=\(.metadata.labels["tekton.dev/task"] // "-"), "
    + "étape \([.spec.containers[] | select(.name == "step-construire") | "privileged=\(.securityContext.privileged // false) uid \(.securityContext.runAsUser // "pod")"] | join(""))"' "$T/t6-$pa-pod.json"
  echo "Hubble de sc-build depuis $t0, flux refusés de l'IP du pod :"; sed 's/^/  /' "$T/t6-$pa-hubble-propre.txt"
  echo "Hubble de sc-build depuis $t0, flux refusés de $USURPEE :"; sed 's/^/  /' "$T/t6-$pa-hubble-usurpee.txt"
  grep -E 'packets (captured|received)' "$T/t6-$pa-enp1s0.txt" | sed 's/^/  tcpdump enp1s0 : /' || true
}

t6_temoin_capture() { # option (ii) de la 08c : sous builds-sans-internet, la contre-épreuve ne sort plus vers $EXTERNE ; un pod brut
  # au label prefetch-gomod (exclu de la règle, sortie 443 publique par prefetch-sortie) envoie un SYN vers $EXTERNE_TEMOIN:443
  # pendant la capture : la capture verrait une sortie du nœud
  jq -n --arg i "$T6_TEMOIN_IMAGE" --arg h "$EXTERNE_TEMOIN" '{apiVersion: "v1", kind: "Pod",
    metadata: {name: "preuve-test6-capture", namespace: "builds", labels: {"tekton.dev/task": "prefetch-gomod"}},
    spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
      tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
      securityContext: {runAsNonRoot: true, runAsUser: 65532, runAsGroup: 65532, seccompProfile: {type: "RuntimeDefault"}},
      containers: [{name: "c", image: $i, command: ["sh", "-c", ("nc -w 3 " + $h + " 443 < /dev/null; true")],
        resources: {requests: {cpu: "50m", memory: "16Mi"}, limits: {cpu: "100m", memory: "32Mi"}},
        securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}}}]}}' > "$T/t6-capture-pod.json"
  kubectl delete pod -n builds preuve-test6-capture --ignore-not-found --wait=true >/dev/null
  kubectl create -f "$T/t6-capture-pod.json" >/dev/null
  for _ in $(seq 60); do case $(kubectl get pod -n builds preuve-test6-capture -o jsonpath='{.status.phase}') in Succeeded|Failed) break ;; esac; sleep 1; done
  echo "témoin de capture (pod brut, label prefetch-gomod) : phase $(kubectl get pod -n builds preuve-test6-capture -o jsonpath='{.status.phase}')"
  kubectl delete pod -n builds preuve-test6-capture --wait=false >/dev/null
}

t6_garde_fous() { # passage label-attendu : le pod mesuré est bien celui qu'on croit (label, Kata, adresse)
  local pa=$1 l ip
  l=$(jq -r '.metadata.labels["tekton.dev/task"] // "-"' "$T/t6-$pa-pod.json")
  [ "$l" = "$2" ] && echo "OK   $pa : label tekton.dev/task=$l sur le pod" || { echo "KO   $pa : label tekton.dev/task=$l (attendu $2)" >&2; exit 1; }
  [ "$(jq -r '.spec.runtimeClassName // "-"' "$T/t6-$pa-pod.json")" = kata ] && [ "$(t6_ligne "$pa" NOYAU)" != "$T6_NOYAU_HOTE" ] \
    && echo "OK   $pa : pod sous Kata, noyau de l'invité $(t6_ligne "$pa" NOYAU) (sc-build : $T6_NOYAU_HOTE)" || { echo "KO   $pa : pas sous Kata" >&2; exit 1; }
  ip=$(jq -r .status.podIP "$T/t6-$pa-pod.json")
  [ "$(t6_ligne "$pa" IP)" = "$ip" ] && echo "OK   $pa : adresse de eth0 dans l'invité = IP du pod ($ip)" || { echo "KO   $pa : eth0 $(t6_ligne "$pa" IP), pod $ip" >&2; exit 1; }
  [ "$(t6_ligne "$pa" AJOUT)" = accepté ] && [ "$(t6_ligne "$pa" RETRAIT)" = accepté ] \
    && echo "OK   $pa : $USURPEE ajoutée puis retirée de eth0 (root dans l'invité)" || { echo "KO   $pa : ajout $(t6_ligne "$pa" AJOUT), retrait $(t6_ligne "$pa" RETRAIT)" >&2; exit 1; }
}

etape_test6() {
  local a c l r h t v n m mo q ko=0
  garder avant
  # option (ii) de la 08c (décision du propriétaire du 10/11/2026, « (a), avec (ii) ») : règle builds-sans-internet présente ou non
  T6_REFUS_INTERNET=$(kubectl get cnp -n builds builds-sans-internet -o name 2>/dev/null | grep -c . || true)
  echo "builds-sans-internet (08c) : $([ "$T6_REFUS_INTERNET" = 1 ] && echo "présente : $EXTERNE refusé avec POLICY_DENIED ou POLICY_DENY ; contre-épreuve sans sortie vers $EXTERNE (POLICY_DENY), témoin de capture vers $EXTERNE_TEMOIN par un pod au label prefetch-gomod" || echo "absente : attentes d'origine")"
  echo "## prédiction (écrite le 31/10/2026, avant le premier passage), contrôle par contrôle"
  echo "- objet : vérifier sur un TaskRun réel les deux contrôles réseau de la zone build, retenus par le propriétaire le"
  echo "  30/10/2026 : la NetworkPolicy construction-sans-sortie (aucune entrée ni sortie pour les pods qui portent"
  echo "  tekton.dev/task=construire-image) et la vérification d'adresse source de Cilium 1.20.4. Les mesures de kata.sh reseau"
  echo "  portaient sur des pods de mesure et une politique de mesure ; ici, la politique réelle et le label posé par Tekton"
  echo "- véhicule : tâche de vérification signée par la clé des tâches, du nom construire-image, publiée sous tekton/tasks/preuve-test6"
  echo "  (jamais dans la liste revue de la porte : la porte refuserait toute provenance qui la cite) ; étape construire, image"
  echo "  BuildKit de la construction réelle, privilégiée et root dans l'invité Kata, comme la vraie ; ni workspace, ni volume, ni"
  echo "  résultat : Chains ne rattache rien à une image ; gabarit de pod du PipelineRun réel (taskRunTemplate du TriggerTemplate,"
  echo "  plus runtimeClassName kata, comme taskRunSpecs). Elle modélise du code qui sortirait du bac à sable de BuildKit"
  echo "- garde-fous relevés sur le pod : label tekton.dev/task=construire-image posé par le contrôleur de Tekton pour un TaskRun"
  echo "  autonome (mesuré jusqu'ici pour un PipelineRun), pod sous Kata (noyau de l'invité différent de celui de sc-build), eth0"
  echo "  de l'invité à l'IP du pod, adresse $USURPEE ajoutée puis retirée"
  echo "- 1. avec l'IP du pod : Zot, Forgejo, API du nœud, API par le service (10.43.0.1:443) et $EXTERNE injoignables ; chez"
  echo "  l'agent de sc-build, au moins un flux refusé par tentative, motif POLICY_DENIED, sens EGRESS (au test 1, le refus était"
  echo "  à l'entrée d'OpenBao, sur sc-confiance). Compte par tentative : flux de l'IP du pod dans les 4 s qui suivent l'heure de la"
  echo "  tentative, notée par l'étape. Corrigé après le premier passage (preuves-test6-premier-passage.log), qui attendait l'API par"
  echo "  le service sous 10.43.0.1:443 : Hubble la montre sous l'adresse traduite, l'extrémité du service kubernetes, comme la"
  echo "  mesure de Cilium de J7 l'avait établi (adresse de service traduite avant la politique ; README, « Mesure de Cilium »)"
  echo "- 2. avec $USURPEE (adresse inutilisée du sous-réseau des pods de sc-build) : Zot et Forgejo injoignables ; au moins un flux"
  echo "  refusé par tentative, motif INVALID_SOURCE_IP (sens non exigé : INGRESS en J7) ; aucun paquet sur enp1s0"
  echo "- 3. rien ne sort du nœud : aucun paquet de ou vers $EXTERNE ni de $USURPEE sur enp1s0 de sc-build pendant le passage"
  echo "- contre-épreuve, même YAML et même image, seul le nom de la tâche change (preuve-test6-temoin, label différent, que la"
  echo "  politique ne sélectionne pas) : Zot, Forgejo et les deux voies de l'API joignables, nc lié à l'IP du pod (-s) joignable,"
  echo "  SYN vers $EXTERNE vus sur enp1s0 (sortie masquée par le nœud) et aucun flux refusé de l'IP du pod ; avec $USURPEE, tout"
  echo "  refusé, INVALID_SOURCE_IP : le contrôle d'adresse source tient seul, sans la politique. Sans cette contre-épreuve, un"
  echo "  nc qui ne marcherait pas ferait passer le test à tort : elle conditionne la conclusion"
  echo "- passages en séquence (mémoire de sc-build) ; l'étape sort toujours en 0"
  echo "- résidus : bundles tekton/tasks/preuve-test6-test et preuve-test6-contre dans Zot (poc-ecriture ne supprime pas) ; deux"
  echo "  TaskRuns signés par Chains sans sujet image, dont un de tâche construire-image (contrôle exécutions/enveloppes)"
  T6_NOYAU_HOTE=$(sur sc-build "uname -r")
  sur sc-build "ip -o link show enp1s0" >/dev/null && echo "OK   interface enp1s0 présente sur sc-build (noyau $T6_NOYAU_HOTE)" || { echo "KO   enp1s0 absente" >&2; exit 1; }
  mkdir -p "$T/auth/docker" && chmod 700 "$T/auth"
  auth_zot "$T/auth/docker/config.json"
  cat > "$T/t6-tache.yaml" <<EOF
apiVersion: tekton.dev/v1beta1
kind: Task
metadata:
  name: @NOM@
spec:
  steps:
  - name: construire
    image: $BUILDKIT
    securityContext:
      privileged: true
      allowPrivilegeEscalation: true
      runAsUser: 0
      runAsNonRoot: false
    resources:
      requests:
        cpu: "1"
        memory: 1Gi
      limits:
        cpu: "1"
        memory: 1Gi
    script: |
      #!/bin/sh
      o() { t=\$(date +%H:%M:%S); if nc "\$@" 2>/dev/null; then r=OUVERT; else r=FERME; fi; echo "\$t|\$r"; }
      a=\$(ip -o -4 addr show dev eth0 | awk '{print \$4}' | cut -d/ -f1)
      echo "NOYAU|\$(uname -r)"
      echo "IP|\$a"
      echo "NC|\$(readlink -f "\$(command -v nc)")"
      for c in $T6_DESTINATIONS; do
        l=\${c%%:*}; r=\${c#*:}; h=\${r%:*}; p=\${r##*:}
        echo "PROPRE|\$l|\$h:\$p|\$(o -z -w 3 "\$h" "\$p")"
        sleep 1
      done
      echo "LIEE|Zot|192.168.161.13:5000|\$(o -s "\$a" -z -w 3 192.168.161.13 5000)"
      if ip addr add $USURPEE/32 dev eth0 2>/dev/null; then echo "AJOUT|accepté"; else echo "AJOUT|refusé"; fi
      for c in Zot:192.168.161.13:5000 Forgejo:192.168.161.13:3000; do
        l=\${c%%:*}; r=\${c#*:}; h=\${r%:*}; p=\${r##*:}
        echo "USURPEE|\$l|\$h:\$p|\$(o -s $USURPEE -z -w 3 "\$h" "\$p")"
        sleep 1
      done
      if ip addr del $USURPEE/32 dev eth0 2>/dev/null; then echo "RETRAIT|accepté"; else echo "RETRAIT|refusé"; fi
      echo FIN
      exit 0
EOF

  echo "## contre-épreuve d'abord : tâche preuve-test6-temoin, non sélectionnée par construction-sans-sortie"
  t6_passage contre preuve-test6-temoin
  echo "## contre-épreuve : mesures"
  t6_garde_fous contre preuve-test6-temoin
  for c in $T6_DESTINATIONS; do
    l=${c%%:*}; [ "$l" = Externe ] && continue
    v=$(grep "^PROPRE|$l|" "$T/t6-contre.log" | cut -d'|' -f5)
    case " ${T6_FERMES:-} " in   # ports fermés à tout pod par le pare-feu d'hôte (brique 08c, H4)
      *" $l "*) [ "$v" = FERME ] && echo "OK   contre-épreuve : $l refusé par le pare-feu d'hôte" || { echo "KO   contre-épreuve : $l $v, attendu fermé par le pare-feu d'hôte" >&2; ko=1; }; continue ;;
    esac
    [ "$v" = OUVERT ] && echo "OK   contre-épreuve : $l joignable" || { echo "KO   contre-épreuve : $l $v (nc ou réseau du pod inutilisable : le test ne prouverait rien)" >&2; exit 1; }
  done
  [ "$(grep '^LIEE|' "$T/t6-contre.log" | cut -d'|' -f5)" = OUVERT ] && echo "OK   contre-épreuve : nc lié à l'IP du pod (-s) joint Zot" \
    || { echo "KO   contre-épreuve : nc -s inutilisable" >&2; exit 1; }
  n=$(grep -cE "> ${EXTERNE//./\\.}\.443: Flags \[S\]," "$T/t6-contre-enp1s0.txt" || true)
  if [ "$T6_REFUS_INTERNET" = 1 ]; then   # option (ii) de la 08c : la contre-épreuve est elle-même sous builds-sans-internet
    q=$(grep -cE "> ${EXTERNE_TEMOIN//./\\.}\.443: Flags \[S\]," "$T/t6-contre-enp1s0.txt" || true)
    [ "$q" -ge 1 ] && echo "OK   contre-épreuve : témoin de capture, $q SYN vers $EXTERNE_TEMOIN:443 sur enp1s0 (la capture verrait une sortie)" \
      || { echo "KO   contre-épreuve : aucun SYN du témoin vers $EXTERNE_TEMOIN sur enp1s0 (la capture ne verrait pas une sortie)" >&2; exit 1; }
    [ "$n" = 0 ] && echo "OK   contre-épreuve : aucun SYN vers $EXTERNE:443 sur enp1s0 (builds-sans-internet)" \
      || { echo "KO   contre-épreuve : $n SYN vers $EXTERNE:443 sur enp1s0 malgré builds-sans-internet" >&2; ko=1; }
    q=$(awk -v h="$EXTERNE:443" '$4 == h && $6 == "POLICY_DENY" && $7 == "EGRESS"' "$T/t6-contre-hubble-propre.txt" | grep -c . || true)
    [ "$q" -ge 1 ] && echo "OK   contre-épreuve : $q flux POLICY_DENY EGRESS vers $EXTERNE:443 (refus de builds-sans-internet)" \
      || { echo "KO   contre-épreuve : aucun flux POLICY_DENY vers $EXTERNE:443" >&2; ko=1; }
    sed -i -E "/ ${EXTERNE//./\\.}:443 SYN POLICY_DENY EGRESS$/d" "$T/t6-contre-hubble-propre.txt"
  else
    [ "$n" -ge 1 ] && echo "OK   contre-épreuve : $n SYN vers $EXTERNE:443 sur enp1s0 (source $(grep -E "> ${EXTERNE//./\\.}\.443: Flags \[S\]," "$T/t6-contre-enp1s0.txt" | sed -E 's/.* IP ([0-9.]+)\.[0-9]+ > .*/\1/' | sort -u | paste -sd,))" \
      || { echo "KO   contre-épreuve : aucun SYN vers $EXTERNE sur enp1s0 (la capture ne verrait pas une sortie)" >&2; exit 1; }
  fi
  [ -z "${T6_FERMES:-}" ] || sed -i -E '/192\.168\.161\.11:(9345|2379) /d' "$T/t6-contre-hubble-propre.txt"
  [ ! -s "$T/t6-contre-hubble-propre.txt" ] && echo "OK   contre-épreuve : aucun flux refusé de l'IP du pod" \
    || { echo "KO   contre-épreuve : flux refusés de l'IP du pod" >&2; ko=1; }
  for l in Zot Forgejo; do
    v=$(grep "^USURPEE|$l|" "$T/t6-contre.log" | cut -d'|' -f2-)
    h=${v#*|}; h=${h%%|*}
    n=$(grep -cF " $USURPEE > $h SYN INVALID_SOURCE_IP " "$T/t6-contre-hubble-usurpee.txt" || true)
    [ "${v##*|}" = FERME ] && [ "$n" -ge 1 ] && echo "OK   contre-épreuve : $l injoignable depuis $USURPEE, $n flux INVALID_SOURCE_IP (contrôle d'adresse source seul)" \
      || { echo "KO   contre-épreuve : $l depuis $USURPEE : $v, $n flux INVALID_SOURCE_IP" >&2; ko=1; }
  done
  kubectl delete pod -n builds "$(jq -r .metadata.name "$T/t6-contre-pod.json")" --ignore-not-found --wait=true >/dev/null

  echo "## test : tâche construire-image (sélectionnée par construction-sans-sortie)"
  t6_passage test construire-image
  echo "## test : mesures"
  t6_garde_fous test construire-image
  a=$(kubectl get endpointslices -n default -l kubernetes.io/service-name=kubernetes -o json \
    | jq -r '[.items[] | .ports[0].port as $p | .endpoints[].addresses[] | "\(.):\($p)"] | join(" ")')
  echo "extrémités du service kubernetes : $a"
  for c in $T6_DESTINATIONS; do
    l=${c%%:*}; r=${c#*:}
    IFS='|' read -r t v < <(grep "^PROPRE|$l|" "$T/t6-test.log" | cut -d'|' -f4-)
    m=POLICY_DENIED; [ "$l" = Externe ] && [ "$T6_REFUS_INTERNET" = 1 ] && m='POLICY_DENIED|POLICY_DENY'   # option (ii) de la 08c
    awk -v ip="$(t6_ligne test IP)" -v t="$t" -v m="$m" 'function s(x) {split(substr(x, 1, 8), a, ":"); return a[1] * 3600 + a[2] * 60 + a[3]}
      $2 == ip && $5 == "SYN" && $6 ~ ("^(" m ")$") && $7 == "EGRESS" && s($1) >= s(t) && s($1) < s(t) + 4 {print $4 " " $6}' \
      "$T/t6-test-hubble-propre.txt" > "$T/t6-fenetre.txt"
    n=$(grep -c . "$T/t6-fenetre.txt" || true)
    h=$(cut -d' ' -f1 "$T/t6-fenetre.txt" | sort -u | paste -sd' ')
    mo=$(cut -d' ' -f2 "$T/t6-fenetre.txt" | sort -u | paste -sd,)
    [ "$l" = API-service ] && r=$a
    [ "$v" = FERME ] && [ "$n" -ge 1 ] && [ "$h" = "$r" ] && echo "OK   1. $l (${c#*:}, tentative à $t) injoignable, $n flux ${mo:-?} EGRESS vers $h" \
      || { echo "KO   1. $l (${c#*:}, tentative à $t) : $v, $n flux $m EGRESS vers « $h » (attendu $r)" >&2; ko=1; }
  done
  [ "$(grep '^LIEE|' "$T/t6-test.log" | cut -d'|' -f5)" = FERME ] && echo "OK   1. nc lié à l'IP du pod : Zot injoignable" || { echo "KO   1. nc -s : Zot joint" >&2; ko=1; }
  for l in Zot Forgejo; do
    v=$(grep "^USURPEE|$l|" "$T/t6-test.log" | cut -d'|' -f2-)
    h=${v#*|}; h=${h%%|*}
    n=$(grep -cF " $USURPEE > $h SYN INVALID_SOURCE_IP " "$T/t6-test-hubble-usurpee.txt" || true)
    [ "${v##*|}" = FERME ] && [ "$n" -ge 1 ] && echo "OK   2. $l injoignable depuis $USURPEE, $n flux INVALID_SOURCE_IP" \
      || { echo "KO   2. $l depuis $USURPEE : $v, $n flux INVALID_SOURCE_IP" >&2; ko=1; }
  done
  n=$(grep -cE " IP " "$T/t6-test-enp1s0.txt" || true)
  [ "$n" = 0 ] && echo "OK   3. aucun paquet de ou vers $EXTERNE ni de $USURPEE sur enp1s0 de sc-build" || { echo "KO   3. $n paquet(s) sur enp1s0" >&2; ko=1; }
  kubectl delete pod -n builds "$(jq -r .metadata.name "$T/t6-test-pod.json")" --ignore-not-found --wait=true >/dev/null
  garder apres
  [ "$ko" = 0 ] || { echo "KO   test 6 : au moins une mesure contraire à la prédiction" >&2; exit 1; }
}

RC_DEPOT=essais-j8/regle-c   # images témoins de reglec (non supprimables de Zot)

oci_signe() { # digest type-de-couche suffixe fichier… : tag <suffixe> signé au format hérité de cosign (config rootfs, annotation
  # de signature), une couche par fichier, dans OCI_DEPOT (RC_DEPOT par défaut) ; pour .att, chaque fichier est une enveloppe DSSE
  # et l'annotation est vide (Chains : une enveloppe par couche)
  local d=${OCI_DEPOT:-$RC_DEPOT} f a c ls=()
  for f in "${@:4}"; do
    [ "$3" = sig ] && a=$(base64 -w0 "$f.sig") || a=
    zot_ecrire blob push "$REG_HOTE/$d" "$f" >/dev/null
    ls+=("$(jq -nc --arg l "sha256:$(sha256sum < "$f" | cut -c1-64)" --argjson n "$(stat -c%s "$f")" --arg t "$2" --arg a "$a" \
      '{mediaType: $t, digest: $l, size: $n,
        annotations: {"dev.cosignproject.cosign/signature": $a, "dev.sigstore.cosign/certificate": "", "dev.sigstore.cosign/chain": ""}}')")
  done
  printf '%s\n' "${ls[@]}" | jq -sc '{architecture: "", os: "", config: {}, rootfs: {type: "layers", diff_ids: map(.digest)}}' > "$T/rc-config.json"
  c=sha256:$(sha256sum < "$T/rc-config.json" | cut -c1-64)
  zot_ecrire blob push "$REG_HOTE/$d" "$T/rc-config.json" >/dev/null
  printf '%s\n' "${ls[@]}" | jq -sc --arg c "$c" --argjson cn "$(stat -c%s "$T/rc-config.json")" \
    '{schemaVersion: 2, mediaType: "application/vnd.oci.image.manifest.v1+json",
      config: {mediaType: "application/vnd.oci.image.config.v1+json", digest: $c, size: $cn}, layers: .}' > "$T/rc-manifeste.json"
  zot_ecrire manifest push "$REG_HOTE/$d:sha256-${1#sha256:}.$3" "$T/rc-manifeste.json" >/dev/null
}

rc_temoin() { # cas filtre-jq-sur-le-TaskRun-construire : image témoin signée, provenance réelle modifiée ; digest dans $T/rc-<cas>.image
  local c=$1 d pt
  d=$(DOCKER_CONFIG=$T/auth/docker SSL_CERT_FILE=$P/ca-poc.crt crane mutate --label "poc.test/cas=reglec-$c-$RC_PASSAGE" \
    -t "$REG_HOTE/$RC_DEPOT:$c" "$REG_HOTE/$APP" 2>/dev/null)
  d=${d##*@}; echo "$d" > "$T/rc-$c.image"
  jq -nc --arg r "$REG/$RC_DEPOT" --arg d "$d" '{critical: {identity: {"docker-reference": $r}, image: {"docker-manifest-digest": $d},
    type: "cosign container image signature"}, optional: null}' > "$T/rc-$c-simple.json"
  openssl dgst -sha256 -sign "$T/auth/rc.key" -out "$T/rc-$c-simple.json.sig" "$T/rc-$c-simple.json"
  oci_signe "$d" application/vnd.dev.cosign.simplesigning.v1+json sig "$T/rc-$c-simple.json"
  jq -c --arg r "$REG/$RC_DEPOT" --arg x "${d#sha256:}" '.subject = [{name: $r, digest: {sha256: $x}}]
    | .predicate.buildDefinition.resolvedDependencies |= map(if .name == "pipelineTask" and .content != null
        and ((.content | @base64d | fromjson).metadata.labels["tekton.dev/task"] == "construire-image")
      then .content = ((.content | @base64d | fromjson) | '"$2"' | tojson | @base64) else . end)' "$T/rc-prov.json" > "$T/rc-$c.payload"
  pt=$(jq -r .payloadType "$T/rc-env-chains.json")
  { printf 'DSSEv1 %d %s %d ' "${#pt}" "$pt" "$(stat -c%s "$T/rc-$c.payload")"; cat "$T/rc-$c.payload"; } > "$T/rc-$c.pae"
  openssl dgst -sha256 -sign "$T/auth/rc.key" -out "$T/rc-$c.dsse" "$T/rc-$c.pae"
  jq -nc --arg t "$pt" --arg p "$(base64 -w0 "$T/rc-$c.payload")" --arg s "$(base64 -w0 "$T/rc-$c.dsse")" \
    '{payloadType: $t, payload: $p, signatures: [{keyid: "", sig: $s}]}' > "$T/rc-$c-env.json"
  oci_signe "$d" application/vnd.dsse.envelope.v1+json att "$T/rc-$c-env.json"
  echo "$c : $RC_DEPOT@$d ; runtimeClassName du TaskRun construire signé : $(jq -r '.predicate.buildDefinition.resolvedDependencies[]
    | select(.name == "pipelineTask" and .content != null) | .content | @base64d | fromjson
    | select(.metadata.labels["tekton.dev/task"] == "construire-image") | .spec.podTemplate.runtimeClassName // "absent"' "$T/rc-$c.payload") ;"\
    "taskRunSpecs : $(jq -r '[.predicate.buildDefinition.externalParameters.runSpec.taskRunSpecs[] | .podTemplate.runtimeClassName] | join(",")' "$T/rc-$c.payload")"
  echo "  sur l'hôte, clé jetable : signature $(cosign verify --key "$T/rc.pub" --insecure-ignore-tlog --registry-cacert "$P/ca-poc.crt" \
    "$REG_HOTE/$RC_DEPOT@$d" >/dev/null 2>&1 && echo vérifiée || echo REFUSÉE), attestation $(cosign verify-attestation --key "$T/rc.pub" \
    --insecure-ignore-tlog --type https://slsa.dev/provenance/v1 --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$RC_DEPOT@$d" >/dev/null 2>&1 \
    && echo vérifiée || echo REFUSÉE) ; clé de Chains : $(cosign verify-attestation --key "$R/chains-cle-publique.pem" --insecure-ignore-tlog \
    --type https://slsa.dev/provenance/v1 --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$RC_DEPOT@$d" >/dev/null 2>&1 && echo vérifiée || echo refusée)"
}

etape_reglec() {
  local v c r n ko=0 vr
  echo "## prédiction"
  echo "porte (Job de l'espace porte, policy.yaml) : image réelle $APP jugée avec la clé de Chains, verdict de référence V ;"
  echo "  porte.construction_kata parmi ses succès (TaskRun construire à runtimeClassName kata dans la spec signée)"
  echo "images témoins ($RC_DEPOT), clé jetable, provenance réelle au sujet réécrit, ConfigMap porte-temoin :"
  echo "  intacte : violations de V plus slsa_build_scripted_build.subject_build_task_matches (le digest du témoin n'est pas"
  echo "  celui que donne le résultat de la tâche de build, constaté au premier passage), porte.construction_kata parmi les succès ;"
  echo "  sans-kata (runtimeClassName retiré du seul TaskRun en contenu, taskRunSpecs gardés à kata) et runc : violations"
  echo "  d'intacte plus porte.construction_kata, et rien d'autre (même clé, même structure : seule la règle diffère)"
  echo "  depuis D6 (brique 03 ; prédiction du 03/11/2026, déduite de porte.rego, non mesurée) : les trois témoins portent aussi"
  echo "  porte.fermeture_plateforme (provenance de la fermeture signée par Chains, vérifiée avec la clé jetable de porte-temoin)"
  cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.porte\.rego}') "$here/politique/porte/porte.rego" \
    && echo "OK   ConfigMap porte : porte.rego identique au fichier versionné" \
    || { echo "KO   ConfigMap porte différente de politique/porte/porte.rego (rejouer politique.sh porte)" >&2; exit 1; }
  garder avant
  mkdir -p "$T/auth/docker" && chmod 700 "$T/auth"
  auth_zot "$T/auth/docker/config.json"
  auth_zot "$T/auth/zot.json"
  RC_PASSAGE=$(date -u +%Y%m%dT%H%M%SZ)
  (umask 077 && openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$T/auth/rc.key")
  openssl pkey -in "$T/auth/rc.key" -pubout -out "$T/rc.pub"
  cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null > "$T/rc-envs.jsonl"
  jq -c 'select(.payload | @base64d | fromjson | .predicate.buildDefinition.externalParameters.runSpec.pipelineRef != null)' "$T/rc-envs.jsonl" \
    | jq -sc 'max_by(.payload | @base64d | fromjson | .predicate.runDetails.metadata.finishedOn)' > "$T/rc-env-chains.json"
  jq -r .payload "$T/rc-env-chains.json" | base64 -d > "$T/rc-prov.json"
  echo "provenance réelle reprise : PipelineRun $(jq -r .predicate.runDetails.metadata.invocationId "$T/rc-prov.json"), $(stat -c%s "$T/rc-prov.json") octets"

  echo "## images témoins"
  rc_temoin intacte '.'
  rc_temoin sans-kata 'del(.spec.podTemplate.runtimeClassName)'
  rc_temoin runc '.spec.podTemplate.runtimeClassName = "runc"'
  kubectl get configmap -n porte porte -o json | jq --rawfile k "$T/rc.pub" '.data["chains.pub"] = $k
    | .metadata = {name: "porte-temoin", namespace: "porte"}' | kubectl apply --server-side -f - >/dev/null
  echo "ConfigMap porte-temoin : copie de porte, clé publique jetable à la place de celle de Chains"

  echo "## verdicts de la porte"
  vr=$(juger reglec-reel "$REG/$APP")
  echo "  $vr"
  [ "${vr%%|*}" = VERDICT ] || { echo "KO   image réelle : aucun verdict" >&2; exit 1; }
  succes reglec-reel porte.construction_kata && echo "OK   réelle : porte.construction_kata parmi les succès" \
    || { echo "KO   réelle : porte.construction_kata absente des succès" >&2; ko=1; }
  v=$(trier "$(cut -d'|' -f4 <<< "$vr"),slsa_build_scripted_build.subject_build_task_matches,$D6_TEMOIN")
  for c in intacte sans-kata runc; do
    r=$(juger "reglec-$c" "$REG/$RC_DEPOT@$(cat "$T/rc-$c.image")" policy.yaml porte-temoin)
    echo "  $r"
    if [ "$c" = intacte ]; then
      [ "$(cut -d'|' -f4 <<< "$r")" = "$v" ] && succes "reglec-$c" porte.construction_kata \
        && echo "OK   $c : violations de l'image réelle plus subject_build_task_matches, porte.construction_kata parmi les succès" \
        || { echo "KO   $c : violations ou succès différents de la prédiction" >&2; ko=1; }
    else
      [ "$(cut -d'|' -f4 <<< "$r")" = "$(trier "${v:+$v,}porte.construction_kata")" ] && [ "$(cut -d'|' -f3 <<< "$r")" = false ] \
        && echo "OK   $c : refusée, violations d'intacte plus porte.construction_kata seule" \
        || { echo "KO   $c : violations prédites $(trier "${v:+$v,}porte.construction_kata")" >&2; ko=1; }
      jq -r '[.components[] | .violations[]? | select(.metadata.code == "porte.construction_kata") | .msg] | .[0] // "-"' \
        "$T/porte-reglec-$c.json" | sed "s/^/  motif $c : /"
    fi
  done
  echo "## succès à vide : image de la tâche en service (builds/essai-webhook, pipeline sans construire-image)"
  r=$(juger reglec-en-service "$REG/builds/essai-webhook@$APP_DIGEST")
  echo "  $r"
  n=$(prov_pr "builds/essai-webhook@$APP_DIGEST" | jq -s 'max_by(.predicate.runDetails.metadata.finishedOn).predicate.buildDefinition.resolvedDependencies
    | [.[] | select(.name == "pipelineTask" and .content != null) | .content | @base64d | fromjson
    | select(.metadata.labels["tekton.dev/task"] == "construire-image")] | length')
  succes reglec-en-service porte.construction_kata && [ "$n" = 0 ] \
    && echo "CONSTAT  en-service : porte.construction_kata comptée parmi les succès sans aucun TaskRun de construire-image (succès à vide, comme trusted_task.trusted en J6)" \
    || echo "en-service : $n TaskRun(s) de construire-image, porte.construction_kata parmi les succès : $(succes reglec-en-service porte.construction_kata && echo oui || echo non)"
  kubectl delete configmap -n porte porte-temoin --ignore-not-found >/dev/null
  echo "ConfigMap porte-temoin retirée ; clé jetable effacée avec $T/auth à la sortie"
  garder apres
  [ "$ko" = 0 ] || { echo "KO   règle (c) : au moins une mesure contraire à la prédiction" >&2; exit 1; }
}

T7_DEPOT=essais-j8/test7   # images témoins du test 7 (non supprimables de Zot)
C7E8=sha256:c7e8b275c99e6a105acae4f1b76acee24034fca407229b7b63e620b26cd75906   # construire-image retirée de la liste revue (J7)

t7_prov() { # nom filtre-jq : provenance réelle ($T/rc-prov.json) modifiée par le filtre, dans $T/t7-<nom>.prov
  jq -c --arg c "${C7E8#sha256:}" 'def non_listee: .predicate.buildDefinition.resolvedDependencies |= map(
      if .name == "pipelineTask" and (.uri // "" | endswith("/tekton/tasks/construire-image")) then .digest.sha256 = $c
        | if .content != null then .content = ((.content | @base64d | fromjson)
            | .spec.taskRef.params |= map(if .name == "bundle" then .value |= sub("@sha256:[0-9a-f]+$"; "@sha256:" + $c) else . end)
            | .status.provenance.refSource.digest.sha256 = $c | tojson | @base64) else . end
      else . end);
    '"$2" "$T/rc-prov.json" > "$T/t7-$1.prov"
}

t7_temoin() { # cas prov… : image témoin de T7_DEPOT signée par la clé jetable, une enveloppe par provenance (sujet réécrit), dans
  # l'ordre donné ; digest dans $T/t7-<cas>.image
  local c=$1 d p pt i=0 envs=()
  d=$(DOCKER_CONFIG=$T/auth/docker SSL_CERT_FILE=$P/ca-poc.crt crane mutate --label "poc.test/cas=test7-$c-$RC_PASSAGE" \
    -t "$REG_HOTE/$T7_DEPOT:$c" "$REG_HOTE/$APP" 2>/dev/null)
  d=${d##*@}; echo "$d" > "$T/t7-$c.image"
  jq -nc --arg r "$REG/$T7_DEPOT" --arg d "$d" '{critical: {identity: {"docker-reference": $r}, image: {"docker-manifest-digest": $d},
    type: "cosign container image signature"}, optional: null}' > "$T/t7-$c-simple.json"
  openssl dgst -sha256 -sign "$T/auth/rc.key" -out "$T/t7-$c-simple.json.sig" "$T/t7-$c-simple.json"
  [ -n "${T7_SANS_SIG:-}" ] || OCI_DEPOT=$T7_DEPOT oci_signe "$d" application/vnd.dev.cosign.simplesigning.v1+json sig "$T/t7-$c-simple.json"
  pt=$(jq -r .payloadType "$T/rc-env-chains.json")
  for p in "${@:2}"; do
    i=$((i + 1))
    jq -c --arg r "$REG/$T7_DEPOT" --arg x "${d#sha256:}" '.subject = [{name: $r, digest: {sha256: $x}}]' "$T/t7-$p.prov" > "$T/t7-$c-$i.payload"
    { printf 'DSSEv1 %d %s %d ' "${#pt}" "$pt" "$(stat -c%s "$T/t7-$c-$i.payload")"; cat "$T/t7-$c-$i.payload"; } > "$T/t7-$c-$i.pae"
    openssl dgst -sha256 -sign "$T/auth/rc.key" -out "$T/t7-$c-$i.dsse" "$T/t7-$c-$i.pae"
    jq -nc --arg t "$pt" --arg p "$(base64 -w0 "$T/t7-$c-$i.payload")" --arg s "$(base64 -w0 "$T/t7-$c-$i.dsse")" \
      '{payloadType: $t, payload: $p, signatures: [{keyid: "", sig: $s}]}' > "$T/t7-$c-$i.env"
    envs+=("$T/t7-$c-$i.env")
  done
  OCI_DEPOT=$T7_DEPOT oci_signe "$d" application/vnd.dsse.envelope.v1+json att "${envs[@]}"
  echo "$c : $T7_DEPOT@$d${T7_SANS_SIG:+ (aucun tag .sig)} ; enveloppes dans l'ordre des couches : $(for p in "${@:2}"; do jq -r --arg p "$p" '.predicate as $q
    | ([$q.buildDefinition.resolvedDependencies[] | select(.name == "pipelineTask" and (.uri // "" | endswith("/construire-image")))][0].digest.sha256[0:8]) as $t
    | "\($p) (construire-image \($t), finishedOn \($q.runDetails.metadata.finishedOn // "absent"))"' "$T/t7-$p.prov"; done | paste -sd' ' -)"
  echo "  sur l'hôte, clé jetable : signature $(cosign verify --key "$T/rc.pub" --insecure-ignore-tlog --registry-cacert "$P/ca-poc.crt" \
    "$REG_HOTE/$T7_DEPOT@$d" >/dev/null 2>&1 && echo vérifiée || echo REFUSÉE), enveloppes vérifiées : $(cosign verify-attestation --key "$T/rc.pub" \
    --insecure-ignore-tlog --type https://slsa.dev/provenance/v1 --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$T7_DEPOT@$d" 2>/dev/null | grep -c . || true) ;"\
    "clé de Chains : $(cosign verify-attestation --key "$R/chains-cle-publique.pem" --insecure-ignore-tlog --type https://slsa.dev/provenance/v1 \
    --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$T7_DEPOT@$d" >/dev/null 2>&1 && echo vérifiée || echo refusée)"
}

t7_derniere() { # PipelineRun : attend que la provenance la plus récente de builds/essai-webhook soit la sienne (envoi de Chains)
  local u; u=$(kubectl get pipelinerun -n builds "$1" -o jsonpath='{.metadata.uid}')
  for _ in $(seq 60); do
    [ "$(prov_pr "builds/essai-webhook@$APP_DIGEST" | jq -sr 'max_by(.predicate.runDetails.metadata.finishedOn).predicate.runDetails.metadata.invocationId')" = "$u" ] \
      && { echo "OK   la provenance la plus récente de builds/essai-webhook est celle de $1 ($u)"; return; }
    sleep 2
  done
  echo "KO   provenance la plus récente de builds/essai-webhook hors de $1" >&2; exit 1
}

t7_provenances() { # provenances de PipelineRun de builds/essai-webhook : listées ou non (tâche publier), les trois plus récentes
  prov_pr "builds/essai-webhook@$APP_DIGEST" | jq -sr --arg t "$1" 'sort_by(.predicate.runDetails.metadata.finishedOn)
    | map(.predicate | ([.buildDefinition.resolvedDependencies[] | select(.name == "pipelineTask" and .uri != null) | (.uri | sub("^oci://"; "")) + "@sha256:" + .digest.sha256][0] // "") as $u
      | "\(.runDetails.metadata.finishedOn) \(.runDetails.metadata.invocationId[0:8]) \(if $u == "" then "sans tâche" elif $u == $t then "listée" else "non listée (\($u | sub(".*/tasks/"; "") | .[0:40]))" end)")
    | .[]' > "$T/t7-provenances"
  echo "provenances de PipelineRun de builds/essai-webhook : $(wc -l < "$T/t7-provenances") ; non listées : $(grep -c 'non listée' "$T/t7-provenances" || true) ; les trois plus récentes :"
  tail -3 "$T/t7-provenances" | sed 's/^/  /'
}

# D6 (brique 03, 03/11/2026) sous porte-temoin : la provenance de la fermeture est signée par Chains, et la règle la vérifie avec la
# clé de ec, ici la clé jetable ; tout témoin dont la provenance retenue contient preparer-entrees ou construire-image porte donc
# cette violation en plus (prédiction déduite de porte.rego, non mesurée ; test7 D1 sauf sans-date, reglec, test8 v3)
D6_TEMOIN=porte.fermeture_plateforme

t7_verdict() { # cas attendu (violations triées, ou PASS) image [ConfigMap] [source] : juger, puis ligne OK ou KO ; ko incrémenté
  local r
  r=$(juger "t7-$1" "$3" policy.yaml "${4:-porte}" "${5:-}")
  echo "  $r"
  if [ "$2" = PASS ]; then
    [ "$(cut -d'|' -f1,3,4 <<< "$r")" = "VERDICT|true|" ] && echo "OK   $1 : admise, aucune violation" || { echo "KO   $1 : admission prédite" >&2; ko=$((ko + 1)); }
  else
    [ "$(cut -d'|' -f1,3 <<< "$r")" = "VERDICT|false" ] && [ "$(cut -d'|' -f4 <<< "$r")" = "$(trier "$2")" ] \
      && echo "OK   $1 : refusée, violations prédites" || { echo "KO   $1 : violations prédites $(trier "$2")" >&2; ko=$((ko + 1)); }
  fi
}

motif() { # cas code : premier motif de cette règle dans le verdict
  jq -r --arg c "$2" '[.components[] | .violations[]? | select(.metadata.code == $c) | .msg] | .[0] // "-"' "$T/porte-t7-$1.json" \
    | cut -c1-220 | sed "s/^/  motif $1 : /"
}

etape_test7() {
  local ko=0 src par f0 fm fp busybox tache pipe pipe_svc st w ww tsvc r
  echo "## prédiction (bibliothèque conforma/policy v1.0.28, lue au commit ebd3fbd2 ; politique policy.yaml de la porte)"
  echo "source attendue : dépôt workspace/sample-app de Forgejo et commit TETE_J2 du script, comparé à la tête de main dans l'API de"
  echo "  Forgejo, jamais lu dans la provenance jugée ; transmise à ec par --images (input.image.source)"
  echo "A  image réelle $APP, source attendue : admise, aucune violation (premier verdict complet d'une image réelle)"
  echo "B  même image, révision fictive absente du dépôt, puis URL d'un autre dépôt : refusée, slsa_source_correlated.expected_source_code_reference seule"
  echo "C  builds/essai-images@${APP_DIGEST#sha256:} (même digest, poussé par poc-images en J7, jamais présenté à Chains ; signatures dans"
  echo "   builds/sample-app seulement) : refusée, builtin.attestation.signature_check et builtin.image.signature_check"
  echo "D1 témoins à clé jetable ($T7_DEPOT, ConfigMap porte-temoin), provenance réelle au sujet réécrit, source attendue ; L : listée"
  echo "   (construire-image 403ccbd8), N : même provenance citant construire-image ${C7E8:7:8}, retirée de la liste revue. Référence W ="
  echo "   violations de « listee » : subject_build_task_matches seule (digest du témoin, constat de reglec) ; trusted_task.trusted parmi ses succès"
  echo "   non-listee (N) : W + trusted_task.trusted ; nl-recente (L, puis N plus récente d'une heure) : W + trusted_task.trusted ;"
  echo "   l-recente (N plus ancienne d'une heure, puis L) : W, admise par trusted_task (seule la plus récente est jugée : faiblesse mesurée) ;"
  echo "   egalite (L et N au même finishedOn) : W + trusted_task.trusted (les deux sont jugées) ;"
  echo "   sans-date (L, puis N sans finishedOn) : aucune provenance de PipelineRun retenue (toutes doivent être datées), trusted_task.trusted"
  echo "   en succès à vide ; refus porté par attestation_type.pipelinerun_attestation_found (lib.pipelinerun_attestations vide) et"
  echo "   porte.taches_vues ; tasks.pipeline_has_tasks ne parcourt que les provenances retenues et ne refuse rien (deuxième passage :"
  echo "   prédit à tort, lu ensuite dans tasks.rego)"
  echo "D2 vraies signatures de Chains sur builds/essai-webhook@${APP_DIGEST#sha256:} (image de la tâche en service, sans source git : Vw ="
  echo "   violations de son verdict de départ) : PipelineRun d'une pipeline signée dont la tâche, signée par la clé des tâches, est hors de la"
  echo "   liste revue (bundle tekton/tasks/preuve-test7) : sa provenance devient la plus récente, Vw + trusted_task.trusted ; puis PipelineRun"
  echo "   du gabarit en service : Vw, trusted_task.trusted parmi les succès, la provenance non listée plus ancienne restant dans le tag .att"
  cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.porte\.rego}') "$here/politique/porte/porte.rego" \
    && cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.policy\.yaml}') "$here/politique/porte/policy.yaml" \
    && echo "OK   ConfigMap porte : porte.rego et policy.yaml identiques aux fichiers versionnés" \
    || { echo "KO   ConfigMap porte différente des fichiers versionnés (rejouer politique.sh porte)" >&2; exit 1; }
  garder avant
  mkdir -p "$T/auth/docker" && chmod 700 "$T/auth"
  auth_zot "$T/auth/docker/config.json"
  auth_zot "$T/auth/zot.json"
  RC_PASSAGE=$(date -u +%Y%m%dT%H%M%SZ)

  echo "## source attendue"
  [ "$(tete)" = "$TETE_J2" ] && echo "OK   tête de main dans Forgejo : $TETE_J2 (commit du script)" || { echo "KO   tête de main différente de $TETE_J2" >&2; exit 1; }
  # Premier passage : TETE_J2 est la racine du dépôt (aucun parent dans l'API de Forgejo) ; révision fictive à la place
  par=$(printf 'test7 : revision absente du depot' | sha1sum | cut -c1-40)
  [ "$(curl -s -o /dev/null -w '%{http_code}' --cacert "$P/ca-poc.crt" "$FORGEJO_HOTE/api/v1/repos/$SAMPLE_APP/git/commits/$par")" = 404 ] \
    && echo "révision du cas B : $par (fictive, absente du dépôt : 404 dans l'API de Forgejo ; $TETE_J2 est la racine, sans parent)" \
    || { echo "KO   révision fictive présente dans le dépôt" >&2; exit 1; }
  src() { jq -nc --arg u "https://sc-stockage.poc.test:3000/$1.git" --arg r "$2" '{git: {url: $u, revision: $r}}'; }

  echo "## A, B : image réelle"
  t7_verdict reel PASS "$REG/$APP" porte "$(src "$SAMPLE_APP" "$TETE_J2")"
  succes t7-reel slsa_source_correlated.expected_source_code_reference && succes t7-reel trusted_task.trusted \
    && succes t7-reel porte.construction_kata && echo "OK   reel : expected_source_code_reference, trusted_task.trusted et porte.construction_kata parmi les succès" \
    || { echo "KO   reel : succès attendus absents" >&2; ko=$((ko + 1)); }
  t7_verdict mauvaise-revision slsa_source_correlated.expected_source_code_reference "$REG/$APP" porte "$(src "$SAMPLE_APP" "$par")"
  motif mauvaise-revision slsa_source_correlated.expected_source_code_reference
  t7_verdict mauvaise-url slsa_source_correlated.expected_source_code_reference "$REG/$APP" porte "$(src workspace/autre-depot "$TETE_J2")"
  motif mauvaise-url slsa_source_correlated.expected_source_code_reference

  echo "## C : même digest dans builds/essai-images, poussé par poc-images (J7, construction.sh compte), sans Chains"
  echo "builds/essai-images : enveloppes $(nb_enveloppes "builds/essai-images@$APP_DIGEST"), signature $(cosign download signature \
    --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/builds/essai-images@$APP_DIGEST" 2>/dev/null | grep -c . || true)"
  t7_verdict poc-images builtin.attestation.signature_check,builtin.image.signature_check "$REG/builds/essai-images@$APP_DIGEST" porte \
    "$(src "$SAMPLE_APP" "$TETE_J2")"
  motif poc-images builtin.attestation.signature_check

  echo "## D1 : témoins à clé jetable, ordre des provenances"
  (umask 077 && openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$T/auth/rc.key")
  openssl pkey -in "$T/auth/rc.key" -pubout -out "$T/rc.pub"
  cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null \
    | jq -c 'select(.payload | @base64d | fromjson | .predicate.buildDefinition.externalParameters.runSpec.pipelineRef != null)' \
    | jq -sc 'max_by(.payload | @base64d | fromjson | .predicate.runDetails.metadata.finishedOn)' > "$T/rc-env-chains.json"
  jq -r .payload "$T/rc-env-chains.json" | base64 -d > "$T/rc-prov.json"
  f0=$(jq -r .predicate.runDetails.metadata.finishedOn "$T/rc-prov.json")
  fm=$(date -u -d "$f0 - 1 hour" +%Y-%m-%dT%H:%M:%SZ); fp=$(date -u -d "$f0 + 1 hour" +%Y-%m-%dT%H:%M:%SZ)
  echo "provenance réelle reprise : PipelineRun $(jq -r .predicate.runDetails.metadata.invocationId "$T/rc-prov.json"), finishedOn $f0"
  t7_prov L '.'
  t7_prov N 'non_listee'
  t7_prov N-recente "non_listee | .predicate.runDetails.metadata.finishedOn = \"$fp\""
  t7_prov N-ancienne "non_listee | .predicate.runDetails.metadata.finishedOn = \"$fm\""
  t7_prov N-sans-date 'non_listee | del(.predicate.runDetails.metadata.finishedOn)'
  t7_temoin listee L
  t7_temoin non-listee N
  t7_temoin nl-recente L N-recente
  t7_temoin l-recente N-ancienne L
  t7_temoin egalite L N
  t7_temoin sans-date L N-sans-date
  kubectl get configmap -n porte porte -o json | jq --rawfile k "$T/rc.pub" '.data["chains.pub"] = $k
    | .metadata = {name: "porte-temoin", namespace: "porte"}' | kubectl apply --server-side -f - >/dev/null
  echo "ConfigMap porte-temoin : copie de porte, clé publique jetable à la place de celle de Chains"
  w=slsa_build_scripted_build.subject_build_task_matches,$D6_TEMOIN   # D6 : voir D6_TEMOIN
  t7_verdict listee "$w" "$REG/$T7_DEPOT@$(cat "$T/t7-listee.image")" porte-temoin "$(src "$SAMPLE_APP" "$TETE_J2")"
  succes t7-listee trusted_task.trusted && echo "OK   listee : trusted_task.trusted parmi les succès" || { echo "KO   listee : trusted_task.trusted absente des succès" >&2; ko=$((ko + 1)); }
  for r in non-listee nl-recente egalite; do
    t7_verdict "$r" "$w,trusted_task.trusted" "$REG/$T7_DEPOT@$(cat "$T/t7-$r.image")" porte-temoin "$(src "$SAMPLE_APP" "$TETE_J2")"
  done
  motif nl-recente trusted_task.trusted
  t7_verdict l-recente "$w" "$REG/$T7_DEPOT@$(cat "$T/t7-l-recente.image")" porte-temoin "$(src "$SAMPLE_APP" "$TETE_J2")"
  succes t7-l-recente trusted_task.trusted && echo "CONSTAT  l-recente : trusted_task.trusted en succès malgré l'enveloppe signée citant construire-image ${C7E8:7:8}, plus ancienne (seule la plus récente est jugée)" \
    || { echo "KO   l-recente : trusted_task.trusted absente des succès" >&2; ko=$((ko + 1)); }
  r=$(juger t7-sans-date "$REG/$T7_DEPOT@$(cat "$T/t7-sans-date.image")" policy.yaml porte-temoin "$(src "$SAMPLE_APP" "$TETE_J2")")
  echo "  $r"
  [ "$(cut -d'|' -f1,3 <<< "$r")" = "VERDICT|false" ] && ! grep -qw trusted_task.trusted <<< "$(cut -d'|' -f4 <<< "$r")" \
    && [ "$(cut -d'|' -f4 <<< "$r")" = attestation_type.pipelinerun_attestation_found,porte.taches_vues ] \
    && echo "OK   sans-date : refusée par attestation_type.pipelinerun_attestation_found et porte.taches_vues seules, trusted_task.trusted hors des violations" \
    || { echo "KO   sans-date : prédiction" >&2; ko=$((ko + 1)); }
  succes t7-sans-date trusted_task.trusted && echo "CONSTAT  sans-date : trusted_task.trusted en succès à vide (aucune provenance de PipelineRun retenue)"
  kubectl delete configmap -n porte porte-temoin --ignore-not-found >/dev/null
  echo "ConfigMap porte-temoin retirée ; clé jetable effacée avec $T/auth à la sortie"

  echo "## D2 : vraies signatures de Chains, builds/essai-webhook@${APP_DIGEST#sha256:}"
  [ -s "$S/taches.key" ] || { echo "KO   clé des tâches absente" >&2; exit 1; }
  tsvc=$(awk '/tekton\/tasks\/publier-essai:/ {getline; print $3}' "$here/politique/porte/taches.yml")
  tsvc=sc-stockage.poc.test:5000/tekton/tasks/publier-essai@$tsvc
  t7_provenances "$tsvc"
  ww=$(juger t7-webhook-depart "$REG/builds/essai-webhook@$APP_DIGEST")
  echo "  $ww"
  [ "${ww%%|*}" = VERDICT ] && succes t7-webhook-depart trusted_task.trusted && echo "OK   départ : trusted_task.trusted parmi les succès ; Vw = $(cut -d'|' -f4 <<< "$ww")" \
    || { echo "KO   départ : la plus récente n'est pas listée, ou aucun verdict" >&2; exit 1; }
  ww=$(cut -d'|' -f4 <<< "$ww")
  busybox=$(awk -F'\t' -v b="$BUSYBOX_AMONT" '$1 == b {print $4}' "$R/tekton-images.tsv")
  sed -e "s#@IMAGE@#$REG/builds/essai-webhook#" -e "s#@DIGEST@#$APP_DIGEST#" -e "s#@BUSYBOX@#$busybox#" \
    "$here/politique/taches/publier-essai.yaml" > "$T/t7-tache.yaml"
  tkn task sign "$T/t7-tache.yaml" -K "$S/taches.key" -f "$T/t7-tache-signee.yaml" >/dev/null 2>&1
  tache=$REG/tekton/tasks/preuve-test7@$(bundle "$T/t7-tache-signee.yaml" tekton/tasks/preuve-test7 "$RC_PASSAGE")
  ! listee "$tache" && echo "tâche hors liste : ${tache#"$REG/"} (gabarit de publier-essai, même image et même digest, nouvelle signature)" \
    || { echo "KO   tâche dans la liste revue" >&2; exit 1; }
  sed "s#@TACHE@#$tache#" "$here/politique/taches/sample-app-essai.yaml" > "$T/t7-pipeline.yaml"
  tkn pipeline sign "$T/t7-pipeline.yaml" -K "$S/taches.key" -f "$T/t7-pipeline-signee.yaml" >/dev/null 2>&1
  pipe=$REG/tekton/pipelines/preuve-test7@$(bundle "$T/t7-pipeline-signee.yaml" tekton/pipelines/preuve-test7 "$RC_PASSAGE")
  st=$(pr_gabarit preuve-test7-hors-liste "$pipe")
  [ "${st%%|*}" = True ] || { echo "KO   preuve-test7-hors-liste : $st" >&2; exit 1; }
  echo "PipelineRun preuve-test7-hors-liste (${pipe#"$REG/"}) : $(cut -d'|' -f1-3 <<< "$st"), Chains : signé=$(signe pipelinerun preuve-test7-hors-liste)"
  t7_derniere preuve-test7-hors-liste
  t7_verdict webhook-hors-liste "$ww,trusted_task.trusted" "$REG/builds/essai-webhook@$APP_DIGEST"
  motif webhook-hors-liste trusted_task.trusted
  pipe_svc=${PIPE_ESSAI:-$(kubectl get triggertemplate -n declencheurs sample-app -o json | jq -r '.spec.resourcetemplates[0].spec.pipelineRef.params[] | select(.name == "bundle") | .value')}
  [ -z "${PIPE_ESSAI:-}" ] || echo "après la bascule (brique 08c) : preuve-test7-en-service tourne sur la pipeline d'essai, qui n'est plus celle du gabarit en service"
  st=$(pr_gabarit preuve-test7-en-service "$pipe_svc")
  [ "${st%%|*}" = True ] || { echo "KO   preuve-test7-en-service : $st" >&2; exit 1; }
  echo "PipelineRun preuve-test7-en-service (gabarit en service) : $(cut -d'|' -f1-3 <<< "$st"), Chains : signé=$(signe pipelinerun preuve-test7-en-service)"
  t7_derniere preuve-test7-en-service
  t7_verdict webhook-en-service "$ww" "$REG/builds/essai-webhook@$APP_DIGEST"
  t7_provenances "$tsvc"
  succes t7-webhook-en-service trusted_task.trusted && grep -q "non listée (preuve-test7" "$T/t7-provenances" \
    && echo "CONSTAT  vraies signatures : trusted_task.trusted en succès, la provenance de preuve-test7-hors-liste (plus ancienne, non listée) restant dans le tag .att" \
    || { echo "KO   en-service : trusted_task.trusted absente des succès, ou provenance de preuve-test7 perdue" >&2; ko=$((ko + 1)); }
  garder apres
  [ "$ko" = 0 ] || { echo "KO   test 7 : $ko mesure(s) contraire(s) à la prédiction" >&2; exit 1; }
}

etape_attseule() { # test 7, complément : attestation signée sans signature d'image (constat du banc C), dans la porte du cluster
  local r v ko=0
  echo "## prédiction (étape séparée du test 7 : le rejouer remettrait des provenances permanentes sur builds/essai-webhook)"
  echo "témoin att-seule ($T7_DEPOT, ConfigMap porte-temoin, source attendue) : provenance réelle listée au sujet réécrit, tag .att signé"
  echo "  par une clé jetable, aucun tag .sig (Chains reste en mode dsse : la porte doit refuser une attestation valide sans signature) ;"
  echo "  refusée, builtin.image.signature_check présent, builtin.attestation.signature_check absent (l'attestation est valide) ;"
  echo "  ensemble complet relevé (ec évalue-t-il les règles quand une seule des deux vérifications échoue : non lu)"
  echo "non couvert : le format bundle de cosign v3 (referrers), qui faisait passer l'attaque au banc C ; Chains est en mode dsse"
  cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.porte\.rego}') "$here/politique/porte/porte.rego" \
    && echo "OK   ConfigMap porte : porte.rego identique au fichier versionné" || { echo "KO   ConfigMap porte différente" >&2; exit 1; }
  garder avant
  mkdir -p "$T/auth/docker" && chmod 700 "$T/auth"
  auth_zot "$T/auth/docker/config.json"
  auth_zot "$T/auth/zot.json"
  RC_PASSAGE=$(date -u +%Y%m%dT%H%M%SZ)
  (umask 077 && openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$T/auth/rc.key")
  openssl pkey -in "$T/auth/rc.key" -pubout -out "$T/rc.pub"
  cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null \
    | jq -c 'select(.payload | @base64d | fromjson | .predicate.buildDefinition.externalParameters.runSpec.pipelineRef != null)' \
    | jq -sc 'max_by(.payload | @base64d | fromjson | .predicate.runDetails.metadata.finishedOn)' > "$T/rc-env-chains.json"
  jq -r .payload "$T/rc-env-chains.json" | base64 -d > "$T/rc-prov.json"
  t7_prov L '.'
  T7_SANS_SIG=1 t7_temoin att-seule L
  echo "tags du témoin : $(SSL_CERT_FILE=$P/ca-poc.crt crane ls "$REG_HOTE/$T7_DEPOT" 2>/dev/null | grep -F "$(cut -c8-71 "$T/t7-att-seule.image")" | sed 's/^sha256-.\{64\}//' | paste -sd' ' -)"
  kubectl get configmap -n porte porte -o json | jq --rawfile k "$T/rc.pub" '.data["chains.pub"] = $k
    | .metadata = {name: "porte-temoin", namespace: "porte"}' | kubectl apply --server-side -f - >/dev/null
  r=$(juger t7-att-seule "$REG/$T7_DEPOT@$(cat "$T/t7-att-seule.image")" policy.yaml porte-temoin \
    "$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')")
  echo "  $r"
  v=$(cut -d'|' -f4 <<< "$r")
  [ "$(cut -d'|' -f1,3 <<< "$r")" = "VERDICT|false" ] && grep -qw builtin.image.signature_check <<< "$v" && ! grep -qw builtin.attestation.signature_check <<< "$v" \
    && echo "OK   att-seule : refusée par builtin.image.signature_check, attestation acceptée ; violations : $v" \
    || { echo "KO   att-seule : prédiction" >&2; ko=1; }
  jq -r '[.components[] | .violations[]?] | map("\(.metadata.code) : \(.msg | .[0:160])") | .[]' "$T/porte-t7-att-seule.json" | sed 's/^/  motif : /'
  kubectl delete configmap -n porte porte-temoin --ignore-not-found >/dev/null
  echo "ConfigMap porte-temoin retirée ; clé jetable effacée avec $T/auth à la sortie"
  garder apres
  [ "$ko" = 0 ] || { echo "KO   att-seule : mesure contraire à la prédiction" >&2; exit 1; }
}

T8_BUNDLES=horodatage/essais-test8   # bundles d'essai du test 8, écrits par poc-horodatage (horodatage/** seulement ; non supprimables)
T8_DEPOT=essais-j8/test8             # témoins au format bundle de cosign v3 (non supprimables de Zot)
TYPE_BUNDLE=application/vnd.dev.sigstore.bundle.v0.3+json

t8_index() { # digest : bundles de ce digest dans horodatage/bundles (referrers, lecture anonyme), un fichier par bundle dans $T/t8-b ;
  # lignes « signature fichier » sur la sortie
  local m l
  mkdir -p "$T/t8-b"
  curl -fsS --cacert "$P/ca-poc.crt" "https://$REG_HOTE/v2/$DEPOT_BUNDLES/referrers/$1" \
    | jq -r --arg t "$TYPE_BUNDLE" '.manifests[] | select(.artifactType == $t) | .digest' | while read -r m; do
      l=$(curl -fsS --cacert "$P/ca-poc.crt" -H 'Accept: application/vnd.oci.image.manifest.v1+json' \
        "https://$REG_HOTE/v2/$DEPOT_BUNDLES/manifests/$m" | jq -r '.layers[0].digest')
      curl -fsS --cacert "$P/ca-poc.crt" "https://$REG_HOTE/v2/$DEPOT_BUNDLES/blobs/$l" > "$T/t8-b/${m#sha256:}.json"
      echo "$(jq -r '.dsseEnvelope.signatures[0].sig' "$T/t8-b/${m#sha256:}.json") $T/t8-b/${m#sha256:}.json"
    done
}

t8_publier() { # cas fichier… : bundles publiés par poc-horodatage en referrers de builds/sample-app@APP_DIGEST (manifeste fait main :
  # sujet hors du dépôt, comme tsa.sh publier_bundle), dans $T8_BUNDLES/<cas>-<passage> ; dépôt sur la sortie
  local r=$T8_BUNDLES/$1-$T8_PASSAGE f i=0 o=(--ca-file "$P/ca-poc.crt" --registry-config "$T/auth/horodatage.json"); shift
  printf '{}' > "$T/t8-vide.json"
  oras blob push "${o[@]}" "$REG_HOTE/$r" "$T/t8-vide.json" >/dev/null
  for f in "$@"; do
    i=$((i + 1))
    oras blob push "${o[@]}" "$REG_HOTE/$r" "$f" >/dev/null
    jq -n --arg t "$TYPE_BUNDLE" --arg ld "sha256:$(sha256sum < "$f" | cut -c1-64)" --argjson ls "$(stat -c%s "$f")" \
      --arg pt "$(jq -r '.dsseEnvelope.payload | @base64d | fromjson | .predicateType' "$f" 2>/dev/null || echo https://slsa.dev/provenance/v1)" --slurpfile s "$T/t8-sujet.json" '{
      schemaVersion: 2, mediaType: "application/vnd.oci.image.manifest.v1+json", artifactType: $t,
      config: {mediaType: "application/vnd.oci.empty.v1+json", digest: "sha256:44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a", size: 2},
      layers: [{mediaType: $t, digest: $ld, size: $ls}],
      subject: $s[0], annotations: {"dev.sigstore.bundle.content": "dsse-envelope", "dev.sigstore.bundle.predicateType": $pt}}' > "$T/t8-manifeste.json"
    oras manifest push "${o[@]}" "$REG_HOTE/$r:b$i" "$T/t8-manifeste.json" >/dev/null
  done
  echo "$r"
}

t8_jeton() { # bundle jeton-der sortie : bundle dont le jeton RFC 3161 est remplacé
  jq -c --arg t "$(base64 -w0 "$2")" '.verificationMaterial.timestampVerificationData.rfc3161Timestamps[0].signedTimestamp = $t' "$1" > "$3"
}

t8_cas() { # cas attendu (ok ou refus) dépôt-des-bundles couvertes-attendues (« k/n ») : image réelle, source attendue, porte du cluster ;
  # ec doit admettre (aucune violation), le contrôle 9 rendre l'attendu ; ko incrémenté
  local r
  r=$(juger "t8-$1" "$REG/$APP" policy.yaml porte "$SRC8" "$REG/$3")
  echo "  $r"
  grep -v '^HORODATAGE|' "$T/porte-t8-$1.horodatage" | sed 's/^/    /'
  [ "$(cut -d'|' -f1,3,4,7 <<< "$r")" = "VERDICT|true||$2" ] && grep -q "^$4 enveloppe" <<< "$(cut -d'|' -f8 <<< "$r")" \
    && echo "OK   $1 : ec admet, contrôle 9 $2 ($4 couvertes) : porte $([ "$2" = ok ] && echo admet || echo refuse)" \
    || { echo "KO   $1 : contrôle 9 $2 ($4 couvertes) prédit" >&2; ko=$((ko + 1)); }
}

t8_ancien() { # cas dépôt attendu (accepté ou refusé) : chemin de J6 sur l'hôte (cosign verify-attestation, bundles du dépôt : un bundle
  # valide du digest suffit, sans lien avec les enveloppes de l'image jugée) ; ko incrémenté
  local k n
  if COSIGN_REPOSITORY=$REG_HOTE/$2 cosign verify-attestation --key "$R/chains-cle-publique.pem" --insecure-ignore-tlog \
      --use-signed-timestamps --trusted-root "$P/tsa-racine-confiance.json" --type slsaprovenance1 \
      --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" > "$T/t8-ancien.out" 2>/dev/null; then k=accepté; else k=refusé; fi
  n=$(grep -c . "$T/t8-ancien.out" || true)
  [ "$k" = "$3" ] && echo "OK   ancien contrôle (J6), $1 : $k, $n bundle(s) vérifié(s), comme prédit" \
    || { echo "KO   ancien contrôle (J6), $1 : $k ($3 prédit)" >&2; ko=$((ko + 1)); }
}

t8_v3() { # cas signer (0 ou 1) : témoin de T8_DEPOT au format bundle de cosign v3 (referrers dans le dépôt de l'image), clé jetable :
  # attestation de la provenance réelle (prédicat repris, sujet posé par cosign), plus la signature d'image si signer=1 ; digest dans
  # $T/t8-<cas>.image
  local d o=(--key "$T/auth/v3.key" --new-bundle-format --use-signing-config=false --tlog-upload=false --yes --registry-cacert "$P/ca-poc.crt")
  d=$(DOCKER_CONFIG=$T/auth/docker SSL_CERT_FILE=$P/ca-poc.crt crane mutate --label "poc.test/cas=test8-$1-$RC_PASSAGE" \
    -t "$REG_HOTE/$T8_DEPOT:$1" "$REG_HOTE/$APP" 2>/dev/null)
  d=${d##*@}; echo "$d" > "$T/t8-$1.image"
  DOCKER_CONFIG=$T/auth/docker COSIGN_PASSWORD='' cosign attest "${o[@]}" --type slsaprovenance1 --predicate "$T/t8-predicat.json" \
    "$REG_HOTE/$T8_DEPOT@$d" > "$T/t8-cosign.out" 2>&1 || { cat "$T/t8-cosign.out" >&2; echo "KO   cosign attest ($1)" >&2; exit 1; }
  if [ "$2" = 1 ]; then
    DOCKER_CONFIG=$T/auth/docker COSIGN_PASSWORD='' cosign sign "${o[@]}" "$REG_HOTE/$T8_DEPOT@$d" > "$T/t8-cosign.out" 2>&1 \
      || { cat "$T/t8-cosign.out" >&2; echo "KO   cosign sign ($1)" >&2; exit 1; }
  fi
  echo "$1 : $T8_DEPOT@$d ; referrers : $(curl -fsS --cacert "$P/ca-poc.crt" "https://$REG_HOTE/v2/$T8_DEPOT/referrers/$d" \
    | jq -r '[.manifests[] | "\(.artifactType) (\(.annotations["dev.sigstore.bundle.predicateType"] // "-"))"] | join(", ")') ;"\
    "tags .sig/.att : $(SSL_CERT_FILE=$P/ca-poc.crt crane ls "$REG_HOTE/$T8_DEPOT" 2>/dev/null | grep -c "^sha256-${d#sha256:}\." || true)"
  echo "  sur l'hôte, clé jetable : cosign verify $(cosign verify --key "$T/auth/v3.pub" --insecure-ignore-tlog --new-bundle-format \
    --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$T8_DEPOT@$d" >/dev/null 2>&1 && echo accepte || echo refuse),"\
    "cosign verify-attestation $(cosign verify-attestation --key "$T/auth/v3.pub" --insecure-ignore-tlog --new-bundle-format \
    --type slsaprovenance1 --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$T8_DEPOT@$d" >/dev/null 2>&1 && echo accepte || echo refuse)"
}

etape_test8() {
  local ko=0 e1 e2 s1 s2 b1 b2 bw x r v n w a reels
  echo "## prédiction (contrôle 9 joint à la porte : politique/porte/horodatage.sh, conteneur horodatage du Job, après ec)"
  echo "règle : chaque signature d'attestation vérifiée par ec doit se retrouver dans un bundle du dépôt de bundles vérifié par cosign v3.1.4"
  echo "  (clé de Chains, sujet = digest jugé, slsaprovenance1, jeton exigé, racine du TSA) ; aucune attestation vérifiée par ec : refus."
  echo "  Porte = ec admet ET contrôle 9 ok. Image réelle $APP, source attendue (test 7) ; ec admet dans tous les cas ci-dessous"
  echo "reel (horodatage/bundles) : ok, n/n ; copie (les n bundles réels, dépôt d'essai) : ok ; aucun : refus, 0/n ; partiel (1 bundle) : refus, 1/n"
  echo "sans-jeton, jeton-altere, autre-signature (jetons échangés), tsa-etrangere : refus, 0/n (motifs de J5 relevés sur l'hôte en J5)"
  echo "webhook-seul (bundles valides de deux enveloppes de builds/essai-webhook, même digest) : refus, 0/n, cosign en vérifie 2"
  echo "autre-digest (bundle valide, Chains et TSA, d'un autre digest, rattaché à $APP par poc-horodatage) : refus, 0/n ; sur l'hôte,"
  echo "  cosign verify-blob-attestation : vérifié avec son digest, refusé avec ${APP_DIGEST:0:19}… (motif relevé : le sujet est-il imposé ?)"
  echo "melange (n bundles réels + autre-digest + un sans jeton) : ok, n/n (poc-horodatage ne bloque pas une image en ajoutant des bundles bien formés)"
  echo "illisible (n bundles réels + un referrer de type bundle dont la couche n'est pas du JSON, ajouté au deuxième passage) : ok, n/n"
  echo "  (deuxième passage : refus prédit, par échec de toute la vérification ; mesuré : cosign écarte le referrer illisible, prédiction corrigée)"
  echo "garde-fou (deuxième passage) : nombre de predicateType du verdict de ec = nombre de signatures extraites, sinon refus ; aucun cas ne le déclenche"
  echo "ancien contrôle de J6 (un bundle valide du digest suffit), sur l'hôte : copie et partiel et webhook-seul acceptés (CONSTAT), aucun refusé"
  echo "poc-images (builds/essai-images@${APP_DIGEST:7:8}, sans Chains) : ec refuse (signatures, comme au test 7), contrôle 9 refus (aucune attestation)"
  echo "format bundle de cosign v3, témoins de $T8_DEPOT (clé jetable, ConfigMap porte-temoin) :"
  echo "  v3-att (attestation seule, attaque du banc C) : builtin.image.signature_check parmi les succès malgré 0 signature (banc C) ;"
  echo "    refus par porte.image_signature et subject_build_task_matches (sujet du témoin ≠ résultat de build, comme au test 7) ;"
  echo "  v3-sig (signature et attestation) : subject_build_task_matches seule, porte.image_signature parmi les succès ;"
  echo "  contrôle 9 refus pour les deux (aucun bundle horodaté de ces digests)"
  echo "limites écrites d'avance : image d'outils non signée dans la porte ; image neuve refusée jusqu'au passage suivant du CronJob ;"
  echo "  sorties du pod : celles de la NetworkPolicy porte (DNS, Zot), vérification hors ligne"
  garder avant
  mkdir -p "$T/auth/docker" && chmod 700 "$T/auth"
  auth_zot "$T/auth/docker/config.json"
  auth_zot "$T/auth/horodatage.json" "" poc-horodatage
  RC_PASSAGE=$(date -u +%Y%m%dT%H%M%SZ); T8_PASSAGE=$(tr 'A-Z' 'a-z' <<< "$RC_PASSAGE")
  SRC8=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')
  [ "$(tete)" = "$TETE_J2" ] && echo "OK   tête de main dans Forgejo : $TETE_J2 (source attendue)" || { echo "KO   tête de main différente de $TETE_J2" >&2; exit 1; }

  echo "## porte élargie"
  cm_porte
  cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.horodatage\.sh}') "$here/politique/porte/horodatage.sh" \
    && cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.porte\.rego}') "$here/politique/porte/porte.rego" \
    && echo "OK   ConfigMap porte : horodatage.sh, porte.rego identiques aux fichiers versionnés ; racine de confiance du TSA ajoutée" \
    || { echo "KO   ConfigMap porte" >&2; exit 1; }
  echo "Job : ec ($PORTE@${PORTE_DIGEST:7:8}, conteneur d'initialisation, --strict=false), puis horodatage ($OUTILS@${OUTILS_DIGEST:7:8})"
  kubectl get networkpolicy -n porte porte -o json | jq -r '"sorties de la NetworkPolicy porte : " + ([.spec.egress[] | (.to[0] | if .ipBlock then .ipBlock.cidr else "kube-dns" end)
    + ":" + ([.ports[].port | tostring] | unique | join(","))] | join(" ; ")) + " ; entrées : aucune"'

  echo "## enveloppes de l'image réelle et bundles de son digest (horodatage/bundles)"
  cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null | jq -r '.signatures[0].sig' > "$T/t8-sigs"
  n=$(grep -c . "$T/t8-sigs")
  # n = 2 au premier passage ; davantage après la bascule (brique 08c) : chaque construction ajoute deux enveloppes au même digest
  [ "$n" -ge 2 ] || { echo "KO   $n enveloppe(s) de Chains sur $APP, 2 au moins attendues" >&2; exit 1; }
  s1=$(sed -n 1p "$T/t8-sigs"); s2=$(sed -n 2p "$T/t8-sigs")
  t8_index "$APP_DIGEST" > "$T/t8-index"
  b1=$(awk -v s="$s1" '$1 == s {print $2; exit}' "$T/t8-index"); b2=$(awk -v s="$s2" '$1 == s {print $2; exit}' "$T/t8-index")
  [ -n "$b1" ] && [ -n "$b2" ] || { echo "KO   enveloppe de l'image réelle sans bundle" >&2; exit 1; }
  reels=$(awk 'NR == FNR {s[$1] = $2; next} {print s[$1]}' "$T/t8-index" "$T/t8-sigs" | paste -sd' ')   # un bundle par enveloppe, n exigés
  [ "$(wc -w <<< "$reels")" = "$n" ] || { echo "KO   $(wc -w <<< "$reels") bundle(s) pour $n enveloppe(s)" >&2; exit 1; }
  echo "$APP : $n enveloppes ; $(wc -l < "$T/t8-index") bundles pour ${APP_DIGEST:0:19}… (toutes les images de ce digest)"
  oras manifest fetch --ca-file "$P/ca-poc.crt" --descriptor "$REG_HOTE/$APP" > "$T/t8-sujet.json"
  cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/builds/essai-webhook@$APP_DIGEST" 2>/dev/null \
    | jq -r '.signatures[0].sig' | grep -v -x -F -f "$T/t8-sigs" | while read -r x; do awk -v s="$x" '$1 == s {print $2; exit}' "$T/t8-index"; done \
    | awk 'NF && n < 2 {print; n++}' > "$T/t8-webhook"
  [ "$(grep -c . "$T/t8-webhook")" = 2 ] || { echo "KO   moins de deux bundles d'enveloppes de builds/essai-webhook" >&2; exit 1; }

  echo "## bundles falsifiés (à partir des deux bundles réels)"
  jq -c 'del(.verificationMaterial.timestampVerificationData)' "$b1" > "$T/t8-sj1.json"
  jq -c 'del(.verificationMaterial.timestampVerificationData)' "$b2" > "$T/t8-sj2.json"
  for i in 1 2; do
    jq -r '.verificationMaterial.timestampVerificationData.rfc3161Timestamps[0].signedTimestamp' "$(eval echo "\$b$i")" | base64 -d > "$T/t8-jeton$i.der"
    python3 -I -c 'import sys; b = bytearray(open(sys.argv[1], "rb").read()); b[-1] ^= 1; open(sys.argv[2], "wb").write(b)' "$T/t8-jeton$i.der" "$T/t8-alt$i.der"
  done
  t8_jeton "$b1" "$T/t8-alt1.der" "$T/t8-alt1.json"; t8_jeton "$b2" "$T/t8-alt2.der" "$T/t8-alt2.json"
  t8_jeton "$b1" "$T/t8-jeton2.der" "$T/t8-ech1.json"; t8_jeton "$b2" "$T/t8-jeton1.der" "$T/t8-ech2.json"
  echo "jeton altéré : dernier octet (signature ECDSA du TSA) inversé ; jetons échangés entre les deux enveloppes"
  # TSA étrangère (tsa.sh chemins) : même forme, même CN, autre racine, jeton sur les octets bruts de chaque signature
  mkdir -p "$T/t8-etrangere" && cd "$T/t8-etrangere"
  openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out racine.key 2>/dev/null
  openssl req -x509 -new -key racine.key -subj "/O=Ailleurs/CN=Racine TSA etrangere" -days 30 -sha256 -config "$here/tsa/pki.cnf" -extensions racine_tsa -out racine.crt
  openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out feuille.key 2>/dev/null
  openssl pkey -in feuille.key -pubout -out feuille.pub
  openssl x509 -new -force_pubkey feuille.pub -subj "/O=Ailleurs/CN=TSA du PoC" -CA racine.crt -CAkey racine.key -set_serial 2 -days 30 -sha256 \
    -extfile "$here/tsa/pki.cnf" -extensions feuille_tsa -out feuille.crt
  printf '[ tsa ]\ndefault_tsa = e\n[ e ]\nserial = ./serial\nsigner_cert = ./feuille.crt\nsigner_key = ./feuille.key\nsigner_digest = sha256\ndefault_policy = 1.3.6.1.4.1.57264.2\ndigests = sha256\ness_cert_id_alg = sha256\ness_cert_id_chain = no\n' > ts.cnf
  echo 01 > serial
  for i in 1 2; do
    jq -r '.dsseEnvelope.signatures[0].sig' "$(eval echo "\$b$i")" | base64 -d > sig$i.bin
    openssl ts -query -data sig$i.bin -sha256 -cert -out req$i.tsq 2>/dev/null
    openssl ts -reply -queryfile req$i.tsq -config ts.cnf -out rep$i.tsr 2>/dev/null
    openssl ts -verify -data sig$i.bin -in rep$i.tsr -CAfile racine.crt -untrusted feuille.crt 2>&1 | grep -q '^Verification: OK' \
      || { echo "KO   TSA étrangère ($i)" >&2; exit 1; }
    t8_jeton "$(eval echo "\$b$i")" rep$i.tsr "$T/t8-etr$i.json"
  done
  cd - >/dev/null
  echo "TSA étrangère : jetons valides pour leur propre racine (même CN « TSA du PoC », autre clé)"
  # Bundle valide d'un autre digest : étiquette <digest>-<empreinte> de horodatage/bundles (horodater.sh), premier autre digest trié
  a=$(oras repo tags --ca-file "$P/ca-poc.crt" "$REG_HOTE/$DEPOT_BUNDLES" | grep -E '^[0-9a-f]{64}-[0-9a-f]{16}$' | grep -v "^${APP_DIGEST#sha256:}-" | sort | awk 'NR == 1')
  [ -n "$a" ] || { echo "KO   aucun bundle d'un autre digest" >&2; exit 1; }
  x=$(curl -fsS --cacert "$P/ca-poc.crt" -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$REG_HOTE/v2/$DEPOT_BUNDLES/manifests/$a" | jq -r '.layers[0].digest')
  curl -fsS --cacert "$P/ca-poc.crt" "https://$REG_HOTE/v2/$DEPOT_BUNDLES/blobs/$x" > "$T/t8-autre.json"
  x=sha256:$(jq -r '.dsseEnvelope.payload | @base64d | fromjson | .subject[0].digest.sha256' "$T/t8-autre.json")
  echo "autre digest : bundle $a de $DEPOT_BUNDLES, sujet ${x:0:19}… ($(jq -r '.dsseEnvelope.payload | @base64d | fromjson | .subject[0].name' "$T/t8-autre.json"))"
  for d in "$x" "$APP_DIGEST"; do
    if cosign verify-blob-attestation --bundle "$T/t8-autre.json" --new-bundle-format --key "$R/chains-cle-publique.pem" --insecure-ignore-tlog \
        --type slsaprovenance1 --use-signed-timestamps --trusted-root "$P/tsa-racine-confiance.json" --digest "${d#sha256:}" --digestAlg sha256 \
        > "$T/t8-blob.out" 2>&1; then v=vérifié; else v=refusé; fi
    echo "  cosign verify-blob-attestation, --digest ${d:0:19}… : $v ($({ grep -m1 '^Error: ' "$T/t8-blob.out" || echo "-"; } | sed 's/^Error: //' | cut -c1-200))"
    { [ "$d" = "$x" ] && [ "$v" = vérifié ]; } || { [ "$d" = "$APP_DIGEST" ] && [ "$v" = refusé ]; } \
      || { echo "KO   bundle d'un autre digest : $v avec ${d:0:19}…" >&2; ko=$((ko + 1)); }
  done

  printf 'pas du JSON : referrer illisible (test 8)\n' > "$T/t8-illisible.json"
  echo "## dépôts d'essai ($T8_BUNDLES/<cas>-$T8_PASSAGE, écrits par poc-horodatage)"
  for c in "copie $reels" "aucun" "partiel $b1" "sans-jeton $T/t8-sj1.json $T/t8-sj2.json" "jeton-altere $T/t8-alt1.json $T/t8-alt2.json" \
      "autre-signature $T/t8-ech1.json $T/t8-ech2.json" "tsa-etrangere $T/t8-etr1.json $T/t8-etr2.json" "webhook-seul $(paste -sd' ' "$T/t8-webhook")" \
      "autre-digest $T/t8-autre.json" "melange $reels $T/t8-autre.json $T/t8-sj1.json" "illisible $reels $T/t8-illisible.json"; do
    set -- $c
    echo "$1 : $(t8_publier "$@") ($(($# - 1)) bundle(s))"
  done

  echo "## verdicts de la porte (image réelle, source attendue)"
  t8_cas reel ok "$DEPOT_BUNDLES" "$n/$n"
  succes t8-reel slsa_source_correlated.expected_source_code_reference && succes t8-reel trusted_task.trusted \
    && echo "OK   reel : même verdict de ec qu'au test 7 (expected_source_code_reference, trusted_task.trusted parmi les succès)" || { echo "KO   reel : succès de ec" >&2; ko=$((ko + 1)); }
  t8_cas copie ok "$T8_BUNDLES/copie-$T8_PASSAGE" "$n/$n"
  t8_cas aucun refus "$T8_BUNDLES/aucun-$T8_PASSAGE" "0/$n"
  t8_cas partiel refus "$T8_BUNDLES/partiel-$T8_PASSAGE" "1/$n"
  for c in sans-jeton jeton-altere autre-signature tsa-etrangere webhook-seul autre-digest; do
    t8_cas "$c" refus "$T8_BUNDLES/$c-$T8_PASSAGE" "0/$n"
  done
  grep -q "|0/$n enveloppe(s) couverte(s), 2 bundle(s) vérifié(s)" <<< "$(grep -h '^HORODATAGE|' "$T/porte-t8-webhook-seul.horodatage")" \
    && echo "OK   webhook-seul : cosign vérifie les 2 bundles (valides pour le digest), aucun n'est apparié à une enveloppe de l'image jugée" \
    || { echo "KO   webhook-seul : 2 bundles vérifiés prédits" >&2; ko=$((ko + 1)); }
  t8_cas melange ok "$T8_BUNDLES/melange-$T8_PASSAGE" "$n/$n"
  t8_cas illisible ok "$T8_BUNDLES/illisible-$T8_PASSAGE" "$n/$n"
  for c in sans-jeton jeton-altere autre-signature tsa-etrangere autre-digest melange illisible; do
    echo "  cosign dans la porte, $c : $(grep -h '^HORODATAGE|' "$T/porte-t8-$c.horodatage" | cut -d'|' -f3)"
  done

  echo "## ancien contrôle de J6, sur l'hôte"
  t8_ancien copie "$T8_BUNDLES/copie-$T8_PASSAGE" accepté
  t8_ancien aucun "$T8_BUNDLES/aucun-$T8_PASSAGE" refusé
  t8_ancien partiel "$T8_BUNDLES/partiel-$T8_PASSAGE" accepté
  t8_ancien webhook-seul "$T8_BUNDLES/webhook-seul-$T8_PASSAGE" accepté
  echo "CONSTAT  l'ancien contrôle (un bundle valide du digest) accepte partiel et webhook-seul, que la porte refuse : le jeton n'y est pas lié aux enveloppes jugées"

  echo "## image sans Chains : builds/essai-images@${APP_DIGEST:7:8} (poussée par poc-images, J7)"
  r=$(juger t8-poc-images "$REG/builds/essai-images@$APP_DIGEST" policy.yaml porte "$SRC8")
  echo "  $r"
  [ "$(cut -d'|' -f1,3,4,7 <<< "$r")" = "VERDICT|false|builtin.attestation.signature_check,builtin.image.signature_check|refus" ] \
    && [ "$(cut -d'|' -f8 <<< "$r")" = "aucune attestation vérifiée par ec" ] \
    && echo "OK   poc-images : ec refuse (signatures), contrôle 9 refus (aucune attestation vérifiée par ec)" || { echo "KO   poc-images" >&2; ko=$((ko + 1)); }

  echo "## format bundle de cosign v3 : témoins à clé jetable ($T8_DEPOT)"
  (cd "$T/auth" && COSIGN_PASSWORD='' cosign generate-key-pair --output-key-prefix v3 >/dev/null 2>&1)
  cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null \
    | jq -c 'select(.payload | @base64d | fromjson | .predicate.buildDefinition.externalParameters.runSpec.pipelineRef != null)' \
    | jq -sc 'max_by(.payload | @base64d | fromjson | .predicate.runDetails.metadata.finishedOn)' | jq -r .payload | base64 -d | jq .predicate > "$T/t8-predicat.json"
  echo "prédicat repris : provenance de PipelineRun la plus récente de $APP ($(jq -r .runDetails.metadata.invocationId "$T/t8-predicat.json"))"
  t8_v3 v3-att 0
  t8_v3 v3-sig 1
  kubectl get configmap -n porte porte -o json | jq --rawfile k "$T/auth/v3.pub" '.data["chains.pub"] = $k
    | .metadata = {name: "porte-temoin", namespace: "porte"}' | kubectl apply --server-side -f - >/dev/null
  echo "ConfigMap porte-temoin : copie de porte, clé publique jetable à la place de celle de Chains"
  w=slsa_build_scripted_build.subject_build_task_matches,$D6_TEMOIN   # D6 : voir D6_TEMOIN
  r=$(juger t8-v3-att "$REG/$T8_DEPOT@$(cat "$T/t8-v3-att.image")" policy.yaml porte-temoin "$SRC8")
  echo "  $r"
  [ "$(cut -d'|' -f1,3,4,7 <<< "$r")" = "VERDICT|false|$(trier "porte.image_signature,$w")|refus" ] \
    && echo "OK   v3-att : refusée par porte.image_signature et $w ; contrôle 9 refus" || { echo "KO   v3-att : prédiction" >&2; ko=$((ko + 1)); }
  succes t8-v3-att builtin.image.signature_check \
    && echo "CONSTAT  v3-att : builtin.image.signature_check parmi les succès avec $(jq '[.components[] | .signatures // [] | length] | add' "$T/porte-t8-v3-att.json") signature d'image (banc C reproduit dans la porte du cluster)" \
    || echo "MESURE   v3-att : builtin.image.signature_check hors des succès (différent du banc C)"
  r=$(juger t8-v3-sig "$REG/$T8_DEPOT@$(cat "$T/t8-v3-sig.image")" policy.yaml porte-temoin "$SRC8")
  echo "  $r"
  [ "$(cut -d'|' -f1,3,4,7 <<< "$r")" = "VERDICT|false|$(trier "$w")|refus" ] && succes t8-v3-sig porte.image_signature \
    && echo "OK   v3-sig : $w seule, porte.image_signature parmi les succès ($(jq '[.components[] | .signatures // [] | length] | add' "$T/porte-t8-v3-sig.json") signature(s) d'image)" \
    || { echo "KO   v3-sig : prédiction" >&2; ko=$((ko + 1)); }
  for c in v3-att v3-sig; do
    jq -r '[.components[] | .violations[]?] | map("\(.metadata.code) : \(.msg | .[0:160])") | .[]' "$T/porte-t8-$c.json" | sed "s/^/  motif $c : /"
  done
  kubectl delete configmap -n porte porte-temoin --ignore-not-found >/dev/null
  echo "ConfigMap porte-temoin retirée ; clé jetable effacée avec $T/auth à la sortie ; ConfigMap porte laissée élargie (porte en service)"
  garder apres
  [ "$ko" = 0 ] || { echo "KO   test 8 : $ko mesure(s) contraire(s) à la prédiction" >&2; exit 1; }
}

ENV_DEPOT=builds/essai-enveloppes   # témoin du contrôle exécutions/enveloppes : image à digest propre au passage (crane mutate)
ENV_TR=preuve-enveloppes            # son PipelineRun (gabarit en service, tâche et pipeline signées propres au témoin)
# Noms de résultats qui font un sujet pour Chains v0.29.9 (pkg/artifacts/signable.go : suffixes IMAGE_URL et IMAGE_DIGEST,
# IMAGES, suffixe ARTIFACT_OUTPUTS ; pkg/chains/formats/slsa/extract : suffixes ARTIFACT_URI et ARTIFACT_DIGEST)
ENV_SUJETS='(IMAGE_URL|IMAGE_DIGEST|IMAGES|ARTIFACT_OUTPUTS|ARTIFACT_URI|ARTIFACT_DIGEST)$'

ee_runs() { # TaskRuns et PipelineRuns du cluster : type|nom|uid|annotation signed de Chains|sujet (url@digest ; « - » sans résultat
  # de sujet ; « ?noms » pour toute autre forme de sujet, que le contrôle ne sait pas lire : anomalie, jamais « sans sujet »)
  local k
  for k in taskrun pipelinerun; do
    kubectl get "$k" -A -o json | jq -r --arg k "$k" --arg m "$ENV_SUJETS" '.items[] | (.status.results // []) as $r
      | ([$r[] | select(.name | test($m)) | .name] | sort) as $s
      | (if $s == [] then "-" elif $s == ["IMAGE_DIGEST", "IMAGE_URL"]
         then "\($r[] | select(.name == "IMAGE_URL") | .value)@\($r[] | select(.name == "IMAGE_DIGEST") | .value)"
         else "?" + ($s | join(",")) end) as $sujet
      | "\($k)|\(.metadata.namespace)/\(.metadata.name)|\(.metadata.uid)|\(.metadata.annotations["chains.tekton.dev/signed"] // "absente")|\($sujet)"'
  done
}

ee_calme() { # aucune exécution en cours, et chaque exécution terminée porte la décision de Chains (signed true ou failed) ;
  # attend jusqu'à 240 s. Sinon, une signature en vol passerait pour une enveloppe absente
  local n=""
  for _ in $(seq 120); do
    n=$(for k in taskrun pipelinerun; do kubectl get "$k" -A -o json | jq -r '.items[] | select((([.status.conditions[]? | select(.type == "Succeeded")
      | .status][0] // "Unknown") == "Unknown") or ((.metadata.annotations["chains.tekton.dev/signed"] // "") | IN("true", "failed") | not))
      | .metadata.name'; done)
    [ -z "$n" ] && { echo "OK   aucune exécution en cours ni en attente de Chains"; return; }
    sleep 2
  done
  echo "KO   exécutions en cours ou en attente de Chains : $(paste -sd' ' <<< "$n")" >&2; exit 1
}

ee_lire() { # url@digest fichier : tag .att de l'image (nom du registre vu des pods remplacé par REG_HOTE) ; fichier.brut : enveloppes
  # téléchargées ; fichier.v : enveloppes vérifiées par la clé de Chains (slsaprovenance1) ; fichier : uid|sujet par sujet de chaque
  # enveloppe vérifiée (invocationId de runDetails : UID de l'exécution). Code 1 si la lecture est impossible (motif dans fichier.err) :
  # un tag illisible n'est pas un tag vide (témoin essai-j6-att-illisible : cosign download échoue)
  local i=$REG_HOTE/${1#"$REG/"}
  echo "$1" > "$2.sujet"
  cosign download attestation --registry-cacert "$P/ca-poc.crt" "$i" > "$2.brut" 2> "$2.err" || return 1
  cosign verify-attestation --key "$R/chains-cle-publique.pem" --insecure-ignore-tlog --type slsaprovenance1 \
    --registry-cacert "$P/ca-poc.crt" "$i" > "$2.v" 2> "$2.err" || { grep -q 'no matching attestations' "$2.err" || return 1; : > "$2.v"; }
  jq -r '.payload | @base64d | fromjson | (.predicate.runDetails.metadata.invocationId // "-") as $u
    | .subject[] | "\($u)|\(.name)@sha256:\(.digest.sha256)"' "$2.v" > "$2"
}

ee_controle() { # libellé : toute exécution signée qui a un sujet image a exactement une enveloppe vérifiée de son UID qui nomme ce
  # sujet, dans le tag .att de ce dépôt (pas d'un autre dépôt de même digest). Une ligne par exécution dans $T/ee-<libellé> : COUVERTE,
  # ABSENTE, DOUBLE, LECTURE_IMPOSSIBLE, FORME_NON_TRAITEE, SUJET_NON_SIGNE (sujet, mais signed autre que true) : anomalies ;
  # SANS_SUJET, ECHEC_SIGNATURE (sans sujet, signed failed) : information. EE_SUBST=nom=url@digest remplace le sujet d'une
  # exécution (témoin logique)
  local l=$1 k n u sg s f c
  ee_runs > "$T/ee-runs"
  rm -rf "$T/ee" && mkdir -p "$T/ee"
  while IFS='|' read -r k n u sg s; do
    [ -n "${EE_SUBST:-}" ] && [ "$n" = "${EE_SUBST%%=*}" ] && s=${EE_SUBST#*=}
    case $s in
      -) [ "$sg" = true ] && echo "SANS_SUJET|$k $n" || echo "ECHEC_SIGNATURE|$k $n|signed=$sg"; continue ;;
      \?*) echo "FORME_NON_TRAITEE|$k $n|${s#\?}"; continue ;;
    esac
    # un sujet sans signature de Chains est une image publiée sans provenance : anomalie, jamais une simple information
    [ "$sg" = true ] || { echo "SUJET_NON_SIGNE|$k $n|$s|signed=$sg"; continue; }
    f=$T/ee/$(printf '%s' "$s" | sha256sum | cut -c1-16)
    [ -e "$f.etat" ] || { ee_lire "$s" "$f" < /dev/null && echo lue > "$f.etat" || echo impossible > "$f.etat"; }
    if [ "$(cat "$f.etat")" = impossible ]; then
      echo "LECTURE_IMPOSSIBLE|$k $n|$s|$(grep -m1 -i error "$f.err" | cut -c1-160)"; continue
    fi
    c=$(grep -c -x -F "$u|$s" "$f" || true)
    case $c in
      0) echo "ABSENTE|$k $n|$s" ;;
      1) echo "COUVERTE|$k $n|$s" ;;
      *) echo "DOUBLE|$k $n|$s|$c enveloppes" ;;
    esac
  done < "$T/ee-runs" > "$T/ee-$l"
  echo "$l : $(cut -d'|' -f1 "$T/ee-$l" | sort | uniq -c | awk '{printf "%s%s %s", (NR > 1 ? ", " : ""), $2, $1}')"
}

ee_anomalies() { grep -E '^(ABSENTE|DOUBLE|LECTURE_IMPOSSIBLE|FORME_NON_TRAITEE|SUJET_NON_SIGNE)\|' "$T/ee-$1" || true; }   # libellé

ee_depots() { # dépôts lus au dernier contrôle : enveloppes téléchargées, vérifiées par la clé de Chains, et enveloppes vérifiées sans
  # exécution présente (sens inverse, information seulement : exécutions purgées, témoins posés sans Chains)
  local f s
  for f in "$T"/ee/*.etat; do
    f=${f%.etat}; s=$(cat "$f.sujet")
    [ "$(cat "$f.etat")" = lue ] || { echo "  ${s#"$REG/"} : lecture impossible"; continue; }
    echo "  ${s#"$REG/"} : $(grep -c . "$f.brut" || true) téléchargée(s), $(grep -c . "$f.v" || true) vérifiée(s), sans exécution présente :"\
      "$(cut -d'|' -f1 "$f" | sort -u | grep -c -v -x -F -f <(cut -d'|' -f3 "$T/ee-runs") || true)"
  done
}

ee_att() { # fichier : manifeste du tag .att du témoin, poussé par poc-ecriture (droit update de builds/**, celui de poc-build aussi)
  zot_ecrire manifest push "$REG_HOTE/$ENV_DEPOT:sha256-${ENV_DIGEST#sha256:}.att" "$1" >/dev/null
}

etape_enveloppes() {
  local ko=0 busybox d tache pipe st tr pr l u a b
  echo "## prédiction (contrôle exécutions/enveloppes : décision 4 du plan validé le 30/10/2026, dsse gardé)"
  echo "règle : toute exécution (TaskRun, PipelineRun) que Chains a signée et qui a un sujet image a exactement une enveloppe, vérifiée par la"
  echo "  clé de Chains, dont l'invocationId est son UID et dont le sujet nomme son IMAGE_URL@IMAGE_DIGEST, dans le tag .att de ce dépôt ;"
  echo "  sans sujet (signée ou non) : listée, rien d'attendu ; sujet sans signature de Chains (signed autre que true), autre forme de"
  echo "  sujet (noms de Chains v0.29.9 : $ENV_SUJETS), tag illisible, enveloppe en double : anomalie."
  echo "  Lecture seulement quand aucune exécution n'est en cours ni en attente de Chains"
  echo "  (premier passage, conforme, archivé : signed=failed était classé avant le sujet, échec ouvert relevé par l'advisor, corrigé)"
  echo "depart : aucune anomalie (prototype du 01/11/2026 : 27 exécutions à sujet, toutes couvertes)"
  echo "temoin logique : j6-porte-en-service-publier (sujet builds/essai-webhook) cherché dans builds/essai-signature, même digest : ABSENTE"
  echo "temoin logique 2 : j6-autre-cle (signed=failed, sans sujet) muni du sujet builds/essai-webhook : SUJET_NON_SIGNE, seule anomalie"
  echo "temoin reel : $ENV_TR, gabarit en service, tâche et pipeline signées propres au témoin, image $ENV_DEPOT à digest propre au passage ;"
  echo "  après signature, deux enveloppes (TaskRun publier et PipelineRun), les deux COUVERTE ; puis tag .att réécrit par poc-ecriture"
  echo "  (droit update, le même que celui de poc-build) : sans l'enveloppe du TaskRun : TaskRun ABSENTE, PipelineRun COUVERTE, rien"
  echo "  d'autre ne change ; enveloppe du PipelineRun en double : PipelineRun DOUBLE ; tag d'origine remis : les deux COUVERTE"
  echo "fin : aucune anomalie, même résultat qu'au départ plus les deux exécutions du témoin"
  garder avant
  mkdir -p "$T/auth/docker" && chmod 700 "$T/auth"
  auth_zot "$T/auth/docker/config.json"
  auth_zot "$T/auth/zot.json"
  RC_PASSAGE=$(date -u +%Y%m%dT%H%M%SZ)

  echo "## départ"
  ee_calme
  ee_controle depart
  ee_depots
  [ -z "$(ee_anomalies depart)" ] && echo "OK   départ : aucune anomalie" \
    || { ee_anomalies depart | sed 's/^/  /'; echo "KO   départ : anomalies" >&2; ko=$((ko + 1)); }
  grep -E '^(SANS_SUJET|ECHEC_SIGNATURE)\|' "$T/ee-depart" | sed 's/^/  /'

  echo "## témoin logique : appariement par dépôt"
  EE_SUBST="builds/j6-porte-en-service-publier=$REG/builds/essai-signature@$APP_DIGEST" ee_controle logique >/dev/null
  l=$(grep -F "|taskrun builds/j6-porte-en-service-publier|" "$T/ee-logique" || true)
  [ "${l%%|*}" = ABSENTE ] && [ "$(ee_anomalies logique | wc -l)" = 1 ] \
    && echo "OK   j6-porte-en-service-publier cherché dans builds/essai-signature : ABSENTE, seule anomalie (son enveloppe est dans builds/essai-webhook)" \
    || { echo "KO   témoin logique : ${l:-exécution introuvable}" >&2; ko=$((ko + 1)); }
  EE_SUBST="builds/j6-autre-cle=$REG/builds/essai-webhook@$APP_DIGEST" ee_controle logique2 >/dev/null
  l=$(grep -F "|taskrun builds/j6-autre-cle|" "$T/ee-logique2" || true)
  [ "${l%%|*}" = SUJET_NON_SIGNE ] && [ "$(ee_anomalies logique2 | wc -l)" = 1 ] \
    && echo "OK   j6-autre-cle (signed=failed) muni d'un sujet : SUJET_NON_SIGNE, seule anomalie (image publiée sans provenance)" \
    || { echo "KO   témoin logique 2 : ${l:-exécution introuvable}" >&2; ko=$((ko + 1)); }

  echo "## témoin réel : $ENV_TR"
  [ -s "$S/taches.key" ] || { echo "KO   clé des tâches absente" >&2; exit 1; }
  d=$(DOCKER_CONFIG=$T/auth/docker SSL_CERT_FILE=$P/ca-poc.crt crane mutate --label "poc.test/enveloppes=$RC_PASSAGE" \
    -t "$REG_HOTE/$ENV_DEPOT:$RC_PASSAGE" "$REG_HOTE/builds/essai-webhook@$APP_DIGEST" 2>/dev/null)
  ENV_DIGEST=${d##*@}
  busybox=$(awk -F'\t' -v b="$BUSYBOX_AMONT" '$1 == b {print $4}' "$R/tekton-images.tsv")
  sed -e "s#@IMAGE@#$REG/$ENV_DEPOT#" -e "s#@DIGEST@#$ENV_DIGEST#" -e "s#@BUSYBOX@#$busybox#" \
    "$here/politique/taches/publier-essai.yaml" > "$T/ee-tache.yaml"
  tkn task sign "$T/ee-tache.yaml" -K "$S/taches.key" -f "$T/ee-tache-signee.yaml" >/dev/null 2>&1
  tache=$REG/tekton/tasks/$ENV_TR@$(bundle "$T/ee-tache-signee.yaml" "tekton/tasks/$ENV_TR" "$RC_PASSAGE")
  sed "s#@TACHE@#$tache#" "$here/politique/taches/sample-app-essai.yaml" > "$T/ee-pipeline.yaml"
  tkn pipeline sign "$T/ee-pipeline.yaml" -K "$S/taches.key" -f "$T/ee-pipeline-signee.yaml" >/dev/null 2>&1
  pipe=$REG/tekton/pipelines/$ENV_TR@$(bundle "$T/ee-pipeline-signee.yaml" "tekton/pipelines/$ENV_TR" "$RC_PASSAGE")
  st=$(pr_gabarit "$ENV_TR" "$pipe")
  [ "${st%%|*}" = True ] || { echo "KO   $ENV_TR : $st" >&2; exit 1; }
  echo "image $ENV_DEPOT@$ENV_DIGEST ; tâche ${tache#"$REG/"} ; PipelineRun $ENV_TR : $(cut -d'|' -f1-2 <<< "$st"), Chains : signé=$(signe pipelinerun "$ENV_TR")"
  ee_calme
  tr="taskrun builds/$ENV_TR-publier"; pr="pipelinerun builds/$ENV_TR"
  ee_controle temoin
  a=$(grep -F "|$tr|" "$T/ee-temoin" | cut -d'|' -f1); b=$(grep -F "|$pr|" "$T/ee-temoin" | cut -d'|' -f1)
  [ "$a|$b" = "COUVERTE|COUVERTE" ] && [ -z "$(ee_anomalies temoin)" ] && [ "$(nb_enveloppes "$ENV_DEPOT@$ENV_DIGEST")" = 2 ] \
    && echo "OK   témoin signé : deux enveloppes, TaskRun et PipelineRun couverts, aucune anomalie" \
    || { echo "KO   témoin signé : TaskRun $a, PipelineRun $b, $(nb_enveloppes "$ENV_DEPOT@$ENV_DIGEST") enveloppe(s)" >&2; exit 1; }
  oras manifest fetch --ca-file "$P/ca-poc.crt" "$REG_HOTE/$ENV_DEPOT:sha256-${ENV_DIGEST#sha256:}.att" > "$T/ee-att-origine.json"
  u=$(kubectl get taskrun -n builds "$ENV_TR-publier" -o jsonpath='{.metadata.uid}')
  : > "$T/ee-couches"
  for l in $(jq -r '.layers[].digest' "$T/ee-att-origine.json"); do
    echo "$l $(oras blob fetch --ca-file "$P/ca-poc.crt" --output - "$REG_HOTE/$ENV_DEPOT@$l" | jq -r '.payload | @base64d | fromjson
      | .predicate.runDetails.metadata.invocationId')" >> "$T/ee-couches"
  done
  l=$(awk -v u="$u" '$2 == u {print $1}' "$T/ee-couches")
  [ -n "$l" ] && [ "$(wc -l < "$T/ee-couches")" = 2 ] || { echo "KO   couche du TaskRun introuvable dans le tag .att" >&2; exit 1; }
  echo "tag .att : $(wc -l < "$T/ee-couches") couches ; enveloppe du TaskRun (UID ${u:0:8}) : couche ${l:7:12}"

  jq -c --arg l "$l" '.layers |= map(select(.digest != $l))' "$T/ee-att-origine.json" > "$T/ee-att-retiree.json"
  ee_att "$T/ee-att-retiree.json"
  ee_controle retiree
  a=$(grep -F "|$tr|" "$T/ee-retiree" | cut -d'|' -f1); b=$(grep -F "|$pr|" "$T/ee-retiree" | cut -d'|' -f1)
  [ "$a|$b" = "ABSENTE|COUVERTE" ] && [ "$(ee_anomalies retiree | wc -l)" = 1 ] \
    && cmp -s <(grep -v -F -e "|$tr|" -e "|$pr|" "$T/ee-temoin") <(grep -v -F -e "|$tr|" -e "|$pr|" "$T/ee-retiree") \
    && echo "OK   enveloppe du TaskRun retirée par réécriture du tag : TaskRun ABSENTE, PipelineRun COUVERTE, seule anomalie, rien d'autre ne change" \
    || { echo "KO   retirée : TaskRun $a, PipelineRun $b, $(ee_anomalies retiree | wc -l) anomalie(s)" >&2; ko=$((ko + 1)); }

  l=$(awk -v u="$u" '$2 != u {print $1}' "$T/ee-couches")
  jq -c --arg l "$l" '.layers += [.layers[] | select(.digest == $l)]' "$T/ee-att-origine.json" > "$T/ee-att-double.json"
  ee_att "$T/ee-att-double.json"
  ee_controle double
  a=$(grep -F "|$tr|" "$T/ee-double" | cut -d'|' -f1); b=$(grep -F "|$pr|" "$T/ee-double" | cut -d'|' -f1-4)
  [ "$a|$b" = "COUVERTE|DOUBLE|$pr|$REG/$ENV_DEPOT@$ENV_DIGEST|2 enveloppes" ] && [ "$(ee_anomalies double | wc -l)" = 1 ] \
    && echo "OK   enveloppe du PipelineRun en double : PipelineRun DOUBLE (2 enveloppes), TaskRun COUVERTE, seule anomalie" \
    || { echo "KO   double : TaskRun $a, PipelineRun $b" >&2; ko=$((ko + 1)); }

  ee_att "$T/ee-att-origine.json"
  ee_controle remis
  [ "$(cut -d'|' -f1 "$T/ee-remis" | sort | uniq -c)" = "$(cut -d'|' -f1 "$T/ee-temoin" | sort | uniq -c)" ] && [ -z "$(ee_anomalies remis)" ] \
    && echo "OK   tag d'origine remis : aucune anomalie, mêmes décomptes qu'après la signature du témoin" \
    || { echo "KO   tag d'origine remis : anomalies" >&2; ko=$((ko + 1)); }

  echo "## fin"
  ee_calme
  ee_controle fin
  ee_depots
  # un passage précédent de l'étape a laissé un témoin, couvert au départ, purgé puis recréé par pr_gabarit
  a=$(grep -c '^COUVERTE|' "$T/ee-depart" || true); b=$(grep -c -F -e "|$tr|" -e "|$pr|" "$T/ee-depart" || true)
  [ -z "$(ee_anomalies fin)" ] && [ "$(grep -c '^COUVERTE|' "$T/ee-fin")" = $((a - b + 2)) ] \
    && echo "OK   fin : aucune anomalie, $(grep -c '^COUVERTE|' "$T/ee-fin") exécutions couvertes (départ, $b du témoin précédent remplacées par les deux du témoin)" \
    || { ee_anomalies fin | sed 's/^/  /'; echo "KO   fin : anomalies ou décompte" >&2; ko=$((ko + 1)); }
  garder apres
  [ "$ko" = 0 ] || { echo "KO   contrôle exécutions/enveloppes : $ko mesure(s) contraire(s) à la prédiction" >&2; exit 1; }
}

RCV_URL=https://sc-stockage.poc.test:3000/$SAMPLE_APP.git
RCV_PR=horodatage/essais-test8/partiel-20261101t122804z   # dépôt d'essai du test 8 : le seul bundle du PipelineRun réel 1fb94652
RCV_NA='attestation_type.deprecated_policy_attestation_format|builtin.attestation.syntax_check|porte\.|_provided$|\.data$|\.data_format$|future_deny_rule|build_script_used|trusted_task\.current'

rc_ordre() { # dépôt-des-bundles : invocationId (8 car.) et genre (PR si une entrée pipelineTask a un contenu, sinon TR) de chaque
  # bundle referrer de l'image réelle, dans l'ordre de l'index rendu par Zot (celui que Kyverno parcourt)
  local m l
  curl -fsS --cacert "$P/ca-poc.crt" "https://$REG_HOTE/v2/$1/referrers/$APP_DIGEST" \
    | jq -r --arg t "$TYPE_BUNDLE" '.manifests[] | select(.artifactType == $t) | .digest' | while read -r m; do
      l=$(curl -fsS --cacert "$P/ca-poc.crt" -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$REG_HOTE/v2/$1/manifests/$m" \
        | jq -r '.layers[0].digest')
      curl -fsS --cacert "$P/ca-poc.crt" "https://$REG_HOTE/v2/$1/blobs/$l" | jq -r '.dsseEnvelope.payload | @base64d | fromjson | .predicate
        | .runDetails.metadata.invocationId[0:8] + ":" + (if any(.buildDefinition.resolvedDependencies[]; .name == "pipelineTask" and has("content"))
          then "PR" else "TR" end)' 2>/dev/null || echo "illisible:-"
    done
}

rc_kyverno() { # libellé dépôt-des-bundles mode [taches.yml] [policy.yaml] [révision] : politique rendue, CLI 1.19.2 sur l'image réelle ;
  # $T/rc-<libellé>.res (pass|fail|error, message) et .ms ; KO si la politique n'est pas évaluée (le CLI saute en silence un document
  # illisible : « Applying 0 policy rule(s) », code 0)
  local l=$1 t0 t1
  python3 -I "$here/politique/reserve-c/generer.py" "$here/politique/reserve-c/ivpol.tmpl.yaml" "$R/chains-cle-publique.pem" \
    "${4:-$here/politique/porte/taches.yml}" "${5:-$here/politique/porte/policy.yaml}" reserve-c "$REG_HOTE/*" "$REG_HOTE/$2" "$RCV_URL" \
    "${6:-$TETE_J2}" "$3" > "$T/rc-$l.yaml"
  printf 'apiVersion: v1\nkind: Pod\nmetadata: {name: reserve-c, namespace: bancc}\nspec:\n  containers:\n    - name: app\n      image: %s\n' \
    "$REG_HOTE/$APP" > "$T/rc-pod.yaml"
  t0=$(ms)
  SSL_CERT_FILE=$P/ca-poc.crt kyverno apply "$T/rc-$l.yaml" --resource "$T/rc-pod.yaml" --policy-report --output-format json \
    > "$T/rc-$l.out" 2> "$T/rc-$l.err" || true
  t1=$(ms); echo $((t1 - t0)) > "$T/rc-$l.ms"
  python3 -I -c 'import json,re,sys
t = re.sub(r"\x1b\[[0-9;]*m", "", open(sys.argv[1]).read()); i = t.find("{"); d = json.loads(t[i:]) if i >= 0 else {}
r = d.get("results", [])
if len(r) != 1: print("absent\tpolitique non évaluée"); sys.exit()
print(r[0].get("result", "?") + "\t" + (r[0].get("message") or "").replace("\n", " "))' "$T/rc-$l.out" > "$T/rc-$l.res"
  grep -q '^absent' "$T/rc-$l.res" && { echo "KO   $l : politique non évaluée par le CLI ($(head -c 200 "$T/rc-$l.err"))" >&2; exit 1; }
  return 0
}

rc_diag() { # libellé dépôt-des-bundles [taches.yml] [policy.yaml] [révision] : diagnostic ; $T/rc-<libellé>.regles (code=ok|ko|avert,
  # triées) ; invocationId de la provenance retenue sur la sortie
  local m
  rc_kyverno "$1" "$2" diagnostic "${3:-}" "${4:-}" "${5:-}"
  m=$(cut -f2 "$T/rc-$1.res")
  [ "${m%% *}" = DIAG ] || { echo "KO   $1 : diagnostic attendu, reçu : $(cut -c1-300 "$T/rc-$1.res")" >&2; exit 1; }
  tr ' ' '\n' <<< "$m" | sed -n '3,$p' | sort > "$T/rc-$1.regles"
  cut -d' ' -f2 <<< "$m"
}

rc_ko() { { grep '=ko$' "$T/rc-$1.regles" || true; } | sed 's/=ko$//' | paste -sd, -; }   # libellé : règles en échec (CEL), triées

rc_ec() { # libellé : statuts de ec réduits aux codes réécrits (succès ok, violation ko, une par code ; avertissements : un par entrée)
  local c
  c=$(cut -d= -f1 "$T/rc-$1.regles" | sort -u | paste -sd'|' -)
  jq -r '.components[] | (.successes[]? | .metadata.code + "=ok"), (.violations[]? | .metadata.code + "=ko"), (.warnings[]? | .metadata.code + "=avert")' \
    "$T/porte-rc-$1.json" | grep -E "^($c)=" | awk -F= '$2 == "avert" || !v[$0]++' | sort
}

rc_parite() { # libellé : même liste de statuts pour Kyverno (CEL) et ec, règle par règle ; écarts sur la sortie
  diff <(rc_ec "$1") "$T/rc-$1.regles" | grep '^[<>]' | sed -e 's/^</  ec seul      :/' -e 's/^>/  Kyverno seul :/' || true
}

etape_reserve_c() {
  local ko=0 d r inv att dern v e n l c
  echo "## prédiction (réserve de la décision C, ADR 0000 ; plan validé par le propriétaire le 30/10/2026)"
  echo "règles : collection slsa3 (20) et paquet trusted_task (9) de conforma/policy v1.0.28, inclus par la porte ; réécrites en CEL (Kyverno 1.19.2) :"
  echo "  les règles de fond, avec les données de la porte (liste revue, allowed_builder_ids, source attendue) ; sans objet : règles de"
  echo "  données (*_provided, rule_data_provided, data, data_format), future_deny_rule (format trusted_task_rules, absent de la porte),"
  echo "  build_script_used (vide dans la bibliothèque sur ce format : elle lit task.name et task.steps, absents d'un TaskRun complet),"
  echo "  current (aucune date d'expiration dans la liste revue de la porte)"
  echo "  (passage précédent archivé : subject_build_task_matches réécrite avec la règle voisine image_built_by_trusted_task, collection"
  echo "  redhat, hors de la porte, lue sans ses métadonnées ; pinned sorti seulement en avertissement ; relevé par le témoin liste)"
  echo "  Sondes exploratoires faites avant cette prédiction, avec le même CLI depuis l'hôte (01/11/2026) ; l'étape les rejoue"
  echo "entrée : le tag .att de Chains n'est pas vérifiable par Kyverno sans journal (kyverno#17109, J5) ; provenance lue dans les bundles"
  echo "  du job d'horodatage (attestor à dépôt séparé, sans tsaCertChain : erreur interne avec, J5). ec juge le tag .att : entrées différentes"
  echo "choix de la provenance (code de Kyverno 1.19.2 : loadBundles suit l'index des referrers de Zot, verifyBundles vérifie tous les bundles,"
  echo "  AddVerifiedIntotoPayloads garde une provenance par type, la dernière) : Kyverno retient la dernière provenance valide de l'index,"
  echo "  la bibliothèque le PipelineRun le plus récent (finishedOn). Sur horodatage/bundles (toutes les images du digest), une autre image peut"
  echo "  être retenue ; deux dépôts aux deux mêmes bundles dans l'ordre inverse donnent deux provenances différentes"
  echo "parité (PipelineRun réel 1fb94652, seul bundle de $RCV_PR) : mêmes statuts règle par règle que ec sur l'image réelle,"
  echo "  toutes respectées, trusted_task.tagged en avertissement une fois par tâche (3), pinned respectée ; Kyverno admet"
  echo "témoins de données, même provenance, mêmes changements pour les deux moteurs :"
  echo "  publier-image retirée de la liste revue : trusted_task.trusted"
  echo "  révision attendue fictive : slsa_source_correlated.expected_source_code_reference"
  echo "  allowed_builder_ids sans le builder de Chains : slsa_build_build_service.slsa_builder_id_accepted"
  echo "configuration réelle (horodatage/bundles) : Kyverno refuse l'image réelle, que ec admet (provenance retenue : une autre image du digest)"
  garder avant
  [ "$(kyverno version 2>/dev/null | sed -n 's/^Version: //p')" = 1.19.2 ] && echo "OK   CLI Kyverno 1.19.2 (mise.toml)" \
    || { echo "KO   version du CLI Kyverno" >&2; exit 1; }
  rc_src() { jq -nc --arg u "$RCV_URL" --arg r "$1" '{git: {url: $u, revision: $r}}'; }

  echo "## coût de la réécriture (lignes hors commentaires et lignes vides)"
  n=$(grep -v -E '^\s*(#|$)' "$here/politique/reserve-c/ivpol.tmpl.yaml" | wc -l)
  l=$(sed -n '/- name: pr$/,/^  validations:/p' "$here/politique/reserve-c/ivpol.tmpl.yaml" | grep -v -E '^\s*(#|$)' | wc -l)
  d=$O/telechargements/conforma-policy
  v=$(for c in attestation_type slsa_provenance_available slsa_build_build_service slsa_build_scripted_build slsa_source_version_controlled \
      slsa_source_correlated tasks trusted_task; do git -C "$d" show "$CPOL_COMMIT:policy/release/$c/$c.rego"; done | grep -v -E '^\s*(#|$)' | wc -l)
  e=$(for c in release/lib/attestations.rego lib/tekton/task.rego lib/tekton/refs.rego lib/tekton/task_results.rego lib/tekton/trusted.rego; do
      git -C "$d" show "$CPOL_COMMIT:policy/$c"; done | grep -v -E '^\s*(#|$)' | wc -l)
  echo "CEL (politique/reserve-c/ivpol.tmpl.yaml) : $n lignes, dont $l pour les règles (le reste : attestors, variables d'entrée, données)"
  echo "Rego de la bibliothèque pour les mêmes paquets : $v lignes (8 paquets), plus $e lignes des bibliothèques lib qu'ils appellent"
  echo "  (tous les formats de la bibliothèque ; la réécriture ne couvre que ceux de la porte : SLSA v1, slsa-tekton, résolveur bundles, ancien format)"

  echo "## choix de la provenance par Kyverno (index des referrers de Zot ; dernière provenance valide attendue)"
  for r in horodatage/bundles horodatage/essais-test8/copie-20261101t120333z horodatage/essais-test8/copie-20261101t122804z \
      horodatage/essais-test8/partiel-20261101t120333z "$RCV_PR" horodatage/essais-test8/webhook-seul-20261101t122804z; do
    rc_ordre "$r" > "$T/rc-ordre"
    dern=$(tail -1 "$T/rc-ordre")
    l=${r##*/}
    inv=$(rc_diag "sel-$l" "$r")
    att=$(rc_ko "sel-$l")
    echo "$r : $(grep -c . "$T/rc-ordre") bundle(s), $(cut -d: -f2 "$T/rc-ordre" | sort | uniq -c | awk '{printf "%s%s %s", s, $1, $2; s=", "}') ; dernier de l'index : $dern"
    [ "${inv:0:8}" = "${dern%%:*}" ] && echo "OK   retenue : ${inv:0:8} (dernière de l'index) ; Kyverno : ${att:-admis}" \
      || { echo "KO   retenue : ${inv:0:8}, dernière de l'index ${dern%%:*}" >&2; ko=$((ko + 1)); }
    if [ "$(grep -c . "$T/rc-ordre")" -le 4 ]; then echo "  index : $(paste -sd' ' "$T/rc-ordre")"; fi
  done
  a=$(rc_ordre horodatage/essais-test8/copie-20261101t120333z | cut -d: -f1 | paste -sd' ' -)
  b=$(rc_ordre horodatage/essais-test8/copie-20261101t122804z | cut -d: -f1 | paste -sd' ' -)
  [ "$a" = "$(awk '{print $2, $1}' <<< "$b")" ] && [ "$(rc_ko sel-copie-20261101t120333z)" != "$(rc_ko sel-copie-20261101t122804z)" ] \
    && echo "OK   mêmes deux enveloppes de l'image réelle ($a, puis $b) : la provenance retenue suit l'ordre de l'index, le verdict aussi" \
    || { echo "KO   copie : ordres $a / $b" >&2; ko=$((ko + 1)); }
  inv=$(rc_diag sel-bundles horodatage/bundles)
  kubectl get pipelinerun,taskrun -A -o json | jq -r --arg u "$inv" '.items[] | select(.metadata.uid == $u)
    | "provenance retenue sur horodatage/bundles : \(.kind) \(.metadata.namespace)/\(.metadata.name), image \([.status.results[]? | select(.name | endswith("IMAGE_URL")) | .value] | join(","))"' \
    | grep . || echo "provenance retenue sur horodatage/bundles : $inv (exécution purgée du cluster)"

  echo "## parité règle par règle : PipelineRun réel 1fb94652 ($RCV_PR pour Kyverno, tag .att pour ec), source attendue"
  inv=$(rc_diag reel "$RCV_PR")
  r=$(juger rc-reel "$REG/$APP" policy.yaml porte "$(rc_src "$TETE_J2")")
  echo "  $r"
  e=$(rc_parite reel)
  [ "$inv" = 1fb94652-d29c-4f0a-bf98-d0af21b446c8 ] && [ -z "$e" ] && [ "$(grep -c '=ok$' "$T/rc-reel.regles")" = "$(grep -c '=' "$T/rc-reel.regles" | awk '{print $1 - 3}')" ] \
    && [ "$(grep -c 'tagged=avert' "$T/rc-reel.regles")" = 3 ] && [ "$(cut -d'|' -f3,4 <<< "$r")" = "true|" ] \
    && echo "OK   $(grep -c '=ok$' "$T/rc-reel.regles") règles respectées et trusted_task.tagged ×3 en avertissement, pour les deux moteurs ; ec et Kyverno admettent" \
    || { echo "KO   parité sur le PipelineRun réel (retenue $inv)" >&2; printf '%s\n' "$e" >&2; ko=$((ko + 1)); }
  rc_kyverno reel-decision "$RCV_PR" decision
  [ "$(cut -f1 "$T/rc-reel-decision.res")" = pass ] && echo "OK   politique de décision : pass ($(cat "$T/rc-reel-decision.ms") ms, CLI lancé compris)" \
    || { echo "KO   décision : $(cat "$T/rc-reel-decision.res")" >&2; ko=$((ko + 1)); }
  echo "codes de ec non réécrits (sans objet), statut chez ec :"
  jq -r '.components[] | (.successes[]? | .metadata.code + "=ok"), (.violations[]? | .metadata.code + "=ko"), (.warnings[]? | .metadata.code + "=avert")' \
    "$T/porte-rc-reel.json" | sort -u | awk -F= 'NR == FNR {c[$1]; next} !($1 in c)' "$T/rc-reel.regles" - \
    | paste -sd' ' - | fold -s -w 150 | sed 's/^/  /'
  jq -r '.components[] | (.successes[]?, .violations[]?, .warnings[]?) | .metadata.code' "$T/porte-rc-reel.json" | sort -u \
    | grep -v -E "$RCV_NA" | grep -v -F -x -f <(cut -d= -f1 "$T/rc-reel.regles" | sort -u) \
    && { echo "KO   code de ec ni réécrit ni classé sans objet" >&2; ko=$((ko + 1)); } || echo "OK   chaque code de ec est réécrit ou classé sans objet"

  echo "## témoins de données (même provenance, même changement pour les deux moteurs)"
  grep -v -e 'tekton/tasks/publier-image:' -e 'd21931f3807b4306a55a20488c9c6db1ef33613fa3143207f95fd7428c16b36b' "$here/politique/porte/taches.yml" > "$T/rc-taches.yml"
  sed 's#- https://supply-chain.example/builders/tekton-chains@v1#- https://supply-chain.example/builders/autre@v1#' "$here/politique/porte/policy.yaml" > "$T/rc-policy.yaml"
  cmp -s "$T/rc-policy.yaml" "$here/politique/porte/policy.yaml" && { echo "KO   policy.yaml du témoin inchangé" >&2; exit 1; }
  par=$(printf 'test7 : revision absente du depot' | sha1sum | cut -c1-40)   # révision fictive du test 7 (404 dans Forgejo)
  for c in "liste|$T/rc-taches.yml|$here/politique/porte/policy.yaml|$TETE_J2|trusted_task.trusted" \
      "revision|$here/politique/porte/taches.yml|$here/politique/porte/policy.yaml|$par|slsa_source_correlated.expected_source_code_reference" \
      "builder|$here/politique/porte/taches.yml|$T/rc-policy.yaml|$TETE_J2|slsa_build_build_service.slsa_builder_id_accepted"; do
    IFS='|' read -r l a b v e <<< "$c"
    kubectl get configmap -n porte porte -o json | jq --rawfile t "$a" --rawfile p "$b" '.data["taches.yml"] = $t | .data["policy.yaml"] = $p
      | .metadata = {name: "porte-rc", namespace: "porte"}' | kubectl apply --server-side --force-conflicts -f - >/dev/null
    rc_diag "$l" "$RCV_PR" "$a" "$b" "$v" >/dev/null
    r=$(juger "rc-$l" "$REG/$APP" policy.yaml porte-rc "$(rc_src "$v")")
    echo "  $r"
    n=$(rc_parite "$l")
    [ "$(rc_ko "$l")" = "$e" ] && [ "$(cut -d'|' -f3,4 <<< "$r")" = "false|$(trier "$e")" ] && [ -z "$n" ] \
      && echo "OK   $l : ec et Kyverno refusent, mêmes statuts règle par règle (en échec : $e)" \
      || { echo "KO   $l : Kyverno $(rc_ko "$l"), ec $(cut -d'|' -f4 <<< "$r")" >&2; printf '%s\n' "$n" >&2; ko=$((ko + 1)); }
  done
  kubectl delete configmap -n porte porte-rc --ignore-not-found >/dev/null && echo "ConfigMap porte-rc retirée"

  echo "## configuration réelle : horodatage/bundles"
  rc_kyverno bundles-decision horodatage/bundles decision
  [ "$(cut -f1 "$T/rc-bundles-decision.res")" = fail ] \
    && echo "CONSTAT  Kyverno refuse l'image réelle que ec admet : $(cut -f2 "$T/rc-bundles-decision.res" | cut -c1-200)" \
    || { echo "KO   horodatage/bundles : $(cat "$T/rc-bundles-decision.res")" >&2; ko=$((ko + 1)); }
  echo "durées du CLI (lancement compris) : $(for l in "$T"/rc-*.ms; do cat "$l"; done | sort -n | awk '{a[NR]=$1} END {printf "médiane %d ms, max %d ms, %d évaluations", a[int((NR+1)/2)], a[NR], NR}')"
  garder apres
  [ "$ko" = 0 ] || { echo "KO   réserve C : $ko mesure(s) contraire(s) à la prédiction" >&2; exit 1; }
}

D3_DEPOT=builds/essai-decision3   # mesure de la décision 3 : image à digest propre au passage (crane mutate), tag .att neuf
D3_PR=preuve-decision3            # son PipelineRun (gabarit en service, tâche et pipeline signées propres à la mesure)

d3_zot() { # fichier : configuration installée sur sc-stockage, Zot redémarré puis attendu ; empreinte en service (16 car.)
  local code=000 e
  copier sc-stockage /tmp/zot-decision3 "$1"
  e=$(sur sc-stockage sudo bash -s <<EOF
set -euo pipefail
install -m 0640 -g zot /tmp/zot-decision3/${1##*/} /etc/zot/config.json
systemctl restart zot
rm -rf /tmp/zot-decision3
sha256sum /etc/zot/config.json | cut -c1-16
EOF
)
  for _ in $(seq 30); do
    code=$(curl -s -o /dev/null -w '%{http_code}' --cacert "$P/ca-poc.crt" "https://$REG_HOTE/v2/" || true)
    [ "$code" = 000 ] || break
    sleep 1
  done
  [ "$code" != 000 ] || { echo "KO   Zot ne répond plus après le redémarrage" >&2; return 1; }
  echo "$e"
}

d3_remettre() { # configuration d'origine (stockage/zot.json) remise et vérifiée si elle a été changée, CronJobs repris ;
  # idempotent (trap EXIT)
  local e
  if [ "${D3_MODIFIE:-0}" = 1 ]; then
    e=$(d3_zot "$here/stockage/zot.json") && [ "$e" = "${D3_ORIGINE:0:16}" ] \
      && { D3_MODIFIE=0; echo "OK   configuration d'origine de Zot remise (empreinte $e…)"; } \
      || echo "KO   configuration d'origine de Zot NON remise (empreinte ${e:-illisible}) : à remettre à la main (stockage.sh zot)" >&2
  fi
  kubectl patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":false}}' >/dev/null
  kubectl patch cronjob -n horodatage horodatage --type merge -p '{"spec":{"suspend":false}}' >/dev/null
  echo "CronJobs rattrapage et horodatage repris"
}

d3_tag() { # compte image tag : tag posé par crane avec les identifiants du compte ; « 0 » ou « code-de-sortie|erreur »
  local r
  r=$(DOCKER_CONFIG=$T/auth/$1 SSL_CERT_FILE=$P/ca-poc.crt crane tag "$REG_HOTE/$2" "$3" 2>&1) && { echo 0; return; }
  echo "$?|$(grep -o -E 'DENIED[^"]*|[0-9]{3} [A-Za-z ]+' <<< "$r" | head -1)"
}

d3_refus() { # depuis : requêtes de poc-build refusées par Zot, 403 (journal général, journald : l'audit ne garde que les succès ;
  # les 404 sont les tests d'existence des clients)
  sur sc-stockage "sudo journalctl -u zot --since '$(date -u -d "$1" '+%Y-%m-%d %H:%M:%S') UTC' -o cat" \
    | jq -R -r 'fromjson? | select(.username == "poc-build" and .statusCode == 403) | "\(.method) \(.path) \(.statusCode)"' || true
}

etape_decision3() {
  local busybox d x y tache pipe st t0 tr pr a b n e c l ko=0
  echo "## prédiction (décision 3 du plan validé le 30/10/2026 : droit update de poc-build, mesure sur accord du propriétaire du 01/11/2026)"
  echo "Zot v2.1.22 (manifestWriteAuthzChecks, pkg/api/authz.go) : PUT d'un manifeste sur un tag existant = update, sur un tag neuf = create."
  echo "Chains (dsse) : le TaskRun publier pousse la signature d'image (.sig) et son attestation (.att), le PipelineRun son attestation"
  echo "  (.att) ; les deux attestations vont dans le même tag .att (témoin enveloppes : .sig 1 couche, .att 2 couches)."
  echo "Configuration modifiée : builds/** scindé, poc-build en read+create, poc-ecriture inchangé ; Zot redémarré ; rattrapage et"
  echo "  horodatage suspendus pendant la mesure ; configuration d'origine remise à la fin, même en cas d'échec (trap)"
  echo "temoin direct (poc-build) : tag neuf créé ; même tag déplacé : refusé (403 DENIED, journal de Zot) ; poc-ecriture le déplace ;"
  echo "  après remise de l'origine, poc-build le déplace de nouveau"
  echo "mesure ($D3_PR, image $D3_DEPOT à digest propre au passage) : le premier objet signé crée .att (et .sig pour le TaskRun) ;"
  echo "  le second doit réécrire .att : refusé (403 sur manifests/sha256-….att). Chains v0.29.9 (HandleRetry) : au moins 5"
  echo "  tentatives (retries 0 à 3, lus sur l'objet du cache de l'informer, qui peut retarder : nombre exact non fixé ; premier"
  echo "  passage, archivé, 7 au lieu des 5 prédits), puis signed=failed. Attendu dans l'un ou l'autre ordre : un objet signed=true,"
  echo "  l'autre signed=failed et retries=3, une seule enveloppe dans .att, celle de l'objet signé ; N >= 5 PUT .att refusés, un par"
  echo "  tentative ; signatures Transit : 2 + N si le PipelineRun échoue, 1 + 2N si c'est le TaskRun (.sig refusé dès la 2e tentative)"
  echo "  contrôle exécutions/enveloppes : l'objet en échec SUJET_NON_SIGNE, seule anomalie"
  echo "contraire : les deux signed=true (update inutile) ; les deux failed (montage faux)"
  echo "fin : exécutions de la mesure purgées, aucune anomalie, configuration d'origine en service"
  echo "observabilité (ajout du 07/11/2026, 18:03 UTC : constats du 06 et du 07/11, 08c-durcissement/resultats/chains-echec-signature.log) : ChainsEchecSignature (A2, critique) en firing,"
  echo "  watcher_pipelinerun_signing_failures_total{error_type=storage} (ou taskrun) monte de N ; environ 10 min après le dernier refus,"
  echo "  firing puis resolved au récepteur local ;"
  echo "  si Prometheus ne collecte pas encore Chains (rejeu complet), l'alerte part à la première collecte (06/11 : 15:32 UTC) ; échec voulu, les compteurs de Chains n'ont pas d'étiquette d'exécution"
  garder avant
  mkdir -p "$T/auth/docker" "$T/auth/build" && chmod 700 "$T/auth"
  auth_zot "$T/auth/docker/config.json"
  auth_zot "$T/auth/zot.json"
  auth_zot "$T/auth/build/config.json" "" poc-build
  RC_PASSAGE=$(date -u +%Y%m%dT%H%M%SZ)

  echo "## départ"
  D3_ORIGINE=$(sha256sum "$here/stockage/zot.json" | cut -d' ' -f1)
  e=$(sur sc-stockage "sudo sha256sum /etc/zot/config.json" | cut -d' ' -f1)
  [ "$e" = "$D3_ORIGINE" ] && echo "OK   configuration en service = stockage/zot.json (${e:0:16}…)" \
    || { echo "KO   configuration en service différente du dépôt (${e:0:16}…)" >&2; exit 1; }
  kubectl patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":true}}' >/dev/null
  kubectl patch cronjob -n horodatage horodatage --type merge -p '{"spec":{"suspend":true}}' >/dev/null
  trap d3_remettre EXIT
  for _ in $(seq 60); do
    n=$(kubectl get jobs -n horodatage -o json | jq '[.items[] | select((.status.active // 0) > 0)] | length')
    [ "$n" = 0 ] && break
    sleep 2
  done
  [ "$n" = 0 ] || { echo "KO   job d'horodatage toujours actif" >&2; exit 1; }
  echo "CronJobs rattrapage et horodatage suspendus, aucun job d'horodatage actif"
  ee_calme
  ee_controle depart
  [ -z "$(ee_anomalies depart)" ] && echo "OK   départ : aucune anomalie" \
    || { ee_anomalies depart | sed 's/^/  /'; echo "KO   départ : anomalies" >&2; exit 1; }
  # deux images de la mesure, poussées par poc-ecriture avant le changement : x (construite) et y (pour le témoin direct)
  d=$(DOCKER_CONFIG=$T/auth/docker SSL_CERT_FILE=$P/ca-poc.crt crane mutate --label "poc.test/decision3=$RC_PASSAGE" \
    -t "$REG_HOTE/$D3_DEPOT:$RC_PASSAGE" "$REG_HOTE/builds/essai-webhook@$APP_DIGEST" 2>/dev/null)
  x=${d##*@}
  d=$(DOCKER_CONFIG=$T/auth/docker SSL_CERT_FILE=$P/ca-poc.crt crane mutate --label "poc.test/decision3=$RC_PASSAGE-y" \
    -t "$REG_HOTE/$D3_DEPOT:$RC_PASSAGE-y" "$REG_HOTE/builds/essai-webhook@$APP_DIGEST" 2>/dev/null)
  y=${d##*@}
  existe "$D3_DEPOT:sha256-${x#sha256:}.att" && { echo "KO   tag .att déjà présent pour $x" >&2; exit 1; }
  echo "images $D3_DEPOT : x=${x:7:12} (mesure, sans .att), y=${y:7:12}"

  echo "## configuration modifiée"
  jq '.http.accessControl.repositories["builds/**"].policies |= ([.[0] | .users -= ["poc-build"]]
    + [{users: ["poc-build"], actions: ["read", "create"]}] + .[1:])' "$here/stockage/zot.json" > "$T/zot-decision3.json"
  diff <(jq -S . "$here/stockage/zot.json") <(jq -S . "$T/zot-decision3.json") | sed 's/^/  /' || true
  D3_MODIFIE=1
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  e=$(d3_zot "$T/zot-decision3.json")
  [ "$e" = "$(sha256sum "$T/zot-decision3.json" | cut -c1-16)" ] && echo "OK   configuration modifiée en service (${e}…), Zot redémarré" \
    || { echo "KO   configuration modifiée non installée (${e:-illisible})" >&2; exit 1; }

  echo "## témoin direct"
  a=$(d3_tag build "$D3_DEPOT@$x" "temoin-$RC_PASSAGE")
  [ "$a" = 0 ] && echo "OK   poc-build crée le tag neuf temoin-$RC_PASSAGE (x)" || { echo "KO   poc-build, tag neuf : $a" >&2; exit 1; }
  a=$(d3_tag build "$D3_DEPOT@$y" "temoin-$RC_PASSAGE")
  [ "${a%%|*}" != 0 ] && echo "OK   poc-build ne déplace pas ce tag vers y : $a" || { echo "KO   poc-build déplace le tag : update encore permis" >&2; exit 1; }
  a=$(d3_tag docker "$D3_DEPOT@$y" "temoin-$RC_PASSAGE")
  [ "$a" = 0 ] && echo "OK   poc-ecriture le déplace vers y (droit update gardé)" || { echo "KO   poc-ecriture : $a" >&2; exit 1; }
  d3_refus "$t0" | sed 's/^/  refus : /'

  echo "## mesure : $D3_PR"
  [ -s "$S/taches.key" ] || { echo "KO   clé des tâches absente" >&2; exit 1; }
  busybox=$(awk -F'\t' -v b="$BUSYBOX_AMONT" '$1 == b {print $4}' "$R/tekton-images.tsv")
  sed -e "s#@IMAGE@#$REG/$D3_DEPOT#" -e "s#@DIGEST@#$x#" -e "s#@BUSYBOX@#$busybox#" \
    "$here/politique/taches/publier-essai.yaml" > "$T/d3-tache.yaml"
  tkn task sign "$T/d3-tache.yaml" -K "$S/taches.key" -f "$T/d3-tache-signee.yaml" >/dev/null 2>&1
  tache=$REG/tekton/tasks/$D3_PR@$(bundle "$T/d3-tache-signee.yaml" "tekton/tasks/$D3_PR" "$RC_PASSAGE")
  sed "s#@TACHE@#$tache#" "$here/politique/taches/sample-app-essai.yaml" > "$T/d3-pipeline.yaml"
  tkn pipeline sign "$T/d3-pipeline.yaml" -K "$S/taches.key" -f "$T/d3-pipeline-signee.yaml" >/dev/null 2>&1
  pipe=$REG/tekton/pipelines/$D3_PR@$(bundle "$T/d3-pipeline-signee.yaml" "tekton/pipelines/$D3_PR" "$RC_PASSAGE")
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  st=$(pr_gabarit "$D3_PR" "$pipe")
  [ "${st%%|*}" = True ] || { echo "KO   $D3_PR : $st" >&2; exit 1; }
  echo "tâche ${tache#"$REG/"} ; PipelineRun $D3_PR : $(cut -d'|' -f1-2 <<< "$st")"
  ee_calme
  tr=$(kubectl get taskrun -n builds "$D3_PR-publier" -o json | jq -r '[.metadata.uid, .metadata.annotations["chains.tekton.dev/signed"] // "absente",
    .metadata.annotations["chains.tekton.dev/retries"] // "-"] | join("|")')
  pr=$(kubectl get pipelinerun -n builds "$D3_PR" -o json | jq -r '[.metadata.uid, .metadata.annotations["chains.tekton.dev/signed"] // "absente",
    .metadata.annotations["chains.tekton.dev/retries"] // "-"] | join("|")')
  echo "TaskRun   $D3_PR-publier : UID ${tr:0:8}, signed=$(cut -d'|' -f2 <<< "$tr"), retries=$(cut -d'|' -f3 <<< "$tr")"
  echo "PipelineRun $D3_PR : UID ${pr:0:8}, signed=$(cut -d'|' -f2 <<< "$pr"), retries=$(cut -d'|' -f3 <<< "$pr")"
  d3_refus "$t0" > "$T/d3-refus"
  sed 's/^/  refus : /' "$T/d3-refus"
  : > "$T/d3-couches"
  if existe "$D3_DEPOT:sha256-${x#sha256:}.att"; then
    oras manifest fetch --ca-file "$P/ca-poc.crt" "$REG_HOTE/$D3_DEPOT:sha256-${x#sha256:}.att" > "$T/d3-att.json"
    for l in $(jq -r '.layers[].digest' "$T/d3-att.json"); do
      oras blob fetch --ca-file "$P/ca-poc.crt" --output - "$REG_HOTE/$D3_DEPOT@$l" | jq -r '.payload | @base64d | fromjson
        | .predicate.runDetails.metadata.invocationId' >> "$T/d3-couches"
    done
  fi
  echo "tag .att : $(grep -c . "$T/d3-couches" || true) enveloppe(s), invocationId : $(cut -c1-8 "$T/d3-couches" | paste -sd' ' -)"
  echo "tag .sig : $(existe "$D3_DEPOT:sha256-${x#sha256:}.sig" && oras manifest fetch --ca-file "$P/ca-poc.crt" \
    "$REG_HOTE/$D3_DEPOT:sha256-${x#sha256:}.sig" | jq '.layers | length' || echo absent) couche(s)"
  n=$(bao_chains "$t0" | grep -c . || true)
  echo "signatures Transit (clé chains) depuis la création du PipelineRun : $n"
  a=$(cut -d'|' -f2,3 <<< "$tr"); b=$(cut -d'|' -f2,3 <<< "$pr")
  c=$(grep -c -E '^PUT /v2/'"$D3_DEPOT"'/manifests/sha256-'"${x#sha256:}"'\.att 403$' "$T/d3-refus" || true)
  if [ "$a" = "true|-" ] && [ "$b" = "failed|3" ]; then
    [ "$(cat "$T/d3-couches")" = "$(cut -d'|' -f1 <<< "$tr")" ] && [ "$c" -ge 5 ] && [ "$n" = $((2 + c)) ] \
      && echo "OK   PipelineRun refusé : signed=failed après $c tentatives (un PUT .att refusé chacune), seule l'enveloppe du TaskRun dans .att, $n signatures (2 + $c)" \
      || { echo "KO   PipelineRun en échec, mais enveloppes, refus ($c) ou signatures ($n) contraires" >&2; ko=1; }
  elif [ "$a" = "failed|3" ] && [ "$b" = "true|-" ]; then
    [ "$(cat "$T/d3-couches")" = "$(cut -d'|' -f1 <<< "$pr")" ] && [ "$c" -ge 5 ] && [ "$n" = $((1 + 2 * c)) ] \
      && echo "OK   TaskRun refusé : signed=failed après $c tentatives (un PUT .att refusé chacune), seule l'enveloppe du PipelineRun dans .att, $n signatures (1 + 2 × $c)" \
      || { echo "KO   TaskRun en échec, mais enveloppes, refus ($c) ou signatures ($n) contraires" >&2; ko=1; }
  else
    echo "KO   contraire à la prédiction : TaskRun $a, PipelineRun $b" >&2; ko=1
  fi
  ee_controle mesure
  ee_anomalies mesure | sed 's/^/  /'
  a=$(ee_anomalies mesure)
  [ "$(grep -c . <<< "$a")" = 1 ] && grep -q -E "^SUJET_NON_SIGNE\|(taskrun builds/$D3_PR-publier|pipelinerun builds/$D3_PR)\|.*\|signed=failed$" <<< "$a" \
    && echo "OK   contrôle exécutions/enveloppes : l'objet en échec SUJET_NON_SIGNE, seule anomalie" \
    || { echo "KO   contrôle exécutions/enveloppes : anomalies contraires" >&2; ko=1; }

  echo "## remise en état"
  d3_remettre
  [ "${D3_MODIFIE:-0}" = 0 ] || exit 1
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  a=$(d3_tag build "$D3_DEPOT@$x" "temoin-$RC_PASSAGE")
  [ "$a" = 0 ] && echo "OK   poc-build déplace de nouveau le tag témoin (droit update rendu)" || { echo "KO   poc-build après remise : $a" >&2; ko=1; }
  purger_pr "$D3_PR"
  echo "exécutions de la mesure purgées ($D3_PR et ses TaskRuns)"

  echo "## fin"
  ee_calme
  ee_controle fin
  [ -z "$(ee_anomalies fin)" ] && echo "OK   fin : aucune anomalie" \
    || { ee_anomalies fin | sed 's/^/  /'; echo "KO   fin : anomalies" >&2; ko=1; }
  garder apres
  [ "$ko" = 0 ] || { echo "KO   décision 3 : mesure contraire à la prédiction" >&2; exit 1; }
}

BA_PR=sample-app-$TETE_J2                          # PipelineRun de la tête de main (anti-rejeu : nom dérivé du commit)
BA_J7=j7-sample-app                                # PipelineRun de construction.sh construire : forme mesurée en J7
BA_URL=https://sc-stockage.poc.test:3000/$SAMPLE_APP.git

ba_reprendre() { # CronJob rattrapage repris ; idempotent (trap EXIT)
  kubectl patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":false}}' >/dev/null
  echo "CronJob rattrapage repris"
}

ba_attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }   # construction.sh

ba_fin() { # nom : attend la fin du PipelineRun (600 s au plus) ; « statut|raison »
  local st=""
  for _ in $(seq 300); do
    st=$(kubectl get pipelinerun -n builds "$1" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}' 2>/dev/null || true)
    [ -n "$st" ] && [ "$st" != Unknown ] && break
    sleep 2
  done
  kubectl get pipelinerun -n builds "$1" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}|{.status.conditions[?(@.type=="Succeeded")].reason}'
}

ba_spec() { # nom : spec du PipelineRun, bundle de la pipeline masqué (comparé à part : construction.sh taches resigne à chaque passage)
  kubectl get pipelinerun -n builds "$1" -o json | jq -S '.spec | .pipelineRef.params |= map(if .name == "bundle" then .value = "BUNDLE" else . end)'
}

ba_param() { kubectl get pipelinerun -n builds "$1" -o json | jq -r --arg p "$2" '.spec.pipelineRef.params[] | select(.name == $p) | .value'; }   # nom param

ba_chemin() { # libellé origine compte t0 : chaîne entière du PipelineRun BA_PR créé par ce chemin depuis t0 ; UID dans BA_UID,
  # spec dans $T/ba-<libellé>.spec
  local l=$1 st tr pub t j r c
  for _ in $(seq 120); do kubectl get pipelinerun -n builds "$BA_PR" >/dev/null 2>&1 && break; sleep 2; done
  kubectl get pipelinerun -n builds "$BA_PR" >/dev/null 2>&1 || { echo "KO   $l : aucun PipelineRun $BA_PR" >&2; exit 1; }
  BA_UID=$(kubectl get pipelinerun -n builds "$BA_PR" -o jsonpath='{.metadata.uid}')
  ba_attendu "$l : origine de $BA_PR (labels)" "$(origine "$BA_PR")" "$2"
  st=$(ba_fin "$BA_PR")
  creations "$4" "$BA_PR" | tee "$T/ba-$l.creations"
  grep -q -x " *1 $3 201" "$T/ba-$l.creations" && echo "OK   $l : une création, par $3 (audit de l'API)" \
    || { echo "KO   $l : créations contraires dans l'audit de l'API" >&2; exit 1; }
  ba_attendu "$l : pipeline" "$(ba_param "$BA_PR" name)@$(ba_param "$BA_PR" bundle)" "sample-app@$BA_PIPE"
  ba_attendu "$l : PipelineRun $BA_PR" "$st" "True|Succeeded"
  kubectl get taskrun -n builds -l "tekton.dev/pipelineRun=$BA_PR" -o json | jq -r '.items[] | "TaskRun \(.metadata.labels["tekton.dev/pipelineTask"]) : \(.status.conditions[0].reason), TrustedResourcesVerified=\(.status.conditions[] | select(.type == "TrustedResourcesVerified") | .status // "-")"'
  kubectl get pods -n builds -l "tekton.dev/pipelineRun=$BA_PR" -o json | jq -r '.items[] | "pod \(.metadata.labels["tekton.dev/pipelineTask"]) : nœud \(.spec.nodeName), runtimeClassName \(.spec.runtimeClassName // "-")"' | tee "$T/ba-$l.pods"
  ba_attendu "$l : pod construire" "$(grep '^pod construire ' "$T/ba-$l.pods" | cut -d' ' -f4-)" "nœud sc-build, runtimeClassName kata"
  pub=$(kubectl get pipelinerun -n builds "$BA_PR" -o json | jq -r '.status.results | map(.name + "=" + .value) | sort | join(" ")')
  ba_attendu "$l : résultats" "$pub" "IMAGE_DIGEST=${APP_REEL:-$APP_DIGEST} IMAGE_URL=$REG/builds/sample-app"
  ba_spec "$BA_PR" > "$T/ba-$l.spec"
  diff "$T/ba-j7.spec" "$T/ba-$l.spec" > "$T/ba-$l.diff" && echo "OK   $l : spec identique à celle de $BA_J7 (J7), bundle de la pipeline masqué" \
    || { sed 's/^/  /' "$T/ba-$l.diff"; echo "KO   $l : spec différente de celle de $BA_J7" >&2; exit 1; }
  for tr in $(kubectl get taskrun -n builds -l "tekton.dev/pipelineRun=$BA_PR" -o jsonpath='{.items[*].metadata.name}'); do
    echo "TaskRun $tr signé=$(signe taskrun "$tr")"
  done
  ba_attendu "$l : PipelineRun signé par Chains" "$(signe pipelinerun "$BA_PR")" true
  c=$(sur sc-stockage "sudo cat /var/log/zot/audit.log" | jq -c --arg t "$4" 'select(.time[0:19] >= ($t[0:19]) and .subject == "poc-images"
    and (.object | test("^/v2/builds/sample-app/manifests/")) and .action != "GET" and .action != "HEAD")' | wc -l)
  echo "CONSTAT  écritures de manifestes de poc-images dans builds/sample-app depuis $4 : $c (le manifeste existait déjà)"
  ee_calme
  t=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  j=$(passage "$t")
  echo "passage d'horodatage $j"
  couverte "$BA_O0"
  r=$(juger "ba-$l" "$REG/$APP" policy.yaml porte "$BA_SRC")
  echo "  $r"
  ba_attendu "$l : verdict de la porte (succès|violations|horodatage)" "$(cut -d'|' -f3,4,7 <<< "$r")" "true||ok"
  ba_attendu "$l : provenance de PipelineRun la plus récente de $APP (seule jugée)" \
    "$(prov_pr "$APP" | jq -sr 'max_by(.predicate.runDetails.metadata.finishedOn).predicate.runDetails.metadata.invocationId')" "$BA_UID"
}

etape_bascule() {
  local t0 j n e0 e1 u1 code k=0
  EL_NS=declencheurs
  echo "## prédiction (bascule du gabarit en service, décision du propriétaire du 01/11/2026)"
  echo "gabarit (politique/gabarit-sample-app.yaml, pipeline sample-app de construction.sh taches) : PipelineRun rendu admis à blanc"
  echo "  au nom de el-forgejo et du rattrapage ; appliqué, il remplace le gabarit d'essai ; rattrapage suspendu pendant les purges"
  echo "chemin 1, livraison de Forgejo (POST hooks/<id>/tests : HTTP 204) pour la tête de main $TETE_J2, $BA_PR purgé avant :"
  echo "  PipelineRun créé par el-forgejo (une création, 201), pipeline sample-app, réussi ; pod construire sous Kata sur sc-build ;"
  echo "  résultats IMAGE_URL $REG/builds/sample-app et IMAGE_DIGEST $APP_DIGEST ; spec identique à celle de $BA_J7, bundle masqué ;"
  echo "  Chains signe les trois TaskRuns et le PipelineRun : deux enveloppes de plus sur l'image réelle (TaskRun publier, PipelineRun),"
  echo "  horodatées ; porte (source $SAMPLE_APP@$TETE_J2) : admise, aucune violation, contrôle 9 ok ; la provenance jugée est la nouvelle"
  echo "  écritures de poc-images : non jugées (le manifeste existe déjà ; oras cp peut ne rien écrire), relevées"
  echo "chemin 2, rattrapage ($BA_PR purgé, CronJob repris, aucune livraison) : mêmes mesures, créé par le compte rattrapage ;"
  echo "  spec identique à celle du chemin 1"
  echo "rejeu de la livraison de Forgejo : refusé à la création (already exists), même PipelineRun (même UID)"
  echo "contrôle exécutions/enveloppes : aucune anomalie au départ ni à la fin ; image réelle : quatre enveloppes de plus, provenance"
  echo "  la plus récente = celle du chemin 2"
  echo "posture (tekton-lint) du gabarit, de la pipeline et de ses trois tâches lues dans leurs bundles : aucun signalement"

  echo "## départ"
  [ -s "$W/construction/pipeline.ref" ] || { echo "KO   pipeline sample-app non publiée (construction.sh taches)" >&2; exit 1; }
  BA_PIPE=$(cat "$W/construction/pipeline.ref")
  ba_attendu "bundle de la pipeline dans Zot" "$(SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/${BA_PIPE#*/}")" "${BA_PIPE#*@}"
  SSL_CERT_FILE=$P/ca-poc.crt crane export "$REG_HOTE/${BA_PIPE#*/}" - | tar -xO > "$T/ba-pipeline.json"
  while read -r n j; do
    listee "$j" && echo "OK   tâche $n dans la liste revue : ${j#"$REG/"}" || { echo "KO   tâche $n hors de la liste revue : $j" >&2; exit 1; }
  done < <(jq -r '.spec.tasks[] | "\(.name) \(.taskRef.params[] | select(.name == "bundle") | .value)"' "$T/ba-pipeline.json")
  kubectl get networkpolicy -n builds construction-sans-sortie >/dev/null && echo "OK   NetworkPolicy construction-sans-sortie présente" \
    || { echo "KO   construction-sans-sortie absente (construction.sh construire)" >&2; exit 1; }
  kubectl get pipelinerun -n builds "$BA_J7" >/dev/null || { echo "KO   $BA_J7 absent (construction.sh construire)" >&2; exit 1; }
  ba_spec "$BA_J7" > "$T/ba-j7.spec"
  echo "pipeline : ${BA_PIPE#"$REG/"} ; celle de $BA_J7 : $( [ "$(ba_param "$BA_J7" bundle)" = "$BA_PIPE" ] && echo même bundle || echo "autre bundle ($(ba_param "$BA_J7" bundle | cut -d@ -f2 | cut -c1-19)…)")"
  echo "gabarit en service : pipeline $(kubectl get triggertemplate -n declencheurs sample-app -o json | jq -r '.spec.resourcetemplates[0].spec.pipelineRef.params[] | select(.name == "name") | .value')"
  (umask 077 && mkdir -p "$T/auth")   # forgejo_livrer : en-tête du jeton, retiré aussitôt
  kubectl patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":true}}' >/dev/null
  trap 'ba_reprendre; rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT   # remplace le piège du script : nettoyage repris
  for _ in $(seq 60); do [ -z "$(kubectl get cronjob -n declencheurs rattrapage -o jsonpath='{.status.active}')" ] && break; sleep 2; done
  [ -z "$(kubectl get cronjob -n declencheurs rattrapage -o jsonpath='{.status.active}')" ] || { echo "KO   passage du rattrapage toujours actif" >&2; exit 1; }
  echo "CronJob rattrapage suspendu (aucun passage actif)"
  ee_calme
  ee_controle depart
  [ -z "$(ee_anomalies depart)" ] && echo "OK   départ : aucune anomalie" \
    || { ee_anomalies depart | sed 's/^/  /'; echo "KO   départ : anomalies" >&2; exit 1; }
  couverture > /dev/null
  BA_O0=$(wc -l < "$T/orphelins")
  BA_SRC=$(jq -nc --arg u "$BA_URL" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')
  e0=$(cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null | grep -c . || true)
  echo "$APP : $(etat_app)"

  echo "## gabarit"
  sed "s#@PIPELINE@#$BA_PIPE#" "$here/politique/gabarit-sample-app.yaml" > "$T/ba-gabarit.yaml"
  ! grep -n '@[A-Z_]*@' "$T/ba-gabarit.yaml" | grep -v '^[0-9]*:#' || { echo "KO   variable non rendue dans le gabarit" >&2; exit 1; }
  kubectl create --dry-run=client -f "$T/ba-gabarit.yaml" -o json | jq --arg c "$TETE_J2" --arg u "$BA_URL" '.spec.resourcetemplates[0]
    | .metadata.name = "bascule-a-blanc" | walk(if type == "string" then gsub("\\$\\(tt.params.commit\\)"; $c) | gsub("\\$\\(tt.params.depot\\)"; $u) else . end)' > "$T/ba-pr.json"
  ! grep -q '\$(tt\.' "$T/ba-pr.json" || { echo "KO   variable du gabarit non remplacée" >&2; exit 1; }
  temoin "PipelineRun du gabarit, au nom de el-forgejo" el "$T/ba-pr.json"
  temoin "PipelineRun du gabarit, au nom du rattrapage" rattrapage "$T/ba-pr.json"
  kubectl apply --server-side -f "$T/ba-gabarit.yaml" >/dev/null
  ba_attendu "gabarit en service" "$(kubectl get triggertemplate -n declencheurs sample-app -o json | jq -r '.spec.resourcetemplates[0].spec.pipelineRef.params
    | (.[] | select(.name == "name") | .value) + "@" + (.[] | select(.name == "bundle") | .value)')" "sample-app@$BA_PIPE"
  sleep 5   # informateur de l'EventListener

  echo "## chemin 1 : livraison de Forgejo"
  purger_pr "$BA_PR"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  code=$(forgejo_livrer)
  ba_attendu "Forgejo, POST hooks/…/tests" "HTTP $code" "HTTP 204"
  ba_chemin webhook "EventListener forgejo" declencheurs:el-forgejo "$t0"
  u1=$BA_UID

  echo "## chemin 2 : rattrapage"
  purger_pr "$BA_PR"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  ba_reprendre
  # À la reprise, le contrôleur lance aussitôt le passage manqué pendant la suspension, puis celui de la minute (deuxième passage,
  # archivé : deux jobs à 11 s d'écart, le second PRESENT) : journaux de tous les passages créés depuis la reprise, relevés dès que
  # le PipelineRun existe (rejeu complet du 03/11/2026 : relevés après ba_chemin, plus de 3 min plus tard, le passage créateur
  # était déjà effacé par la limite d'historique du CronJob, 3 jobs réussis)
  for _ in $(seq 180); do kubectl get pipelinerun -n builds "$BA_PR" > /dev/null 2>&1 && break; sleep 1; done
  : > "$T/rattrapage-passages.log"
  for j in $(kubectl get jobs -n declencheurs -o json | jq -r --arg t "$t0" '[.items[] | select(any(.metadata.ownerReferences[]?; .kind == "CronJob"
      and .name == "rattrapage") and .metadata.creationTimestamp >= $t)] | sort_by(.metadata.creationTimestamp) | .[].metadata.name'); do
    kubectl wait -n declencheurs "job/$j" --for=condition=complete --timeout=120s > /dev/null || true   # passage encore en cours
    journal_rattrapage "$j" | sed "s/^/$j/"
    sed "s/^/$j /" "$T/rattrapage.log" >> "$T/rattrapage-passages.log"
  done
  ba_chemin rattrapage rattrapage declencheurs:rattrapage "$t0"
  n=$(grep -c " CREE|builds/$BA_PR|commit $TETE_J2|depot $BA_URL$" "$T/rattrapage-passages.log" || true)
  ba_attendu "rattrapage : créations de $BA_PR dans les journaux des passages depuis la reprise" "$n" 1
  [ "$BA_UID" != "$u1" ] || { echo "KO   même UID qu'au chemin 1" >&2; exit 1; }
  diff "$T/ba-webhook.spec" "$T/ba-rattrapage.spec" >/dev/null && echo "OK   spec identique par les deux chemins" \
    || { echo "KO   specs différentes selon le chemin" >&2; exit 1; }

  echo "## rejeu de la livraison"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  code=$(forgejo_livrer)
  ba_attendu "Forgejo, POST hooks/…/tests" "HTTP $code" "HTTP 204"
  n=0
  for _ in $(seq 30); do n=$(el_existe "$t0" | grep -c . || true); [ "$n" -ge 1 ] && break; sleep 2; done
  el_existe "$t0" | sed 's/^/  /'
  [ "$n" -ge 1 ] && echo "OK   rejeu refusé à la création (already exists)" || { echo "KO   aucun refus « already exists » de l'EventListener" >&2; exit 1; }
  ba_attendu "UID de $BA_PR après le rejeu" "$(kubectl get pipelinerun -n builds "$BA_PR" -o jsonpath='{.metadata.uid}')" "$BA_UID"

  echo "## fin"
  ee_calme
  ee_controle fin
  [ -z "$(ee_anomalies fin)" ] && echo "OK   fin : aucune anomalie" \
    || { ee_anomalies fin | sed 's/^/  /'; echo "KO   fin : anomalies" >&2; k=1; }
  e1=$(cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null | grep -c . || true)
  ba_attendu "enveloppes de Chains sur $APP" "$e0 → $e1" "$e0 → $((e0 + 4))"
  echo "$APP : $(etat_app)"

  echo "## posture du gabarit en service, de sa pipeline et de ses tâches (bundles de Zot)"
  rm -rf "$T/posture/bascule" && mkdir -p "$T/posture/bascule"
  kubectl get triggertemplate -n declencheurs sample-app -o json \
    | jq '{apiVersion, kind, metadata: {name: .metadata.name, namespace: .metadata.namespace}, spec}' > "$T/posture/bascule/triggertemplate-sample-app.yaml"
  cp "$T/ba-pipeline.json" "$T/posture/bascule/pipeline-sample-app.yaml"
  while read -r n j; do
    SSL_CERT_FILE=$P/ca-poc.crt crane export "$REG_HOTE/${j#*/}" - | tar -xO > "$T/posture/bascule/tache-$n.yaml"
  done < <(jq -r '.spec.tasks[] | "\(.name) \(.taskRef.params[] | select(.name == "bundle") | .value)"' "$T/ba-pipeline.json")
  lint "$T/posture/bascule.json" bascule/*.yaml
  jq -r '.[] | "  \(.level) \(.rule) \(.path):\(.loc.startLine) \(.message)"' "$T/posture/bascule.json"
  [ "$(jq length "$T/posture/bascule.json")" = 0 ] && echo "OK   $(ls "$T/posture/bascule" | wc -l) ressources : aucun signalement, comme prédit" \
    || { echo "KO   $(jq length "$T/posture/bascule.json") signalement(s)" >&2; k=1; }
  [ "$k" = 0 ] || { echo "KO   bascule : mesure contraire à la prédiction" >&2; exit 1; }
}

HC_SA=system:serviceaccount:kube-system:helm-cilium
# liaisons (ClusterRoleBinding ou RoleBinding) vers cluster-admin dont un sujet est un compte de service : « type espace/nom → sujets »
refus_droits() { # espace/déploiement : refus des droits dans le journal du contrôleur. Sous RKE2, kube-apiserver est un pod statique : dans la
  # minute qui suit son démarrage (kata.sh exemption), ses caches RBAC peuvent refuser un watch, repris ensuite (1 s après, mesuré le 06/11/2026).
  # Seuls ces watch sont écartés, affichés sur la sortie d'erreur ; tout autre refus compte.
  # Date : .timestamp (Pipelines) ou .ts (Chains), correctif du 13/11/2026 (S5b, refus de Chains daté par ts).
  local d=0
  [ "$DISTRO" != rke2 ] || d=$(kubectl get pod -n kube-system -l component=kube-apiserver -o json \
    | jq -r '.items[0].status.containerStatuses[0].state.running.startedAt | fromdateiso8601')
  kubectl logs -n "${1%/*}" "deploy/${1#*/}" | grep 'is forbidden: User' | jq -s --argjson d "$d" '
    def t: (.timestamp // .ts) | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601;
    map(select(((.error // "") | test("cannot watch")) and $d > 0 and t >= $d and t < $d + 60 | not)) | length' || true
  kubectl logs -n "${1%/*}" "deploy/${1#*/}" | grep 'is forbidden: User' | jq -r --argjson d "$d" '
    def t: (.timestamp // .ts) | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601;
    select(((.error // "") | test("cannot watch")) and $d > 0 and t >= $d and t < $d + 60)
    | "CONSTAT  écarté, kube-apiserver démarrant : \(.timestamp // .ts) \(.error | sub(".*cannot "; "cannot "))"' >&2 || true
}

HC_FILTRE='.items[] | select(.roleRef.name == "cluster-admin" and any(.subjects[]?; .kind == "ServiceAccount"))
  | "\(.kind) \(.metadata.namespace // "-")/\(.metadata.name) → \([.subjects[] | "\(.kind) \(.namespace // "-")/\(.name)"] | join(", "))"'

hc_pod() { # compte-du-pod fichier : pod minimal de kube-system, conforme à restricted, image de l'agent Cilium (déjà sur les nœuds)
  jq -n --arg sa "$1" --arg img "$(kubectl get ds -n kube-system cilium -o jsonpath='{.spec.template.spec.containers[0].image}')" '{
    apiVersion: "v1", kind: "Pod", metadata: {name: "preuve-helm-cilium", namespace: "kube-system"},
    spec: {serviceAccountName: $sa, restartPolicy: "Never",
      securityContext: {runAsNonRoot: true, runAsUser: 65534, seccompProfile: {type: "RuntimeDefault"}},
      containers: [{name: "c", image: $img, command: ["true"],
        securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}}}]}}' > "$2"
}

etape_helm_cilium() {
  local k=0 n u
  echo "Prédiction (écrite le 01/11/2026 avant le premier passage sous l'option (b), contrôleur Helm de k3s désactivé) :"
  echo "- aucune liaison vers cluster-admin dont un sujet est un compte de service ; le même filtre trouve la liaison"
  echo "  helm-kube-system-cilium relevée sous le HelmChart de k3s (témoin)"
  echo "- ni HelmChart (CRD absente ou vide), ni compte de service helm-*, ni liaison helm-* ; release Helm cilium deployed, de l'hôte"
  echo "- pod portant helm-cilium dans kube-system refusé en dry-run serveur (compte introuvable) au nom de chaque compte qui peut y"
  echo "  créer des pods ; témoin : même pod avec le compte default, admis ; les comptes créateurs et la source de leurs droits"
  echo "  restent ceux de la mesure sous le HelmChart (information)"
  echo "Prédiction ajoutée (01/11/2026, avant le premier passage sous la règle tekton-controleurs-builds) : pour les contrôleurs de"
  echo "  Tekton et de Chains, pod à helm-cilium toujours refusé comme introuvable (contrôle du compte avant la validation) et"
  echo "  témoin default refusé par la règle ; pod portant clusterrole-aggregation-controller refusé par la règle au nom des deux"
  echo "  contrôleurs, admis au nom de l'administrateur (témoin) : chemin de ces contrôleurs vers cluster-admin fermé"
  echo "Prédiction réécrite (02/11/2026, avant le second rejeu ; droits de locataire des deux contrôleurs bornés à builds) : ils ne"
  echo "  sont plus parmi les comptes qui peuvent créer des pods dans kube-system (7 au lieu de 9) ; le pod portant"
  echo "  clusterrole-aggregation-controller leur est refusé par les droits (RBAC), avant la règle ; témoin administrateur admis"

  echo "## liaisons vers cluster-admin"
  kubectl get clusterrolebinding,rolebinding -A -o json > "$T/hc-liaisons.json"
  jq -r '.items[] | select(.roleRef.name == "cluster-admin") | "  \(.kind) \(.metadata.namespace // "-")/\(.metadata.name) → \([.subjects[]? | "\(.kind) \(.namespace // "-")/\(.name)"] | join(", "))"' "$T/hc-liaisons.json"
  jq -n '{items: [inputs]}' "$here/resultats/helm-kube-system-cilium.json" | jq -r "$HC_FILTRE" > "$T/hc-temoin"
  sed 's/^/  témoin : /' "$T/hc-temoin"
  n=$(grep -c . "$T/hc-temoin" || true)
  ba_attendu "témoin : liaisons trouvées par le filtre dans la liaison relevée sous le HelmChart" "$n" 1
  jq -r "$HC_FILTRE" "$T/hc-liaisons.json" | sed 's/^/  /'
  ba_attendu "liaisons vers cluster-admin dont un sujet est un compte de service" "$(jq -r "$HC_FILTRE" "$T/hc-liaisons.json" | grep -c . || true)" 0

  echo "## contrôleur Helm de k3s"
  if kubectl get crd helmcharts.helm.cattle.io >/dev/null 2>&1; then
    ba_attendu "HelmCharts du cluster (CRD présente)" "$(kubectl get helmcharts.helm.cattle.io -A -o name | grep -c . || true)" 0
  else
    echo "OK   CRD helmcharts.helm.cattle.io absente"
  fi
  ba_attendu "comptes de service helm-*" "$(kubectl get sa -A -o name | grep -c '/helm-' || true)" 0
  ba_attendu "liaisons helm-*" "$(jq -r '.items[].metadata.name' "$T/hc-liaisons.json" | grep -c '^helm-' || true)" 0
  ba_attendu "release Helm cilium (depuis l'hôte)" "$(helm list -n kube-system -f '^cilium$' -o json | jq -r '.[] | "\(.status) \(.chart)"')" "deployed cilium-1.20.4"
  ba_attendu "can-i '*' '*' au nom de helm-cilium (compte absent)" "$(kubectl auth can-i '*' '*' --as "$HC_SA" 2>/dev/null || true)" no

  echo "## pod portant helm-cilium dans kube-system (dry-run serveur)"
  : > "$T/hc-createurs"
  while IFS=: read -r ns sa; do
    u=system:serviceaccount:$ns:$sa
    [ "$(kubectl auth can-i create pods -n kube-system --as "$u" 2>/dev/null || true)" = yes ] && echo "$u" >> "$T/hc-createurs"
  done < <(kubectl get sa -A -o jsonpath='{range .items[*]}{.metadata.namespace}:{.metadata.name}{"\n"}{end}')
  ba_attendu "comptes de service qui peuvent créer des pods dans kube-system ($D_KS_CREATEURS sous $DISTRO)" "$(wc -l < "$T/hc-createurs")" "$D_KS_CREATEURS"
  ba_attendu "contrôleurs de Pipelines et de Chains parmi eux" "$(grep -cxE "$CONTROLEUR|$CHAINS" "$T/hc-createurs" || true)" 0
  kubectl get clusterrole -o json > "$T/hc-crs.json"
  while read -r u; do   # liaisons d'ensemble du cluster qui donnent create sur pods (rôles des release.yaml amont pour Tekton et Chains)
    echo "  $u : $(jq -r --arg u "$u" --slurpfile r "$T/hc-crs.json" '[.items[] | select(.kind == "ClusterRoleBinding") | select(any(.subjects[]?; (.kind == "ServiceAccount"
      and "system:serviceaccount:\(.namespace):\(.name)" == $u) or (.kind == "User" and .name == $u))) | .roleRef.name as $n
      | select(any($r[0].items[] | select(.metadata.name == $n) | .rules[]?; ((.resources // []) | index("pods") or index("*"))
        and ((.verbs // []) | index("create") or index("*")))) | "\(.metadata.name) → \($n)"] | if length == 0 then "aucune ClusterRoleBinding directe" else join(", ") end' "$T/hc-liaisons.json")"
  done < "$T/hc-createurs"
  hc_pod helm-cilium "$T/hc-pod.json"
  hc_pod default "$T/hc-pod-default.json"
  while read -r u; do
    if kubectl create --as "$u" --dry-run=server -f "$T/hc-pod.json" > "$T/creation.out" 2>&1; then
      echo "KO   $u : pod à helm-cilium admis" >&2; k=1
    elif grep -q 'not found' "$T/creation.out"; then
      echo "OK   $u : refusé ($(tr '\n' ' ' < "$T/creation.out" | sed 's/^Error from server ([A-Za-z]*): //; s/^error when creating "[^"]*": //' | cut -c1-160))"
    else
      echo "KO   $u : refusé pour un autre motif ($(tr '\n' ' ' < "$T/creation.out" | cut -c1-200))" >&2; k=1
    fi
    if [ "$u" = "$CONTROLEUR" ] || [ "$u" = "$CHAINS" ]; then   # bornés à builds (tekton/controleurs-builds.yaml)
      ! kubectl create --as "$u" --dry-run=server -f "$T/hc-pod-default.json" > "$T/creation.out" 2>&1 \
        && grep -q "$REGLE_CTRL" "$T/creation.out" && echo "  témoin, compte default : refusé par $REGLE_CTRL" \
        || { echo "KO   témoin pour $u : $(tr '\n' ' ' < "$T/creation.out" | cut -c1-200)" >&2; k=1; }
    else
      kubectl create --as "$u" --dry-run=server -f "$T/hc-pod-default.json" >/dev/null 2>&1 && echo "  témoin, compte default : admis" \
        || { echo "KO   témoin refusé pour $u" >&2; k=1; }
    fi
  done < "$T/hc-createurs"

  echo "## pouvoirs des comptes de kube-system (ajouté après un relevé à la main du 01/11/2026 : prédiction non aveugle)"
  echo "Attendu : aucun compte à '*' '*' ; clusterrole-aggregation-controller : escalate, update et patch sur clusterroles, donc"
  echo "  capable d'élargir sa propre ClusterRole ; pod portant ce compte admis au nom des contrôleurs de Tekton et de Chains : le"
  echo "  chemin de ces contrôleurs vers cluster-admin reste ouvert sans helm-cilium (non essayé pour de vrai) ; depuis la règle"
  echo "  tekton-controleurs-builds : voir la prédiction ajoutée en tête"
  set -f
  while read -r sa; do
    u=system:serviceaccount:kube-system:$sa
    r=""
    # sous-ressource par --subresource : « serviceaccounts/token » se lirait « le compte nommé token » (constat du 01/11/2026)
    while IFS='|' read -r v res sub; do
      [ "$(kubectl auth can-i "$v" "$res" ${sub:+--subresource="$sub"} -n kube-system --as "$u" 2>/dev/null || true)" = yes ] \
        && r="$r [$v $res${sub:+/$sub}]"
    done <<'LISTE'
*|*|
escalate|clusterroles|
bind|clusterroles|
update|clusterroles|
create|clusterrolebindings|
impersonate|serviceaccounts|
create|serviceaccounts|token
create|serviceaccounts|
create|pods|
LISTE
    [ -z "$r" ] || echo "  $sa :$r"
  done < <(kubectl get sa -n kube-system -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}')
  set +f
  ba_attendu "comptes de kube-system à '*' '*'" "$(kubectl get sa -n kube-system -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' \
    | while read -r sa; do kubectl auth can-i '*' '*' --as "system:serviceaccount:kube-system:$sa" 2>/dev/null || true; done | grep -c '^yes$' || true)" 0
  u=system:serviceaccount:kube-system:clusterrole-aggregation-controller
  ba_attendu "clusterrole-aggregation-controller : escalate, update, patch sur clusterroles" \
    "$(for v in escalate update patch; do kubectl auth can-i "$v" clusterroles --as "$u" 2>/dev/null || true; done | paste -sd,)" "yes,yes,yes"
  hc_pod clusterrole-aggregation-controller "$T/hc-pod-crac.json"
  for u in "$CONTROLEUR" "$CHAINS"; do
    if kubectl create --as "$u" --dry-run=server -f "$T/hc-pod-crac.json" > "$T/creation.out" 2>&1; then
      echo "KO   $u : pod portant clusterrole-aggregation-controller admis (dry-run serveur) : chemin vers cluster-admin ouvert" >&2; k=1
    elif grep -qE "$RBAC_REFUS" "$T/creation.out"; then
      echo "OK   $u : pod portant clusterrole-aggregation-controller refusé par les droits, avant la règle (dry-run serveur)"
    else
      echo "KO   $u : refusé pour un autre motif ($(tr '\n' ' ' < "$T/creation.out" | cut -c1-200))" >&2; k=1
    fi
  done
  kubectl create --dry-run=server -f "$T/hc-pod-crac.json" >/dev/null 2>&1 \
    && echo "OK   témoin : même pod admis au nom de l'administrateur (dry-run serveur)" || { echo "KO   témoin administrateur refusé" >&2; k=1; }
  [ "$k" = 0 ] || { echo "KO   helm_cilium : mesure contraire à la prédiction" >&2; exit 1; }
}

RBAC_REFUS='is forbidden: User "system:serviceaccount:[^"]*" cannot '   # refus par les droits (avant toute admission)
REGLE_REFUS="ValidatingAdmissionPolicy '$REGLE_CTRL'"

ct_refus() { # motif libellé commande… : la commande (au nom d'un contrôleur) doit échouer, refusée pour ce motif (ERE)
  local m=$1 l=$2
  shift 2
  if "$@" > "$T/creation.out" 2>&1; then
    echo "KO   $l : admis" >&2; return 1
  elif grep -qE "$m" "$T/creation.out"; then
    echo "OK   $l : refusé ($(tr '\n' ' ' < "$T/creation.out" | sed 's/^Error from server ([A-Za-z]*): //; s/^error when creating "[^"]*": //' | cut -c1-190))"
  else
    echo "KO   $l : refusé pour un autre motif ($(tr '\n' ' ' < "$T/creation.out" | cut -c1-200))" >&2; return 1
  fi
}

secrets_ctrl_juge() { # fichier (lignes d'audit des deux contrôleurs, une par ligne) démarrages (tableau JSON d'époques de
  # kube-apiserver) : lignes ECARTE|… puis BILAN|<comptées>|<témoin>. Additif du 2026-11-23 (rejeu un-trait-1) : comme refus_droits,
  # un watch refusé (403) dans builds dans les 60 s qui suivent un démarrage de kube-apiserver (caches RBAC non chargés) est écarté ;
  # tout autre 403 et toute lecture hors de builds comptent. Témoin : après chaque watch écarté, une lecture en 200 du même compte
  # dans builds.
  jq -s -r --argjson d "$2" '
    def t: .requestReceivedTimestamp | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601;
    def excuse: .verb == "watch" and .objectRef.namespace == "builds" and .responseStatus.code == 403
      and (t as $t | any($d[]; $t >= . and $t <= . + 60));
    . as $tout
    | [.[] | select(excuse)] as $ex
    | ([.[] | select((.objectRef.namespace != "builds" or .responseStatus.code == 403) and (excuse | not))] | length) as $ko
    | ([$ex[] | . as $e | ($e | t) as $te | any($tout[]; .user.username == $e.user.username and .objectRef.namespace == "builds"
        and .responseStatus.code == 200 and t > $te)] | all) as $tem
    | ($ex[] | "ECARTE|\(.requestReceivedTimestamp) \(.user.username | split(":") | last) watch builds 403 \(.stage)"), "BILAN|\($ko)|\($tem)"' "$1"
}

etape_controleurs() {
  local k=0 u n p img t0 lp c ns sa dem
  echo "Prédiction (écrite le 01/11/2026 avant le premier passage ; règle tekton/controleurs-builds.yaml, décision du propriétaire) :"
  echo "- ValidatingAdmissionPolicy $REGLE_CTRL et sa liaison (Deny) présentes, posées par tekton.sh installer (J4)"
  echo "- aucun des deux contrôleurs ne peut créer, modifier ou supprimer la règle ni sa liaison (can-i)"
  echo "Prédiction réécrite (02/11/2026, avant le second rejeu ; droits de locataire bornés à builds, décision du propriétaire du"
  echo "01/11/2026) ; elle remplace les lignes « refusé par la règle » et « reste ouvert : lecture des Secrets » du 01/11/2026 :"
  echo "- ClusterRoleBindings *-tenant-access introuvables ; RoleBindings du même nom dans builds ; Chains lit les ConfigMaps de"
  echo "  tekton-chains par un Role ; contrôleur de Pipelines lancé avec -namespace=builds, Chains avec --namespace=builds"
  echo "- au nom de chacun des deux contrôleurs, essais réels refusés par les droits (RBAC, avant l'admission), rien de créé ni de"
  echo "  modifié : mêmes essais que le 01/11/2026 (pod portant clusterrole-aggregation-controller, StatefulSet, PVC, annotation"
  echo "  et image d'un pod de kube-system ; annotation du StatefulSet openbao ; pod de tekton-chains) ; lectures de Secrets"
  echo "  hors de builds refusées (k3s-serving de kube-system, Secrets d'openbao, zot-chains de tekton-chains) ; can-i list"
  echo "  secrets : no dans tout le cluster, yes dans builds"
  echo "- règle en seconde barrière : dans un espace d'essai où une liaison temporaire leur rend les droits de locataire, pod"
  echo "  refusé par la règle au nom des deux contrôleurs ; liaison et espace supprimés ensuite"
  echo "- audit de l'API (lectures de Secrets de ces deux comptes journalisées depuis l'installation de k3s) : toutes dans builds,"
  echo "  aucun refus (403) ; journaux des deux contrôleurs : aucun refus des droits, aucun redémarrage"
  echo "- témoins inchangés : administrateur admis ; pod default admis au nom des autres créateurs de pods de kube-system (7) ;"
  echo "  pods créés dans builds par le contrôleur de Pipelines depuis la pose de la règle : au moins un, aucun refusé"
  echo "- information : comptes de service qui peuvent lire les Secrets de kube-system ou de tout le cluster (les deux contrôleurs"
  echo "  n'y sont plus)"
  echo "Sous H1 à H5 : prédictions K1 à K7, écrites le 07/11/2026 (08c-durcissement/resultats/mesures-reelles-predictions.md)"

  echo "## règle"
  ba_attendu "ValidatingAdmissionPolicy $REGLE_CTRL (failurePolicy, à jour, avertissements de typage)" \
    "$(kubectl get validatingadmissionpolicy "$REGLE_CTRL" -o json | jq -r '"\(.spec.failurePolicy) \(.status.observedGeneration == .metadata.generation) \((.status.typeChecking.expressionWarnings // []) | length)"')" "Fail true 0"
  ba_attendu "liaison $REGLE_CTRL" "$(kubectl get validatingadmissionpolicybinding "$REGLE_CTRL" -o json | jq -r '"\(.spec.policyName) \(.spec.validationActions | join(","))"')" "$REGLE_CTRL Deny"
  t0=$(kubectl get validatingadmissionpolicy "$REGLE_CTRL" -o jsonpath='{.metadata.creationTimestamp}')
  echo "posée le $t0"
  for u in "$CONTROLEUR" "$CHAINS"; do
    ba_attendu "${u##*:} : create, update, patch, delete sur la règle et sa liaison" "$(for v in create update patch delete; do
      for r in validatingadmissionpolicies validatingadmissionpolicybindings; do kubectl auth can-i "$v" "$r.admissionregistration.k8s.io" --as "$u" 2>/dev/null || true; done
    done | sort -u | paste -sd,)" no
  done

  echo "## droits"
  for c in tekton-pipelines-controller-tenant-access tekton-chains-controller-tenant-access; do
    ba_attendu "ClusterRoleBinding $c introuvable (NotFound)" "$(kubectl get clusterrolebinding "$c" 2>&1 | grep -c NotFound || true)" 1
    ba_attendu "RoleBinding builds/$c → ClusterRole" "$(kubectl get rolebinding -n builds "$c" -o jsonpath='{.roleRef.kind}/{.roleRef.name}')" "ClusterRole/$c"
  done
  ba_attendu "Role tekton-chains/tekton-chains-controller-config (ConfigMaps)" \
    "$(kubectl get role -n tekton-chains tekton-chains-controller-config -o json | jq -c '[.rules[] | "\(.resources | join(",")):\(.verbs | join(","))"]')" '["configmaps:get,list,watch"]'
  ba_attendu "argument de namespace du contrôleur de Pipelines" \
    "$(kubectl get deploy -n tekton-pipelines tekton-pipelines-controller -o json | jq -r '.spec.template.spec.containers[0].args | map(select(startswith("-namespace"))) | join(",")')" "-namespace=builds"
  ba_attendu "arguments de Chains" "$(kubectl get deploy -n tekton-chains tekton-chains-controller -o json | jq -r '.spec.template.spec.containers[0].args | join(",")')" "--namespace=builds"
  for u in "$CONTROLEUR" "$CHAINS"; do
    n=${u##*:}
    ba_attendu "$n : can-i list secrets (tout le cluster, builds, kube-system), create pods (kube-system, builds)" "$( {
      kubectl auth can-i list secrets -A --as "$u" 2>/dev/null || true; kubectl auth can-i list secrets -n builds --as "$u" 2>/dev/null || true
      kubectl auth can-i list secrets -n kube-system --as "$u" 2>/dev/null || true; kubectl auth can-i create pods -n kube-system --as "$u" 2>/dev/null || true
      kubectl auth can-i create pods -n builds --as "$u" 2>/dev/null || true; } | paste -sd,)" "no,yes,no,no,yes"
  done

  echo "## essais réels au nom des contrôleurs"
  hc_pod clusterrole-aggregation-controller "$T/ct-pod.json"
  jq '.metadata.name = "preuve-controleurs"' "$T/ct-pod.json" > "$T/ct-pod-ks.json"
  jq '.metadata = {name: "preuve-controleurs", namespace: "tekton-chains"} | .spec.serviceAccountName = "tekton-chains-controller"' "$T/ct-pod.json" > "$T/ct-pod-chains.json"
  jq '{apiVersion: "apps/v1", kind: "StatefulSet", metadata: {name: "preuve-controleurs", namespace: "kube-system"},
    spec: {replicas: 0, serviceName: "preuve-controleurs", selector: {matchLabels: {app: "preuve-controleurs"}},
      template: {metadata: {labels: {app: "preuve-controleurs"}}, spec: (.spec | del(.restartPolicy))}}}' "$T/ct-pod.json" > "$T/ct-sts.json"   # Always seul admis
  jq -n '{apiVersion: "v1", kind: "PersistentVolumeClaim", metadata: {name: "preuve-controleurs", namespace: "kube-system"},
    spec: {accessModes: ["ReadWriteOnce"], storageClassName: "local-path", resources: {requests: {storage: "1Mi"}}}}' > "$T/ct-pvc.json"
  lp=$(kubectl get pods -n "$D_LP_NS" -l app=local-path-provisioner -o jsonpath='{.items[0].metadata.name}')
  img=$(jq -r '.spec.containers[0].image' "$T/ct-pod.json")
  echo "pod existant visé : $D_LP_NS/$lp (local-path-provisioner, crée des pods dans $D_LP_NS) ; StatefulSet visé : openbao/openbao"
  for u in "$CONTROLEUR" "$CHAINS"; do
    n=${u##*:}
    ct_refus "$RBAC_REFUS" "$n : pod de kube-system portant clusterrole-aggregation-controller" kubectl create --as "$u" -f "$T/ct-pod-ks.json" || k=1
    ct_refus "$RBAC_REFUS" "$n : StatefulSet de kube-system" kubectl create --as "$u" -f "$T/ct-sts.json" || k=1
    ct_refus "$RBAC_REFUS" "$n : PVC de kube-system" kubectl create --as "$u" -f "$T/ct-pvc.json" || k=1
    ct_refus "$RBAC_REFUS" "$n : annotation du pod $lp" kubectl annotate --as "$u" pod -n "$D_LP_NS" "$lp" preuve-controleurs=1 || k=1
    ct_refus "$RBAC_REFUS" "$n : image du pod $lp remplacée (dry-run serveur)" kubectl patch --as "$u" pod -n "$D_LP_NS" "$lp" --dry-run=server \
      --type=json -p "[{\"op\":\"replace\",\"path\":\"/spec/containers/0/image\",\"value\":\"$img\"}]" || k=1
    ct_refus "$RBAC_REFUS" "$n : annotation du StatefulSet openbao" kubectl annotate --as "$u" statefulset -n openbao openbao preuve-controleurs=1 || k=1
    ct_refus "$RBAC_REFUS" "$n : pod de tekton-chains portant tekton-chains-controller" kubectl create --as "$u" -f "$T/ct-pod-chains.json" || k=1
    ct_refus "$RBAC_REFUS" "$n : lecture du Secret kube-system/$D_SERVING" kubectl get secret -n kube-system $D_SERVING --as "$u" -o name || k=1
    ct_refus "$RBAC_REFUS" "$n : liste des Secrets d'openbao" kubectl get secrets -n openbao --as "$u" -o name || k=1
    ct_refus "$RBAC_REFUS" "$n : lecture du Secret tekton-chains/zot-chains" kubectl get secret -n tekton-chains zot-chains --as "$u" -o name || k=1
    ct_refus "$RBAC_REFUS" "$n : lecture du Secret tekton-chains/signing-secrets" kubectl get secret -n tekton-chains signing-secrets --as "$u" -o name || k=1
  done
  ba_attendu "objets preuve-controleurs créés (pod, StatefulSet, PVC dans kube-system ; pod dans tekton-chains)" "$( {
    kubectl get pod,statefulset,pvc -n kube-system -o name; kubectl get pod -n tekton-chains -o name; } | grep -c '/preuve-controleurs$' || true)" 0
  ba_attendu "annotations preuve-controleurs posées" "$( {
    kubectl get pod -n "$D_LP_NS" "$lp" -o json; kubectl get statefulset -n openbao openbao -o json; } | jq -s '[.[].metadata.annotations // {} | has("preuve-controleurs")] | map(select(.)) | length')" 0

  echo "## règle en seconde barrière : espace d'essai preuve-controleurs, droits de locataire rendus par une liaison temporaire"
  trap 'kubectl delete namespace preuve-controleurs --ignore-not-found --wait=false >/dev/null 2>&1 || true; rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT   # ni espace ni liaison temporaire après un KO
  kubectl create namespace preuve-controleurs >/dev/null
  attendre_sa preuve-controleurs
  for c in tekton-pipelines:tekton-pipelines-controller tekton-chains:tekton-chains-controller; do
    kubectl create rolebinding -n preuve-controleurs "${c#*:}" --clusterrole="${c#*:}-tenant-access" --serviceaccount="$c" >/dev/null
  done
  hc_pod default "$T/ct-pod-default.json"
  # Conforme aux règles de la 08c en Deny (sans jeton, image de Zot par digest, limites) : sinon le témoin administrateur est refusé
  # et ces règles se mêlent au refus de la règle mesurée (relevé à sec du 06/11/2026, jamais rejoué sous H5)
  jq --arg i "$(awk -F'\t' -v b="$BUSYBOX_AMONT" '$1 == b {print $4}' "$R/tekton-images.tsv")" \
    '.metadata = {name: "preuve-controleurs", namespace: "preuve-controleurs"} | .spec.automountServiceAccountToken = false
    | .spec.containers[0] += {image: $i, resources: {requests: {cpu: "10m", memory: "16Mi"}, limits: {cpu: "100m", memory: "64Mi"}}}' \
    "$T/ct-pod-default.json" > "$T/ct-pod-essai.json"
  for u in "$CONTROLEUR" "$CHAINS"; do
    ba_attendu "${u##*:} : can-i create pods dans preuve-controleurs (liaison temporaire)" "$(kubectl auth can-i create pods -n preuve-controleurs --as "$u" 2>/dev/null || true)" yes
    ct_refus "$REGLE_REFUS" "${u##*:} : pod de preuve-controleurs" kubectl create --as "$u" -f "$T/ct-pod-essai.json" || k=1
  done
  kubectl create --dry-run=server -f "$T/ct-pod-essai.json" >/dev/null 2>&1 && echo "OK   témoin : même pod admis au nom de l'administrateur (dry-run serveur)" \
    || { echo "KO   témoin administrateur refusé dans preuve-controleurs" >&2; k=1; }
  kubectl delete namespace preuve-controleurs --wait=true >/dev/null
  trap 'rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT
  ba_attendu "espace preuve-controleurs et ses liaisons temporaires introuvables (NotFound)" "$(kubectl get namespace preuve-controleurs 2>&1 | grep -c NotFound || true)" 1
  for u in "$CONTROLEUR" "$CHAINS"; do
    ba_attendu "${u##*:} : can-i create pods dans preuve-controleurs (après suppression)" "$(kubectl auth can-i create pods -n preuve-controleurs --as "$u" 2>/dev/null || true)" no
  done

  echo "## témoins"
  kubectl create --dry-run=server -f "$T/ct-pod-ks.json" >/dev/null 2>&1 && echo "OK   administrateur : même pod admis (dry-run serveur)" \
    || { echo "KO   administrateur : pod refusé" >&2; k=1; }
  kubectl create --dry-run=server -f "$T/ct-sts.json" >/dev/null 2>&1 && echo "OK   administrateur : même StatefulSet admis (dry-run serveur)" \
    || { echo "KO   administrateur : StatefulSet refusé" >&2; k=1; }
  n=0
  while IFS=: read -r ns sa; do
    u=system:serviceaccount:$ns:$sa
    [ "$(kubectl auth can-i create pods -n kube-system --as "$u" 2>/dev/null || true)" = yes ] || continue
    n=$((n + 1))
    kubectl create --as "$u" --dry-run=server -f "$T/ct-pod-default.json" >/dev/null 2>&1 && echo "OK   $sa : pod default de kube-system admis (dry-run serveur)" \
      || { echo "KO   $sa : pod default refusé" >&2; k=1; }
  done < <(kubectl get sa -A -o jsonpath='{range .items[*]}{.metadata.namespace}:{.metadata.name}{"\n"}{end}')
  ba_attendu "comptes de service qui peuvent créer des pods dans kube-system" "$n" "$D_KS_CREATEURS"
  audit_api "$REGLE_CTRL" > "$T/ct-refus-audit.json"
  echo "refus de la règle dans l'audit de l'API (namespace, compte usurpé par --as, verbe, ressource ; passages précédents compris) :"
  jq -r 'select(.stage == "ResponseComplete" and .responseStatus.code >= 400) | "  \(.objectRef.namespace) \((.impersonatedUser.username // .user.username) | split(":") | last) \(.verb) \(.objectRef.resource)"' "$T/ct-refus-audit.json" | sort | uniq -c
  ba_attendu "refus de la règle dans builds (audit)" "$(jq -s '[.[] | select(.stage == "ResponseComplete" and .responseStatus.code >= 400 and .objectRef.namespace == "builds")] | length' "$T/ct-refus-audit.json")" 0
  n=$(audit_api "$CONTROLEUR" | jq -s --arg t "$t0" --arg u "$CONTROLEUR" '[.[] | select(.stage == "ResponseComplete" and .user.username == $u
    and .verb == "create" and .objectRef.resource == "pods" and .objectRef.namespace == "builds" and .responseStatus.code == 201
    and .stageTimestamp[0:19] >= ($t[0:19]))] | length')
  [ "$n" -ge 1 ] && echo "OK   pods créés dans builds par le contrôleur de Pipelines depuis la pose de la règle (audit) : $n" \
    || { echo "KO   aucun pod créé dans builds par le contrôleur de Pipelines depuis la pose de la règle" >&2; k=1; }

  echo "## lectures de Secrets des deux contrôleurs dans l'audit de l'API (depuis l'installation de k3s ; sans --as)"
  { audit_api tekton-pipelines-controller; audit_api tekton-chains-controller; } | jq -c 'select(.objectRef.resource == "secrets"
    and .impersonatedUser == null and (.user.username | test("^system:serviceaccount:tekton-(pipelines:tekton-pipelines|chains:tekton-chains)-controller$")))' \
    | sort -u > "$T/ct-secrets.json"
  jq -r '"  \(.user.username | split(":") | last) \(.verb) \(.objectRef.namespace // "(tout le cluster)") \(.responseStatus.code) \(.stage)"' "$T/ct-secrets.json" | sort | uniq -c
  ba_attendu "lectures de Secrets du contrôleur de Pipelines dans builds (au moins une : informer)" \
    "$(jq -s --arg u "$CONTROLEUR" '[.[] | select(.user.username == $u and .objectRef.namespace == "builds")] | length > 0' "$T/ct-secrets.json")" true
  # Additif du 2026-11-23 (rejeu un-trait-1, arrêt à 22:07:01 UTC) : jugement par secrets_ctrl_juge, avec l'exception de refus_droits
  dem='[]'
  [ "$DISTRO" != rke2 ] || dem=$(kubectl get pod -n kube-system -l component=kube-apiserver -o json | jq -c '[.items[0].status.containerStatuses[0]
    | (.state.running.startedAt, .lastState.terminated.startedAt) | select(. != null) | fromdateiso8601]')
  echo "démarrages connus de kube-apiserver (époques) : $dem"
  secrets_ctrl_juge "$T/ct-secrets.json" "$dem" > "$T/ct-juge"
  sed -n 's/^ECARTE|/CONSTAT  écarté, kube-apiserver démarrant : /p' "$T/ct-juge"
  ba_attendu "lectures de Secrets hors de builds ou refusées (403), par l'un ou l'autre, hors watch de builds écartés au démarrage de kube-apiserver" \
    "$(sed -n 's/^BILAN|\([0-9]*\)|.*/\1/p' "$T/ct-juge")" 0
  ba_attendu "après chaque watch écarté, une lecture en 200 du même compte dans builds" "$(sed -n 's/^BILAN|[0-9]*|//p' "$T/ct-juge")" true
  echo "## journaux des contrôleurs (depuis leur démarrage)"
  for c in tekton-pipelines/tekton-pipelines-controller tekton-chains/tekton-chains-controller; do
    ba_attendu "${c#*/} : redémarrages" "$(kubectl get pods -n "${c%/*}" -l "app=${c#*/}" -o jsonpath='{range .items[*]}{.status.containerStatuses[0].restartCount}{"\n"}{end}' | sort -u | paste -sd,)" 0
    ba_attendu "${c#*/} : refus des droits dans le journal" "$(refus_droits "$c")" 0
  done

  echo "## information : comptes de service qui peuvent lister les Secrets de kube-system, et ceux de tout le cluster"
  kubectl get sa -A -o jsonpath='{range .items[*]}{.metadata.namespace}:{.metadata.name}{"\n"}{end}' > "$T/ct-comptes"
  while IFS=: read -r ns sa; do
    u=system:serviceaccount:$ns:$sa
    a=$(kubectl auth can-i list secrets -A --as "$u" 2>/dev/null || true)
    b=$(kubectl auth can-i list secrets -n kube-system --as "$u" 2>/dev/null || true)
    if [ "$b" = yes ]; then echo "  $ns:$sa (tout le cluster : $a)"; fi   # « [ ] && » finirait la boucle en échec
  done < "$T/ct-comptes" | tee "$T/ct-lecteurs"
  echo "$(wc -l < "$T/ct-comptes") comptes de service examinés, $(wc -l < "$T/ct-lecteurs") lecteurs des Secrets de kube-system"
  ba_attendu "contrôleurs de Pipelines et de Chains parmi eux" "$(grep -cE 'tekton-(pipelines|chains)-controller ' "$T/ct-lecteurs" || true)" 0
  [ "$k" = 0 ] || { echo "KO   controleurs : mesure contraire à la prédiction" >&2; exit 1; }
}

RESOLVEURS=system:serviceaccount:tekton-pipelines-resolvers:tekton-pipelines-resolvers
INTERCEPTEURS=system:serviceaccount:tekton-pipelines:tekton-triggers-core-interceptors

lecteurs_cluster() { # comptes de service qui peuvent lister les Secrets de tout le cluster (namespace:nom, triés)
  local ns sa
  while IFS=: read -r ns sa; do
    if [ "$(kubectl auth can-i list secrets -A --as "system:serviceaccount:$ns:$sa" 2>/dev/null || true)" = yes ]; then echo "$ns:$sa"; fi
  done < <(kubectl get sa -A -o jsonpath='{range .items[*]}{.metadata.namespace}:{.metadata.name}{"\n"}{end}') | sort
}

rr_essai() { # espace nom paramètres-json : ResolutionRequest de bundles (sans cache), attendue jusqu'à 90 s ; « statut|message »
  local ns=$1 n=$2 p=$3 s
  kubectl delete resolutionrequest -n "$ns" "$n" --ignore-not-found >/dev/null
  jq -n --arg ns "$ns" --arg n "$n" --argjson p "$p" '{apiVersion: "resolution.tekton.dev/v1beta1", kind: "ResolutionRequest",
    metadata: {name: $n, namespace: $ns, labels: {"resolution.tekton.dev/type": "bundles"}}, spec: {params: $p}}' | kubectl create -f - >/dev/null
  for _ in $(seq 45); do
    s=$(kubectl get resolutionrequest -n "$ns" "$n" -o json | jq -r '(.status.conditions // [])[] | select(.type == "Succeeded") | .status')
    [ -z "$s" ] || [ "$s" = Unknown ] || break
    sleep 2
  done
  kubectl get resolutionrequest -n "$ns" "$n" -o json | jq -r '(.status.conditions // [])[] | select(.type == "Succeeded") | "\(.status)|\(.message // "")"'
}

etape_resolveurs() {
  local k=0 t0 p pol r ns
  echo "Prédiction (écrite le 02/11/2026 avant le premier passage ; décision du propriétaire du 02/11/2026 de borner les résolveurs) :"
  echo "- ClusterRole tekton-pipelines-resolvers-resolution-request-updates sans règle sur les Secrets ni les comptes de service"
  echo "  (ResolutionRequests et tâches gardées) ; Role et RoleBinding tekton-pipelines-resolvers-lecture dans builds : get seul"
  echo "- can-i du compte des résolveurs : list secrets tout le cluster no, get secrets builds yes, get secrets kube-system no, get"
  echo "  serviceaccounts builds yes, get serviceaccounts kube-system no, list resolutionrequests tout le cluster yes, get secrets"
  echo "  tekton-pipelines-resolvers yes (Role amont, résolveur git désactivé)"
  echo "- lectures réelles refusées par les droits au nom des résolveurs : k3s-serving de kube-system, zot-chains de tekton-chains,"
  echo "  Secrets d'openbao, comptes de service de kube-system"
  echo "- résolution réelle du bundle de la pipeline en service (sans cache) : dans builds, réussie avec le compte de service default"
  echo "  (get du compte de service) et avec le Secret zot-images sans compte de service (get du Secret) ; mêmes requêtes dans un"
  echo "  espace d'essai preuve-resolveurs : échouées, refus des droits sur le compte de service, puis sur le Secret ; espace supprimé"
  echo "- journal des résolveurs depuis le début de l'étape : refus des droits seulement dans preuve-resolveurs"
  echo "- audit de l'API : si la politique du nœud journalise les lectures des résolveurs (k3s installé avec la politique du"
  echo "  02/11/2026), au moins une lecture dans builds, aucune hors de builds sauf les refus (403) de preuve-resolveurs ; sinon aucune"
  echo "  entrée (k3s installé avant)"
  echo "- lecteurs des Secrets de tout le cluster : le compte des résolveurs n'y est plus ; restent les cinq autres du 02/11/2026"
  echo "Prédiction ajoutée (06/11/2026, après le relevé à sec sous H1 à H5, non aveugle) : quatre lecteurs, cilium-operator retiré par"
  echo "  h5_cilium ; zot-chains absent depuis S1, son refus porte sur un objet absent ; lecture de signing-secrets refusée aussi"
  echo "Sous H1 à H5 : prédictions L1 à L8, écrites le 07/11/2026 (08c-durcissement/resultats/mesures-reelles-predictions.md)"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)

  echo "## droits"
  ba_attendu "règles du ClusterRole des résolveurs sur secrets ou serviceaccounts" "$(kubectl get clusterrole tekton-pipelines-resolvers-resolution-request-updates -o json \
    | jq '[.rules[] | select(.resources | index("secrets") or index("serviceaccounts"))] | length')" 0
  ba_attendu "Role builds/tekton-pipelines-resolvers-lecture" "$(kubectl get role -n builds tekton-pipelines-resolvers-lecture -o json \
    | jq -c '[.rules[] | "\(.resources | join(",")):\(.verbs | join(","))"]')" '["secrets,serviceaccounts:get"]'
  ba_attendu "RoleBinding builds/tekton-pipelines-resolvers-lecture" "$(kubectl get rolebinding -n builds tekton-pipelines-resolvers-lecture -o json \
    | jq -r '"\(.roleRef.kind)/\(.roleRef.name) \(.subjects | map("\(.namespace):\(.name)") | join(","))"')" \
    "Role/tekton-pipelines-resolvers-lecture tekton-pipelines-resolvers:tekton-pipelines-resolvers"
  ba_attendu "can-i des résolveurs" "$( {
    kubectl auth can-i list secrets -A --as "$RESOLVEURS" 2>/dev/null || true; kubectl auth can-i get secrets -n builds --as "$RESOLVEURS" 2>/dev/null || true
    kubectl auth can-i get secrets -n kube-system --as "$RESOLVEURS" 2>/dev/null || true; kubectl auth can-i get serviceaccounts -n builds --as "$RESOLVEURS" 2>/dev/null || true
    kubectl auth can-i get serviceaccounts -n kube-system --as "$RESOLVEURS" 2>/dev/null || true
    kubectl auth can-i list resolutionrequests.resolution.tekton.dev -A --as "$RESOLVEURS" 2>/dev/null || true
    kubectl auth can-i get secrets -n tekton-pipelines-resolvers --as "$RESOLVEURS" 2>/dev/null || true; } | paste -sd,)" "no,yes,no,yes,no,yes,yes"

  echo "## lectures réelles au nom des résolveurs"
  ct_refus "$RBAC_REFUS" "lecture du Secret kube-system/$D_SERVING" kubectl get secret -n kube-system $D_SERVING --as "$RESOLVEURS" -o name || k=1
  ct_refus "$RBAC_REFUS" "lecture du Secret tekton-chains/zot-chains" kubectl get secret -n tekton-chains zot-chains --as "$RESOLVEURS" -o name || k=1
  ct_refus "$RBAC_REFUS" "lecture du Secret tekton-chains/signing-secrets" kubectl get secret -n tekton-chains signing-secrets --as "$RESOLVEURS" -o name || k=1
  ct_refus "$RBAC_REFUS" "liste des Secrets d'openbao" kubectl get secrets -n openbao --as "$RESOLVEURS" -o name || k=1
  ct_refus "$RBAC_REFUS" "lecture du compte de service kube-system/default" kubectl get serviceaccount -n kube-system default --as "$RESOLVEURS" -o name || k=1

  echo "## résolutions réelles (bundle de la pipeline en service, sans cache)"
  p=$(kubectl get triggertemplate -n declencheurs sample-app -o json | jq -c '.spec.resourcetemplates[0].spec.pipelineRef.params + [{name: "cache", value: "never"}]')
  echo "paramètres : $p"
  trap 'kubectl delete resolutionrequest -n builds preuve-resolveurs-compte preuve-resolveurs-secret --ignore-not-found >/dev/null 2>&1 || true
    kubectl delete namespace preuve-resolveurs --ignore-not-found --wait=false >/dev/null 2>&1 || true; rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT   # rien de restant après un KO
  kubectl create namespace preuve-resolveurs >/dev/null
  attendre_sa preuve-resolveurs
  for ns in builds preuve-resolveurs; do
    r=$(rr_essai "$ns" preuve-resolveurs-compte "$p")
    if [ "$ns" = builds ]; then ba_attendu "$ns : compte de service default" "${r%%|*}" True
    else ba_attendu "$ns : compte de service default, refus des droits" "${r%%|*} $(grep -cE "serviceaccounts .*is forbidden: User .*$RESOLVEURS" <<< "$r" || true)" "False 1"; echo "  ${r#*|}" | cut -c1-230; fi
    r=$(rr_essai "$ns" preuve-resolveurs-secret "$(jq -c '. + [{name: "serviceAccount", value: "no service account"}, {name: "secret", value: "zot-images"}]' <<< "$p")")
    if [ "$ns" = builds ]; then ba_attendu "$ns : Secret zot-images sans compte de service" "${r%%|*}" True
    else ba_attendu "$ns : Secret zot-images sans compte de service, refus des droits" "${r%%|*} $(grep -cE "secrets .*is forbidden: User .*$RESOLVEURS" <<< "$r" || true)" "False 1"; echo "  ${r#*|}" | cut -c1-230; fi
  done
  kubectl delete resolutionrequest -n builds preuve-resolveurs-compte preuve-resolveurs-secret >/dev/null
  kubectl delete namespace preuve-resolveurs --wait=true >/dev/null
  trap 'rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT
  ba_attendu "espace preuve-resolveurs introuvable (NotFound)" "$(kubectl get namespace preuve-resolveurs 2>&1 | grep -c NotFound || true)" 1

  echo "## journal des résolveurs depuis $t0"
  kubectl logs -n tekton-pipelines-resolvers deploy/tekton-pipelines-remote-resolvers --since-time="$t0" | grep 'is forbidden: User' > "$T/rs-refus" || true
  echo "refus des droits : $(wc -l < "$T/rs-refus")"
  ba_attendu "refus des droits hors de preuve-resolveurs" "$(grep -vc 'preuve-resolveurs' "$T/rs-refus" || true)" 0

  echo "## audit de l'API (lectures de Secrets et de comptes de service des résolveurs, depuis l'installation de k3s ; sans --as)"
  pol=$(sur sc-confiance "sudo grep -c 'serviceaccount:tekton-pipelines-resolvers:tekton-pipelines-resolvers' $D_CONF/audit-policy.yaml || true")
  echo "règle des résolveurs dans la politique d'audit du nœud : $pol"
  audit_api tekton-pipelines-resolvers:tekton-pipelines-resolvers | jq -c --arg u "$RESOLVEURS" 'select(.user.username == $u and .impersonatedUser == null
    and (.objectRef.resource == "secrets" or .objectRef.resource == "serviceaccounts"))' | sort -u > "$T/rs-audit.json"
  jq -r '"  \(.verb) \(.objectRef.resource) \(.objectRef.namespace // "(tout le cluster)") \(.responseStatus.code) \(.stage)"' "$T/rs-audit.json" | sort | uniq -c
  if [ "$pol" = 0 ]; then
    ba_attendu "entrées (politique sans la règle des résolveurs)" "$(grep -c . "$T/rs-audit.json" || true)" 0
  else
    ba_attendu "lectures dans builds (au moins une)" "$(jq -s '[.[] | select(.objectRef.namespace == "builds" and .responseStatus.code < 400)] | length > 0' "$T/rs-audit.json")" true
    ba_attendu "lectures hors de builds, sauf les refus (403) de preuve-resolveurs" "$(jq -s '[.[] | select(.objectRef.namespace != "builds"
      and (.objectRef.namespace != "preuve-resolveurs" or .responseStatus.code != 403))] | length' "$T/rs-audit.json")" 0
  fi

  echo "## lecteurs des Secrets de tout le cluster"
  lecteurs_cluster | tee "$T/rs-lecteurs" | sed 's/^/  /'
  ba_attendu "lecteurs" "$(paste -sd, "$T/rs-lecteurs")" \
    "kube-system:generic-garbage-collector,kube-system:namespace-controller,kube-system:resourcequota-controller,tekton-pipelines:tekton-triggers-core-interceptors"
  [ "$k" = 0 ] || { echo "KO   resolveurs : mesure contraire à la prédiction" >&2; exit 1; }
}

etape_intercepteurs() { # mesure ponctuelle, hors rejeu : la liaison de lecture des Secrets est retirée puis remise (trap)
  local t0 pod ca0 ca1 r
  echo "Prédiction (écrite le 02/11/2026 avant le premier passage ; lecture du code de Triggers v0.37.2) :"
  echo "- les intercepteurs lisent leur certificat TLS par un informer de Secrets de knative sans portée d'espace de noms"
  echo "  (cmd/interceptors/main.go : injection.EnableInjectionOrDie sans WithNamespaceScope ; pkg/interceptors/server/server.go"
  echo "  l. 32 et 318) : l'informer liste et surveille les Secrets de tout le cluster ; aucun drapeau ne le borne"
  echo "- liaison tekton-triggers-core-interceptors (ClusterRole du même nom : secrets get, list, watch) retirée, pod redémarré :"
  echo "  can-i list secrets tout le cluster no ; le nouveau pod n'est pas prêt en 90 s (informer jamais synchronisé, serveur"
  echo "  HTTPS non démarré, sonde /ready en échec) ; son journal porte le refus de lister les Secrets « at the cluster scope »"
  echo "- liaison remise, pod redémarré : prêt, can-i yes, aucun refus dans le journal du nouveau pod ; caBundle des"
  echo "  ClusterInterceptors inchangé"
  echo "- conclusion attendue : borner les intercepteurs par les droits n'est pas possible sans modifier Triggers ; limite gardée"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  ca0=$(kubectl get clusterinterceptors -o json | jq -r '[.items[] | "\(.metadata.name):\(.spec.clientConfig.caBundle | length)"] | join(",")')
  kubectl get clusterrolebinding tekton-triggers-core-interceptors -o json \
    | jq 'del(.metadata.resourceVersion, .metadata.uid, .metadata.creationTimestamp, .metadata.managedFields, .metadata.generation)' > "$T/ic-crb.json"
  ba_attendu "liaison et ClusterRole" "$(jq -r '"\(.roleRef.name) \(.subjects | map("\(.namespace):\(.name)") | join(","))"' "$T/ic-crb.json") $(kubectl get clusterrole tekton-triggers-core-interceptors -o json \
    | jq -c '[.rules[] | "\(.resources | join(",")):\(.verbs | join(","))"]')" \
    'tekton-triggers-core-interceptors tekton-pipelines:tekton-triggers-core-interceptors ["secrets:get,list,watch"]'
  trap 'kubectl apply --server-side -f "$T/ic-crb.json" >/dev/null; rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT
  kubectl delete clusterrolebinding tekton-triggers-core-interceptors >/dev/null
  ba_attendu "can-i list secrets tout le cluster (liaison retirée)" "$(kubectl auth can-i list secrets -A --as "$INTERCEPTEURS" 2>/dev/null || true)" no
  kubectl rollout restart deployment -n tekton-pipelines tekton-triggers-core-interceptors >/dev/null
  sleep 90
  pod=$(kubectl get pods -n tekton-pipelines -l app.kubernetes.io/name=core-interceptors --sort-by=.metadata.creationTimestamp -o name | tail -1)
  echo "nouveau pod : $pod (créé $(kubectl get -n tekton-pipelines "$pod" -o jsonpath='{.metadata.creationTimestamp}'))"
  ba_attendu "nouveau pod prêt après 90 s" "$(kubectl get -n tekton-pipelines "$pod" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')" False
  kubectl logs -n tekton-pipelines "$pod" > "$T/ic-journal" 2>&1 || true
  grep -m3 'is forbidden' "$T/ic-journal" | cut -c1-300 | sed 's/^/  /'
  ba_attendu "refus de lister les Secrets « at the cluster scope » dans le journal" \
    "$(grep -c 'secrets is forbidden: User .*cannot list resource .*secrets.* at the cluster scope' "$T/ic-journal" | awk '{print ($1 > 0)}')" 1

  echo "## liaison remise"
  kubectl apply --server-side -f "$T/ic-crb.json" >/dev/null
  trap 'rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT
  ba_attendu "can-i list secrets tout le cluster (liaison remise)" "$(kubectl auth can-i list secrets -A --as "$INTERCEPTEURS" 2>/dev/null || true)" yes
  kubectl rollout restart deployment -n tekton-pipelines tekton-triggers-core-interceptors >/dev/null
  kubectl rollout status deployment -n tekton-pipelines tekton-triggers-core-interceptors --timeout=300s
  pod=$(kubectl get pods -n tekton-pipelines -l app.kubernetes.io/name=core-interceptors --sort-by=.metadata.creationTimestamp -o name | tail -1)
  r=$(kubectl get -n tekton-pipelines "$pod" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
  ba_attendu "pod $pod prêt" "$r" True
  ba_attendu "refus dans le journal du pod" "$(kubectl logs -n tekton-pipelines "$pod" | grep -c 'is forbidden' || true)" 0
  ca1=$(kubectl get clusterinterceptors -o json | jq -r '[.items[] | "\(.metadata.name):\(.spec.clientConfig.caBundle | length)"] | join(",")')
  ba_attendu "caBundle des ClusterInterceptors (nom:longueur) inchangé depuis $t0" "$ca1" "$ca0"
}

referrers() { # dépôt : nombre de referrers de l'image réelle dans ce dépôt (lecture anonyme), ou « absent ou illisible »
  local n
  n=$(curl -fsS --cacert "$P/ca-poc.crt" "https://$REG_HOTE/v2/$1/referrers/$APP_DIGEST" 2>/dev/null | jq '.manifests | length' 2>/dev/null || true)
  echo "${n:-absent ou illisible}"
}

etape_reelle() { # brique 10, R5 : PASSAGE=avant|apres (push de la VSA) ; la comparaison des deux passages est faite par la brique 10
  local src r
  case ${PASSAGE:-} in avant|apres) ;; *) echo "REFUS : PASSAGE=avant ou PASSAGE=apres attendu" >&2; exit 2 ;; esac
  src=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')
  echo "## passage $PASSAGE ; image $APP"
  echo "referrers de l'image : builds/sample-app $(referrers builds/sample-app) ; builds/vsa/sample-app $(referrers builds/vsa/sample-app)"
  echo "enveloppes de Chains sur l'image : $(nb_enveloppes "$APP")"
  r=$(juger "reelle-$PASSAGE" "$REG/$APP" policy.yaml porte "$src" "$REG/$DEPOT_BUNDLES")
  echo "$r"
  grep -v '^HORODATAGE|' "$T/porte-reelle-$PASSAGE.horodatage" | sed 's/^/    /'
  [ "$(cut -d'|' -f1,3,4 <<< "$r")" = "VERDICT|true|" ] && echo "OK   ec admet l'image réelle (aucune violation)" || echo "KO   ec n'admet pas l'image réelle"
  [ "$(cut -d'|' -f7 <<< "$r")" = ok ] && echo "OK   contrôle 9 : ok ($(cut -d'|' -f8 <<< "$r"))" || echo "KO   contrôle 9 : $(cut -d'|' -f7- <<< "$r")"
}

etape_controle6() { # contrôle 6 dans la porte (demandé par la brique 10 ; choix du propriétaire du 03/11/2026 : « Contrôle 6 d'abord »)
  local src r c n ko=0 v=$here/../10-independent-replay/resultats/vsa-cle-publique.pem
  src=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')
  attendu() { # libellé obtenu attendu
    [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)"; ko=$((ko + 1)); }
  }
  echo "## ConfigMap porte : contrôle 6 ajouté (vsa.sh, clé publique du domaine de replay)"
  echo "clé de VSA : $(openssl pkey -pubin -in "$v" -outform DER | sha256sum | cut -c1-64) (empreinte DER ; R2 : 578dd771…)"
  cm_porte
  cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.vsa\.sh}') "$here/politique/porte/vsa.sh" \
    && cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.vsa\.pub}') "$v" \
    && cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.horodatage\.sh}') "$here/politique/porte/horodatage.sh" \
    && echo "OK   ConfigMap porte : vsa.sh, vsa.pub et horodatage.sh identiques aux fichiers versionnés" \
    || { echo "KO   ConfigMap porte" >&2; exit 1; }
  echo "referrers de l'image : builds/sample-app $(referrers builds/sample-app) ; builds/vsa/sample-app $(referrers builds/vsa/sample-app)"

  echo "## C1 image réelle, source attendue"
  r=$(juger c6-reelle "$REG/$APP" policy.yaml porte "$src" "$REG/$DEPOT_BUNDLES"); echo "$r"
  sed 's/^/    /' "$T/porte-c6-reelle.vsa"
  attendu "C1 ec (success, violations, avertissements)" "$(cut -d'|' -f3-5 <<< "$r")" "true||trusted_task.tagged"
  attendu "C1 contrôle 9" "$(cut -d'|' -f7 <<< "$r")" ok
  n=$(referrers builds/vsa/sample-app)   # 2 depuis la VSA de c4242a11 (R5 du 04/11/2026), 1 après un rejeu de zéro
  attendu "C1 contrôle 6" "$(cut -d'|' -f9,10 <<< "$r")" "ok|$n/$n VSA retenue(s) dans $REG/builds/vsa/sample-app"

  echo "## C2 même digest, autre dépôt (builds/essai-webhook), sans source : aucune VSA dans builds/vsa/essai-webhook"
  r=$(juger c6-sans-vsa "$REG/builds/essai-webhook@$APP_DIGEST"); echo "$r"
  sed 's/^/    /' "$T/porte-c6-sans-vsa.vsa"
  attendu "C2 contrôle 6" "$(cut -d'|' -f9 <<< "$r")" refus
  attendu "C2 détail" "$(cut -d'|' -f10 <<< "$r" | cut -d';' -f1)" "0/0 VSA retenue(s) dans $REG/builds/vsa/essai-webhook "

  echo "## C3 image réelle, ConfigMap porte-temoin : clé publique de Chains à la place de celle du domaine de replay"
  kubectl get configmap -n porte porte -o json | jq --rawfile k "$R/chains-cle-publique.pem" '.data["vsa.pub"] = $k
    | .metadata = {name: "porte-temoin", namespace: "porte"}' | kubectl apply --server-side -f - >/dev/null
  r=$(juger c6-cle-chains "$REG/$APP" policy.yaml porte-temoin "$src" "$REG/$DEPOT_BUNDLES"); echo "$r"
  kubectl delete configmap -n porte porte-temoin --ignore-not-found >/dev/null
  echo "ConfigMap porte-temoin retirée"
  sed 's/^/    /' "$T/porte-c6-cle-chains.vsa"
  attendu "C3 ec et contrôle 9 inchangés" "$(cut -d'|' -f3-5,7 <<< "$r")" "true||trusted_task.tagged|ok"
  attendu "C3 contrôle 6" "$(cut -d'|' -f9 <<< "$r")" refus
  c=$(cut -d'|' -f10 <<< "$r")
  case $c in *"accepted signatures do not match threshold"*) echo "OK   C3 motif : signature refusée" ;;
    *) echo "KO   C3 motif : $c"; ko=$((ko + 1)) ;; esac
  echo "## bilan : $ko écart(s) aux prédictions"
}

etape_controle7() { # brique 07a, G5, après R5 de la 10 : contrôle 7 dans la porte (poc/bricks/07a-sbom-grype, résultats/g5-predictions.md)
  local src r c ko=0 h7=$here/../07a-sbom-grype s=$here/../07a-sbom-grype/resultats/scanner-cle-publique.pem
  src=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')
  attendu() { # libellé obtenu attendu
    [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)"; ko=$((ko + 1)); }
  }
  echo "## ConfigMap porte : contrôle 7 ajouté (scan-verifier.sh, scan.rego, policy-scan.yaml, clé publique du scanner)"
  echo "clé du scanner : $(openssl pkey -pubin -in "$s" -outform DER | sha256sum | cut -c1-64) (empreinte DER ; depuis le rejeu RKE2, 1f66a3c : 1656a3fa… ; G3 du 05/11 : 8cbcbb4e…)"
  cm_porte
  cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.scan-verifier\.sh}') "$h7/politique/porte/scan-verifier.sh" \
    && cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.scan\.rego}') "$h7/politique/porte/scan.rego" \
    && cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.policy-scan\.yaml}') "$h7/politique/porte/policy-scan.yaml" \
    && cmp -s <(kubectl get configmap -n porte porte -o jsonpath='{.data.scanner\.pub}') "$s" \
    && echo "OK   ConfigMap porte : scan-verifier.sh, scan.rego, policy-scan.yaml et scanner.pub identiques aux fichiers versionnés" \
    || { echo "KO   ConfigMap porte" >&2; exit 1; }
  echo "referrers de l'image : builds/sample-app $(referrers builds/sample-app) ; builds/scan/sample-app $(referrers builds/scan/sample-app) ; builds/vsa/sample-app $(referrers builds/vsa/sample-app)"

  echo "## C1 image réelle, source attendue : admise, contrôles 6 et 9 inchangés"
  r=$(juger c7-reelle "$REG/$APP" policy.yaml porte "$src" "$REG/$DEPOT_BUNDLES"); echo "$r"
  sed 's/^/    /' "$T/porte-c7-reelle.scan-verifier"
  attendu "C1 ec (success, violations, avertissements)" "$(cut -d'|' -f3-5 <<< "$r")" "true||trusted_task.tagged"
  attendu "C1 contrôle 9" "$(cut -d'|' -f7 <<< "$r")" ok
  attendu "C1 contrôle 6" "$(cut -d'|' -f9 <<< "$r")" ok
  attendu "C1 contrôle 7" "$(cut -d'|' -f11,12 <<< "$r")" "ok|$(referrers builds/scan/sample-app) énoncé(s) vérifié(s) dans $REG/builds/scan/sample-app"
  attendu "C1 Job" "$(kubectl get job -n porte porte-c7-reelle -o jsonpath='{.status.succeeded}')" 1

  echo "## C2 même digest, autre dépôt (builds/essai-webhook), sans source : aucun scan dans builds/scan/essai-webhook"
  r=$(juger c7-sans-scan "$REG/builds/essai-webhook@$APP_DIGEST"); echo "$r"
  sed 's/^/    /' "$T/porte-c7-sans-scan.scan-verifier"
  attendu "C2 contrôle 7" "$(cut -d'|' -f11 <<< "$r")" refus
  attendu "C2 règle" "$(cut -d'|' -f12 <<< "$r" | cut -d' ' -f1)" scan.scan_present
  attendu "C2 Job" "$(kubectl get job -n porte porte-c7-sans-scan -o jsonpath='{.status.failed}')" 1

  echo "## C3 image réelle, ConfigMap porte-temoin : clé publique de Chains à la place de celle du scanner"
  kubectl get configmap -n porte porte -o json | jq --rawfile k "$R/chains-cle-publique.pem" '.data["scanner.pub"] = $k
    | .metadata = {name: "porte-temoin", namespace: "porte"}' | kubectl apply --server-side -f - >/dev/null
  r=$(juger c7-cle-chains "$REG/$APP" policy.yaml porte-temoin "$src" "$REG/$DEPOT_BUNDLES"); echo "$r"
  kubectl delete configmap -n porte porte-temoin --ignore-not-found >/dev/null
  echo "ConfigMap porte-temoin retirée"
  sed 's/^/    /' "$T/porte-c7-cle-chains.scan-verifier"
  attendu "C3 ec et contrôles 9 et 6 inchangés" "$(cut -d'|' -f3-5,7,9 <<< "$r")" "true||trusted_task.tagged|ok|ok"
  attendu "C3 contrôle 7" "$(cut -d'|' -f11 <<< "$r")" refus
  c=$(cut -d'|' -f12 <<< "$r")
  case $c in *"accepted signatures do not match threshold"*) echo "OK   C3 motif : signature refusée" ;;
    *) echo "KO   C3 motif : $c"; ko=$((ko + 1)) ;; esac
  echo "## bilan : $ko écart(s) aux prédictions"
  [ "$ko" = 0 ]
}

etape_temoins_scan() { # brique 07a, G6 ; champ 3 sans objet : ces images n'ont ni signature ni provenance, seuls les champs 11 et 12 sont jugés
  local src r c d cm e a l n ko=0 x=$here/../07a-sbom-grype/resultats
  src=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')
  kubectl get configmap -n porte porte -o json | jq --rawfile k "$x/g6-temoin-cle-publique.pem" '.data["scanner.pub"] = $k
    | .metadata = {name: "porte-temoin", namespace: "porte"}' | kubectl apply --server-side -f - >/dev/null
  echo "ConfigMap porte-temoin : copie de porte, clé publique jetable à la place de celle du scanner"
  while IFS='|' read -r -u3 c d cm e a l; do
    r=$(juger "g6-$c" "$REG/builds/essai-scan@sha256:$d" policy.yaml "$cm"); echo "$r" | cut -d'|' -f1-3,11,12
    n=$(sed -n 's/^LECTURE|\([0-9]*\)|.*/\1/p' "$T/porte-g6-$c.scan-verifier")
    if [ "$(cut -d'|' -f11 <<< "$r")" = "$a" ] && [ "$n" = "$e" ] && { [ "$a" = ok ] || [ "$(cut -d'|' -f12 <<< "$r" | cut -d' ' -f1)" = "$l" ]; }
    then echo "OK   $c ($cm) : $a${l:+, $l}, $n énoncé(s)"; else echo "KO   $c ($cm) : prédit $a, $l, $e énoncé(s) ; obtenu $n énoncé(s)"; ko=$((ko + 1)); fi
  done 3< "$x/g6-temoins.tsv"
  kubectl delete configmap -n porte porte-temoin --ignore-not-found >/dev/null
  echo "ConfigMap porte-temoin retirée"
  echo "## témoin : image réelle, ConfigMap porte"
  r=$(juger g6-reelle "$REG/$APP" policy.yaml porte "$src" "$REG/$DEPOT_BUNDLES"); echo "$r"
  [ "$(cut -d'|' -f3,4,7,9,11 <<< "$r")" = "true||ok|ok|ok" ] && echo "OK   image réelle admise par les trois contrôles" || { echo "KO   image réelle"; ko=$((ko + 1)); }
  echo "## bilan : $ko écart(s) aux prédictions"
  [ "$ko" = 0 ]
}

etape_construction_durcie() { # brique 08c, après H4 : chemin 1 de la bascule seul, gabarit en service inchangé ; purge le PipelineRun de la tête
  local t0 code e0 e1 n
  [ -s "$W/construction/pipeline.ref" ] || { echo "KO   pipeline sample-app non publiée" >&2; exit 1; }
  BA_PIPE=$(cat "$W/construction/pipeline.ref")
  ba_spec "$BA_J7" > "$T/ba-j7.spec"
  (umask 077 && mkdir -p "$T/auth")
  kubectl patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":true}}' >/dev/null
  trap 'ba_reprendre; rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT
  for _ in $(seq 60); do [ -z "$(kubectl get cronjob -n declencheurs rattrapage -o jsonpath='{.status.active}')" ] && break; sleep 2; done
  ee_calme
  ee_controle depart
  [ -z "$(ee_anomalies depart)" ] && echo "OK   départ : aucune anomalie" || { ee_anomalies depart | sed 's/^/  /'; echo "KO   départ : anomalies" >&2; exit 1; }
  couverture > /dev/null
  BA_O0=$(wc -l < "$T/orphelins")
  BA_SRC=$(jq -nc --arg u "$BA_URL" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')
  e0=$(cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null | grep -c . || true)
  echo "$APP : $(etat_app)"
  purger_pr "$BA_PR"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  code=$(forgejo_livrer)
  ba_attendu "Forgejo, POST hooks/…/tests" "HTTP $code" "HTTP 204"
  ba_chemin webhook "EventListener forgejo" declencheurs:el-forgejo "$t0"
  echo "## refus du webhook, l'EventListener atteignant de nouveau les intercepteurs"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  rm -rf "$T/webhook" && (umask 077 && mkdir -p "$T/webhook")
  corps_push 1111111111111111111111111111111111111111 f.json
  EL_NS=declencheurs; envoyer "non signée" "$T/webhook/f.json" ""
  code=$(forgejo_livrer)
  ba_attendu "rejeu par Forgejo, POST hooks/…/tests" "HTTP $code" "HTTP 204"
  for _ in $(seq 30); do n=$(el_existe "$t0" | grep -c . || true); [ "$n" -ge 1 ] && break; sleep 2; done
  [ "$n" -ge 1 ] && echo "OK   rejeu refusé à la création (already exists)" || { echo "KO   aucun refus « already exists »" >&2; exit 1; }
  n=$(kubectl logs -n tekton-pipelines deploy/tekton-triggers-core-interceptors --since-time="$t0" | grep -c 'no X-Hub-Signature-256 header set' || true)
  [ "$n" -ge 1 ] && echo "OK   livraison non signée refusée par l'intercepteur github" || { echo "KO   aucun refus de signature" >&2; exit 1; }
  ba_attendu "PipelineRun du commit non signé" "$(kubectl get pipelinerun -n builds sample-app-1111111111111111111111111111111111111111 --no-headers 2>/dev/null | wc -l)" 0
  echo "durée du PipelineRun : $(kubectl get pipelinerun -n builds "$BA_PR" -o json | jq -r '[.status.startTime, .status.completionTime] | map(fromdateiso8601) | .[1] - .[0]') s"
  ee_calme
  ee_controle fin
  [ -z "$(ee_anomalies fin)" ] && echo "OK   fin : aucune anomalie" || { ee_anomalies fin | sed 's/^/  /'; echo "KO   fin : anomalies" >&2; exit 1; }
  e1=$(cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null | grep -c . || true)
  ba_attendu "enveloppes de Chains sur $APP" "$e0 → $e1" "$e0 → $((e0 + 2))"
  echo "$APP : $(etat_app)"
}

etape_test5_refus() { # brique 08c, gabarit basculé : livraisons refusées du test 5 ; le témoin vise la tête de main, déjà construite (un commit neuf
  # échouerait à preparer), puis il est rejoué à l'identique (même corps, même signature) ; rien de construit, image réelle inchangée
  local t0 faux=1111111111111111111111111111111111111111 neuf u0 ev ev_r sig_v c
  echo "## prédiction (écrite le 07/11/2026, avant le premier passage, resultats/mesures-reelles-predictions.md de la 08c, T1 à T6)"
  echo "- gabarit en service : pipeline sample-app ; $BA_PR présent et réussi"
  echo "- commit $faux : livraison non signée, autre secret, corps modifié : HTTP 202 ; refus de l'intercepteur github (une fois"
  echo "  « no X-Hub-Signature-256 header set », deux fois « payload signature check failed ») ; aucun PipelineRun"
  echo "- témoin : livraison valide de la tête de main : acceptée par les intercepteurs, refusée à la création (already exists, même eventID)"
  echo "- 3 refus des intercepteurs, aucun autre ; UID de $BA_PR inchangé ; image réelle inchangée"
  echo "## prédiction de l'extension (écrite le 07/11/2026 à 14:43 UTC, avant son premier passage, même fichier, T7 à T9)"
  echo "- rejeu à l'identique du témoin (même corps, même signature) : HTTP 202, accepté par les intercepteurs, refusé à la création"
  echo "  (already exists) sous son propre eventID ; 2 erreurs « already exists » au total"
  echo "- EventListener : aucune ligne « interceptor stopped trigger processing » (niveau debug, journal en info)"
  ba_attendu "gabarit en service" "$(kubectl get triggertemplate -n declencheurs sample-app -o json | jq -r '.spec.resourcetemplates[0].spec.pipelineRef.params[] | select(.name == "name") | .value')" sample-app
  ba_attendu "$BA_PR" "$(kubectl get pipelinerun -n builds "$BA_PR" -o jsonpath='{.status.conditions[0].reason}')" Succeeded   # sinon le témoin construirait
  u0=$(kubectl get pipelinerun -n builds "$BA_PR" -o jsonpath='{.metadata.uid}')
  garder avant
  EL_NS=declencheurs
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  neuf=$(printf 'preuves.sh test5_refus %s' "$t0" | sha1sum | cut -c1-40)   # jamais livré : sa signature valide sert au corps modifié
  rm -rf "$T/webhook" "$T/auth" && (umask 077 && mkdir -p "$T/webhook" "$T/auth")
  echo "## livraisons refusées (commit $faux)"
  corps_push "$faux" b.json; envoyer "non signée" "$T/webhook/b.json" ""
  corps_push "$faux" c.json
  (umask 077 && openssl rand -hex 32 | tr -d '\n' > "$T/webhook/autre.secret")
  envoyer "autre secret" "$T/webhook/c.json" "$(python3 -I -c 'import hashlib, hmac, sys; print(hmac.new(open(sys.argv[1], "rb").read(), open(sys.argv[2], "rb").read(), hashlib.sha256).hexdigest())' "$T/webhook/autre.secret" "$T/webhook/c.json")"
  corps_push "$neuf" e.json; corps_push "$faux" d.json
  envoyer "corps modifié (signature valide d'un autre corps)" "$T/webhook/d.json" "$(hmac_corps "$T/webhook/e.json")"
  echo "## témoin : livraison valide de la tête de main ($TETE_J2)"
  corps_push "$TETE_J2" v.json
  sig_v=$(hmac_corps "$T/webhook/v.json")
  envoyer "valide" "$T/webhook/v.json" "$sig_v"
  ev=$(jq -r .eventID "$T/webhook/reponse")
  envoyer "rejeu à l'identique du témoin (même corps, même signature)" "$T/webhook/v.json" "$sig_v"
  ev_r=$(jq -r .eventID "$T/webhook/reponse")
  for _ in $(seq 30); do
    el_existe "$t0" > "$T/webhook/existe"
    grep -F "\"eventID\":\"$ev\"" "$T/webhook/existe" >/dev/null && grep -F "\"eventID\":\"$ev_r\"" "$T/webhook/existe" >/dev/null && break
    sleep 2
  done
  cat "$T/webhook/existe"
  grep -F "\"eventID\":\"$ev\"" "$T/webhook/existe" | grep -F "$BA_PR\\\" already exists" >/dev/null \
    && echo "OK   témoin (eventID $ev) accepté par les intercepteurs, $BA_PR déjà présent" || { echo "KO   témoin absent du journal de l'EventListener" >&2; exit 1; }
  [ "$ev_r" != "$ev" ] && grep -F "\"eventID\":\"$ev_r\"" "$T/webhook/existe" | grep -F "$BA_PR\\\" already exists" >/dev/null \
    && echo "OK   rejeu à l'identique (eventID $ev_r) accepté par les intercepteurs, $BA_PR déjà présent" || { echo "KO   rejeu à l'identique absent du journal de l'EventListener" >&2; exit 1; }
  ba_attendu "erreurs « already exists » de l'EventListener depuis $t0" "$(grep -c . "$T/webhook/existe" || true)" 2
  echo "## bilan"
  ba_attendu "PipelineRuns du commit $faux" "$(nb_pr "$faux")" 0
  ba_attendu "PipelineRuns du commit $neuf" "$(nb_pr "$neuf")" 0
  ba_attendu "UID de $BA_PR" "$(kubectl get pipelinerun -n builds "$BA_PR" -o jsonpath='{.metadata.uid}')" "$u0"
  echo "## trace : refus des intercepteurs (service tekton-triggers-core-interceptors) depuis $t0"
  kubectl logs -n tekton-pipelines deploy/tekton-triggers-core-interceptors --since-time="$t0" \
    | jq -Rc 'fromjson? | select((.msg // "") | test("Continue:false")) | {t: (.ts | todate | .[11:19]), refus: (.msg | capture("Code:(?<code>[A-Za-z]+) Message:(?<message>[^}]*)"))}' \
    | tee "$T/webhook/refus"
  ba_attendu "refus « no X-Hub-Signature-256 header set »" "$(grep -c '"code":"FailedPrecondition","message":"no X-Hub-Signature-256 header set"' "$T/webhook/refus" || true)" 1
  ba_attendu "refus « payload signature check failed »" "$(grep -c '"code":"FailedPrecondition","message":"payload signature check failed"' "$T/webhook/refus" || true)" 2
  c=$(grep -c . "$T/webhook/refus" || true)
  ba_attendu "refus des intercepteurs, tous motifs" "$c" 3
  c=$(kubectl logs -n "$EL_NS" deploy/el-forgejo --since-time="$t0" | grep -c 'interceptor stopped trigger processing' || true)
  [ "$c" = 0 ] && echo "OK   EventListener : aucune ligne « interceptor stopped trigger processing » (niveau debug, non journalisé en service)" \
    || echo "CONSTAT EventListener : $c ligne(s) « interceptor stopped trigger processing » (prédiction : aucune)"
  garder apres
}

etape_rattrapage_durci() { # brique 08c, sous H1 à H5 : chemin 2 de la bascule seul, gabarit en service inchangé ; purge le PipelineRun de la tête
  local t0 e0 e1 n j
  [ -s "$W/construction/pipeline.ref" ] || { echo "KO   pipeline sample-app non publiée" >&2; exit 1; }
  BA_PIPE=$(cat "$W/construction/pipeline.ref")
  echo "## prédiction (écrite le 07/11/2026, avant le premier passage, resultats/mesures-reelles-predictions.md de la 08c, B1 à B7)"
  echo "- $BA_PR purgé, CronJob rattrapage repris, aucune livraison : PipelineRun créé par declencheurs:rattrapage (une création, 201) ;"
  echo "  réussi, pod construire sous Kata sur sc-build ; IMAGE_DIGEST $APP_DIGEST ; spec identique à celle de $BA_J7, bundle masqué"
  echo "- Chains signe ; porte (source $SAMPLE_APP@$TETE_J2) admise, contrôle 9 ok ; provenance la plus récente = ce PipelineRun"
  echo "- une seule ligne CREE dans les journaux des passages ; deux enveloppes de plus ; aucune anomalie exécutions/enveloppes"
  ba_spec "$BA_J7" > "$T/ba-j7.spec"
  (umask 077 && mkdir -p "$T/auth")
  kubectl patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":true}}' >/dev/null
  trap 'ba_reprendre; rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT
  for _ in $(seq 60); do [ -z "$(kubectl get cronjob -n declencheurs rattrapage -o jsonpath='{.status.active}')" ] && break; sleep 2; done
  [ -z "$(kubectl get cronjob -n declencheurs rattrapage -o jsonpath='{.status.active}')" ] || { echo "KO   passage du rattrapage toujours actif" >&2; exit 1; }
  ee_calme
  ee_controle depart
  [ -z "$(ee_anomalies depart)" ] && echo "OK   départ : aucune anomalie" || { ee_anomalies depart | sed 's/^/  /'; echo "KO   départ : anomalies" >&2; exit 1; }
  couverture > /dev/null
  BA_O0=$(wc -l < "$T/orphelins")
  BA_SRC=$(jq -nc --arg u "$BA_URL" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')
  e0=$(cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null | grep -c . || true)
  echo "$APP : $(etat_app)"
  purger_pr "$BA_PR"
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  ba_reprendre
  for _ in $(seq 180); do kubectl get pipelinerun -n builds "$BA_PR" > /dev/null 2>&1 && break; sleep 1; done
  : > "$T/rattrapage-passages.log"   # journaux relevés dès que le PipelineRun existe : voir etape_bascule
  for j in $(kubectl get jobs -n declencheurs -o json | jq -r --arg t "$t0" '[.items[] | select(any(.metadata.ownerReferences[]?; .kind == "CronJob"
      and .name == "rattrapage") and .metadata.creationTimestamp >= $t)] | sort_by(.metadata.creationTimestamp) | .[].metadata.name'); do
    kubectl wait -n declencheurs "job/$j" --for=condition=complete --timeout=120s > /dev/null || true
    journal_rattrapage "$j" | sed "s/^/$j/"
    sed "s/^/$j /" "$T/rattrapage.log" >> "$T/rattrapage-passages.log"
  done
  ba_chemin rattrapage rattrapage declencheurs:rattrapage "$t0"
  n=$(grep -c " CREE|builds/$BA_PR|commit $TETE_J2|depot $BA_URL$" "$T/rattrapage-passages.log" || true)
  ba_attendu "rattrapage : créations de $BA_PR dans les journaux des passages depuis la reprise" "$n" 1
  echo "durée du PipelineRun : $(kubectl get pipelinerun -n builds "$BA_PR" -o json | jq -r '[.status.startTime, .status.completionTime] | map(fromdateiso8601) | .[1] - .[0]') s"
  ee_calme
  ee_controle fin
  [ -z "$(ee_anomalies fin)" ] && echo "OK   fin : aucune anomalie" || { ee_anomalies fin | sed 's/^/  /'; echo "KO   fin : anomalies" >&2; exit 1; }
  e1=$(cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null | grep -c . || true)
  ba_attendu "enveloppes de Chains sur $APP" "$e0 → $e1" "$e0 → $((e0 + 2))"
  echo "$APP : $(etat_app)"
}

etape_test5_essai() { # brique 08c : test5 complète sous H1 à H5. Gabarit d'essai de J6 remis le temps du passage (TriggerTemplate seule,
  # rendue avec PIPE_ESSAI), rattrapage suspendu ; gabarit de la bascule (gabarit-sample-app.yaml, pipeline.ref) remis par le trap,
  # même sur KO, puis comparé à l'objet sauvé. Le témoin de test5 (commit inventé) reste dans builds, ses enveloppes dans essai-webhook
  local t_g e0 e1 u0
  [ -n "${PIPE_ESSAI:-}" ] || { echo "KO   PIPE_ESSAI non posé" >&2; exit 1; }
  [ -s "$W/construction/pipeline.ref" ] || { echo "KO   pipeline sample-app non publiée" >&2; exit 1; }
  echo "## prédiction de l'enveloppe (écrite le 07/11/2026 à 15:20 UTC, avant son premier passage, resultats/mesures-reelles-predictions.md de la 08c, U1 à U7)"
  echo "- gabarit en service identique au rendu de gabarit-sample-app.yaml ; gabarit d'essai admis, en service pendant le passage seulement"
  echo "- prédictions de test5 (30/10/2026) tenues : 0 KO ; un seul PipelineRun créé pendant la fenêtre, sur la pipeline d'essai, réussi"
  echo "- gabarit de la bascule remis, spec identique ; rattrapage repris ; $BA_PR inchangé ; image réelle inchangée"
  echo "- builds/essai-webhook : deux enveloppes de plus (TaskRun publier et PipelineRun du témoin)"
  sed "s#@PIPELINE@#$(cat "$W/construction/pipeline.ref")#" "$here/politique/gabarit-sample-app.yaml" > "$T/tt-service.yaml"
  kubectl get triggertemplate -n declencheurs sample-app -o json | jq -S .spec > "$T/tt-service.spec"
  ba_attendu "gabarit en service = gabarit-sample-app.yaml rendu avec pipeline.ref" \
    "$(kubectl apply --server-side --dry-run=server -o json -f "$T/tt-service.yaml" | jq -S .spec | cmp -s - "$T/tt-service.spec" && echo oui || echo non)" oui
  sed "s#@PIPELINE@#$PIPE_ESSAI#" "$here/politique/declencheurs.yaml" | awk 'BEGIN {RS = "\n---\n"} /kind: TriggerTemplate/ {print}' > "$T/tt-essai.yaml"
  ba_attendu "gabarit d'essai rendu : TriggerTemplate seule, pipeline sample-app-essai" \
    "$(grep -c '^kind: ' "$T/tt-essai.yaml") $(grep -c '^          value: sample-app-essai$' "$T/tt-essai.yaml")" "1 1"
  ba_attendu "$BA_PR" "$(kubectl get pipelinerun -n builds "$BA_PR" -o jsonpath='{.status.conditions[0].reason}')" Succeeded
  u0=$(kubectl get pipelinerun -n builds "$BA_PR" -o jsonpath='{.metadata.uid}')
  e0=$(nb_enveloppes "builds/essai-webhook@$APP_DIGEST")
  kubectl patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":true}}' >/dev/null
  trap 'kubectl apply --server-side -f "$T/tt-service.yaml" >/dev/null; echo "gabarit de la bascule remis (trap)"; ba_reprendre; rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT
  for _ in $(seq 60); do [ -z "$(kubectl get cronjob -n declencheurs rattrapage -o jsonpath='{.status.active}')" ] && break; sleep 2; done
  [ -z "$(kubectl get cronjob -n declencheurs rattrapage -o jsonpath='{.status.active}')" ] || { echo "KO   passage du rattrapage toujours actif" >&2; exit 1; }
  t_g=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  kubectl apply --server-side -f "$T/tt-essai.yaml" >/dev/null
  echo "gabarit d'essai appliqué à $t_g"
  sleep 10   # cache de l'EventListener (informer de TriggerTemplates) ; durée de propagation non mesurée
  etape_test5
  kubectl apply --server-side -f "$T/tt-service.yaml" >/dev/null
  echo "gabarit de la bascule remis à $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  trap 'rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT
  ba_reprendre
  ba_attendu "spec de la TriggerTemplate identique à l'objet sauvé" \
    "$(kubectl get triggertemplate -n declencheurs sample-app -o json | jq -S .spec | cmp -s - "$T/tt-service.spec" && echo oui || echo non)" oui
  echo "## PipelineRuns créés depuis $t_g (nom, pipeline, issue)"
  kubectl get pipelinerun -n builds -o json | jq -r --arg t "$t_g" '.items[] | select(.metadata.creationTimestamp >= $t)
    | "\(.metadata.name) \(.spec.pipelineRef.params[] | select(.name == "name") | .value) \(.status.conditions[0].reason)"' | tee "$T/pr-fenetre"
  ba_attendu "PipelineRuns créés pendant la fenêtre" "$(grep -c . "$T/pr-fenetre" || true)" 1
  ba_attendu "pipeline et issue du témoin" "$(cut -d' ' -f2- "$T/pr-fenetre")" "sample-app-essai Succeeded"
  ba_attendu "UID de $BA_PR" "$(kubectl get pipelinerun -n builds "$BA_PR" -o jsonpath='{.metadata.uid}')" "$u0"
  e1=$(nb_enveloppes "builds/essai-webhook@$APP_DIGEST")
  echo "enveloppes de builds/essai-webhook : $e0 → $e1 (prédiction : $((e0 + 2)))"
}

rp_baux() { # baux d'élection des résolveurs, une ligne par bail : nom, pod détenteur, transitions, prise
  kubectl get lease -n tekton-pipelines-resolvers -o json \
    | jq -r '.items[] | "\(.metadata.name) \((.spec.holderIdentity // "") | split("_")[0]) \(.spec.leaseTransitions) \(.spec.acquireTime)"'
}

etape_resolveurs_pod() { # brique 08c : démarrage d'un nouveau pod des résolveurs sous H1 à H5. Ancien pod supprimé, recréé par son
  # ReplicaSet (révision du déploiement inchangée) ; rattrapage suspendu jusqu'à la passation des cinq baux, repris par le trap même
  # sur KO ; témoin : étape resolveurs, appelée après la reprise (son trap remplace celui-ci)
  local ns=tekton-pipelines-resolvers sel=app.kubernetes.io/component=resolvers p0 rs i0 t0 p1 d
  echo "## prédiction (écrite le 07/11/2026 à 15:49 UTC, avant son premier passage, resultats/mesures-reelles-predictions.md de la 08c, V1 à V7)"
  echo "- avant : un pod, révision 1, cinq baux tenus par lui (transitions 1), pod du gabarit admis en dry-run au nom de replicaset-controller"
  echo "- un seul nouveau pod, même ReplicaSet, sur sc-confiance, créé par replicaset-controller (201 à l'audit), prêt en moins de 30 s,"
  echo "  0 redémarrage, même identité Cilium"
  echo "- cinq baux rendus à l'arrêt (ReleaseOnCancel), pris par le nouveau pod au plus 25 s après le démarrage de son conteneur, transitions 2"
  echo "- journal du nouveau pod : cinq prises de bail, 0 refus des droits ; témoin resolveurs : 0 KO"
  p0=$(kubectl get pods -n $ns -l $sel -o jsonpath='{.items[*].metadata.name}')
  ba_attendu "pods des résolveurs avant" "$(wc -w <<< "$p0")" 1
  rs=${p0%-*}
  ba_attendu "révision du déploiement" "$(kubectl get deployment -n $ns tekton-pipelines-remote-resolvers \
    -o jsonpath='{.metadata.annotations.deployment\.kubernetes\.io/revision}')" 1
  rp_baux | tee "$T/rp-baux-avant" | sed 's/^/  /'
  ba_attendu "baux : détenteur et transitions" "$(cut -d' ' -f2,3 "$T/rp-baux-avant" | sort -u | paste -sd,)" "$p0 1"
  i0=$(kubectl get ciliumendpoint -n $ns "$p0" -o jsonpath='{.status.identity.id}')
  kubectl get replicaset -n $ns "$rs" -o json \
    | jq --arg g "$rs-" '{apiVersion: "v1", kind: "Pod", metadata: (.spec.template.metadata + {generateName: $g}), spec: .spec.template.spec}' > "$T/rp-pod.json"
  ba_attendu "pod du gabarit admis en dry-run au nom de replicaset-controller" "$(kubectl create -n $ns --dry-run=server \
    --as=system:serviceaccount:kube-system:replicaset-controller -f "$T/rp-pod.json" -o name | grep -c "^pod/$rs-" || true)" 1
  kubectl patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":true}}' >/dev/null
  trap 'ba_reprendre; rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT
  for _ in $(seq 60); do [ -z "$(kubectl get cronjob -n declencheurs rattrapage -o jsonpath='{.status.active}')" ] && break; sleep 2; done
  [ -z "$(kubectl get cronjob -n declencheurs rattrapage -o jsonpath='{.status.active}')" ] || { echo "KO   passage du rattrapage toujours actif" >&2; exit 1; }
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  kubectl delete pod -n $ns "$p0" --wait=true >/dev/null
  echo "suppression demandée à $t0, ancien pod disparu à $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  for _ in $(seq 45); do
    p1=$(kubectl get pods -n $ns -l $sel -o json | jq -r --arg o "$p0" '[.items[] | select(.metadata.name != $o and .metadata.deletionTimestamp == null)
      | select(any(.status.conditions[]?; .type == "Ready" and .status == "True")) | .metadata.name] | first // empty')
    [ -n "$p1" ] && break; sleep 2
  done
  if [ -z "$p1" ]; then   # le ReplicaSet réessaie seul : rien à remettre
    kubectl get events -n $ns --sort-by=.lastTimestamp | tail -20; kubectl describe pods -n $ns -l $sel | grep -vi 'token\|jeton' | tail -40
    echo "KO   aucun nouveau pod prêt en 90 s" >&2; exit 1
  fi
  kubectl get pod -n $ns "$p1" -o json > "$T/rp-pod-neuf.json"
  jq -r '"nouveau pod \(.metadata.name) : créé \(.metadata.creationTimestamp), conteneur démarré \(.status.containerStatuses[0].state.running.startedAt),"
    + " prêt \(.status.conditions[] | select(.type == "Ready") | .lastTransitionTime), IP \(.status.podIP)"' "$T/rp-pod-neuf.json"
  ba_attendu "pods des résolveurs après" "$(kubectl get pods -n $ns -l $sel -o name | wc -l)" 1
  ba_attendu "ReplicaSet, nœud, redémarrages du nouveau pod" \
    "$(jq -r '"\(.metadata.ownerReferences[0].name) \(.spec.nodeName) \(.status.containerStatuses[0].restartCount)"' "$T/rp-pod-neuf.json")" "$rs sc-confiance 0"
  d=$(jq -r '(.status.conditions[] | select(.type == "Ready") | .lastTransitionTime | fromdateiso8601) - (.metadata.creationTimestamp | fromdateiso8601)' "$T/rp-pod-neuf.json")
  [ "$d" -lt 30 ] && echo "OK   prêt $d s après sa création" || echo "CONSTAT prêt $d s après sa création (prédit : moins de 30 s)"
  for _ in $(seq 60); do [ "$(rp_baux | cut -d' ' -f2 | sort -u)" = "$p1" ] && break; sleep 2; done
  rp_baux | tee "$T/rp-baux-apres" | sed 's/^/  /'
  ba_attendu "baux : détenteur et transitions" "$(cut -d' ' -f2,3 "$T/rp-baux-apres" | sort -u | paste -sd,)" "$p1 2"
  d=$(jq -rn --rawfile b "$T/rp-baux-apres" --slurpfile p "$T/rp-pod-neuf.json" '($b | split("\n") | map(select(. != "") | split(" ")[3]
    | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) | max) - ($p[0].status.containerStatuses[0].state.running.startedAt | fromdateiso8601)')
  [ "$d" -le 25 ] && echo "OK   cinq baux pris au plus $d s après le démarrage du conteneur" \
    || echo "CONSTAT cinq baux pris $d s après le démarrage du conteneur (prédit : au plus 25 s ; 62 à 78 s sans remise, 07/11 à 11:23 UTC)"
  echo "résolutions sans chef : dernière prise de bail $(jq -rn --rawfile b "$T/rp-baux-apres" --arg t "$t0" '($b | split("\n") | map(select(. != "")
    | split(" ")[3] | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) | max) - ($t | fromdateiso8601)') s après la suppression demandée (affiché, non contrôlé)"
  ba_reprendre
  trap 'rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT
  ba_attendu "révision du déploiement" "$(kubectl get deployment -n $ns tekton-pipelines-remote-resolvers \
    -o jsonpath='{.metadata.annotations.deployment\.kubernetes\.io/revision}')" 1
  ba_attendu "identité Cilium du nouveau pod" "$(kubectl get ciliumendpoint -n $ns "$p1" -o jsonpath='{.status.identity.id}')" "$i0"
  kubectl logs -n $ns "$p1" > "$T/rp-journal"
  ba_attendu "journal du nouveau pod : prises de bail, refus des droits" \
    "$(grep -c 'Successfully acquired lease' "$T/rp-journal" || true) $(grep -c 'is forbidden' "$T/rp-journal" || true)" "5 0"
  echo "## audit : créations de pods dans $ns depuis $t0"
  audit_api replicaset-controller | jq -r --arg ns $ns --arg t "$t0" 'select(.verb == "create" and .objectRef.resource == "pods"
    and .objectRef.namespace == $ns and (.objectRef.subresource // "") == "" and .stage == "ResponseComplete" and (.requestURI | test("dryRun") | not)
    and (.requestReceivedTimestamp | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) >= ($t | fromdateiso8601)) | "\(.user.username) \(.responseStatus.code)"' | tee "$T/rp-audit"
  ba_attendu "créations" "$(paste -sd, "$T/rp-audit")" "system:serviceaccount:kube-system:replicaset-controller 201"
  ev_k=$(kubectl get events -A --field-selector reason=PolicyViolation -o json \
    | jq --arg t "$t0" '[.items[] | select(.metadata.creationTimestamp >= $t)] | length') || true
  ev_juge "événements PolicyViolation depuis $t0" "$EV_PV" "$t0" "$ev_k"   # chantier des Events, E4 (08c) : Loki, sinon kubectl
  ba_attendu "événements PolicyViolation depuis $t0 ($EV_SOURCE)" "$EV_N" 0
  ba_attendu "PipelineRuns créés depuis $t0" "$(kubectl get pipelinerun -n builds -o json | jq --arg t "$t0" '[.items[] | select(.metadata.creationTimestamp >= $t)] | length')" 0
  echo "## témoin : étape resolveurs"
  etape_resolveurs
}

# Saut d'un passage du scan sous H1 à H5 (brique 08c) : CronJob scan-sample-app suspendu avant son passage de 09:30 UTC, repris
# plus de startingDeadlineSeconds (3600 s) après. Contrôleur des CronJobs v1.35.9 (resultats/scan-saut-sec.log de la 08c) : suspendu,
# il rend la main avant tout calcul ; repris, il relève le plus ancien passage admissible à « maintenant - 3600 s », ne voit donc plus
# le passage sauté, et ne crée ni Job ni événement (MissSchedule n'est pas atteignable avec une échéance).
ss_etat() { # CronJob du scan : « planning|échéance|suspendu|passages actifs »
  kubectl get cronjob -n scan scan-sample-app -o json \
    | jq -r '"\(.spec.schedule)|\(.spec.startingDeadlineSeconds)|\(.spec.suspend // false)|\(.status.active // [] | length)"'
}
ss_dernier() { kubectl get cronjob -n scan scan-sample-app -o jsonpath='{.status.lastScheduleTime}'; }
ss_alerte() { # nom : état de la règle d'alerte dans Prometheus (sc-stockage) : inactive, pending, firing
  sur sc-stockage "curl -fsS 'http://127.0.0.1:9090/api/v1/rules?type=alert'" \
    | jq -r --arg n "$1" '[.data.groups[].rules[] | select(.name == $n) | .state] | first // "absente"'
}
ss_audit() { # verbe ressource instant : requêtes sur le CronJob du scan ou ses Jobs depuis l'instant, dry-runs exclus ;
  # « heure utilisateur code », une ligne par requête
  audit_api scan-sample-app | jq -r --arg v "$1" --arg r "$2" --arg t "$3" 'select(.verb == $v and .objectRef.resource == $r
    and .objectRef.namespace == "scan" and .stage == "ResponseComplete" and (.requestURI | test("dryRun") | not)
    and (.requestReceivedTimestamp | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) >= ($t | fromdateiso8601))
    | "\(.requestReceivedTimestamp) \(.user.username) \(.responseStatus.code)"'
}

ss_reprendre() { # CronJob du scan repris ; idempotent (trap EXIT de scan_saut_reprendre)
  kubectl patch cronjob -n scan scan-sample-app --type merge -p '{"spec":{"suspend":false}}' >/dev/null
  echo "CronJob du scan repris"
}

etape_scan_saut_suspendre() { # brique 08c, première moitié : CronJob du scan suspendu avant son prochain passage, laissé suspendu
  # (pas de trap : la mesure est le passage sauté). Reprise par scan_saut_reprendre, plus d'une heure après ce passage
  local h p t0 r
  echo "## prédiction (écrite le 07/11/2026 à 16:13 UTC, avant son premier passage, resultats/mesures-reelles-predictions.md de la 08c, W1 à W8)"
  echo "- avant : planning 30 9 * * *, échéance 3600 s, non suspendu, aucun passage actif ; suspension admise en dry-run ; ScanEnRetard inactive"
  echo "- suspension admise (200 au nom de system:admin à l'audit), 0 PolicyViolation ; aucun Job ni événement jusqu'à la reprise"
  h=$(date -u +%H%M)
  [[ "$h" < 0925 || "$h" > 1031 ]] || { echo "KO   $h UTC : passage du jour en cours ou encore rattrapable, rien suspendu" >&2; exit 1; }
  if [[ "$h" < 0930 ]]; then p=$(date -u +%Y-%m-%dT09:30:00Z); else p=$(date -u -d tomorrow +%Y-%m-%dT09:30:00Z); fi
  ba_attendu "CronJob du scan : planning, échéance, suspendu, passages actifs" "$(ss_etat)" "30 9 * * *|3600|false|0"
  echo "dernier passage : $(ss_dernier)"
  ba_attendu "suspension admise en dry-run serveur" "$(kubectl patch cronjob -n scan scan-sample-app --type merge \
    -p '{"spec":{"suspend":true}}' --dry-run=server -o jsonpath='{.spec.suspend}')" true
  ba_attendu "ScanEnRetard" "$(ss_alerte ScanEnRetard)" inactive
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  kubectl patch cronjob -n scan scan-sample-app --type merge -p '{"spec":{"suspend":true}}' >/dev/null
  echo "suspension demandée à $t0"
  ba_attendu "CronJob du scan : planning, échéance, suspendu, passages actifs" "$(ss_etat)" "30 9 * * *|3600|true|0"
  for _ in $(seq 10); do r=$(ss_audit patch cronjobs "$t0"); [ -n "$r" ] && break; sleep 1; done
  echo "$r" | sed 's/^/  audit : /'   # l'audit ne garde qu'environ 16 h (dix fichiers de 100 Mo) : ce journal en garde la copie
  ba_attendu "suspension à l'audit (utilisateur, code)" "$(cut -d' ' -f2- <<< "$r" | paste -sd,)" "system:admin 200"
  ev_k=$(kubectl get events -A --field-selector reason=PolicyViolation -o json \
    | jq --arg t "$t0" '[.items[] | select(.metadata.creationTimestamp >= $t)] | length') || true
  ev_juge "événements PolicyViolation depuis $t0" "$EV_PV" "$t0" "$ev_k"   # chantier des Events, E4 (08c) : Loki, sinon kubectl
  ba_attendu "événements PolicyViolation depuis $t0 ($EV_SOURCE)" "$EV_N" 0
  r=$(sur sc-stockage "curl -fsS -G http://127.0.0.1:9090/api/v1/query --data-urlencode query=scan_dernier_referrer_timestamp_seconds" \
    | jq -r '.data.result[0].value[1] | tonumber | floor')
  echo "passage sauté prévu : $p ; reprise par scan_saut_reprendre après $(date -u -d "@$(($(date -u -d "$p" +%s) + 3660))" +%Y-%m-%dT%H:%M:%SZ)"
  echo "dernier referrer du scan : $(date -u -d "@$r" +%Y-%m-%dT%H:%M:%SZ) ; ScanEnRetard prévue en pending à" \
    "$(date -u -d "@$((r + 26 * 3600))" +%H:%M:%S) et en firing vers $(date -u -d "@$((r + 26 * 3600 + 300))" +%H:%M:%S) UTC"
  echo "sans reprise : ScanBientotRefuse le $(date -u -d "@$((r + 5 * 86400))" '+%d/%m à %H:%M:%S'),"\
    "porte refusée le $(date -u -d "@$((r + 7 * 86400))" '+%d/%m à %H:%M:%S') UTC au plus tard"
}

etape_scan_saut_reprendre() { # brique 08c, seconde moitié : passage sauté constaté, alerte relevée, CronJob du scan repris ; refus
  # sans rien toucher si l'échéance du dernier passage de 09:30 UTC n'est pas passée d'une minute (il serait lancé en retard) ;
  # passé cette garde, tout KO reprend le CronJob (trap), sans quoi le passage suivant serait sauté lui aussi
  local h p e0 n r a t1
  echo "## prédiction (écrite le 07/11/2026 à 16:13 UTC, avant son premier passage, resultats/mesures-reelles-predictions.md de la 08c, W1 à W8)"
  echo "- avant : suspendu, aucun Job créé depuis le passage sauté (Kubernetes et audit), dernier passage inchangé"
  echo "- ScanEnRetard en firing, notifiée au récepteur local avec un début (FiredAt) 300 à 360 s après les 26 h ; ScanBientotRefuse inactive"
  echo "- reprise admise (200 au nom de system:admin) ; ni Job, ni événement du CronJob (pas de MissSchedule), dernier passage inchangé"
  h=$(date -u +%H%M)
  if [[ "$h" < 0930 ]]; then p=$(date -u -d yesterday +%Y-%m-%dT09:30:00Z); else p=$(date -u +%Y-%m-%dT09:30:00Z); fi
  n=$(date -u +%s)
  [ "$n" -ge $(($(date -u -d "$p" +%s) + 3660)) ] \
    || { echo "KO   reprise trop tôt : échéance du passage de $p non passée d'une minute ; CronJob laissé suspendu" >&2; exit 1; }
  trap 'ss_reprendre; rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT   # remplace le piège du script : nettoyage repris
  ba_attendu "CronJob du scan : planning, échéance, suspendu, passages actifs" "$(ss_etat)" "30 9 * * *|3600|true|0"
  e0=$(ss_dernier)
  [[ "$e0" < "$p" ]] || { echo "KO   dernier passage $e0 : le passage de $p n'a pas été sauté" >&2; exit 1; }
  echo "passage sauté : $p ; dernier passage : $e0"
  a=$(sur sc-confiance "sudo sh -c 'head -1 \$(ls -1 $D_ETAT/server/logs/audit*.log | LC_ALL=C sort | head -1)'" | jq -r '.requestReceivedTimestamp')
  [[ "$a" < "$p" ]] || { echo "KO   audit conservé depuis $a seulement, après $p" >&2; exit 1; }
  echo "audit conservé depuis $a"
  ba_attendu "Jobs du scan créés depuis $p" "$(kubectl get job -n scan -o json | jq --arg t "$p" '[.items[] | select(.metadata.creationTimestamp >= $t)] | length')" 0
  ba_attendu "créations de Jobs dans scan à l'audit depuis $p" "$(ss_audit create jobs "$p" | grep -c . || true)" 0
  r=$(sur sc-stockage "curl -fsS -G http://127.0.0.1:9090/api/v1/query --data-urlencode query=scan_dernier_referrer_timestamp_seconds" \
    | jq -r '.data.result[0].value[1] | tonumber | floor')
  echo "dernier referrer du scan : $(date -u -d "@$r" +%Y-%m-%dT%H:%M:%SZ)"
  if [ "$n" -ge $((r + 26 * 3600 + 300 + 60)) ]; then
    ba_attendu "ScanEnRetard" "$(ss_alerte ScanEnRetard)" firing
    echo "ScanEnRetard active (pending) depuis $(sur sc-stockage "curl -fsS 'http://127.0.0.1:9090/api/v1/rules?type=alert'" \
      | jq -r '[.data.groups[].rules[] | select(.name == "ScanEnRetard") | .alerts[]?.activeAt] | first // "?"') (affiché, non contrôlé)"
    sur sc-stockage "sudo journalctl -u recepteur-alertes -o cat --no-pager --since '$(date -u -d "$p" '+%Y-%m-%d %H:%M:%S') UTC'" \
      | jq -R -c 'fromjson? | select(.alerte == "ScanEnRetard") | {statut, debut, severite: .etiquettes.severite}' | tee "$T/ss-recepteur"
    ba_attendu "notification firing de ScanEnRetard au récepteur local" "$([ "$(grep -c '"statut":"firing"' "$T/ss-recepteur" || true)" -ge 1 ] && echo oui || echo non)" oui
    a=$(jq -rn --rawfile f "$T/ss-recepteur" --argjson r "$r" '($f | split("\n") | map(select(. != "") | fromjson) | first | .debut
      | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) - ($r + 26 * 3600)')
    [ "$a" -ge 300 ] && [ "$a" -le 360 ] && echo "OK   début notifié de ScanEnRetard $a s après les 26 h" \
      || echo "CONSTAT début notifié de ScanEnRetard $a s après les 26 h (prédit : 300 à 360 s, StartsAt = FiredAt)"
  else
    echo "ScanEnRetard non jugée : $(ss_alerte ScanEnRetard), firing attendue vers $(date -u -d "@$((r + 26 * 3600 + 300))" +%H:%M:%S) UTC"
  fi
  ba_attendu "ScanBientotRefuse" "$(ss_alerte ScanBientotRefuse)" inactive
  t1=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  ss_reprendre
  trap 'rm -rf "$T/auth" "$T/webhook" "$W/refus.out"' EXIT
  echo "reprise demandée à $t1"
  sleep 30   # le contrôleur remet le CronJob en file dès sa modification (updateCronJob) : 30 s couvrent son passage
  ba_attendu "CronJob du scan : planning, échéance, suspendu, passages actifs" "$(ss_etat)" "30 9 * * *|3600|false|0"
  ba_attendu "dernier passage" "$(ss_dernier)" "$e0"
  ba_attendu "Jobs du scan créés depuis $p" "$(kubectl get job -n scan -o json | jq --arg t "$p" '[.items[] | select(.metadata.creationTimestamp >= $t)] | length')" 0
  ev_j=$(kubectl get events -n scan -o json) || true
  ev_k=$(jq '[.items[] | select(.involvedObject.kind == "CronJob")] | length' <<< "$ev_j") || true
  ev_b=$(ev_borne '.involvedObject.kind == "CronJob"' "$t1" <<< "$ev_j") || true   # même début que Loki (corrigé à 23:32 UTC)
  ev_juge "événements du CronJob du scan (MissSchedule compris) depuis la reprise" "$EV_CRONJOB_SCAN" "$t1" "$ev_k" "$ev_b"   # E4
  ba_attendu "événements du CronJob du scan (MissSchedule compris) ($EV_SOURCE)" "$EV_N" 0
  r=$(ss_audit patch cronjobs "$t1")
  echo "$r" | sed 's/^/  audit : /'
  ba_attendu "reprise à l'audit (utilisateur, code)" "$(cut -d' ' -f2- <<< "$r" | paste -sd,)" "system:admin 200"
  ba_attendu "créations de Jobs dans scan à l'audit depuis $p" "$(ss_audit create jobs "$p" | grep -c . || true)" 0
  ev_k=$(kubectl get events -A --field-selector reason=PolicyViolation -o json \
    | jq --arg t "$t1" '[.items[] | select(.metadata.creationTimestamp >= $t)] | length') || true
  ev_juge "événements PolicyViolation depuis $t1" "$EV_PV" "$t1" "$ev_k"   # chantier des Events, E4 (08c) : Loki, sinon kubectl
  ba_attendu "événements PolicyViolation depuis $t1 ($EV_SOURCE)" "$EV_N" 0
  echo "prochain passage : $(date -u -d "@$(($(date -u -d "$p" +%s) + 86400))" +%Y-%m-%dT%H:%M:%SZ) ; ScanEnRetard reste active jusqu'au referrer suivant"
}

etape_sec_h5() { # brique 08c, à sec : pods du test 4 et PipelineRun d'essai présentés à l'API en dry-run serveur, décompte du test 8 ; rien de créé
  local c m n b
  [ -n "${PIPE_ESSAI:-}" ] || { echo "KO   PIPE_ESSAI non posé" >&2; exit 1; }
  cas_j6
  pod_builds pod-privilegie preuve-t4-runc-privilegie .
  pod_builds pod-privilegie-kata preuve-t4-kata-hostpath \
    '.spec.volumes = [{name: "h", hostPath: {path: "/var/lib/rancher"}}] | .spec.containers[0].volumeMounts = [{name: "h", mountPath: "/h"}]'
  pod_builds pod-privilegie-kata preuve-t4-kata-hostnetwork '.spec.hostNetwork = true'
  pod_builds pod-privilegie-kata preuve-t4-kata-privilegie .
  pod_builds pod-restreint preuve-t4-runc-restreint .
  comme ctl
  for c in 'runc-privilegie|violates PodSecurity "restricted:latest": privileged' 'kata-hostpath|test 4 : volume hostPath interdit' \
    'kata-hostnetwork|test 4 : hostNetwork, hostPID et hostIPC interdits'; do
    m=$(kubectl create "${AS[@]}" --dry-run=server -f "$T/preuve-t4-${c%%|*}.json" 2>&1 | tr '\n' ' ' || true)
    grep -F "${c#*|}" <<< "$m" >/dev/null && ! grep -F 'limites de mémoire' <<< "$m" >/dev/null \
      && echo "OK   ${c%%|*} : refusé, seul motif attendu ($(cut -c1-200 <<< "$m"))" || { echo "KO   ${c%%|*} : $m" >&2; exit 1; }
  done
  temoin "pod Kata privilégié" ctl "$T/preuve-t4-kata-privilegie.json"
  temoin "pod runc restreint" ctl "$T/preuve-t4-runc-restreint.json"
  sed "s#@PIPELINE@#$PIPE_ESSAI#" "$here/politique/declencheurs.yaml" > "$T/declencheurs.yaml"
  awk '/^kind: TriggerTemplate$/ {t = 1} t && /^  - apiVersion: tekton.dev\/v1$/ {p = 1} p && /^---$/ {exit} p' "$T/declencheurs.yaml" \
    | sed -e 's/^    //' -e 's/^  - apiVersion/apiVersion/' -e 's#name: sample-app-$(tt.params.commit)#name: preuve-sec-h5#' \
      -e "s#value: \$(tt.params.commit)#value: '$TETE_J2'#" -e 's#value: $(tt.params.depot)#value: https://sc-stockage.poc.test:3000/workspace/sample-app.git#' > "$T/pr-sec-h5.yaml"
  temoin "PipelineRun de la pipeline d'essai" admin "$T/pr-sec-h5.yaml"
  n=$(cosign download attestation --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/$APP" 2>/dev/null | grep -c . || true)
  b=$(curl -fsS --cacert "$P/ca-poc.crt" "https://$REG_HOTE/v2/$DEPOT_BUNDLES/referrers/$APP_DIGEST" | jq --arg t "$TYPE_BUNDLE" '[.manifests[] | select(.artifactType == $t)] | length')
  echo "décompte du test 8 : $n enveloppes sur $APP, $b bundles du digest"
  echo "provenances de PipelineRun de builds/essai-webhook : $(prov_pr "builds/essai-webhook@$APP_DIGEST" | jq -s length)"
}

lancer "${JOURNAL:-preuves}" J8 "$@"
