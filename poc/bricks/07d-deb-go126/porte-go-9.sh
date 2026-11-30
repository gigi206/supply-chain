#!/usr/bin/env bash
# Brique 07d, étape 9 (30/11/2026) : COPIE de porte-go-4.sh, après la VSA du deb 17cc214b (rejeu-go-4.sh). Seuls changent les
# attendus de J2 (VSA et scan du deb neuf : ok, scan présent depuis R8), le nom des Jobs (07d-deb9, 07d-deb9-06), le dossier et
# les journaux (porte-go-9-<étape>.log). Le reste de l'en-tête ci-dessous est celui de porte-go-4.sh.
# Brique 07d, révision 1.0.0-4 (27/11/2026), pas R6 : COPIE de porte-go.sh, réduite à juger (la liste revue ne change pas : construire-deb
# fc29f221 inchangée, R4 ; poser n'est pas rejoué). Changements : dossier 07d/porte-go-4 ; deb neuf = artefact de la 1.0.0-4
# (construction-go-4-pipeline.log) ; Jobs 07d-deb4 et 07d-deb4-06 ; journaux porte-go-4-<étape>.log. Témoin de non-régression
# inchangé (60f25f5c, verdict de porte-go-juger.log du 26/11).
# Brique 07d, étape 6 de la carte, quatrième partie : porte. Écrit à sec le 26/11/2026, pendant les PipelineRuns s6-07d-deb-*.
#   poser   CLUSTER, ACCORD DE POLITIQUE NOMMÉ : liste revue (08-trust-plane/politique/porte/taches.yml) posée dans la ConfigMap
#           porte/porte, sur la SEULE clé taches.yml (méthode de porte-taches.sh de la 07c) ; avant : version du commit ef20de14 ;
#           après : version du dépôt, quatre références de plus (publier-essai@17b50c7c de la 07c, construire-builder@ee7e49ac,
#           preparer-builder@b4635986, construire-deb@fc29f221), aucune retirée ; autres clés inchangées. Retour arrière :
#           taches.yml de ef20de14 reposé de la même façon ($T/taches-avant.yml), au choix du propriétaire
#   juger   CLUSTER, ACCORD NOMMÉ (Jobs de la porte) : passage d'horodatage, puis Job de la porte sur le deb neuf (prédiction : ec
#           en succès, sans violation, horodatage complet, VSA et scan refusés, Job en échec) et sur le deb en service 60f25f5c
#           (non-régression : verdict de s6a-porte.log du 23/11, tout ok)
# Prédictions : resultats/porte-go-predictions.md, commitées avant tout lancement.
# Usage (racine du dépôt) : ACCORD='…' DISTRO=rke2 mise exec -- bash poc/bricks/07d-deb-go126/porte-go-4.sh juger   (journal : resultats/porte-go-4-juger.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
. "$h/../08-trust-plane/politique.sh"   # here (08), commun.sh, juger, passage, prov_pr…
for f in $(declare -F | awk '$3 ~ /^etape_/ {print $3}'); do unset -f "$f"; done   # seules les étapes de ce script sont appelables
R=$h/resultats
T=$HOME/.cache/supply-chain-poc/07d/porte-go-9
mkdir -p "$T"
L=$here/politique/porte/taches.yml
AVANT=ef20de14   # commit dont la liste est celle du cluster (relevé du 26/11, empreinte 8e4e1b31…)
DEB_GO=builds/sample-app-deb@sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6   # 1.0.0-4 (essai ; construction-go-4-pipeline.log)
DEB06=builds/sample-app-deb@sha256:60f25f5c3fb58b7c4be625c4e20222aeef35b1490f18af4f58cadc1e27f8279e    # deb en service
SRC=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')
NOUVELLES="17b50c7c8bfa6c61 ee7e49ac874057de b4635986e675e01b fc29f22135579b10"
ECARTS=0

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
champ() { cut -d'|' -f"$2" <<< "$1"; }
toutes() { awk '{split($1, a, "/"); print (a[1] == a[2] && a[1] > 0 && a[1] ~ /^[0-9]+$/) ? "toutes" : $1}' <<< "$1"; }   # s4d3.sh
empreinte() { sha256sum | cut -c1-16; }
cm_taches() { kubectl get cm -n porte porte -o json < /dev/null | jq -j '.data["taches.yml"]'; }
autres_cles() { kubectl get cm -n porte porte -o json < /dev/null | jq -r '.data | to_entries[] | select(.key != "taches.yml") | "\(.key) \(.value | @base64)"' | empreinte; }

etape_poser() {
  local a r
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  attendu "P0 liste du dépôt sans modification hors commit" "$(git -C "$repo" status --porcelain -- "$L" | wc -l)" 0
  git -C "$repo" show "$AVANT:poc/bricks/08-trust-plane/politique/porte/taches.yml" > "$T/taches-avant.yml"
  attendu "P1 taches.yml du cluster = liste du commit $AVANT" "$(cm_taches | empreinte)" "$(empreinte < "$T/taches-avant.yml")"
  attendu "P1 références ajoutées depuis $AVANT (dépôt)" \
    "$(comm -13 <(grep -o 'ref: sha256:[0-9a-f]*' "$T/taches-avant.yml" | cut -c13-28 | sort) <(grep -o 'ref: sha256:[0-9a-f]*' "$L" | cut -c13-28 | sort) | paste -sd' ')" \
    "$(tr ' ' '\n' <<< "$NOUVELLES" | sort | paste -sd' ')"
  attendu "P1 références retirées depuis $AVANT (dépôt)" \
    "$(comm -23 <(grep -o 'ref: sha256:[0-9a-f]*' "$T/taches-avant.yml" | sort) <(grep -o 'ref: sha256:[0-9a-f]*' "$L" | sort) | wc -l)" 0
  a=$(autres_cles); echo "autres clés de la ConfigMap (empreinte) : $a"
  kubectl patch cm -n porte porte --type merge -p "$(jq -n --rawfile t "$L" '{data: {"taches.yml": $t}}')" < /dev/null > /dev/null; echo "patch : code $?"
  attendu "P2 taches.yml du cluster = dépôt" "$(cm_taches | empreinte)" "$(empreinte < "$L")"
  for r in $NOUVELLES 3726ff0b116cb6f4 746c2e11858d37ae; do
    attendu "P2 référence $r présente" "$(cm_taches | grep -c "ref: sha256:$r")" 1
  done
  attendu "P2 autres clés inchangées" "$(autres_cles)" "$a"
}

etape_juger() {
  local t j v
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  attendu "J0 taches.yml du cluster = dépôt (étape poser)" "$(cm_taches | empreinte)" "$(empreinte < "$L")"
  attendu "J0 PipelineRuns en cours dans builds" "$(kubectl get pipelineruns -n builds -o json < /dev/null | jq '[.items[] | select((.status.conditions[0].status // "Unknown") == "Unknown")] | length')" 0
  t=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  j=$(passage "$t")
  echo "passage d'horodatage $j"
  echo "## deb neuf $DEB_GO (prédiction : ec en succès, sans violation ; horodatage complet ; VSA et scan ok ; Job réussi)"
  v=$(juger 07d-deb9 "$REG/$DEB_GO" policy.yaml porte "$SRC" "$REG/$DEPOT_BUNDLES"); echo "$v"
  mesure "J1 deb neuf : succès de ec" "$(champ "$v" 3)" true
  mesure "J1 deb neuf : violations" "$(champ "$v" 4)" ""
  mesure "J1 deb neuf : avertissements" "$(champ "$v" 5)" trusted_task.tagged
  mesure "J1 deb neuf : horodatage, enveloppes toutes couvertes ($(champ "$v" 8 | cut -d' ' -f1))" "$(champ "$v" 7)|$(toutes "$(champ "$v" 8)")" "ok|toutes"
  mesure "J1 deb neuf : règles du PoC parmi les succès" "$(jq -r '[.components[] | .successes[]? | .metadata.code | select(startswith("porte."))] | unique | join(",")' "$T/porte-07d-deb9.json")" \
    porte.construction_kata,porte.fermeture_plateforme,porte.image_signature,porte.preparation_appariee,porte.taches_vues
  mesure "J2 deb neuf : VSA" "$(champ "$v" 9)" ok
  mesure "J2 deb neuf : scan" "$(champ "$v" 11)" ok
  echo "## deb en service $DEB06 (non-régression ; prédiction : verdict de s6a-porte.log du 23/11)"
  v=$(juger 07d-deb9-06 "$REG/$DEB06" policy.yaml porte "$SRC" "$REG/$DEPOT_BUNDLES"); echo "$v"
  mesure "J3 deb en service : succès, violations, avertissements" "$(champ "$v" 3)|$(champ "$v" 4)|$(champ "$v" 5)" "true||trusted_task.tagged"
  mesure "J3 deb en service : horodatage, enveloppes toutes couvertes" "$(champ "$v" 7)|$(toutes "$(champ "$v" 8)")" "ok|toutes"
  mesure "J3 deb en service : VSA, scan" "$(champ "$v" 9)|$(champ "$v" 11)" "ok|ok"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

for e in "$@"; do
  j=$R/porte-go-9-$e.log; k=2
  while [ -e "$j" ]; do j=$R/porte-go-9-$e-$k.log; k=$((k + 1)); done
  case $e in
    juger) { echo "# porte-go-9.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), journal ${j##*/}"; "etape_$e"; } 2>&1 \
      | sed -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | tee "$j"
      rc=${PIPESTATUS[0]}; sed -i "s#$HOME#~#g" "$j"; [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
