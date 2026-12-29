#!/usr/bin/env bash
# Brique 21, choix 2 : la porte admet-elle une seconde tâche construire-image, et à quoi tient la coupure réseau ?
# Prédictions : resultats/choix2-porte-predictions.md. Hôte seul, sans interface réseau (unshare -rn) : ni cluster, ni Zot, ni VM,
# ni signature, ni téléchargement. Rien n'est modifié hors de resultats/choix2-porte.log et de ~/.cache/supply-chain-poc/21/choix2-porte
# (effacé à la fin). Règles jugées par ec opa eval : porte.rego et taches.yml du dépôt, bibliothèque lue par son arbre git.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/choix2-porte.sh
#   passage suivant : PASSAGE=N, journal choix2-porte-passageN.log ; un journal n'est jamais réécrit.
set -uo pipefail
export LC_ALL=C
umask 077
RACINE=$PWD
here=$RACINE/poc/bricks/21-applications
P08=$RACINE/poc/bricks/08-trust-plane
C=$HOME/.cache/supply-chain-poc
B=$C/21/choix2-porte
LOG=$here/resultats/choix2-porte${PASSAGE:+-passage$PASSAGE}.log
PROV=$C/10/provenance.json
FERM=$C/03/f2/prov.json
CPOL=$C/16/u24-q-cpol/depot
CPOL_ARBRE=$(sed -n 's/^CPOL_ARBRE=\([0-9a-f]\{40\}\).*/\1/p' "$P08/politique.sh")
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
for f in "$PROV" "$FERM" "$here/choix2-porte.py" "$here/choix2-porte.rego"; do [ -s "$f" ] || { echo "entrée absente : $f" >&2; exit 2; }; done
[ "$(git -C "$CPOL" cat-file -t "$CPOL_ARBRE" 2> /dev/null)" = tree ] || { echo "arbre de la bibliothèque introuvable" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
nettoyer() { [ ! -e "$B" ] || find "$HOME/.cache/supply-chain-poc/21/choix2-porte" -delete; }
trap nettoyer EXIT
echo "# choix2-porte.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), ec $(ec version 2> /dev/null | awk '/^Version/ {print $2}'), bibliothèque arbre $CPOL_ARBRE"
sha256sum "$PROV" "$FERM" "$P08/politique/porte/porte.rego" "$P08/politique/porte/taches.yml" "$here"/choix2-porte.{sh,py,rego} | sed "s#$RACINE/##; s/^/  /"
mkdir -p "$B/lib" "$B/e"
git -C "$CPOL" archive "$CPOL_ARBRE" policy/lib policy/release | tar -xf - -C "$B/lib"
find "$B/lib" -name '*_test.rego' -delete

echo "## tâches des provenances jugées (empreintes fabriquées : toutes sauf 2070d601, 4dcbc4b7 et d21931f3)"
python3 -I "$here/choix2-porte.py" "$PROV" "$FERM" "$P08/politique/porte/taches.yml" "$B/e" | sed 's/^/  /' || { echo "KO   entrées du banc"; exit 1; }

evaluer() { # cas, requête : valeur en JSON
  (cd "$B" && unshare -rn "$(command -v ec)" opa eval -f json -d lib/policy -d "$P08/politique/porte/porte.rego" -d "$here/choix2-porte.rego" \
    -d "e/$1.yml" -i "e/$1.json" "$2") > "$B/$1.out" 2> "$B/$1.err" || { echo "erreur"; head -c 400 "$B/$1.err" >&2; return; }
  jq -c '.result[0].expressions[0].value' "$B/$1.out"
}
codes() { evaluer "$1" 'data.banc21.refus' | jq -r 'if type != "array" then "ILLISIBLE" elif length == 0 then "aucun" else map(.code) | unique | join(" ") end'; }

echo "## témoins"
egal "R-0 paquets de règles chargés" "$(evaluer T0 'count(data.banc21.presents)')" 9
egal "T0 provenance réelle de sample-app, liste du dépôt" "$(codes T0)" aucun
egal "T1 même provenance, liste étendue" "$(codes T1)" aucun
echo "## variantes de même nom"
egal "V1 caddy, deux variantes non inscrites" "$(codes V1)" trusted_task.trusted
egal "V1 tâches refusées" "$(evaluer V1 'count(data.banc21.refus)')" 2
egal "V2 caddy, deux variantes inscrites" "$(codes V2)" aucun
egal "V3 troisième construire-image, non inscrite" "$(codes V3)" trusted_task.trusted
egal "V3 tâches refusées" "$(evaluer V3 'count(data.banc21.refus)')" 1
egal "V4 variante inscrite, sans Kata" "$(codes V4)" porte.construction_kata
echo "## tâches renommées, inscrites sous leur nouveau nom"
egal "N1 construire-image-caddy, sans Kata" "$(codes N1)" aucun
egal "N2 preparer-entrees-caddy" "$(codes N2)" porte.fermeture_plateforme
echo "## source attendue"
egal "S1 image de caddy, source attendue sample-app" "$(codes S1)" slsa_source_correlated.expected_source_code_reference
egal "S2 image de caddy, autre commit attendu" "$(codes S2)" slsa_source_correlated.expected_source_code_reference
echo "## recette d'une autre application"
egal "C1 source de caddy, recette de sample-app (4dcbc4b7)" "$(codes C1)" aucun
egal "C2 source de sample-app, recette de caddy" "$(codes C2)" aucun

echo "## coupure réseau : label choisi par construction-sans-sortie.yaml, face au label des TaskRun"
sel=$(sed -n 's/^ *tekton\.dev\/task: *\([a-z-]*\)$/\1/p' "$P08/politique/construction-sans-sortie.yaml")
label() { jq -r '.attestations[0].statement.predicate.buildDefinition.resolvedDependencies[] | select(.content) | .content | @base64d | fromjson
  | .metadata.labels | select(.["tekton.dev/pipelineTask"] == "construire") | .["tekton.dev/task"]' "$B/e/$1.json"; }
egal "L1 provenance réelle : label du TaskRun de construction = sélecteur" "$(label T0)" "$sel"
egal "L2 variante renommée : le sélecteur la manque" "$([ "$(label N1)" = "$sel" ] && echo non || echo oui)" oui
nettoyer; trap - EXIT
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
