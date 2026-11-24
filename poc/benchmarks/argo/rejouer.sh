#!/usr/bin/env bash
# Banc Argo : captures d'un vrai Argo rejouées dans l'attesteur, hors cluster. Usage : rejouer.sh <dossier de captures>
# La configuration est celle du banc : digest du modèle calculé sur l'objet relu de l'API, ni Kata ni privilège.
set -euo pipefail
cd "$(dirname "$0")"
O=$1
C=$HOME/.cache/supply-chain-argo-l3
export GOROOT=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64
export GOTOOLCHAIN=local GOPROXY=off GOCACHE=$C/go-build GOPATH=$C/go CGO_ENABLED=0
T=$(mktemp -d "$C/rejeu.XXXXXX")
trap 'rm -rf -- "${T:?}"' EXIT
(cd attesteur && "$GOROOT/bin/go" build -trimpath -o "$T/attesteur" .)
date -u +%Y-%m-%dT%H:%M:%SZ
D=$("$T/attesteur" digest -modele "$O/modele.json")
yq -o json modeles/banc-v1.yaml > "$T/fichier.json"
F=$("$T/attesteur" digest -modele "$T/fichier.json")
echo "PR20 digest du modèle : relu $D ; fichier $F ; $([ "$D" = "$F" ] && echo identiques || echo différents)"
jq -n --arg d "$D" '{constructeur: "https://supply-chain.example/builders/argo-attesteur@v1", typeConstruction: "https://supply-chain.example/buildtypes/argo-workflow/v1",
  cluster: "argo-l3", espace: "builds", versionArgo: "v4.1.6", compteBuild: "build",
  imageExecuteur: "quay.io/argoproj/argoexec@sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00",
  modeles: {"banc-v1": {specSha256: $d, depotImage: "zot.registre.svc:5055/builds/banc", publication: "publier", source: {depot: "depot", commit: "commit"},
    parametres: {depot: "https://forgejo\\.poc\\.test/workspace/[a-z0-9-]+\\.git", commit: "[0-9a-f]{40}"},
    etapes: {preparer: {}, construire: {}, publier: {}}}}}' > "$T/config.json"
"$T/attesteur" relire -config "$T/config.json" -modele "$O/modele.json"
echo "PR10 spec figée, champs : $(jq -r '.status.storedWorkflowTemplateSpec | keys | join(",")' "$O/workflow.json") ; modèle : $(jq -r '.spec | keys | join(",")' "$O/modele.json") ; soumise : $(jq -r '.spec | keys | join(",")' "$O/workflow.json")"
mkdir "$T/s"
"$T/attesteur" enonce -config "$T/config.json" -workflow "$O/workflow.json" -modele "$O/modele.json" -pods "$O/pods.json" -sortie "$T/s" || echo "PR14 refus"
[ ! -s "$T/s/provenance.json" ] || { mkdir -p resultats; jq . "$T/s/provenance.json" > "resultats/provenance-$(basename "$O").json"; }
date -u +%Y-%m-%dT%H:%M:%SZ
