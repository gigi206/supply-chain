#!/usr/bin/env bash
# shellcheck disable=SC2154   # repo, here, REG, SAMPLE_APP, TETE_J2, DEPOT_BUNDLES : définis par politique.sh et commun.sh
# Auto-amorçage, pose de la liste revue de c1342317 dans la ConfigMap porte/porte, seule clé taches.yml (accord « Poser (Reco.) » du
# propriétaire, question 2026-12-06T21:53:10Z, réponse 22:21:04Z). Prédictions : pose-predictions.md (43399de3, 664324e2).
# Modèle : 07d-deb-go126/porte-go-9.sh (cm_taches, autres_cles, juger de politique.sh), dont les étapes poser refuseraient
# (AVANT=ef20de14, NOUVELLES). La liste d'avant est lue dans la ConfigMap, jamais dans git.
# Étapes (journal pose-<étape>.log dans ce dossier ; un journal existant n'est jamais réécrit : le renommer en -passageN d'abord) :
#   temoin  T-1 à T-7 : liste du dépôt = HEAD ; cluster = f21ec945 ; liste d'avant sauvée depuis le cluster (fichier existant admis
#           seulement s'il est égal au cluster) ; Job porte-16-pose-temoin sur le deb en service 17cc214b, sous la liste en service ;
#           arrêt avant tout patch si T-3 ou T-4 diffère ou si le témoin n'a pas de verdict
#   pose    P-1 à P-3, J-1 à J-3 : patch de la seule clé taches.yml, contrôles, Job porte-16-pose-apres, comparaison au témoin.
#           Dès le patch, toute sortie sans comparaison conforme (écart J-1 ou J-2, KO, Job sans verdict, passage non vu, erreur)
#           repose la liste d'avant (R-1) par le piège EXIT ; un écart J-3 seul est consigné sans retour
#   grafana G-1, G-2 : comptes de lignes dans Loki sur 3 h (lecture, compte auditeur, comme 07d-deb-go126/releve-grafana-etape7.sh)
#   retour  R-1 à la main : liste d'avant reposée (même patch), sur demande du propriétaire
# Usage (racine du dépôt) : ACCORD='Poser (Reco.)' DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/auto-amorcage/pose.sh temoin pose grafana
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
. "$h/../../08-trust-plane/politique.sh"   # here (08), repo, commun.sh, juger, passage
for f in $(declare -F | awk '$3 ~ /^etape_/ {print $3}'); do unset -f "$f"; done   # seules les étapes de ce script sont appelables
T=$HOME/.cache/supply-chain-poc/16/pose
mkdir -p "$T"
L=$here/politique/porte/taches.yml
AVANT_ATTENDU=f21ec945501be82d   # liste de 2a4ce9d0 = c1342317^ (J0 du 01/12, rejeu-bloc-go-amont-4/porte-go-9-juger.log, ligne 3)
APRES_ATTENDU=8951cb81a52b01aa   # liste de c1342317
DEB=builds/sample-app-deb@sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6   # deb en service
SRC=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')   # porte-go-9.sh
AJOUTEES="0af5fd86 4a50d537"; RETIREES="4dac0609 ee7e49ac"
O8=$HOME/.cache/supply-chain-poc/08
ECARTS=0; ECARTS_J3=0; CONFORME=0; POSEE=0; AUTRES=""

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
champ() { cut -d'|' -f"$2" <<< "$1"; }
toutes() { awk '{split($1, a, "/"); print (a[1] == a[2] && a[1] > 0 && a[1] ~ /^[0-9]+$/) ? "toutes" : $1}' <<< "$1"; }   # porte-go-9.sh
empreinte() { sha256sum | cut -c1-16; }
cm_taches() { kubectl get cm -n porte porte -o json < /dev/null | jq -j '.data["taches.yml"]'; }
autres_cles() { kubectl get cm -n porte porte -o json < /dev/null | jq -r '.data | to_entries[] | select(.key != "taches.yml") | "\(.key) \(.value | @base64)"' | empreinte; }
regles() { jq -r '[.components[] | .successes[]? | .metadata.code | select(startswith("porte."))] | unique | join(",")' "$1"; }
refs_cluster() { cm_taches | grep -o 'ref: sha256:[0-9a-f]*' | cut -c13-20; }
accord() { [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }; echo "accord du propriétaire, recopié : « $ACCORD »"; }
patcher() { kubectl patch cm -n porte porte --type merge -p "$(jq -n --rawfile t "$1" '{data: {"taches.yml": $t}}')" < /dev/null > /dev/null; }
pipelineruns() { kubectl get pipelineruns -n builds -o json < /dev/null | jq '[.items[] | select((.status.conditions[0].status // "Unknown") == "Unknown")] | length'; }

reposer() { # R-1 : liste d'avant reposée ; appelé par le piège EXIT de pose (errexit levé) ou par l'étape retour
  local e
  echo "## R-1 retour à la liste d'avant ($T/taches-avant.yml)"
  [ "$(empreinte < "$T/taches-avant.yml")" = "$AVANT_ATTENDU" ] || { echo "KO   R-1 liste d'avant sauvée : empreinte inattendue, rien reposé" >&2; return 1; }
  patcher "$T/taches-avant.yml"; echo "R-1 patch de retour : code $?"
  e=$(cm_taches | empreinte)
  if [ "$e" = "$AVANT_ATTENDU" ]; then echo "OK   R-1 taches.yml du cluster = liste d'avant : $e"
  else echo "KO   R-1 taches.yml du cluster : $e (attendu : $AVANT_ATTENDU)" >&2; return 1; fi
  if [ -n "$AUTRES" ]; then
    e=$(autres_cles)
    if [ "$e" = "$AUTRES" ]; then echo "OK   R-1 autres clés inchangées : $e"
    else echo "KO   R-1 autres clés : $e (attendu : $AUTRES)" >&2; return 1; fi
  fi
}
# Piège EXIT de pose : retour si la liste est posée sans comparaison conforme. Il est posé dans le sous-shell du tube de
# journalisation (boucle du bas) ; celui de politique.sh (ligne 113, effacement de $T/auth et $W/refus.out) reste actif dans le
# shell parent. Ni juger ni passage ne créent $T/auth (seules les étapes de politique.sh qui appellent auth_zot, lignes 131 et 248).
# Banc du squelette : pose-banc.sh (B-1, B-2). Un SIGKILL n'exécute aucun piège : si le journal de pose n'a ni « liste posée » ni
# « RETOUR fait », lancer l'étape retour.
retour_auto() {
  local rc=$?
  trap - EXIT
  if [ "$POSEE" = 1 ] && [ "$CONFORME" != 1 ]; then
    set +e
    echo "## sortie après le patch sans comparaison conforme (code $rc, écarts J-1/J-2 : $ECARTS) : retour automatique"
    if reposer; then echo "RETOUR fait ; décision avec le propriétaire"
    else echo "KO   retour automatique incomplet : décision avec le propriétaire"; fi
    exit 1
  fi
  exit "$rc"
}

etape_temoin() {
  local c v nom
  accord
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
  echo "liste d'avant : ~/.cache/supply-chain-poc/16/pose/taches-avant.yml, $(grep -c 'ref: sha256:' "$T/taches-avant.yml") références"
  attendu "T-2 PipelineRuns en cours dans builds" "$(pipelineruns)" 0
  v=$(passage "$(date -u +%Y-%m-%dT%H:%M:%SZ)"); echo "passage d'horodatage $v"
  echo "## Job témoin sur $DEB, liste en service"
  nom=16-pose-temoin-$(date -u +%H%M%S)   # nom neuf à chaque passage : juger supprime d'abord un Job du même nom
  find ~/.cache/supply-chain-poc/16/pose -maxdepth 1 \( -name temoin.verdict -o -name temoin.nom \) -delete   # chemin littéral (règle)
  v=$(juger "$nom" "$REG/$DEB" policy.yaml porte "$SRC" "$REG/$DEPOT_BUNDLES"); echo "$v"
  [ "$(champ "$v" 1)" = VERDICT ] || { echo "KO   T-3 Job témoin sans verdict : arrêt avant le patch" >&2; exit 1; }
  attendu "T-3 témoin : succès, violations, avertissements" "$(champ "$v" 3)|$(champ "$v" 4)|$(champ "$v" 5)" "true||trusted_task.tagged"
  attendu "T-4 témoin : règles porte.* parmi les succès" "$(regles "$T/porte-$nom.json")" \
    porte.construction_kata,porte.fermeture_plateforme,porte.image_signature,porte.preparation_appariee,porte.taches_vues
  printf '%s\n' "$v" > "$T/temoin.verdict"; echo "$nom" > "$T/temoin.nom"   # seulement après T-3 et T-4 : garde de pose
  mesure "T-5 témoin : horodatage, enveloppes toutes couvertes ($(champ "$v" 8 | cut -d' ' -f1))" "$(champ "$v" 7)|$(toutes "$(champ "$v" 8)")" "ok|toutes"
  mesure "T-6 témoin : VSA" "$(champ "$v" 9)" ok
  mesure "T-7 témoin : scan" "$(champ "$v" 11)" ok
  echo "écarts T-5 à T-7 (sans arrêt) : $ECARTS"
}

etape_pose() {
  local v t p nt nom
  accord
  [ -s "$T/temoin.verdict" ] && [ -s "$T/temoin.nom" ] || { echo "KO   témoin conforme absent (étape temoin d'abord)" >&2; exit 1; }
  t=$(cat "$T/temoin.verdict"); nt=$(cat "$T/temoin.nom")
  attendu "J0 témoin $nt : succès, violations, avertissements" "$(champ "$t" 3)|$(champ "$t" 4)|$(champ "$t" 5)" "true||trusted_task.tagged"
  attendu "J0 liste d'avant sauvée" "$(empreinte < "$T/taches-avant.yml")" "$AVANT_ATTENDU"
  attendu "J0 taches.yml du cluster, avant le patch" "$(cm_taches | empreinte)" "$AVANT_ATTENDU"
  attendu "J0 liste du dépôt" "$(empreinte < "$L")" "$APRES_ATTENDU"
  AUTRES=$(autres_cles); echo "autres clés de la ConfigMap (empreinte) : $AUTRES"
  trap retour_auto EXIT
  POSEE=1
  patcher "$L"; echo "P-1 patch : code $?"
  attendu "P-1 taches.yml du cluster = dépôt" "$(cm_taches | empreinte)" "$APRES_ATTENDU"
  for p in $AJOUTEES; do attendu "P-2 référence $p" "$(refs_cluster | grep -c "^$p" || true)" 1; done
  for p in $RETIREES; do attendu "P-2 référence $p" "$(refs_cluster | grep -c "^$p" || true)" 0; done
  attendu "P-2 références en tout" "$(refs_cluster | wc -l)" 21
  attendu "P-3 autres clés inchangées" "$(autres_cles)" "$AUTRES"
  attendu "J0 PipelineRuns en cours dans builds" "$(pipelineruns)" 0
  v=$(passage "$(date -u +%Y-%m-%dT%H:%M:%SZ)"); echo "passage d'horodatage $v"
  echo "## Job d'après sur $DEB, liste posée"
  nom=16-pose-apres-$(date -u +%H%M%S)
  v=$(juger "$nom" "$REG/$DEB" policy.yaml porte "$SRC" "$REG/$DEPOT_BUNDLES"); echo "$v"
  [ "$(champ "$v" 1)" = VERDICT ] || { echo "KO   Job d'après sans verdict" >&2; exit 1; }
  mesure "J-1 après = témoin : succès, violations, avertissements" "$(champ "$v" 3)|$(champ "$v" 4)|$(champ "$v" 5)" "$(champ "$t" 3)|$(champ "$t" 4)|$(champ "$t" 5)"
  mesure "J-2 après = témoin : règles porte.* parmi les succès" "$(regles "$T/porte-$nom.json")" "$(regles "$T/porte-$nt.json")"
  [ "$ECARTS" = 0 ] || { echo "KO   écarts J-1/J-2 : $ECARTS" >&2; exit 1; }
  if [ "$(champ "$v" 7)|$(toutes "$(champ "$v" 8)")|$(champ "$v" 9)|$(champ "$v" 11)" = "$(champ "$t" 7)|$(toutes "$(champ "$t" 8)")|$(champ "$t" 9)|$(champ "$t" 11)" ]; then
    echo "OK   J-3 après = témoin : horodatage, VSA, scan : $(champ "$v" 7)|$(toutes "$(champ "$v" 8)")|$(champ "$v" 9)|$(champ "$v" 11)"
  else
    echo "ÉCART J-3 (consigné, sans retour) : $(champ "$v" 7)|$(toutes "$(champ "$v" 8)")|$(champ "$v" 9)|$(champ "$v" 11) (témoin : $(champ "$t" 7)|$(toutes "$(champ "$t" 8)")|$(champ "$t" 9)|$(champ "$t" 11))"
    ECARTS_J3=1
  fi
  CONFORME=1
  trap - EXIT
  echo "liste posée : $(cm_taches | empreinte) ; écart J-3 : $ECARTS_J3"
}

etape_grafana() { # G-1, G-2 : comptes seulement, jamais de corps de réponse ; requêtes de lecture (/api/ds/query)
  local g n
  gq() { printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" | curl -sS -K - --cacert "$O8/pki/ca-poc.crt" 'https://192.168.161.13:3001/api/ds/query' -H 'Content-Type: application/json' -d "$1"; }
  lk() { gq "$(jq -nc --arg e "$1" '{queries:[{refId:"A",datasource:{uid:"loki"},expr:$e,queryType:"instant"}],from:"now-3h",to:"now"}')" | jq -r '.results.A.frames[]? | ([.schema.fields[].labels // empty] | add // {} | to_entries | map(.key+"="+.value) | join(",")) + " " + ((.data.values[1] // [])[-1]|tostring)'; }
  echo "## G-1 Loki : lignes citant porte-16-pose-apres (3 h)"
  g=$(lk 'sum by (job) (count_over_time({job=~".+"} |= "porte-16-pose-apres" [3h]))'); echo "$g"
  n=$(awk '$1 == "job=evenements-k8s" {print $2}' <<< "$g")
  mesure "G-1 lignes sous job=evenements-k8s, au moins une" "$([ "${n:-0}" -gt 0 ] && echo oui || echo non)" oui
  echo "## G-2 Loki : lignes citant namespaces/porte/configmaps/porte et patch (3 h)"
  g=$(lk 'sum by (job) (count_over_time({job=~".+"} |= "namespaces/porte/configmaps/porte" |= "patch" [3h]))'); echo "$g"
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
  j=$h/pose-$e.log
  [ ! -e "$j" ] || { echo "KO   journal existant ${j##*/} : le renommer en -passageN d'abord" >&2; exit 1; }
  case $e in
    temoin|pose|grafana|retour)
      set +e   # la ligne « # fin » est écrite même si l'étape échoue (pose-banc.sh, B-1)
      { set -e; echo "# pose.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), journal ${j##*/}"; "etape_$e"; } 2>&1 \
        | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" | tee "$j"
      rc=${PIPESTATUS[0]}; echo "# fin $(date -u +%FT%TZ), code $rc" | tee -a "$j"; [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
