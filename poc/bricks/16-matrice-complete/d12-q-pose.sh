#!/usr/bin/env bash
# shellcheck disable=SC2154   # repo, here, REG, REG_HOTE, SAMPLE_APP, TETE_J2, DEPOT_BUNDLES : définis par politique.sh et commun.sh
# Brique 16, Debian 12, Q : pose de la liste revue de 6640becc (24 références, empreinte f09d666e) dans la ConfigMap porte/porte,
# seule clé taches.yml (accord « Poser (Reco.) » du propriétaire, question 2026-12-08T11:29:26Z, réponse 11:32:02Z). Prédictions :
# resultats/d12-q-predictions.md (T-1 à T-11, P-1 à P-3, J-1 à J-6, G-1, G-2). Modèle : auto-amorcage/pose.sh (cm_taches,
# autres_cles, juger et passage de politique.sh, piège de retour). La liste d'avant est lue dans la ConfigMap, jamais dans git.
# Quatre Jobs de la porte (noms neufs, gardés dans l'espace porte) :
#   1 deb trixie en service 17cc214b, liste en service  : témoin de non-régression
#   2 deb bookworm ca044da7, liste en service             : témoin négatif (refus attendu par la liste)
#   3 17cc214b, liste posée                               : non-régression (seul critère du retour automatique)
#   4 ca044da7, liste posée                               : les codes de la liste disparaissent ; Job en échec (ni VSA ni scan)
# Étapes (journal resultats/d12-q-<étape>.log ; un journal existant n'est jamais réécrit : le renommer en -passageN d'abord) :
#   temoin  T-1 à T-11 : liste du dépôt = HEAD ; cluster = 8951cb81 ; liste d'avant sauvée ; Jobs 1 et 2. Arrêt avant tout patch
#           si le Job 1 diffère du 06/12 ou n'a pas de verdict, ou si le Job 2 réussit ou ne porte aucun des deux codes de la liste
#   pose    P-1 à P-3, J-1 à J-6 : patch, contrôles, Job 3 (comparé au Job 1), puis Job 4. Toute sortie entre le patch et une
#           comparaison conforme du Job 3 repose la liste d'avant (piège EXIT). Écarts du Job 4 : consignés, sans retour
#   grafana G-1, G-2 : comptes de lignes dans Loki sur 3 h (lecture, compte auditeur), à lancer quelques minutes après pose
#   retour  liste d'avant reposée à la main, sur demande du propriétaire
# Usage (racine du dépôt) : ACCORD='Poser (Reco.)' DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/d12-q-pose.sh temoin
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
. "$h/../08-trust-plane/politique.sh"   # here (08), repo, commun.sh, juger, passage
for f in $(declare -F | awk '$3 ~ /^etape_/ {print $3}'); do unset -f "$f"; done   # seules les étapes de ce script sont appelables
T=$HOME/.cache/supply-chain-poc/16/q-pose
mkdir -p "$T"
L=$here/politique/porte/taches.yml
AVANT_ATTENDU=8951cb81a52b01aa   # liste de c1342317, posée le 06/12 (pose-pose.log de l'auto-amorçage)
APRES_ATTENDU=f09d666e844b98f6   # liste de 6640becc
AJOUTEES="c97c73d4 fda4f065 bde403c3"
O8=$HOME/.cache/supply-chain-poc/08
GRAF=https://${REG_HOTE%:*}:3001
IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")
# Digests lus dans les fichiers, jamais recopiés : deb en service (pose.sh de l'auto-amorçage), deb bookworm (journal de D2)
DEB=$(sed -n 's#^DEB=\(builds/sample-app-deb@sha256:[0-9a-f]\{64\}\) .*#\1#p' "$h/auto-amorcage/pose.sh")
DEB12=$(sed -n "s#^image publiée : $REG/\(builds/sample-app-deb12@sha256:[0-9a-f]\{64\}\)\$#\1#p" "$h/resultats/d12-d2-build.log")
DEB12_SUJET=$(sed -n "s#^OK   D2-29 sujet : $REG/\(builds/sample-app-deb12@sha256:[0-9a-f]\{64\}\)\$#\1#p" "$h/resultats/d12-d2-build.log")
SRC=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')   # pose.sh
REGLES=porte.construction_kata,porte.fermeture_plateforme,porte.image_signature,porte.preparation_appariee,porte.taches_vues
ECARTS=0; ECARTS_J1=0; CONFORME=0; POSEE=0; AUTRES=""

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
champ() { cut -d'|' -f"$2" <<< "$1"; }
toutes() { awk '{split($1, a, "/"); print (a[1] == a[2] && a[1] > 0 && a[1] ~ /^[0-9]+$/) ? "toutes" : $1}' <<< "$1"; }   # porte-go-9.sh
empreinte() { sha256sum | cut -c1-16; }
cm_taches() { kubectl get cm -n porte porte -o json < /dev/null | jq -j '.data["taches.yml"]'; }
autres_cles() { kubectl get cm -n porte porte -o json < /dev/null | jq -r '.data | to_entries[] | select(.key != "taches.yml") | "\(.key) \(.value | @base64)"' | empreinte; }
regles() { jq -r '[.components[] | .successes[]? | .metadata.code | select(startswith("porte."))] | unique | join(",")' "$1"; }
refs_cluster() { cm_taches | grep -o 'ref: sha256:[0-9a-f]*' | cut -c13-20; }
refs_fichier() { grep -o 'ref: sha256:[0-9a-f]*' "$1" | cut -c13-20; }
a_code() { grep -qx -- "$2" <<< "${1//,/$'\n'}"; }   # liste de codes séparés par des virgules, code
accord() { [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }; echo "accord du propriétaire, recopié : « $ACCORD »"; }
patcher() { kubectl patch cm -n porte porte --type merge -p "$(jq -n --rawfile t "$1" '{data: {"taches.yml": $t}}')" < /dev/null > /dev/null; }
pipelineruns() { kubectl get pipelineruns -n builds -o json < /dev/null | jq '[.items[] | select((.status.conditions[0].status // "Unknown") == "Unknown")] | length'; }
valeurs() {
  attendu "deb en service lu dans pose.sh" "$(grep -c . <<< "$DEB")|${DEB:21:15}" "1|@sha256:17cc214"
  attendu "deb bookworm lu dans d12-d2-build.log (image publiée)" "$(grep -c . <<< "$DEB12")|${DEB12:23:15}" "1|@sha256:ca044da"
  attendu "deb bookworm : image publiée = sujet de la provenance (D2-29)" "$DEB12_SUJET" "$DEB12"
}

reposer() { # liste d'avant reposée ; appelée par le piège EXIT de pose (errexit levé) ou par l'étape retour
  local e
  echo "## retour à la liste d'avant (~/.cache/supply-chain-poc/16/q-pose/taches-avant.yml)"
  [ "$(empreinte < "$T/taches-avant.yml")" = "$AVANT_ATTENDU" ] || { echo "KO   liste d'avant sauvée : empreinte inattendue, rien reposé" >&2; return 1; }
  patcher "$T/taches-avant.yml"; echo "patch de retour : code $?"
  e=$(cm_taches | empreinte)
  if [ "$e" = "$AVANT_ATTENDU" ]; then echo "OK   taches.yml du cluster = liste d'avant : $e"
  else echo "KO   taches.yml du cluster : $e (attendu : $AVANT_ATTENDU)" >&2; return 1; fi
  if [ -n "$AUTRES" ]; then
    e=$(autres_cles)
    if [ "$e" = "$AUTRES" ]; then echo "OK   autres clés inchangées : $e"
    else echo "KO   autres clés : $e (attendu : $AUTRES)" >&2; return 1; fi
  fi
}
# Piège EXIT de pose (pose.sh, banc pose-banc.sh B-1 et B-2) : retour si la liste est posée sans comparaison conforme du Job 3.
# Un SIGKILL n'exécute aucun piège : si le journal de pose n'a ni « liste posée » ni « RETOUR fait », lancer l'étape retour.
retour_auto() {
  local rc=$?
  trap - EXIT
  if [ "$POSEE" = 1 ] && [ "$CONFORME" != 1 ]; then
    set +e
    echo "## sortie après le patch sans comparaison conforme du Job 3 (code $rc, écarts J-1 : $ECARTS_J1) : retour automatique"
    if reposer; then echo "RETOUR fait ; décision avec le propriétaire"
    else echo "KO   retour automatique incomplet : décision avec le propriétaire"; fi
    exit 1
  fi
  exit "$rc"
}

job() { # nom-court image : ligne VERDICT de juger (Job porte-16-q-<nom-court>-HHMMSS)
  local nom
  nom=16-q-$1-$(date -u +%H%M%S)
  echo "$nom" > "$T/$1.nom"
  juger "$nom" "$REG/$2" policy.yaml porte "$SRC" "$REG/$DEPOT_BUNDLES"
}

etape_temoin() {
  local c v w n1 n2 viol
  accord; valeurs
  attendu "T-1 liste du dépôt : modifications hors commit" "$(git -C "$repo" status --porcelain -- "$L" | wc -l)" 0
  attendu "T-1 liste du dépôt : empreinte" "$(empreinte < "$L")" "$APRES_ATTENDU"
  c=$(cm_taches | empreinte)
  attendu "T-2 taches.yml du cluster" "$c" "$AVANT_ATTENDU"
  if [ -e "$T/taches-avant.yml" ]; then
    attendu "T-2 liste d'avant déjà sauvée, égale au cluster" "$(empreinte < "$T/taches-avant.yml")" "$c"
  else
    cm_taches > "$T/taches-avant.yml"
    attendu "T-2 liste d'avant sauvée depuis le cluster" "$(empreinte < "$T/taches-avant.yml")" "$c"
  fi
  echo "liste d'avant : ~/.cache/supply-chain-poc/16/q-pose/taches-avant.yml, $(grep -c 'ref: sha256:' "$T/taches-avant.yml") références"
  attendu "T-2 PipelineRuns en cours dans builds" "$(pipelineruns)" 0
  v=$(passage "$(date -u +%Y-%m-%dT%H:%M:%SZ)"); echo "passage d'horodatage $v"
  find ~/.cache/supply-chain-poc/16/q-pose -maxdepth 1 \( -name '*.verdict' -o -name '*.nom' \) -delete   # chemin littéral (règle)
  echo "## Job 1 : $DEB, liste en service"
  v=$(job avant-trixie "$DEB"); echo "$v"; n1=$(cat "$T/avant-trixie.nom")
  [ "$(champ "$v" 1)" = VERDICT ] || { echo "KO   T-3 Job 1 sans verdict : arrêt avant le patch" >&2; exit 1; }
  attendu "T-3 Job 1 : succès, violations, avertissements" "$(champ "$v" 3)|$(champ "$v" 4)|$(champ "$v" 5)" "true||trusted_task.tagged"
  attendu "T-4 Job 1 : règles porte.* parmi les succès" "$(regles "$T/porte-$n1.json")" "$REGLES"
  mesure "T-5 Job 1 : horodatage, enveloppes toutes couvertes ($(champ "$v" 8 | cut -d' ' -f1))" "$(champ "$v" 7)|$(toutes "$(champ "$v" 8)")" "ok|toutes"
  mesure "T-6 Job 1 : VSA" "$(champ "$v" 9)" ok
  mesure "T-6 Job 1 : scan (confiance basse)" "$(champ "$v" 11)" ok
  echo "## Job 2 : $DEB12, liste en service (témoin négatif)"
  w=$(job avant-bookworm "$DEB12"); echo "$w"; n2=$(cat "$T/avant-bookworm.nom")
  [ "$(champ "$w" 1)" = VERDICT ] || { echo "KO   T-7 Job 2 sans verdict : arrêt avant le patch" >&2; exit 1; }
  viol=$(champ "$w" 4)
  attendu "T-7 Job 2 : succès de ec" "$(champ "$w" 3)" false
  if ! a_code "$viol" porte.fermeture_plateforme && ! a_code "$viol" trusted_task.trusted; then
    echo "KO   T-8 Job 2 : aucun des deux codes de la liste ($viol) : témoin négatif non discriminant, arrêt avant le patch" >&2; exit 1
  fi
  mesure "T-8 Job 2 : violations" "$viol" porte.fermeture_plateforme,trusted_task.trusted
  echo "     règles porte.* parmi les succès du Job 2 (relevé) : $(regles "$T/porte-$n2.json")"
  mesure "T-9 Job 2 : horodatage, enveloppes toutes couvertes ($(champ "$w" 8 | cut -d' ' -f1))" "$(champ "$w" 7)|$(toutes "$(champ "$w" 8)")" "ok|toutes"
  mesure "T-9 Job 2 : enveloppes couvertes" "$(champ "$w" 8 | cut -d' ' -f1)" 2/2
  mesure "T-10 Job 2 : VSA" "$(champ "$w" 9)" refus
  mesure "T-11 Job 2 : scan" "$(champ "$w" 11)" refus
  if a_code "$(champ "$w" 12 | cut -d' ' -f1)" scan.scan_present; then echo "OK   T-11 Job 2 : scan.scan_present parmi les codes du scan"
  else echo "ÉCART T-11 Job 2 : scan.scan_present absent des codes du scan ($(champ "$w" 12 | cut -c1-120))"; ECARTS=$((ECARTS + 1)); fi
  printf '%s\n' "$v" > "$T/avant-trixie.verdict"; printf '%s\n' "$w" > "$T/avant-bookworm.verdict"   # garde de pose
  echo "écarts T-5 à T-11 (sans arrêt) : $ECARTS"
}

etape_pose() {
  local v t w p n1 n3 n4 viol
  ECARTS=0
  accord; valeurs
  [ -s "$T/avant-trixie.verdict" ] && [ -s "$T/avant-bookworm.verdict" ] || { echo "KO   témoins absents (étape temoin d'abord)" >&2; exit 1; }
  t=$(cat "$T/avant-trixie.verdict"); n1=$(cat "$T/avant-trixie.nom")
  attendu "J0 Job 1 $n1 : succès, violations, avertissements" "$(champ "$t" 3)|$(champ "$t" 4)|$(champ "$t" 5)" "true||trusted_task.tagged"
  attendu "J0 liste d'avant sauvée" "$(empreinte < "$T/taches-avant.yml")" "$AVANT_ATTENDU"
  attendu "J0 taches.yml du cluster, avant le patch" "$(cm_taches | empreinte)" "$AVANT_ATTENDU"
  attendu "J0 liste du dépôt" "$(empreinte < "$L")" "$APRES_ATTENDU"
  AUTRES=$(autres_cles); echo "autres clés de la ConfigMap (empreinte) : $AUTRES"
  trap retour_auto EXIT
  POSEE=1
  patcher "$L"; echo "P-1 patch : code $?"
  attendu "P-1 taches.yml du cluster = dépôt" "$(cm_taches | empreinte)" "$APRES_ATTENDU"
  for p in $AJOUTEES; do attendu "P-2 référence $p" "$(refs_cluster | grep -c "^$p" || true)" 1; done
  attendu "P-2 références en tout" "$(refs_cluster | wc -l)" 24
  attendu "P-2 références d'avant absentes du cluster" "$(comm -23 <(refs_fichier "$T/taches-avant.yml" | sort) <(refs_cluster | sort) | wc -l)" 0
  attendu "P-3 autres clés inchangées" "$(autres_cles)" "$AUTRES"
  attendu "J0 PipelineRuns en cours dans builds" "$(pipelineruns)" 0
  v=$(passage "$(date -u +%Y-%m-%dT%H:%M:%SZ)"); echo "passage d'horodatage $v"
  echo "## Job 3 : $DEB, liste posée"
  v=$(job apres-trixie "$DEB"); echo "$v"; n3=$(cat "$T/apres-trixie.nom")
  [ "$(champ "$v" 1)" = VERDICT ] || { echo "KO   Job 3 sans verdict" >&2; exit 1; }
  mesure "J-1 Job 3 = Job 1 : succès, violations, avertissements" "$(champ "$v" 3)|$(champ "$v" 4)|$(champ "$v" 5)" "$(champ "$t" 3)|$(champ "$t" 4)|$(champ "$t" 5)"
  mesure "J-1 Job 3 = Job 1 : règles porte.* parmi les succès" "$(regles "$T/porte-$n3.json")" "$(regles "$T/porte-$n1.json")"
  ECARTS_J1=$ECARTS
  [ "$ECARTS_J1" = 0 ] || { echo "KO   écarts J-1 : $ECARTS_J1" >&2; exit 1; }
  if [ "$(champ "$v" 7)|$(toutes "$(champ "$v" 8)")|$(champ "$v" 9)|$(champ "$v" 11)" = "$(champ "$t" 7)|$(toutes "$(champ "$t" 8)")|$(champ "$t" 9)|$(champ "$t" 11)" ]; then
    echo "OK   J-2 Job 3 = Job 1 : horodatage, VSA, scan : $(champ "$v" 7)|$(toutes "$(champ "$v" 8)")|$(champ "$v" 9)|$(champ "$v" 11)"
  else
    echo "ÉCART J-2 (consigné, sans retour) : $(champ "$v" 7)|$(toutes "$(champ "$v" 8)")|$(champ "$v" 9)|$(champ "$v" 11) (Job 1 : $(champ "$t" 7)|$(toutes "$(champ "$t" 8)")|$(champ "$t" 9)|$(champ "$t" 11))"
    ECARTS=$((ECARTS + 1))
  fi
  CONFORME=1
  trap - EXIT
  echo "liste posée : $(cm_taches | empreinte) ; non-régression conforme ; plus de retour automatique"
  echo "## Job 4 : $DEB12, liste posée"
  w=$(job apres-bookworm "$DEB12"); echo "$w"; n4=$(cat "$T/apres-bookworm.nom")
  if [ "$(champ "$w" 1)" != VERDICT ]; then echo "ÉCART Job 4 sans verdict (sans retour) : décision avec le propriétaire"; exit 1; fi
  viol=$(champ "$w" 4)
  mesure "J-3 Job 4 : porte.fermeture_plateforme absent des violations" "$(a_code "$viol" porte.fermeture_plateforme && echo présent || echo absent)" absent
  mesure "J-3 Job 4 : trusted_task.trusted absent des violations" "$(a_code "$viol" trusted_task.trusted && echo présent || echo absent)" absent
  mesure "J-4 Job 4 : succès de ec, violations" "$(champ "$w" 3)|$viol" "true|"
  mesure "J-5 Job 4 : règles porte.* parmi les succès" "$(regles "$T/porte-$n4.json")" "$REGLES"
  mesure "J-6 Job 4 : VSA ; scan" "$(champ "$w" 9) ; $(champ "$w" 11)" "refus ; refus"
  echo "     avertissements et horodatage du Job 4 (relevé) : $(champ "$w" 5) ; $(champ "$w" 7)|$(champ "$w" 8 | cut -d' ' -f1)"
  echo "écarts (J-2 à J-6, sans retour) : $ECARTS"
  [ "$ECARTS" = 0 ] || { echo "KO   écarts après la comparaison du Job 3 : liste laissée posée, décision avec le propriétaire" >&2; exit 1; }
}

graf() { # expression Loki : comptes par job (jamais de corps de réponse)
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -sS -K - --max-time 30 --cacert "$O8/pki/ca-poc.crt" "$GRAF/api/ds/query" -H 'Content-Type: application/json' \
      -d "$(jq -nc --arg e "$1" '{queries:[{refId:"A",datasource:{uid:"loki"},expr:$e,queryType:"instant"}],from:"now-3h",to:"now"}')" \
    | jq -r '.results.A.frames[]? | ([.schema.fields[].labels // empty] | add // {} | to_entries | map(.key+"="+.value) | join(",")) + " " + ((.data.values[1] // [])[-1]|tostring)'
}

etape_grafana() { # G-1, G-2 : requêtes de lecture (/api/ds/query), compte auditeur
  local g n
  echo "## G-1 Loki : lignes citant porte-16-q- (3 h)"
  g=$(graf 'sum by (job) (count_over_time({job=~".+"} |= "porte-16-q-" [3h]))'); echo "$g"
  n=$(awk '$1 == "job=evenements-k8s" {print $2}' <<< "$g")
  mesure "G-1 lignes sous job=evenements-k8s, au moins une" "$([ "${n:-0}" -gt 0 ] && echo oui || echo non)" oui
  echo "## G-2 Loki : lignes citant namespaces/porte/configmaps/porte et patch (3 h)"
  g=$(graf 'sum by (job) (count_over_time({job=~".+"} |= "namespaces/porte/configmaps/porte" |= "patch" [3h]))'); echo "$g"
  n=$(awk '{s += $2} END {print s + 0}' <<< "$g")
  mesure "G-2 lignes, au moins une" "$([ "$n" -gt 0 ] && echo oui || echo non)" oui
  echo "écarts G : $ECARTS"
}

etape_retour() {
  accord
  AUTRES=$(autres_cles)
  reposer
}

for e in "$@"; do
  j=$h/resultats/d12-q-$e.log
  [ ! -e "$j" ] || { echo "KO   journal existant ${j##*/} : le renommer en -passageN d'abord" >&2; exit 1; }
  case $e in
    temoin|pose|grafana|retour)
      set +e   # la ligne « # fin » est écrite même si l'étape échoue (pose-banc.sh, B-1)
      { set -e; echo "# d12-q-pose.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16), journal ${j##*/}"; "etape_$e"; } 2>&1 \
        | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" \
        | sed -u "s#$IP_RE#[adresse du registre]#g" | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
      rc=${PIPESTATUS[0]}; echo "# fin $(date -u +%FT%TZ), code $rc" | tee -a "$j"; [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
