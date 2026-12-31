#!/usr/bin/env bash
# Brique 22, étape C, préparation du choix 6 : chaîne de scan entière (Syft sur l'image, Syft sur les sources, fusion, Grype), comme scanner.sh,
# avec un SBOM posé dans l'image. Outil de fusion d'aujourd'hui puis corrigé (correctifs/scan-outil.patch, non appliqué). Hôte seul, sans réseau.
# Prédit : 0 avis avec l'outil d'aujourd'hui, 19 avec l'outil corrigé (valkey 8.0.0, faux exprès) ; fusion de sample-app (07a, G0) inchangée.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/22-deuxieme-application/valkey-chaine.sh ; PASSAGE=N. Lit le dossier de valkey-sbom.py.
set -uo pipefail
export LC_ALL=C.UTF-8
[ -n "${ISOLE:-}" ] || exec unshare -rn env ISOLE=1 bash "$0" "$@"
here=$PWD/poc/bricks/22-deuxieme-application
C=$HOME/.cache/supply-chain-poc
W=$C/22/valkey-chaine${PASSAGE:+-passage$PASSAGE}
LOG=$here/resultats/c-valkey-chaine${PASSAGE:+-passage$PASSAGE}.log
GO=$C/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64/bin/go
[ ! -e "$W" ] && [ ! -e "$LOG" ] || { echo "journal ou dossier déjà présent" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# valkey-chaine.sh, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD)"
export SYFT_CHECK_FOR_APP_UPDATE=false GRYPE_CHECK_FOR_APP_UPDATE=false GRYPE_DB_AUTO_UPDATE=false GRYPE_DB_VALIDATE_AGE=false \
  GRYPE_DB_CACHE_DIR=$HOME/.cache/supply-chain-argo-l3/cdx-temoins/grype/db
for v in avant apres; do mkdir -p "$W/$v"; git archive HEAD poc/bricks/07a-sbom-grype/outil | tar -xf - -C "$W/$v"; done
patch -s -p1 -d "$W/apres" < "$here/correctifs/scan-outil.patch"; egal "correctif appliqué à la copie" "$?" 0
for v in avant apres; do
  (cd "$W/$v/poc/bricks/07a-sbom-grype/outil" && env -u GOROOT -u GOTOOLDIR GOTOOLCHAIN=local GOFLAGS=-mod=mod GOPROXY=off GOCACHE="$W/gocache" CGO_ENABLED=0 "$GO" build -o "$W/$v/scan-outil" .)
  egal "outil $v : compilé" "$?" 0
done
syft scan "dir:$C/22/valkey/src" -o "cyclonedx-json=$W/source.json" -q
echo "  sources de valkey, vues par Syft : $(jq '[.components[]? | select(.type != "file")] | length' "$W/source.json") composant(s) : $(jq -r '[.components[]? | select(.type != "file") | .purl // .name] | unique | .[:6] | join(", ")' "$W/source.json")"
I=sc-stockage.poc.test:5000/builds/valkey@sha256:$(printf '0%.0s' {1..64})
for v in avant apres; do
  for c in 2 3 4; do
    "$W/$v/scan-outil" fusion "$W/source.json" "$C/22/valkey-sbom/$c/sbom.json" source image "$I" > "$W/$v/$c.json"
    grype "sbom:$W/$v/$c.json" -o json --file "$W/$v/$c-grype.json" -q
  done
done
m() { jq "[.matches[] | select(.artifact.name == \"$2\")] | length" "$W/$1-grype.json"; }
egal "valkey 8.0.0, outil d'aujourd'hui : avis" "$(m avant/2 valkey)" 0
egal "valkey 8.0.0, outil corrigé : avis" "$(m apres/2 valkey)" 19
egal "lua 5.1.5 déclaré avec valkey, outil corrigé : avis" "$(m apres/3 lua)" 2
egal "valkey 9.2.2, outil corrigé : composant présent" "$(jq '[.components[] | select(.name == "valkey" and .version == "9.2.2")] | length' "$W/apres/4.json")" 1
egal "valkey 9.2.2, outil corrigé : avis" "$(m apres/4 valkey)" 0
echo "  tous les avis avec valkey 9.2.2 : $(jq '.matches | length' "$W/apres/4-grype.json")"
G=$C/07a/g0
for v in avant apres; do "$W/$v/scan-outil" fusion "$G/sbom-source.json" "$G/sbom-image.json" source image "$I" > "$W/$v/g0.json"; done
egal "sample-app (07a, G0), $(jq '.components | length' "$W/avant/g0.json") composants : fusion inchangée par le correctif" "$(sha256sum < "$W/apres/g0.json" | cut -c1-16)" "$(sha256sum < "$W/avant/g0.json" | cut -c1-16)"
echo "  composants generic dans ce SBOM : $(jq '[.components[] | select(.purl | startswith("pkg:generic/"))] | length' "$W/avant/g0.json")"
echo "# fin $(date -u +%FT%TZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
