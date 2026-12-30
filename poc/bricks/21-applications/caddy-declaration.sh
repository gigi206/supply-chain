#!/usr/bin/env bash
# Brique 21, étape D : déclaration de caddy mise en vigueur dans le DÉPÔT, sous l'accord « Oui » (2026-12-30T12:54:11Z).
# Hôte seul, sans réseau : ni cluster, ni Zot, ni VM. Prédictions : resultats/d5-declaration-predictions.md.
#   appliquer : copie exacte d'exemples/caddy.json vers applications/caddy.json ; refusée tant qu'elle n'est pas enregistrée ;
#   apres     : une fois enregistrée, contrôle par applications.py (HEAD seul), puis comparaison à la provenance signée de c2-caddy-1
#               (copie du cache, signature vérifiée à l'étape C, pas revérifiée ici).
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-declaration.sh appliquer|apres
set -uo pipefail
export LC_ALL=C PYTHONDONTWRITEBYTECODE=1
E=${1:-}
case $E in appliquer | apres) ;; *) echo "usage : $0 appliquer|apres" >&2; exit 2 ;; esac
A=poc/bricks/21-applications
D=$A/applications/caddy.json
X=$A/exemples/caddy.json
PROV=$HOME/.cache/supply-chain-poc/21/c1/construire-1/prov.json
LOG=$A/resultats/caddy-declaration-$E.log
[ -f "$X" ] || { echo "à lancer à la racine du dépôt" >&2; exit 2; }
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
sha() { sha256sum < "$1" | cut -c1-64; }
py() { python3 -I "$A/applications.py" "$@" 2>&1; }
echo "# caddy-declaration.sh $E, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"

if [ "$E" = appliquer ]; then
  egal "V-1 projet égal à HEAD ; déclaration absente" "$(git status --porcelain -- "$X" | wc -l) ; $([ -e "$D" ] && echo présente || echo absente)" "0 ; absente"
  [ "$k" = 0 ] || { echo "# arrêt avant toute écriture : $n OK, $k KO"; exit 1; }
  mkdir -p "$A/applications"
  cat "$X" > "$D"
  egal "V-1 copie exacte du projet" "$(sha "$D")" "$(sha "$X")"
  egal "V-2 non enregistrée : refusée" "$(py verifier | cut -d' ' -f1)" REFUS
else
  egal "V-3 enregistrée, égale au projet" "$(git show "HEAD:$D" | sha256sum | cut -c1-64) ; $(git status --porcelain -- "$A/applications" | wc -l)" "$(git show "HEAD:$X" | sha256sum | cut -c1-64) ; 0"
  egal "V-3 déclarations en vigueur" "$(py verifier | tail -1)" "1 déclaration(s) conforme(s)"
  S=$(py source caddy); T=$(py recette caddy image)
  egal "V-4 source attendue" "$S" '{"git":{"url":"https://sc-stockage.poc.test:3000/workspace/caddy.git","revision":"0d98caea58f794f88e709b1bef2880996a471bca"}}'
  egal "V-4 recette attendue" "$T" sha256:37f0d39526affb3c65eec2ab066203a9bf1c57dd28706ea07443f8515d597c9b
  deps() { jq -r "[.predicate.buildDefinition.resolvedDependencies[] | $1] | unique | join(\",\")" "$PROV"; }
  egal "V-5 provenance : image jugée" "$(jq -r '[.subject[] | .name + "@" + .digest.sha256[0:8]] | join(",")' "$PROV")" sc-stockage.poc.test:5000/builds/caddy@df740531
  egal "V-5 provenance : source git, égale à la déclarée" "$(deps 'select((.uri // "") | startswith("git+")) | .uri + " " + .digest.sha1')" "$(jq -r '"git+" + .git.url + " " + .git.revision' <<< "$S")"
  egal "V-5 provenance : tâche de construction, égale à la déclarée" "$(deps 'select((.uri // "") | endswith("/tekton/tasks/construire-image")) | "sha256:" + .digest.sha256')" "$T"
fi
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
