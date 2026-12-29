#!/usr/bin/env bash
# Brique 21, avant l'étape C : une version absente du SBOM cache-t-elle les avis visant caddy lui-même ? Même enchaînement que le
# scanner de la 07a (syft → CycloneDX → grype sbom:), avec les mêmes versions d'outils. Hôte seul, sans réseau. Base Grype du
# 24/12/2026 déjà présente (autre session), montée en lecture seule dans un espace de montage propre : jamais modifiée.
# Attendus, écrits avant le passage :
#   G0  image abd91cbc, SBOM tel quel (version absente)                   0 avis sur caddy
#   G1  même image, version rétablie (réglage FROM_CONTENTS de Syft)      0 avis ou plus sur caddy : relevé, sans prédiction
#   G2  témoin : SBOM de G1 avec la version de caddy changée en v2.4.0    au moins 1 avis sur caddy
#   G3  témoin : SBOM de G0 dont tous les autres modules restent          mêmes avis que G1, hors caddy
# G2 à au moins 1 et G0 à 0 : le contrôle ne verrait pas une version vulnérable de caddy. G2 à 0 : rien de prouvé.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-grype.sh   (dossier 21/caddy-gr, effacé à la main ensuite)
set -uo pipefail
export LC_ALL=C
here=$PWD/poc/bricks/21-applications
C=$HOME/.cache/supply-chain-poc
W=$C/21/caddy-gr
B=$HOME/.cache/supply-chain-argo-l3/remplacant-go/tri-avis/db
LOG=$here/resultats/caddy-grype.log
[ ! -e "$LOG" ] && [ ! -e "$W" ] || { echo "journal ou dossier déjà présent" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
mkdir -p "$W/maison" "$W/db" "$W/image"
tar -C "$W/image" -xf "$C/21/caddy-b1/image-1.tar"
SYFT=$(mise which syft) GRYPE=$(mise which grype)
echo "# caddy-grype.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16), $("$SYFT" --version), $("$GRYPE" --version)"
echo "base : $(jq -c '{schemaVersion, built} // .' "$B/6/import.json" 2> /dev/null || ls "$B/6") ; $(stat -c '%s octets, %y' "$B/6/vulnerability.db")"
avant=$(stat -c '%s %Y' "$B/6/vulnerability.db")
hors() { unshare -rnm sh -c 'mount --bind "$1" "$2" && mount -o remount,ro,bind "$2" && shift 2 && exec "$@"' sh "$B" "$W/db" env -i PATH=/usr/bin:/bin HOME="$W/maison" \
  SYFT_CHECK_FOR_APP_UPDATE=false GRYPE_CHECK_FOR_APP_UPDATE=false GRYPE_DB_CACHE_DIR="$W/db" GRYPE_DB_AUTO_UPDATE=false GRYPE_DB_VALIDATE_AGE=false "$@"; }
hors "$SYFT" scan "oci-dir:$W/image" -o "cyclonedx-json=$W/g0.cdx" -q; echo "SBOM G0 : code $?"
hors SYFT_GOLANG_MAIN_MODULE_VERSION_FROM_CONTENTS=true "$SYFT" scan "oci-dir:$W/image" -o "cyclonedx-json=$W/g1.cdx" -q; echo "SBOM G1 : code $?"
jq '(.components[] | select(.name == "github.com/caddyserver/caddy/v2")) |= (.version = "v2.4.0" | .purl |= sub("v2\\.11\\.9"; "v2.4.0") | del(.cpe))' "$W/g1.cdx" > "$W/g2.cdx"
for g in g0 g1 g2; do
  hors "$GRYPE" "sbom:$W/$g.cdx" -o json --file "$W/$g.json" -q; c=$?
  echo "$g | code $c | composant : $(jq -r '[.components[] | select(.name == "github.com/caddyserver/caddy/v2") | "\(.version) \(.purl)"] | join(" ; ")' "$W/$g.cdx") | avis : $(jq '.matches | length' "$W/$g.json"), dont caddy $(jq '[.matches[] | select(.artifact.name == "github.com/caddyserver/caddy/v2")] | length' "$W/$g.json"), KEV $(jq '[.matches[] | select((.vulnerability.knownExploited // []) | length > 0)] | length' "$W/$g.json")"
done
echo "avis sur caddy, G2 : $(jq -r '[.matches[] | select(.artifact.name == "github.com/caddyserver/caddy/v2") | .vulnerability.id] | unique | join(" ")' "$W/g2.json")"
echo "avis hors caddy, G1 :"; jq -r '.matches[] | select(.artifact.name != "github.com/caddyserver/caddy/v2") | "  \(.vulnerability.id) \(.vulnerability.severity) \(.artifact.name) \(.artifact.version) corrigé : \(.vulnerability.fix.versions | join(","))"' "$W/g1.json" | sort -u
d() { jq -r '.matches[] | select(.artifact.name != "github.com/caddyserver/caddy/v2") | "\(.vulnerability.id) \(.artifact.name)"' "$W/$1.json" | sort -u | sha256sum | cut -c1-16; }
echo "G3 : avis hors caddy identiques entre G0 et G1 : $([ "$(d g0)" = "$(d g1)" ] && echo oui || echo non)"
echo "base inchangée : $([ "$(stat -c '%s %Y' "$B/6/vulnerability.db")" = "$avant" ] && echo oui || echo non)"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
