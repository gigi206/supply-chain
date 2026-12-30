#!/usr/bin/env bash
# Brique 21, étape D : job de scan de caddy, rendu sans réseau ni cluster. Lancement et relecture : caddy-scan-cluster.sh.
#   rendre   politique/scan-job.yaml de la 07a rendu sur caddy, avec PURL_ATTENDUE (correctifs/scanner-version.patch) dans le seul
#            conteneur analyser, et la ConfigMap scan-config-caddy à la place de scan-config, qui reste celle des scans planifiés.
#            Limites du conteneur revocation : celles des scans planifiés (06, s6a.sh ; 16, d12-s.sh), exigées par Kyverno à l'admission
#            Version et commit : provenance signée, vérifiée à l'étape C ; version refusée si les deux tâches diffèrent.
#            Écrit ~/.cache/supply-chain-poc/21/caddy-scan/job.yaml ; le gabarit de la 07a n'est pas modifié
#            Écrit aussi scanner.sh : celui de HEAD avec le correctif, dans une copie ; le dépôt n'est pas modifié
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-scan.sh rendre   (PASSAGE=N)
set -euo pipefail
export LC_ALL=C
[ "${1:-}" = rendre ] || { echo "usage : $0 rendre" >&2; exit 2; }
h=$PWD/poc/bricks/21-applications
P07=$PWD/poc/bricks/07a-sbom-grype
C=$HOME/.cache/supply-chain-poc
PROV=$C/21/c1/construire-1/prov.json
T=$C/21/caddy-scan
REG=sc-stockage.poc.test:5000
LOG=$h/resultats/caddy-scan-rendre${PASSAGE:+-passage$PASSAGE}.log
[ ! -e "$LOG" ] || { echo "journal déjà présent : $LOG" >&2; exit 2; }
mkdir -p "$T"
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
echo "# caddy-scan.sh rendre, $(date -u +%FT%TZ), HEAD $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)"; exit 1; }; }
val07() { sed -n "s/^$1=\([^ ]*\).*/\1/p" "$P07/plateforme.sh" | head -1; }
IMAGE=$(sed -n "s#^IMAGE : $REG/\(builds/caddy@sha256:[0-9a-f]\{64\}\)\$#\1#p" "$h/resultats/caddy-plateforme-construire.log")
attendu "sujet de la provenance" "$(jq -r '.subject[].digest.sha256' "$PROV")" "${IMAGE#*@sha256:}"
COMMIT=$(jq -r '.predicate.buildDefinition.resolvedDependencies[] | select((.uri // "") | endswith("/workspace/caddy.git")) | .digest.sha1' "$PROV")
[[ $COMMIT =~ ^[0-9a-f]{40}$ ]] || { echo "KO   commit illisible"; exit 1; }
VERSION=$(jq -r '[.predicate.buildDefinition.resolvedDependencies[] | select(.content) | .content | @base64d | fromjson
  | select(.metadata.labels["tekton.dev/pipelineTask"] | IN("preparer", "construire")) | [.spec.params[]? | select(.name == "version") | .value]]
  | if length == 2 and (map(length) == [1, 1]) and (map(.[0]) | unique | length) == 1 then .[0][0] else "illisible" end' "$PROV")
[[ $VERSION =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "KO   version : $VERSION"; exit 1; }
PURL="pkg:golang/github.com/caddyserver/caddy@$VERSION#v2"
echo "image $IMAGE ; commit $COMMIT ; version attendue $PURL"
rendu() { # gabarit de la 07a, mêmes remplacements que rendre_scan de plateforme.sh
  sed -e "s#@NOM@#scan-caddy-1#" -e "s#@IMAGE@#$REG/$IMAGE#g" -e "s#@NOM_IMAGE@#caddy#" -e "s#@DEPOT@#$REG/builds/scan/caddy#" \
    -e "s#@BASES@#$REG/vulndb/grype#" -e "s#@SOURCE@#https://sc-stockage.poc.test:3000/workspace/caddy.git#" -e "s#@COMMIT@#$COMMIT#" \
    -e "s#@OUTILS@#$REG/$(val07 OUTILS_SCAN)@$(val07 OUTILS_SCAN_DIGEST)#g" -e "s#@BAO@#$REG/$(val07 BAO_IMAGE)#g" -e "s#@BUILDKIT@#$REG/$(val07 BUILDKIT_IMAGE)#g" \
    "$P07/politique/scan-job.yaml"
}
rendu > "$T/sans.yaml"
awk -v p="$PURL" '{print} /^        - \{name: BASES, value: / {print "        - {name: PURL_ATTENDUE, value: \"" p "\"}"}' "$T/sans.yaml" \
  | sed 's/^          name: scan-config$/          name: scan-config-caddy/' > "$T/job-base.yaml"
yq '(.spec.template.spec.containers[] | select(.name == "revocation") | .resources) = {"requests": {"cpu": "10m", "memory": "32Mi"}, "limits": {"cpu": "500m", "memory": "256Mi"}}' \
  "$T/job-base.yaml" > "$T/job.yaml"
S=poc/bricks/07a-sbom-grype/politique/scanner.sh
git show "HEAD:$S" > "$T/scanner.sh"
patch -s --no-backup-if-mismatch "$T/scanner.sh" "$h/correctifs/scanner-version.patch"
attendu "scanner.sh : lignes ajoutées, retirées par le correctif" "$(diff <(git show "HEAD:$S") "$T/scanner.sh" | grep -c '^>' || true) $(diff <(git show "HEAD:$S") "$T/scanner.sh" | grep -c '^<' || true)" "6 0"
attendu "scanner.sh : syntaxe" "$(sh -n "$T/scanner.sh" && echo bonne)" bonne
attendu "marques restantes, hors commentaires" "$(grep -v '^#' "$T/job.yaml" | grep -cE '@[A-Z_]+@' || true)" 0
attendu "lignes changées au rendu (version ajoutée, nom de la ConfigMap)" "$(diff "$T/sans.yaml" "$T/job-base.yaml" | grep -c '^[<>]' || true)" 3
yq -o=json "$T/job.yaml" > "$T/job.json"
attendu "conteneurs qui reçoivent la version attendue" "$(jq -r '[.spec.template.spec | (.initContainers + .containers)[] | select(any(.env[]?; .name == "PURL_ATTENDUE")) | .name] | join(",")' "$T/job.json")" analyser
attendu "valeur reçue" "$(jq -r '[.spec.template.spec.initContainers[].env[]? | select(.name == "PURL_ATTENDUE") | .value] | join(",")' "$T/job.json")" "$PURL"
attendu "limites ajoutées : seul écart avec le job sans elles" "$(diff <(yq -o=json "$T/job-base.yaml" | jq -S .) <(jq -S 'del(.spec.template.spec.containers[0].resources)' "$T/job.json") > /dev/null && echo oui || echo non)" oui
attendu "conteneurs finals sans limites de mémoire et de processeur" "$(jq '[.spec.template.spec.containers[] | select((.resources.limits | has("cpu") and has("memory")) | not)] | length' "$T/job.json")" 0
attendu "ConfigMap montée" "$(jq -r '[.spec.template.spec.volumes[] | .configMap.name // empty] | join(",")' "$T/job.json")" scan-config-caddy
attendu "images épinglées par digest" "$(jq -r '[.spec.template.spec | (.initContainers + .containers)[] | .image | test("^sc-stockage[^@]+@sha256:[0-9a-f]{64}$")] | all' "$T/job.json")" true
attendu "version présente dans le SBOM de l'image (étape C)" "$(jq --arg p "$PURL" '[.components[] | select(.purl == $p)] | length > 0' "$C/21/c1/essai-3/sbom.cdx")" true
echo "# fin $(date -u +%FT%TZ) ; bilan : tout OK ; job : $T/job.yaml, sha256 $(sha256sum < "$T/job.yaml" | cut -c1-16) ; scanner.sh $(sha256sum < "$T/scanner.sh" | cut -c1-16)"
