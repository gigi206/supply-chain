#!/usr/bin/env bash
# shellcheck disable=SC2154   # repo, here, REG, REG_HOTE, S, P, SAMPLE_APP, TETE_J2, DEPOT_BUNDLES : définis par politique.sh et commun.sh
# Brique 16, Ubuntu 24.04, Q : pose de la liste revue de 9fd27fcb (30 références, empreinte 2a44a9dd) dans la ConfigMap porte/porte,
# clé taches.yml seule (accord « 1 » du propriétaire, 2026-12-28T21:08:50Z). Prédictions QS-1 à QS-13 : resultats/u24-q-predictions.md.
# Dérivé de d12-q-pose.sh ; patch conditionnel et essais à blanc repris de pose_liste.sh (session closure). Pas d'attente du CronJob
# d'horodatage : OpenBao reste scellé, et les artefacts jugés sont déjà horodatés.
# Quatre Jobs de la porte (porte-16-u24q-…, noms neufs, gardés) :
#   1 deb trixie en service 17cc214b, liste en service  : témoin de non-régression
#   2 deb noble 9a39e898, liste en service                : témoin négatif (refus attendu par la liste)
#   3 17cc214b, liste posée                               : non-régression (seul critère du retour automatique)
#   4 9a39e898, liste posée                               : les codes de la liste disparaissent ; Job en échec (ni VSA ni scan)
# Étapes (journal resultats/u24-q-<étape>.log ; un journal existant n'est jamais réécrit : le renommer en -passageN d'abord) :
#   temoin  QS-1 à QS-7 : listes, deux patchs à blanc, Jobs 1 et 2 ; arrêt avant tout patch sur QS-1 à QS-4 ou QS-6
#   pose    QS-8 à QS-12 : patch, contrôles, Job 3 (comparé au Job 1), puis Job 4. Toute sortie entre le patch et une comparaison
#           conforme du Job 3 repose la liste d'avant (piège EXIT). Écarts du Job 4 : consignés, sans retour
#   grafana QS-13 : comptes de lignes dans Loki (lecture, compte auditeur), à lancer quelques minutes après pose
#   retour  liste d'avant reposée à la main, sur demande du propriétaire
# Usage (racine du dépôt) : ACCORD='…' DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-q-pose.sh temoin
# Répétition sans cluster : u24-q-pose-banc.sh (FAUX=<dossier du faux kubectl>).
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
. "$h/../08-trust-plane/politique.sh"   # here (08), repo, commun.sh, juger
trap - EXIT   # celui de politique.sh vise son propre dossier de travail
for f in $(declare -F | awk '$3 ~ /^etape_/ {print $3}'); do unset -f "$f"; done   # seules les étapes de ce script sont appelables
T=${FAUX:+$FAUX/travail}; T=${T:-$HOME/.cache/supply-chain-poc/16/u24-q-pose}
JX=${FAUX:+$FAUX/journaux}; JX=${JX:-$h/resultats}
mkdir -p "$T" "$JX"
if [ -n "${FAUX:-}" ]; then
  export KUBECONFIG=/dev/null
  [ "$(command -v kubectl)" = "$FAUX/bin/kubectl" ] || { echo "KO   répétition : le kubectl trouvé n'est pas le faux" >&2; exit 1; }
fi
L=$here/politique/porte/taches.yml
AVANT=1dbe9f5bb4c0e1c6   # liste de 4d10f2b7, posée le 28/12 par la session closure
APRES=2a44a9dd6e01fb6a   # liste de 9fd27fcb
AJOUTEES="18d7f11a a4ec4cde 6802c974 cb712b35"
NB_APRES=30
GRAF=https://${REG_HOTE%:*}:3001
IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")
# Digests lus dans les fichiers, jamais recopiés
DEB=$(sed -n 's#^DEB=\(builds/sample-app-deb@sha256:[0-9a-f]\{64\}\) .*#\1#p' "$h/auto-amorcage/pose.sh")
NOBLE=$(sed -n "s#^image publiée : $REG/\(builds/sample-app-ubuntu2404@sha256:[0-9a-f]\{64\}\)\$#\1#p" "$h/resultats/u24-d2-build.log")
SRC=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')
REGLES=porte.construction_kata,porte.fermeture_plateforme,porte.image_signature,porte.preparation_appariee,porte.taches_vues
ECARTS=0; CONFORME=0; POSEE=0; AUTRES=""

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
a_code() { grep -x -- "$2" <<< "${1//,/$'\n'}" > /dev/null; }   # liste de codes séparés par des virgules, code
accord() { [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }; echo "accord du propriétaire, recopié : « $ACCORD »"; }
calme() { # rien d'autre en cours : ni construction, ni jugement de la porte
  attendu "PipelineRuns en cours dans builds" "$(kubectl get pipelineruns -n builds -o json < /dev/null | jq '[.items[] | select(.status.completionTime == null)] | length')" 0
  attendu "Jobs en cours dans porte" "$(kubectl get jobs -n porte -o json < /dev/null | jq '[.items[] | select((.status.active // 0) > 0)] | length')" 0
}
patcher() { # valeur attendue dans le cluster, valeur neuve (fichiers) [option] : refusé par l'API si la liste a changé entre-temps
  jq -n --rawfile a "$1" --rawfile b "$2" '[{op: "test", path: "/data/taches.yml", value: $a}, {op: "replace", path: "/data/taches.yml", value: $b}]' > "$T/patch.json"
  kubectl patch cm -n porte porte --type json --patch-file "$T/patch.json" ${3:+"$3"} < /dev/null > /dev/null
}
listes() { # liste du dépôt = HEAD = celle de l'accord ; copie de travail ; digests lus
  attendu "QS-1 liste de HEAD : empreinte" "$(git -C "$repo" show HEAD:poc/bricks/08-trust-plane/politique/porte/taches.yml | empreinte)" "$APRES"
  cp "$L" "$T/taches-apres.yml"
  attendu "QS-1 liste du dépôt : empreinte" "$(empreinte < "$T/taches-apres.yml")" "$APRES"
  attendu "deb en service lu dans pose.sh" "$(grep -c . <<< "$DEB")|${DEB#*@}" "1|sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6"
  attendu "deb noble lu dans u24-d2-build.log" "$(grep -c . <<< "$NOBLE")|${NOBLE#*@}" "1|sha256:9a39e898b5dfe5b0cb1f28d2be348b57b613ad77358f420ddb7c7b3a4d0a2b0d"
}
patch_a_blanc() { # le vrai patch sans écriture (--dry-run=server) ; puis avec un test faux, que l'API doit refuser
  patcher "$T/taches-avant.yml" "$T/taches-apres.yml" --dry-run=server; echo "OK   patch à blanc accepté par l'API"
  if patcher "$T/taches-apres.yml" "$T/taches-avant.yml" --dry-run=server 2> "$T/blanc.err"; then echo "KO   patch à blanc accepté malgré un test faux" >&2; exit 1; fi
  attendu "patch à blanc, test faux : refusé, et pas faute d'accès" "$(grep -iE 'forbidden|unauthorized|refused|timeout|no route|unable to connect' "$T/blanc.err" > /dev/null && echo "faute d'accès" || echo oui)" oui
  attendu "liste du cluster après les deux essais à blanc" "$(cm_taches | empreinte)" "$AVANT"
}
juge() { # nom-court image : ligne VERDICT, gardée ; arrêt si ec n'a rien rendu
  local nom v; nom=16-u24q-$1-$(date -u +%H%M%S); echo "$nom" > "$T/$1.nom"
  v=$(juger "$nom" "$REG/$2" policy.yaml porte "$SRC" "$REG/$DEPOT_BUNDLES"); echo "$v"; printf '%s\n' "$v" > "$T/$1.verdict"
  [ "$(champ "$v" 1)" = VERDICT ] || { echo "KO   $1 : la porte n'a rendu aucun verdict" >&2; exit 1; }
}
lu() { cat "$T/$1.verdict"; }
trois() { champ "$(lu "$1")" 3-5; }   # succès|violations|avertissements de ec
annexes() { local v; v=$(lu "$1"); echo "$(champ "$v" 7)|$(toutes "$(champ "$v" 8)")|$(champ "$v" 9)|$(champ "$v" 11)"; }   # horodatage, enveloppes, VSA, scan
couvertes() { champ "$(lu "$1")" 8 | cut -d' ' -f1; }

reposer() { # liste d'avant reposée ; jamais par-dessus une liste inconnue
  local e; echo "## retour à la liste d'avant"
  [ "$(empreinte < "$T/taches-avant.yml")" = "$AVANT" ] || { echo "KO   liste d'avant sauvée : empreinte inattendue, rien reposé" >&2; return 1; }
  e=$(cm_taches | empreinte)
  case $e in
    "$AVANT") echo "OK   la liste d'avant est déjà en place, rien à reposer" ;;
    "$APRES") patcher "$T/taches-apres.yml" "$T/taches-avant.yml"; echo "patch de retour : code $?" ;;
    *) echo "KO   liste inconnue dans le cluster ($e) : rien reposé, elle vient de quelqu'un d'autre" >&2; return 1 ;;
  esac
  e=$(cm_taches | empreinte); [ "$e" = "$AVANT" ] || { echo "KO   liste du cluster : $e (attendu : $AVANT)" >&2; return 1; }
  echo "OK   liste du cluster = liste d'avant : $e"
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
  local c x viol
  accord
  [ -n "${FAUX:-}" ] || find ~/.cache/supply-chain-poc/16/u24-q-pose -maxdepth 1 \( -name '*.verdict' -o -name '*.nom' -o -name temoin.ok \) -delete   # chemin littéral (règle)
  listes
  c=$(cm_taches | empreinte); attendu "QS-2 liste du cluster" "$c" "$AVANT"
  cm_taches > "$T/taches-avant.yml"; attendu "QS-2 liste d'avant sauvée" "$(empreinte < "$T/taches-avant.yml")" "$c"
  for x in policy.yaml porte.rego; do attendu "$x du cluster = dépôt" "$(cm | jq -j --arg k "$x" '.data[$k]' | empreinte)" "$(empreinte < "$here/politique/porte/$x")"; done
  attendu "QS-9 autres clés, avant" "$(autres_cles | cut -c1-8)" 7a27c02b
  patch_a_blanc; calme
  echo "## Job 1 : $DEB, liste en service"; juge avant-trixie "$DEB"
  attendu "QS-3 Job 1 : succès, violations, avertissements" "$(trois avant-trixie)" "true||trusted_task.tagged"
  attendu "QS-4 Job 1 : règles porte.* parmi les succès" "$(regles avant-trixie)" "$REGLES"
  mesure "QS-5 Job 1 : horodatage ; enveloppes ; VSA" "$(annexes avant-trixie | cut -d'|' -f1,3) ; $(couvertes avant-trixie)" "ok|ok ; 8/8"
  echo "relevé (non compté) QS-5 Job 1, scan : $(champ "$(lu avant-trixie)" 11) (prédit : ok ou refus)"
  echo "## Job 2 : $NOBLE, liste en service (témoin négatif)"; juge avant-noble "$NOBLE"
  viol=$(champ "$(lu avant-noble)" 4)
  attendu "QS-6 Job 2 : succès de ec" "$(champ "$(lu avant-noble)" 3)" false
  if ! a_code "$viol" porte.fermeture_plateforme && ! a_code "$viol" trusted_task.trusted; then
    echo "KO   QS-6 Job 2 : aucun des deux codes de la liste ($viol) : témoin négatif non discriminant, arrêt avant le patch" >&2; exit 1
  fi
  mesure "QS-6 Job 2 : violations" "$viol" porte.fermeture_plateforme,trusted_task.trusted
  mesure "QS-7 Job 2 : horodatage, VSA, scan ; enveloppes" "$(annexes avant-noble) ; $(couvertes avant-noble)" "ok|toutes|refus|refus ; 2/2"
  mesure "QS-7 Job 2 : scan.scan_present parmi les codes du scan" "$(a_code "$(champ "$(lu avant-noble)" 12 | cut -d' ' -f1)" scan.scan_present && echo oui || echo non)" oui
  echo "     règles porte.* parmi les succès du Job 2 (relevé) : $(regles avant-noble)"
  echo "écarts sans arrêt : $ECARTS"
  date -u +%s > "$T/temoin.ok"
}

etape_pose() {
  local x a viol
  accord; listes
  a=$(( $(date -u +%s) - $(cat "$T/temoin.ok" 2> /dev/null || echo 0) ))
  attendu "témoins complets, de moins de deux heures" "$([ "$a" -lt 7200 ] && echo oui || echo non)" oui
  attendu "liste d'avant sauvée" "$(empreinte < "$T/taches-avant.yml")" "$AVANT"
  attendu "liste du cluster, avant le patch" "$(cm_taches | empreinte)" "$AVANT"
  calme
  AUTRES=$(autres_cles); echo "autres clés de la ConfigMap (empreinte) : $AUTRES"
  trap retour_auto EXIT
  POSEE=1
  echo "patch lancé à $(date -u +%FT%TZ)"
  patcher "$T/taches-avant.yml" "$T/taches-apres.yml"
  attendu "QS-8 liste du cluster = dépôt" "$(cm_taches | empreinte)" "$APRES"
  for x in $AJOUTEES; do attendu "QS-8 référence $x" "$(cm_taches | refs | grep -c "^$x" || true)" 1; done
  attendu "QS-8 références en tout ; d'avant, absentes" "$(cm_taches | refs | wc -l) ; $(comm -23 <(refs < "$T/taches-avant.yml" | sort) <(cm_taches | refs | sort) | wc -l)" "$NB_APRES ; 0"
  attendu "QS-9 autres clés inchangées" "$(autres_cles)" "$AUTRES"
  echo "## Job 3 : $DEB, liste posée"; juge apres-trixie "$DEB"
  attendu "QS-10 Job 3 = Job 1 : succès, violations, avertissements" "$(trois apres-trixie)" "$(trois avant-trixie)"
  attendu "QS-10 Job 3 = Job 1 : règles porte.* parmi les succès" "$(regles apres-trixie)" "$(regles avant-trixie)"
  CONFORME=1
  trap - EXIT
  echo "liste posée : $(cm_taches | empreinte) ; non-régression conforme ; plus de retour automatique"
  mesure "QS-10 Job 3 = Job 1 : horodatage, VSA, scan (sans retour)" "$(annexes apres-trixie)" "$(annexes avant-trixie)"
  echo "## Job 4 : $NOBLE, liste posée"; juge apres-noble "$NOBLE"
  viol=$(champ "$(lu apres-noble)" 4)
  mesure "QS-11 Job 4 : succès, violations" "$(champ "$(lu apres-noble)" 3)|$viol" "true|"
  mesure "QS-11 Job 4 : règles porte.* parmi les succès" "$(regles apres-noble)" "$REGLES"
  mesure "QS-12 Job 4 : horodatage, VSA, scan ; enveloppes" "$(annexes apres-noble) ; $(couvertes apres-noble)" "ok|toutes|refus|refus ; 2/2"
  echo "     avertissements du Job 4 (relevé) : $(champ "$(lu apres-noble)" 5)"
  echo "écarts sans retour : $ECARTS"
  [ "$ECARTS" = 0 ] || { echo "KO   écarts après la comparaison du Job 3 : liste laissée posée, décision avec le propriétaire" >&2; exit 1; }
}

loki() { # expression, instant (époque, s) : somme des lignes, « illisible » si la requête échoue ; jamais de corps de réponse
  local c
  jq -nc --arg e "$1" --arg t "${2}000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: "loki"}, expr: $e, instant: true, range: false, queryType: "instant", maxLines: 1}]}' > "$T/q.json"
  c=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -q -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true)
  [ "$c" = 200 ] || { echo "illisible (HTTP ${c:-aucun})"; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then 0 else add end' "$T/r.json" 2> /dev/null || echo illisible
}
positif() { case $1 in ''|*[!0-9]*|0) echo non ;; *) echo oui ;; esac; }
etape_grafana() { # QS-13
  local t n x d
  accord
  # fenêtre ouverte à l'heure du patch : le patch de la session closure (20:46:22Z) n'y entre pas
  t=$(sed -n 's/^patch lancé à \(.*Z\)$/\1/p' "$h/resultats/u24-q-pose.log"); attendu "heure du patch lue dans u24-q-pose.log" "$(grep -c . <<< "$t")" 1
  n=$(date -u +%s); d=$((n - $(date -d "$t" +%s) + 2))
  x=$(loki "sum(count_over_time({source=\"evenements-k8s\"} |= \"porte-16-u24q-\" [3h]))" "$n")
  mesure "QS-13 Events nommant les Jobs de Q ($x lignes en 3 h)" "$(positif "$x")" oui
  x=$(loki "sum(count_over_time({source=\"audit-k8s\"} |= \"namespaces/porte/configmaps/porte?fieldManager\" [${d}s]))" "$n")
  mesure "QS-13 audit de l'API : patch de porte/porte depuis $t ($x lignes)" "$(positif "$x")" oui
  x=$(loki "sum(count_over_time({source=\"audit-k8s\"} |= \"namespaces/porte/configmaps/porte?fieldManager\" [45m]))" "$(date -d 2026-12-08T12:15:00Z +%s)")
  echo "relevé (non compté) patch de Debian 12, 08/12 de 11:30 à 12:15 UTC : $x lignes"
  x=$(loki "sum(count_over_time({source=\"audit-k8s\"}[45m]))" "$(date -d 2026-12-08T12:15:00Z +%s)")
  echo "relevé (non compté) toutes lignes de l'audit de l'API sur la même fenêtre : $x (0 : période absente de Loki, on ne conclut pas)"
  echo "écarts : $ECARTS"; [ "$ECARTS" = 0 ]
}

etape_retour() { accord; cp "$L" "$T/taches-apres.yml"; AUTRES=$(autres_cles); reposer; }

[ $# = 1 ] || { echo "usage : $0 temoin|pose|grafana|retour" >&2; exit 2; }
case $1 in temoin|pose|grafana|retour) ;; *) echo "étape inconnue : $1" >&2; exit 2 ;; esac
j=$JX/u24-q-$1.log
[ ! -e "$j" ] || { echo "KO   journal existant ${j##*/} : le renommer en -passageN d'abord" >&2; exit 1; }
exec 9> "${FAUX:-$HOME/.cache/supply-chain-poc/16}/u24-p-d.verrou"
flock -n 9 || { echo "KO   une étape de P, de D ou de Q tourne déjà" >&2; exit 1; }
set +e   # la ligne « # fin » est écrite même si l'étape échoue
{ set -e; echo "# u24-q-pose.sh $1, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), script $(empreinte < "$0")${FAUX:+, RÉPÉTITION SANS CLUSTER}"; "etape_$1"; } 2>&1 \
  | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" \
  | sed -u "s#$IP_RE#[adresse du registre]#g" | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
rc=${PIPESTATUS[0]}; echo "# fin $(date -u +%FT%TZ), code $rc" | tee -a "$j"; exit "$rc"
