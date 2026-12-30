#!/usr/bin/env bash
# Brique 21, étape D : état d'après l'inscription, répété dans une copie jetable du dépôt (rien n'est modifié ici, ni réseau ni VM).
# La variante de caddy-liste-banc.sh (21/caddy-liste) y est enregistrée, puis la déclaration de caddy ; applications.py, qui ne lit
# que HEAD, juge la copie. Prédictions : resultats/d4-liste-predictions.md (L-8 à L-10).
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-liste-copie.sh
set -uo pipefail
export LC_ALL=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null PYTHONDONTWRITEBYTECODE=1
RACINE=$PWD
W=$HOME/.cache/supply-chain-poc/21/caddy-liste-copie
V=$HOME/.cache/supply-chain-poc/21/caddy-liste/taches.yml
LOG=$RACINE/poc/bricks/21-applications/resultats/caddy-liste-copie.log
L=poc/bricks/08-trust-plane/politique/porte
A=poc/bricks/21-applications
[ ! -e "$LOG" ] && [ ! -e "$W" ] && [ -s "$V" ] || { echo "journal ou copie déjà présents, ou variante absente" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
trap 'chmod -R u+w ~/.cache/supply-chain-poc/21/caddy-liste-copie; find ~/.cache/supply-chain-poc/21/caddy-liste-copie -delete' EXIT
echo "# caddy-liste-copie.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), variante $(sha256sum < "$V" | cut -c1-16)"
git clone -q --no-hardlinks --single-branch "$RACINE" "$W" && cd "$W" || exit 1
g() { git -c user.name=essai -c user.email=poc@supply-chain.invalid "$@"; }
py() { python3 -I "$A/applications.py" "$@" 2>&1; }
cp "$V" "$L/taches.yml" && g commit -qam "copie : liste" && egal "L-8 liste enregistrée, aucune déclaration" "$(py verifier)" "0 déclaration(s) conforme(s)"
mkdir -p "$A/applications" && cp "$A/exemples/caddy.json" "$A/applications/caddy.json"
egal "L-8 déclaration non enregistrée : refusée" "$(py verifier | cut -d' ' -f1)" REFUS
git add "$A/applications/caddy.json" && g commit -qm "copie : déclaration"
egal "L-9 déclaration enregistrée" "$(py verifier | tail -1)" "1 déclaration(s) conforme(s)"
egal "L-9 source attendue" "$(py source caddy)" '{"git":{"url":"https://sc-stockage.poc.test:3000/workspace/caddy.git","revision":"0d98caea58f794f88e709b1bef2880996a471bca"}}'
egal "L-9 recette attendue" "$(py recette caddy image)" sha256:37f0d39526affb3c65eec2ab066203a9bf1c57dd28706ea07443f8515d597c9b
egal "L-10 tests d'applications.py" "$(python3 "$A/applications_test.py" 2>&1 | tail -1)" OK
rendu() { # liste : politique Kyverno de réserve (reserve-c), autre lecteur de la liste ; références rendues
  python3 -I poc/bricks/08-trust-plane/politique/reserve-c/generer.py poc/bricks/08-trust-plane/politique/reserve-c/ivpol.tmpl.yaml \
    poc/bricks/08-trust-plane/resultats/chains-cle-publique.pem "$1" "$L/policy.yaml" essai 'x/*' x/y https://x/y.git 0 decision > "$W/rendu.yaml" 2> "$W/rendu.err" \
    || { echo "erreur : $(head -c 200 "$W/rendu.err")"; return; }
  grep -oE "sha256:[0-9a-f]{64}" "$W/rendu.yaml" | sort -u | wc -l
}
git show HEAD~2:"$L/taches.yml" > "$W/avant.yml"
a=$(rendu "$W/avant.yml"); b=$(rendu "$L/taches.yml")
egal "L-10 generer.py (politique de réserve) : références rendues, avant puis après" "$a $b" "30 32"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
