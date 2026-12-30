#!/usr/bin/env bash
# shellcheck disable=SC2154   # repo, here, REG, REG_HOTE, S, P, SAMPLE_APP, TETE_J2, DEPOT_BUNDLES : définis par politique.sh et commun.sh
# Brique 21, étape D : pose de la liste revue du dépôt dans la ConfigMap porte/porte, clé taches.yml seule. Trois références de plus que
# dans le cluster (30 -> 33) : les deux tâches de caddy (37f0d395, 3883ee29) et construire-image en Go 1.26.12 (d55772f7, session closure).
# Prédictions Y-1 à Y-13 : resultats/d7-pose-predictions.md. Dérivé de 16-matrice-complete/u24-q-pose.sh, joué le 28/12.
# L'empreinte de la liste n'est pas écrite ici : les références le sont. temoin garde l'empreinte de HEAD, pose exige la même.
# Quatre Jobs de la porte (porte-21-pose-…, noms neufs, gardés) :
#   1 deb trixie en service 17cc214b, liste en service  : témoin de non-régression
#   2 caddy df740531, source déclarée, liste en service  : témoin négatif (refus attendu par la liste)
#   3 17cc214b, liste posée                              : non-régression (seul critère du retour automatique)
#   4 caddy, source déclarée, liste posée                : le code de la liste disparaît ; Job en échec (ni VSA ni scan)
# Étapes (journal resultats/caddy-pose-<étape>.log ; un journal existant n'est jamais réécrit : le renommer en -passageN d'abord) :
#   temoin  Y-1 à Y-7 : listes, deux patchs à blanc, Jobs 1 et 2 ; arrêt avant tout patch sur Y-1 à Y-4 ou Y-6
#   pose    Y-8 à Y-12 : patch, contrôles, Job 3 (comparé au Job 1), puis Job 4. Toute sortie entre le patch et une comparaison
#           conforme du Job 3 repose la liste d'avant (piège EXIT). Écarts du Job 4 : consignés, sans retour
#   grafana Y-13 : comptes de lignes dans Loki (lecture, compte auditeur), à lancer quelques minutes après pose
#   retour  liste d'avant reposée à la main, sur demande du propriétaire
# Usage (racine du dépôt) : ACCORD='…' DISTRO=rke2 mise exec -- bash poc/bricks/21-applications/caddy-pose.sh temoin
# Répétition sans cluster : caddy-pose-banc.sh (FAUX=<dossier du faux kubectl>).
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
. "$h/../08-trust-plane/politique.sh"   # here (08), repo, commun.sh, juger
trap - EXIT   # celui de politique.sh vise son propre dossier de travail
for f in $(declare -F | awk '$3 ~ /^etape_/ {print $3}'); do unset -f "$f"; done   # seules les étapes de ce script sont appelables
T=${FAUX:+$FAUX/travail}; T=${T:-$HOME/.cache/supply-chain-poc/21/caddy-pose}
JX=${FAUX:+$FAUX/journaux}; JX=${JX:-$h/resultats}
mkdir -p "$T" "$JX"
if [ -n "${FAUX:-}" ]; then
  export KUBECONFIG=/dev/null
  [ "$(command -v kubectl)" = "$FAUX/bin/kubectl" ] || { echo "KO   répétition : le kubectl trouvé n'est pas le faux" >&2; exit 1; }
fi
L=$here/politique/porte/taches.yml
AVANT=2a44a9dd6e01fb6a   # liste de 9fd27fcb, posée le 28/12 (u24-q-pose.log)
APRES=""                 # liste de HEAD, lue par listes
AJOUTEES="37f0d395 3883ee29 d55772f7"
NB_APRES=33
GRAF=https://${REG_HOTE%:*}:3001
IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")
# Digests lus dans les fichiers, jamais recopiés
DEB=$(sed -n 's#^DEB=\(builds/sample-app-deb@sha256:[0-9a-f]\{64\}\) .*#\1#p' "$h/../16-matrice-complete/auto-amorcage/pose.sh")
CADDY=$(sed -n "s#^IMAGE : $REG/\(builds/caddy@sha256:[0-9a-f]\{64\}\)\$#\1#p" "$h/resultats/caddy-plateforme-construire.log")
SRC=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')
SRC_CADDY=""   # déclaration approuvée, lue par listes (temoin, pose) : retour et grafana n'en dépendent pas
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
delta() { # liste d'avant, liste neuve : références ajoutées, retirées, total
  echo "$(comm -13 <(refs < "$1" | sort) <(refs < "$2" | sort) | paste -sd' ') ; $(comm -23 <(refs < "$1" | sort) <(refs < "$2" | sort) | wc -l) ; $(refs < "$2" | wc -l)"
}
listes() { # liste du dépôt = HEAD ; ses références, comparées à l'accord par delta ; copie de travail ; digests lus
  APRES=$(git -C "$repo" show HEAD:poc/bricks/08-trust-plane/politique/porte/taches.yml | empreinte); echo "liste de HEAD : $APRES"
  attendu "Y-1 liste de HEAD différente de celle en service" "$([ "$APRES" != "$AVANT" ] && echo oui || echo non)" oui
  SRC_CADDY=$(cd "$repo" && python3 -I poc/bricks/21-applications/applications.py source caddy) || { echo "KO   déclaration de caddy refusée ou absente" >&2; exit 1; }
  echo "source déclarée de caddy : $SRC_CADDY"
  cp "$L" "$T/taches-apres.yml"
  attendu "Y-1 liste du dépôt : empreinte" "$(empreinte < "$T/taches-apres.yml")" "$APRES"
  attendu "deb en service lu dans pose.sh" "$(grep -c . <<< "$DEB")|${DEB#*@}" "1|sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6"
  attendu "image de caddy lue dans caddy-plateforme-construire.log" "$(grep -c . <<< "$CADDY")|${CADDY#*@}" "1|sha256:df740531e3808c91a6e6314b4d8d386dff4ce0a205b5df25f3f57718ebd73c54"
}
patch_a_blanc() { # le vrai patch sans écriture (--dry-run=server) ; puis avec un test faux, que l'API doit refuser
  patcher "$T/taches-avant.yml" "$T/taches-apres.yml" --dry-run=server; echo "OK   patch à blanc accepté par l'API"
  if patcher "$T/taches-apres.yml" "$T/taches-avant.yml" --dry-run=server 2> "$T/blanc.err"; then echo "KO   patch à blanc accepté malgré un test faux" >&2; exit 1; fi
  attendu "patch à blanc, test faux : refusé, et pas faute d'accès" "$(grep -iE 'forbidden|unauthorized|refused|timeout|no route|unable to connect' "$T/blanc.err" > /dev/null && echo "faute d'accès" || echo oui)" oui
  attendu "liste du cluster après les deux essais à blanc" "$(cm_taches | empreinte)" "$AVANT"
}
juge() { # nom-court image source : ligne VERDICT, gardée ; arrêt si ec n'a rien rendu
  local nom v; nom=21-pose-$1-$(date -u +%H%M%S); echo "$nom" > "$T/$1.nom"
  v=$(juger "$nom" "$REG/$2" policy.yaml porte "$3" "$REG/$DEPOT_BUNDLES"); echo "$v"; printf '%s\n' "$v" > "$T/$1.verdict"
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
  [ -n "${FAUX:-}" ] || find ~/.cache/supply-chain-poc/21/caddy-pose -maxdepth 1 \( -name '*.verdict' -o -name '*.nom' -o -name temoin.ok \) -delete   # chemin littéral (règle)
  listes
  c=$(cm_taches | empreinte); attendu "Y-2 liste du cluster" "$c" "$AVANT"
  cm_taches > "$T/taches-avant.yml"; attendu "Y-2 liste d'avant sauvée" "$(empreinte < "$T/taches-avant.yml")" "$c"
  attendu "Y-2 références ajoutées ; retirées ; total" "$(delta "$T/taches-avant.yml" "$T/taches-apres.yml")" "$AJOUTEES ; 0 ; $NB_APRES"
  for x in policy.yaml porte.rego; do attendu "$x du cluster = dépôt" "$(cm | jq -j --arg k "$x" '.data[$k]' | empreinte)" "$(empreinte < "$here/politique/porte/$x")"; done
  attendu "Y-9 autres clés, avant" "$(autres_cles | cut -c1-8)" 7a27c02b
  patch_a_blanc; calme
  echo "## Job 1 : $DEB, liste en service"; juge avant-deb "$DEB" "$SRC"
  attendu "Y-3 Job 1 : succès, violations, avertissements" "$(trois avant-deb)" "true||trusted_task.tagged"
  attendu "Y-4 Job 1 : règles porte.* parmi les succès" "$(regles avant-deb)" "$REGLES"
  mesure "Y-5 Job 1 : horodatage ; enveloppes ; VSA" "$(annexes avant-deb | cut -d'|' -f1,3) ; $(couvertes avant-deb)" "ok|ok ; 8/8"
  echo "relevé (non compté) Y-5 Job 1, scan : $(champ "$(lu avant-deb)" 11) (prédit : ok ou refus)"
  echo "## Job 2 : $CADDY, liste en service (témoin négatif)"; juge avant-caddy "$CADDY" "$SRC_CADDY"
  viol=$(champ "$(lu avant-caddy)" 4)
  attendu "Y-6 Job 2 : succès de ec" "$(champ "$(lu avant-caddy)" 3)" false
  if ! a_code "$viol" trusted_task.trusted; then
    echo "KO   Y-6 Job 2 : sans le code de la liste ($viol) : témoin négatif non discriminant, arrêt avant le patch" >&2; exit 1
  fi
  mesure "Y-6 Job 2 : violations" "$viol" trusted_task.trusted
  mesure "Y-7 Job 2 : horodatage, enveloppes, VSA, scan" "$(annexes avant-caddy)" "ok|toutes|refus|refus"
  mesure "Y-7 Job 2 : scan.scan_present parmi les codes du scan" "$(a_code "$(champ "$(lu avant-caddy)" 12 | cut -d' ' -f1)" scan.scan_present && echo oui || echo non)" oui
  echo "     règles porte.* parmi les succès du Job 2 (relevé) : $(regles avant-caddy)"
  echo "écarts sans arrêt : $ECARTS"
  echo "$APRES" > "$T/apres.empreinte"; date -u +%s > "$T/temoin.ok"
}

etape_pose() {
  local x a viol
  accord; listes
  a=$(( $(date -u +%s) - $(cat "$T/temoin.ok" 2> /dev/null || echo 0) ))
  attendu "témoins complets, de moins de deux heures" "$([ "$a" -lt 7200 ] && echo oui || echo non)" oui
  attendu "liste de HEAD : celle des témoins" "$APRES" "$(cat "$T/apres.empreinte")"
  attendu "liste d'avant sauvée" "$(empreinte < "$T/taches-avant.yml")" "$AVANT"
  attendu "liste du cluster, avant le patch" "$(cm_taches | empreinte)" "$AVANT"
  calme
  AUTRES=$(autres_cles); echo "autres clés de la ConfigMap (empreinte) : $AUTRES"
  trap retour_auto EXIT
  POSEE=1
  echo "patch lancé à $(date -u +%FT%TZ)"
  patcher "$T/taches-avant.yml" "$T/taches-apres.yml"
  attendu "Y-8 liste du cluster = dépôt" "$(cm_taches | empreinte)" "$APRES"
  for x in $AJOUTEES; do attendu "Y-8 référence $x" "$(cm_taches | refs | grep -c "^$x" || true)" 1; done
  attendu "Y-8 références en tout ; d'avant, absentes" "$(cm_taches | refs | wc -l) ; $(comm -23 <(refs < "$T/taches-avant.yml" | sort) <(cm_taches | refs | sort) | wc -l)" "$NB_APRES ; 0"
  attendu "Y-9 autres clés inchangées" "$(autres_cles)" "$AUTRES"
  echo "## Job 3 : $DEB, liste posée"; juge apres-deb "$DEB" "$SRC"
  attendu "Y-10 Job 3 = Job 1 : succès, violations, avertissements" "$(trois apres-deb)" "$(trois avant-deb)"
  attendu "Y-10 Job 3 = Job 1 : règles porte.* parmi les succès" "$(regles apres-deb)" "$(regles avant-deb)"
  CONFORME=1
  trap - EXIT
  echo "liste posée : $(cm_taches | empreinte) ; non-régression conforme ; plus de retour automatique"
  mesure "Y-10 Job 3 = Job 1 : horodatage, VSA, scan (sans retour)" "$(annexes apres-deb)" "$(annexes avant-deb)"
  echo "## Job 4 : $CADDY, liste posée"; juge apres-caddy "$CADDY" "$SRC_CADDY"
  viol=$(champ "$(lu apres-caddy)" 4)
  mesure "Y-11 Job 4 : succès, violations" "$(champ "$(lu apres-caddy)" 3)|$viol" "true|"
  mesure "Y-11 Job 4 : règles porte.* parmi les succès" "$(regles apres-caddy)" "$REGLES"
  mesure "Y-12 Job 4 : horodatage, enveloppes, VSA, scan" "$(annexes apres-caddy)" "ok|toutes|refus|refus"
  echo "     avertissements du Job 4 (relevé) : $(champ "$(lu apres-caddy)" 5)"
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
etape_grafana() { # Y-13
  local t n x d
  accord
  # fenêtre ouverte à l'heure du patch
  t=$(sed -n 's/^patch lancé à \(.*Z\)$/\1/p' "$h/resultats/caddy-pose-pose.log"); attendu "heure du patch lue dans caddy-pose-pose.log" "$(grep -c . <<< "$t")" 1
  n=$(date -u +%s); d=$((n - $(date -d "$t" +%s) + 2))
  x=$(loki "sum(count_over_time({source=\"evenements-k8s\"} |= \"porte-21-pose-\" [3h]))" "$n")
  mesure "Y-13 Events nommant les Jobs de la pose ($x lignes en 3 h)" "$(positif "$x")" oui
  x=$(loki "sum(count_over_time({source=\"audit-k8s\"} |= \"namespaces/porte/configmaps/porte?fieldManager\" [${d}s]))" "$n")
  mesure "Y-13 audit de l'API : patch de porte/porte depuis $t ($x lignes)" "$(positif "$x")" oui
  echo "écarts : $ECARTS"; [ "$ECARTS" = 0 ]
}

etape_retour() { accord; cp "$L" "$T/taches-apres.yml"; APRES=$(empreinte < "$T/taches-apres.yml"); AUTRES=$(autres_cles); reposer; }

[ $# = 1 ] || { echo "usage : $0 temoin|pose|grafana|retour" >&2; exit 2; }
case $1 in temoin|pose|grafana|retour) ;; *) echo "étape inconnue : $1" >&2; exit 2 ;; esac
j=$JX/caddy-pose-$1.log
[ ! -e "$j" ] || { echo "KO   journal existant ${j##*/} : le renommer en -passageN d'abord" >&2; exit 1; }
exec 9> "${FAUX:-$HOME/.cache/supply-chain-poc/21}/caddy-pose.verrou"
flock -n 9 || { echo "KO   une étape de la pose tourne déjà" >&2; exit 1; }
set +e   # la ligne « # fin » est écrite même si l'étape échoue
{ set -e; echo "# caddy-pose.sh $1, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), script $(empreinte < "$0")${FAUX:+, RÉPÉTITION SANS CLUSTER}"; "etape_$1"; } 2>&1 \
  | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" \
  | sed -u "s#$IP_RE#[adresse du registre]#g" | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
rc=${PIPESTATUS[0]}; echo "# fin $(date -u +%FT%TZ), code $rc" | tee -a "$j"; exit "$rc"
