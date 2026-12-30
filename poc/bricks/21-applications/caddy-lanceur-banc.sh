#!/usr/bin/env bash
# Brique 21, étape D : le lanceur de caddy lit-il bien la déclaration ? caddy-plateforme.sh construire-sec joué dans un clone jetable.
# Hôte seul : ni cluster, ni vrai Zot (un Zot jetable sur 127.0.0.1 recalcule le bundle), ni VM, ni signature.
# Prédictions : resultats/d6-reconstruction-predictions.md (W-1 à W-9).
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash poc/bricks/21-applications/caddy-lanceur-banc.sh ; BANC=N pour un passage suivant
# shellcheck disable=SC2034   # h, RES, T, u1 : lus par les lignes extraites du lanceur
set -uo pipefail
export LC_ALL=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null PYTHONDONTWRITEBYTECODE=1
RACINE=$PWD
A=poc/bricks/21-applications
D=$A/applications/caddy.json
S=$A/caddy-plateforme.sh
C1=$HOME/.cache/supply-chain-poc/21/c1
W=$HOME/.cache/supply-chain-poc/21/caddy-lanceur-banc
LOG=$RACINE/$A/resultats/caddy-lanceur-banc${BANC:+-passage$BANC}.log
[ -f "$S" ] || { echo "à lancer à la racine du dépôt" >&2; exit 2; }
[ ! -e "$LOG" ] && [ ! -e "$W" ] || { echo "journal ou clone déjà présent" >&2; exit 2; }
for p in 901 902 903 904 905 906; do [ ! -e "$C1/construire-sec-$p" ] || { echo "dossier d'essai déjà présent : construire-sec-$p" >&2; exit 2; }; done
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
nettoyer() {
  cd "$RACINE" || return
  local C=~/.cache/supply-chain-poc/21
  [ ! -e "$C/caddy-lanceur-banc" ] || find ~/.cache/supply-chain-poc/21/caddy-lanceur-banc -delete
  [ ! -e "$C/c1/construire-sec-901" ] || find ~/.cache/supply-chain-poc/21/c1/construire-sec-901 -delete
  [ ! -e "$C/c1/construire-sec-902" ] || find ~/.cache/supply-chain-poc/21/c1/construire-sec-902 -delete
  [ ! -e "$C/c1/construire-sec-903" ] || find ~/.cache/supply-chain-poc/21/c1/construire-sec-903 -delete
  [ ! -e "$C/c1/construire-sec-904" ] || find ~/.cache/supply-chain-poc/21/c1/construire-sec-904 -delete
  [ ! -e "$C/c1/construire-sec-905" ] || find ~/.cache/supply-chain-poc/21/c1/construire-sec-905 -delete
  [ ! -e "$C/c1/construire-sec-906" ] || find ~/.cache/supply-chain-poc/21/c1/construire-sec-906 -delete
}
trap nettoyer EXIT
echo "# caddy-lanceur-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), lanceur $(sha256sum < "$S" | cut -c1-16)"
egal "lanceur égal à HEAD" "$(git status --porcelain -- "$S" "$D" | wc -l)" 0
garde_avant=$(cd "$C1/garde" && sha256sum -- * | sha256sum)
git clone -q --no-hardlinks --single-branch "$RACINE" "$W" && cd "$W" || exit 1
g() { git -c user.name=essai -c user.email=poc@supply-chain.invalid "$@"; }
lancer() { PASSAGE=$1 bash "$S" construire-sec > "$W.sortie" 2>&1; c=$?; mv "$W.sortie" "$W/sortie-$1"; }
rendu() { [ -s "$C1/construire-sec-$1/pr-caddy.json" ] && echo oui || echo non; }
commit_lance() { jq -r '.spec.params[] | select(.name == "commit") | .value' "$C1/construire-sec-$1/pr-caddy.json"; }
sans_nom() { jq -S 'del(.metadata.name)' "$1" | sha256sum | cut -c1-16; }
AUTRE=0123456789abcdef0123456789abcdef01234567

lancer 901
sed 's/^/     | /' "$W/sortie-901"
egal "W-1 déclaration en vigueur : code ; PipelineRun rendu" "$c ; $(rendu 901)" "0 ; oui"
egal "W-1 même PipelineRun que c2-caddy-1, au nom près" "$(sans_nom "$C1/construire-sec-901/pr-caddy.json")" "$(sans_nom "$C1/construire-1/pr-caddy.json")"

sed -i "s/^VERSION=v2.11.9 COMMIT=.*/VERSION=v2.11.9 COMMIT=$AUTRE/; s#^SOURCE=https://.*#SOURCE=https://sc-stockage.poc.test:3000/workspace/autre.git#" "$S"
egal "W-2 constantes du lanceur altérées dans la copie" "$(git diff --numstat -- "$S" | cut -f1)" 2
lancer 902
egal "W-2 constantes sans effet : code ; PipelineRun" "$c ; $(sans_nom "$C1/construire-sec-902/pr-caddy.json")" "0 ; $(sans_nom "$C1/construire-1/pr-caddy.json")"
g checkout -q -- "$S"

sed -i "s/\"commit\": \"[0-9a-f]*\"/\"commit\": \"$AUTRE\"/" "$D"
lancer 903
egal "W-3 déclaration modifiée, non enregistrée : code ; rendu ; motif" "$c ; $(rendu 903) ; $(grep -c '^REFUS .*modifié ou non commité' "$W/sortie-903")" "1 ; non ; 1"
g commit -qam "copie : autre commit déclaré"
lancer 904
egal "W-4 autre commit déclaré et enregistré : code ; commit lancé" "$c ; $(commit_lance 904)" "0 ; $AUTRE"

g checkout -q HEAD~1 -- "$D"
sed -i 's/"digest": "sha256:[0-9a-f]*"/"digest": "sha256:4dcbc4b7468137d894bb40085b32b9cc816a37bfece3204ed06466ee4741eb6b"/' "$D"
g commit -qam "copie : recette de sample-app"
lancer 905
egal "W-5 recette de sample-app déclarée : code ; rendu ; motif" "$c ; $(rendu 905) ; $(grep -c '^KO   tâche de construction de la pipeline = recette déclarée' "$W/sortie-905")" "1 ; non ; 1"

g rm -q "$D" && g commit -qm "copie : sans déclaration"
lancer 906
egal "W-6 aucune déclaration : code ; rendu ; motif" "$c ; $(rendu 906) ; $(grep -c '^KO   déclaration de caddy refusée ou absente' "$W/sortie-906")" "1 ; non ; 1"
if [ "$k" != 0 ]; then for x in 902 903 904 905 906; do echo "## sortie $x"; tail -6 "$W/sortie-$x" | sed 's/^/     | /'; done; fi

cd "$RACINE" || exit 1   # lignes de « construire » que construire-sec ne joue pas, extraites du lanceur et jouées sur la provenance du 29/12
V=$C1/construire-1
h=$RACINE/$A RES=$RACINE/$A/resultats T=$V PRC=c2-caddy-2
mesure() { M+="${2}|${3}#"; }
bloc=$(sed -n '/^  if \[ "\$PRC" != c2-caddy-1 \]; then$/,/^  fi$/p' "$S")
egal "W-8 bloc de la seconde construction extrait : lignes" "$(grep -c . <<< "$bloc")" 5
M=; u1=; eval "$bloc"
egal "W-8 provenance de c2-caddy-1 retrouvée ; début après la déclaration (faux le 29/12)" "$M" "3c5d567a-f4bc-4003-a791-27c89426ad34|3c5d567a-f4bc-4003-a791-27c89426ad34#false|true#"
eval "$(grep '^  dep() { jq ' "$S")"
BU=$(yq '.spec.tasks[] | select(.name == "preparer") | .params[] | select(.name == "builder") | .value' "$A/pipelines/caddy.signee.yaml")
egal "W-9 image de build : provenance ; pipeline signée" "$(dep "oci://${BU%@*}") ; ${BU#*@}" "sha256:8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7 ; sha256:8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7"
egal "W-9 image de BuildKit : tâche signée de caddy = tâche signée de sample-app" "$(yq '.spec.steps[0].image' "$A/taches/construire-image.signee.yaml")" "$(yq '.spec.steps[0].image' poc/bricks/08-trust-plane/politique/taches/construire-image.signee.yaml)"

egal "W-7 valeurs gardées de l'étape C inchangées" "$(cd "$C1/garde" && sha256sum -- * | sha256sum)" "$garde_avant"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
