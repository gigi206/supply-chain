#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, racine Debian 13 : chaque épingle de la pipeline est-elle le bundle du fichier comparé au banc ?
# Hôte seul : Zot jetable sur 127.0.0.1, aucune signature, aucune requête à Zot ni au cluster. La clé publique suffit.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/u24-r13-epingles.sh
set -euo pipefail
export LC_ALL=C TZ=Europe/Paris   # digest de tkn bundle push dépendant du fuseau (07d/rejeu-bloc.sh)
cd "$(dirname "$0")/../../.."
R=poc/bricks/16-matrice-complete U=$R/ubuntu2404
PI=$U/racine-debian13/pipelines/builder-sbuild.yaml
PUBLIER=$(git grep -lE '^  name: publier-image' -- 'poc/bricks/*signee.yaml' | head -1)
T=$(mktemp -d "$HOME/.cache/supply-chain-poc/16/u24-r13-epingles.XXXXXX")
ZJ=127.0.0.1:5079 ZP="" ko=0
trap '[ -z "$ZP" ] || kill "$ZP" 2> /dev/null || true; find "$T" -delete' EXIT
mkdir -p "$T/data" "$T/vide"
jq --arg d "$T/data" '.storage.rootDirectory = $d | .http.port = "5079" | .http.compat = ["docker2s2"]' poc/bricks/03-deps-closure/zot-config.json > "$T/config.json"
! curl -q -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
zot serve "$T/config.json" > "$T/zot.log" 2>&1 & ZP=$!
for _ in $(seq 30); do curl -q -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
echo "# u24-r13-epingles.sh, $(date -u +%FT%TZ), Zot jetable $ZJ, TZ=$TZ"
jugee() { # libellé vu attendu
  if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; ko=$((ko + 1)); fi
}
epingle() { N=$1 yq '.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value' "$PI"; }
digest() { # genre nom fichier : digest du bundle dans le Zot jetable
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/tekton/$1/$2:t" -f "$3" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; return 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/tekton/$1/$2:t"
}
while read -r poste nom f; do
  jugee "$poste : épingle = bundle de ${f#poc/bricks/}" "$(epingle "$poste")" "sc-stockage.poc.test:5000/tekton/tasks/$nom@$(digest tasks "$nom" "$f")"
done << L
prefetch prefetch-deb $R/auto-amorcage/taches/prefetch-deb.signee.yaml
prefetch-noble prefetch-deb $U/taches/prefetch-deb.signee.yaml
preparer preparer-builder $U/taches/preparer-builder.signee.yaml
construire construire-builder $U/taches/construire-builder.signee.yaml
publier publier-image $PUBLIER
L
jugee "pipeline 16-u24 : bundle du fichier signé" "$(digest pipelines builder-sbuild "$U/pipelines/builder-sbuild.signee.yaml")" "$(sed -n 's/^BUNDLE POUSSÉ builder-sbuild : .*@//p' $R/resultats/u24-t2-bundles-pipeline.log)"
jugee "tâche neuve : sha256 = marqueur lu par le banc" "$(sha256sum < $U/racine-debian13/taches/construire-builder.yaml | cut -c1-64)" "$(sed -n 's/^OK   tâche jugée par sec (sha256 du marqueur) : //p' $R/resultats/u24-r13-t-passage1.log)"
echo "la première ligne « construire » est l'épingle PROVISOIRE (tâche 16-u24), à remplacer à la signature"
echo "écarts : $ko"; [ "$ko" = 0 ]
