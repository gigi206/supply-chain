#!/usr/bin/env bash
# shellcheck disable=SC2154   # here, repo, REG, REG_HOTE, SAMPLE_APP, TETE_J2, DEPOT_BUNDLES : définis par politique.sh et commun.sh
# closure, décision 1 : pose de la liste revue de 4d10f2b7 (26 références) dans la ConfigMap porte/porte, clé taches.yml seule.
# Prédictions : cadrage-pose-liste.md (PL-1 à PL-8). Modèle : 16-matrice-complete/d12-q-pose.sh (juger de politique.sh, retour
# automatique), sans son attente d'un passage d'horodatage : elle dépend d'OpenBao, et les artefacts jugés sont déjà horodatés. Deux changements face au modèle : l'image en service est jugée aussi, car elle passe par les deux mêmes
# dépôts de tâches ; le patch porte un test de l'ancienne valeur, donc il n'écrase jamais une liste posée par quelqu'un d'autre.
# Étapes (un journal existant n'est jamais réécrit) :
#   temoin  lecture, sauf trois Jobs de la porte : liste du cluster = f09d666e, sauvée ; jugés avec elle : deb et image en service
#           (admis), deb d'essai construit avec closure (refusé par la seule porte.fermeture_plateforme). Sinon, arrêt.
#   pose    patch, contrôles, mêmes trois Jobs. Toute sortie entre le patch et une non-régression conforme du deb ET de l'image
#           repose l'ancienne liste. Un écart sur le deb d'essai est consigné, sans retour.
#   loki    lecture : traces des Jobs et du patch (compte auditeur de Grafana : mot de passe lu, jamais affiché)
#   retour  ancienne liste reposée à la main
#   essai   si une autre pose (brique 16, Q) a déjà porté closure : le deb d'essai seul, un Job, aucun patch
# Usage (racine du worktree) : ACCORD='…' DISTRO=rke2 mise exec -- bash poc/benchmarks/remplacant-go/banc/pose_liste.sh temoin
# Répétition sans cluster : banc/pose_liste_banc.sh (FAUX=<dossier du faux kubectl>).
set -euo pipefail
export LC_ALL=C
ici=$(cd "$(dirname "$0")/.." && pwd)
. "$ici/../../bricks/08-trust-plane/politique.sh"
trap - EXIT   # celui de politique.sh vise son propre dossier de travail
for f in $(declare -F | awk '$3 ~ /^etape_/ {print $3}'); do unset -f "$f"; done   # seules les étapes de ce script sont appelables
T=${FAUX:+$FAUX/travail}; T=${T:-$HOME/.cache/supply-chain-argo-l3/remplacant-go/pose-liste}
JX=${FAUX:+$FAUX/journaux}; JX=${JX:-$ici/resultats}
mkdir -p "$T" "$JX"
if [ -n "${FAUX:-}" ]; then
  export KUBECONFIG=/dev/null
  [ "$(command -v kubectl)" = "$FAUX/bin/kubectl" ] || { echo "KO   répétition : le kubectl trouvé n'est pas le faux" >&2; exit 1; }
fi
PRINCIPALE=claude/focused-fermi-ul5y20; INSCRITE=4d10f2b7
LISTE=poc/bricks/08-trust-plane/politique/porte/taches.yml
AVANT=f09d666e844b98f6; APRES=1dbe9f5bb4c0e1c6; AJOUTEES="6a97118d 0765bf98"; NB_APRES=26
DEB=builds/sample-app-deb@sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6
IMG=builds/sample-app@$APP_DIGEST
ESSAI=builds/essai-closure-deb@${DEB#*@}   # même contenu que le deb en service, provenance qui cite la fermeture de closure
SRC=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')
IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")
ECARTS=0; POSEE=0; CONFORME=0; AUTRES=""

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
champ() { cut -d'|' -f"$2" <<< "$1"; }
toutes() { awk '{split($1, a, "/"); print (a[1] == a[2] && a[1] > 0 && a[1] ~ /^[0-9]+$/) ? "toutes" : $1}' <<< "$1"; }
empreinte() { sha256sum | cut -c1-16; }
cm() { kubectl get cm -n porte porte -o json < /dev/null; }
cm_taches() { cm | jq -j '.data["taches.yml"]'; }
autres_cles() { cm | jq -r '.data | to_entries[] | select(.key != "taches.yml") | "\(.key) \(.value | @base64)"' | empreinte; }
refs() { grep -o 'ref: sha256:[0-9a-f]*' | cut -c13-20; }
regles() { jq -r '[.components[] | .successes[]? | .metadata.code | select(startswith("porte."))] | unique | join(",")' "$T/porte-$(cat "$T/$1.nom").json"; }
accord() { [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }; echo "accord du propriétaire, recopié : « $ACCORD »"; }
calme() { # rien d'autre en cours : ni construction, ni jugement de la porte
  attendu "PipelineRuns en cours dans builds" "$(kubectl get pipelineruns -n builds -o json < /dev/null | jq '[.items[] | select((.status.conditions[0].status // "Unknown") == "Unknown")] | length')" 0
  attendu "Jobs en cours dans porte" "$(kubectl get jobs -n porte -o json < /dev/null | jq '[.items[] | select((.status.active // 0) > 0)] | length')" 0
}
patcher() { # valeur attendue dans le cluster, valeur neuve (fichiers) [option] : refusé par l'API si la liste a changé entre-temps
  jq -n --rawfile a "$1" --rawfile b "$2" '[{op: "test", path: "/data/taches.yml", value: $a}, {op: "replace", path: "/data/taches.yml", value: $b}]' > "$T/patch.json"
  kubectl patch cm -n porte porte --type json --patch-file "$T/patch.json" ${3:+"$3"} < /dev/null > /dev/null
}
constantes() { grep -E '^(PORTE|PORTE_DIGEST|OUTILS|OUTILS_DIGEST|DEPOT_BUNDLES|TETE_J2|SAMPLE_APP|APP_DIGEST|REG|REG_HOTE)=' | awk '{print $1}' | empreinte; }
listes() { # liste inscrite, lue dans git ; celle de la tête de la principale doit être la même
  git -C "$repo" show "$INSCRITE:$LISTE" > "$T/taches-apres.yml"
  attendu "liste inscrite ($INSCRITE), empreinte" "$(empreinte < "$T/taches-apres.yml")" "$APRES"
  attendu "liste de la principale ($(git -C "$repo" rev-parse --short=8 "$PRINCIPALE"))" "$(git -C "$repo" show "$PRINCIPALE:$LISTE" | empreinte)" "$APRES"
  attendu "gabarit du Job = celui de la principale" "$(empreinte < "$here/politique/porte-job.yaml")" "$(git -C "$repo" show "$PRINCIPALE:poc/bricks/08-trust-plane/politique/porte-job.yaml" | empreinte)"
  attendu "images et constantes du Job = celles de la principale" "$(cat "$here/politique.sh" "$here/commun.sh" | constantes)" "$({ git -C "$repo" show "$PRINCIPALE:poc/bricks/08-trust-plane/politique.sh"; git -C "$repo" show "$PRINCIPALE:poc/bricks/08-trust-plane/commun.sh"; } | constantes)"
}
patch_a_blanc() { # le vrai patch, refusé d'écrire par --dry-run=server ; puis avec une valeur de test fausse, que l'API doit refuser
  patcher "$T/taches-avant.yml" "$T/taches-apres.yml" --dry-run=server; echo "OK   PL-1 patch à blanc accepté par l'API"
  if patcher "$T/taches-apres.yml" "$T/taches-avant.yml" --dry-run=server 2> "$T/blanc.err"; then echo "KO   PL-1 patch à blanc accepté malgré un test faux" >&2; exit 1; fi
  echo "     message de l'API : $(tr '\n' ' ' < "$T/blanc.err" | cut -c1-200)"   # libellé réel inconnu avant le premier passage : seule une panne d'accès est écartée
  attendu "PL-1 patch à blanc, test faux : refusé, et pas faute d'accès" "$(grep -qiE 'forbidden|unauthorized|refused|timeout|no route|unable to connect' "$T/blanc.err" && echo "faute d'accès" || echo oui)" oui
  attendu "PL-1 liste du cluster après les deux essais à blanc" "$(cm_taches | empreinte)" "$AVANT"
}
juge() { # nom-court image : ligne VERDICT, gardée ; arrêt si ec n'a rien rendu
  local nom v; nom=closure-$1-$(date -u +%H%M%S); echo "$nom" > "$T/$1.nom"
  v=$(juger "$nom" "$REG/$2" policy.yaml porte "$SRC" "$REG/$DEPOT_BUNDLES"); echo "$v" | tee "$T/$1.verdict"
  [ "$(champ "$v" 1)" = VERDICT ] || { echo "KO   $1 : la porte n'a rendu aucun verdict" >&2; exit 1; }
}
trois() { champ "$1" 3-5; }   # succès|violations|avertissements de ec
annexes() { echo "$(champ "$1" 7)|$(toutes "$(champ "$1" 8)")|$(champ "$1" 9)|$(champ "$1" 11)"; }   # horodatage, enveloppes, VSA, scan

reposer() { # ancienne liste reposée ; jamais par-dessus une liste inconnue
  local e; echo "## retour à l'ancienne liste"
  [ "$(empreinte < "$T/taches-avant.yml")" = "$AVANT" ] || { echo "KO   ancienne liste sauvée : empreinte inattendue, rien reposé" >&2; return 1; }
  e=$(cm_taches | empreinte)
  case $e in
    "$AVANT") echo "OK   l'ancienne liste est déjà en place, rien à reposer" ;;
    "$APRES") patcher "$T/taches-apres.yml" "$T/taches-avant.yml"; echo "patch de retour : code $?" ;;
    *) echo "KO   liste inconnue dans le cluster ($e) : rien reposé, elle vient de quelqu'un d'autre" >&2; return 1 ;;
  esac
  e=$(cm_taches | empreinte); [ "$e" = "$AVANT" ] || { echo "KO   liste du cluster : $e (attendu : $AVANT)" >&2; return 1; }
  echo "OK   liste du cluster = ancienne liste : $e"
  if [ -n "$AUTRES" ]; then e=$(autres_cles); [ "$e" = "$AUTRES" ] || { echo "KO   autres clés : $e (attendu : $AUTRES)" >&2; return 1; }; echo "OK   autres clés inchangées : $e"; fi
}
# Un SIGKILL n'exécute aucun piège : si le journal de pose n'a ni « liste posée » ni « RETOUR fait », lancer l'étape retour.
retour_auto() {
  local rc=$?
  trap - EXIT
  if [ "$POSEE" = 1 ] && [ "$CONFORME" != 1 ]; then
    set +e
    echo "## sortie après le patch sans non-régression conforme (code $rc) : retour automatique"
    if reposer; then echo "RETOUR fait ; décision avec le propriétaire"; else echo "KO   retour automatique incomplet : décision avec le propriétaire"; fi
    exit 1
  fi
  exit "$rc"
}

etape_temoin() {
  local c x
  accord; rm -f "$T/temoin.ok"; listes
  c=$(cm_taches | empreinte); attendu "PL-1 liste du cluster" "$c" "$AVANT"
  cm_taches > "$T/taches-avant.yml"; attendu "PL-1 ancienne liste sauvée" "$(empreinte < "$T/taches-avant.yml")" "$c"
  for x in policy.yaml porte.rego; do attendu "PL-1 $x du cluster = principale" "$(cm | jq -j --arg k "$x" '.data[$k]' | empreinte)" "$(git -C "$repo" show "$PRINCIPALE:${LISTE%/*}/$x" | empreinte)"; done
  patch_a_blanc; calme; find "$T" -maxdepth 1 \( -name '*.verdict' -o -name '*.nom' \) -delete
  echo "## deb en service, ancienne liste"; juge avant-deb "$DEB"
  attendu "PL-2 deb en service : succès, violations, avertissements" "$(trois "$(cat "$T/avant-deb.verdict")")" "true||trusted_task.tagged"
  echo "## image en service, ancienne liste"; juge avant-image "$IMG"
  attendu "PL-2 image en service : succès, violations" "$(champ "$(cat "$T/avant-image.verdict")" 3-4)" "true|"
  echo "## deb d'essai construit avec closure, ancienne liste"; juge avant-essai "$ESSAI"
  attendu "PL-3 deb de closure : refusé, et par la liste seule" "$(champ "$(cat "$T/avant-essai.verdict")" 3-4)" "false|porte.fermeture_plateforme"
  for x in deb image essai; do echo "     $x : horodatage|enveloppes|VSA|scan : $(annexes "$(cat "$T/avant-$x.verdict")") ; règles porte.* : $(regles avant-$x)"; done
  date -u +%s > "$T/temoin.ok"
}

juger_essai() {
  echo "## deb d'essai construit avec closure, liste posée"; juge apres-essai "$ESSAI"
  mesure "PL-6 deb de closure : succès, violations" "$(champ "$(cat "$T/apres-essai.verdict")" 3-4)" "true|"
  mesure "PL-6 porte.fermeture_plateforme parmi les succès" "$(regles apres-essai | tr ',' '\n' | grep -cx porte.fermeture_plateforme || true)" 1
  mesure "PL-7 deb de closure : VSA ; scan" "$(champ "$(cat "$T/apres-essai.verdict")" 9) ; $(champ "$(cat "$T/apres-essai.verdict")" 11)" "refus ; refus"
}
etape_essai() { # si une autre pose a déjà porté closure : PL-6 et PL-7 seules, un Job, aucun patch
  accord; for x in $AJOUTEES; do attendu "référence $x dans la liste du cluster ($(cm_taches | empreinte))" "$(cm_taches | refs | grep -c "^$x" || true)" 1; done
  calme; juger_essai; echo "écarts : $ECARTS"; [ "$ECARTS" = 0 ]
}

etape_pose() {
  local x
  accord; listes
  for x in deb image essai; do [ -s "$T/avant-$x.verdict" ] || { echo "KO   témoin absent : $x (étape temoin d'abord)" >&2; exit 1; }; done
  attendu "témoins complets, de moins de deux heures" "$([ -s "$T/temoin.ok" ] && [ $(($(date -u +%s) - $(cat "$T/temoin.ok"))) -lt 7200 ] && echo oui || echo non)" oui
  attendu "ancienne liste sauvée" "$(empreinte < "$T/taches-avant.yml")" "$AVANT"
  attendu "liste du cluster, avant le patch" "$(cm_taches | empreinte)" "$AVANT"
  calme; AUTRES=$(autres_cles); echo "autres clés de la ConfigMap (empreinte) : $AUTRES"
  trap retour_auto EXIT; POSEE=1
  patcher "$T/taches-avant.yml" "$T/taches-apres.yml"
  attendu "PL-4 liste du cluster = liste inscrite" "$(cm_taches | empreinte)" "$APRES"
  for x in $AJOUTEES; do attendu "PL-4 référence $x" "$(cm_taches | refs | grep -c "^$x" || true)" 1; done
  attendu "PL-4 références en tout ; d'avant, absentes" "$(cm_taches | refs | wc -l) ; $(comm -23 <(refs < "$T/taches-avant.yml" | sort) <(cm_taches | refs | sort) | wc -l)" "$NB_APRES ; 0"
  attendu "PL-4 autres clés inchangées" "$(autres_cles)" "$AUTRES"
  echo "## deb en service, liste posée"; juge apres-deb "$DEB"
  echo "## image en service, liste posée"; juge apres-image "$IMG"
  for x in deb image; do
    attendu "PL-5 $x en service : comme avant" "$(trois "$(cat "$T/apres-$x.verdict")")" "$(trois "$(cat "$T/avant-$x.verdict")")"
    attendu "PL-5 $x en service, règles porte.* : comme avant" "$(regles apres-$x)" "$(regles avant-$x)"
  done
  CONFORME=1; trap - EXIT
  echo "liste posée : $(cm_taches | empreinte) ; non-régression conforme ; plus de retour automatique"
  for x in deb image; do mesure "PL-5 $x : horodatage, VSA, scan comme avant" "$(annexes "$(cat "$T/apres-$x.verdict")")" "$(annexes "$(cat "$T/avant-$x.verdict")")"; done
  juger_essai
  echo "écarts sans retour : $ECARTS"
  [ "$ECARTS" = 0 ] || { echo "KO   écarts après la non-régression : liste laissée posée, décision avec le propriétaire" >&2; exit 1; }
}

graf() { # expression Loki : comptes par job, jamais de corps de réponse
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
    | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" "https://${REG_HOTE%:*}:3001/api/ds/query" -H 'Content-Type: application/json' \
      -d "$(jq -nc --arg e "$1" '{queries: [{refId: "A", datasource: {uid: "loki"}, expr: $e, queryType: "instant"}], from: "now-3h", to: "now"}')" \
    | jq -r '.results.A.frames[]? | ([.schema.fields[].labels // empty] | add // {} | to_entries | map(.key + "=" + .value) | join(",")) + " " + ((.data.values[1] // [])[-1] | tostring)'; }
etape_loki() {
  local g; accord
  g=$(graf 'sum by (job) (count_over_time({job=~".+"} |= "porte-closure-" [3h]))'); echo "$g"
  mesure "PL-8 Jobs de la porte dans Loki, événements Kubernetes" "$(awk '$1 == "job=evenements-k8s" && $2 > 0 {print "oui"}' <<< "$g" | grep . || echo non)" oui
  # Le flux d'audit porte source="audit-k8s" et pas de job : chercher dans {job=~".+"} ne trouverait que l'écho de ses propres requêtes
  g=$(graf 'sum by (source) (count_over_time({source="audit-k8s"} |= "namespaces/porte/configmaps/porte?fieldManager" |= "\"verb\":\"patch\"" |= "\"code\":200" [3h]))'); echo "$g"
  mesure "PL-8 patchs réels de la liste dans l'audit de l'API" "$(awk '{s += $2} END {print s + 0}' <<< "$g")" 1
  [ "$ECARTS" = 0 ]
}
etape_retour() { accord; git -C "$repo" show "$INSCRITE:$LISTE" > "$T/taches-apres.yml"; AUTRES=$(autres_cles); reposer; }

[ $# -gt 0 ] || { echo "étape attendue : temoin, pose, loki, retour ou essai" >&2; exit 2; }
for e in "$@"; do
  case $e in temoin|pose|loki|retour|essai) ;; *) echo "étape inconnue : $e" >&2; exit 2 ;; esac
  j=$JX/pose-liste-$e.txt
  [ ! -e "$j" ] || { echo "KO   journal existant ${j##*/} : le renommer en -passageN d'abord" >&2; exit 1; }
  set +e   # la ligne « # fin » est écrite même si l'étape échoue
  { set -e; echo "# pose_liste.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), script $(empreinte < "$0")${FAUX:+, RÉPÉTITION SANS CLUSTER}"; "etape_$e"; } 2>&1 \
    | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" | sed -u "s#$IP_RE#[adresse du registre]#g" | tee "$j"
  rc=${PIPESTATUS[0]}; echo "# fin $(date -u +%FT%TZ), code $rc" | tee -a "$j"; [ "$rc" = 0 ] || exit 1
done
