#!/usr/bin/env bash
# Brique 21, étape D : correctifs/scanner-version.patch joué sur l'hôte, sans réseau, avec le sh de busybox. Mode « artefact » entier de
# scanner.sh sur la vraie image de caddy. Simulés : oras (copie locale du layout) ; syft, seulement au cas « illisible », où la version
# de caddy est retirée de son résultat, comme mesuré à l'étape B sans la version dans la recette (resultats/caddy-grype.log).
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-scan-banc.sh   (PASSAGE=N)
set -uo pipefail
export LC_ALL=C
here=$PWD/poc/bricks/21-applications
S=poc/bricks/07a-sbom-grype/politique/scanner.sh
W=$HOME/.cache/supply-chain-poc/21/d-scan-banc
LOG=$here/resultats/caddy-scan-banc${PASSAGE:+-passage$PASSAGE}.log
[ ! -e "$LOG" ] && [ ! -e "$W" ] || { echo "journal ou dossier déjà présent" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
echo "# caddy-scan-banc.sh, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
D=$(sed -n 's/^IMAGE|//p' "$here/resultats/caddy-construire-passage3.log")
BON='pkg:golang/github.com/caddyserver/caddy@v2.11.9#v2'
mkdir -p "$W/bin" "$W/bin-illisible" "$W/maison" "$W/a/$(dirname "$S")"
cp "$S" "$W/avant.sh"; cp "$S" "$W/a/$S"
(cd "$W/a" && git init -q && git apply "$here/correctifs/scanner-version.patch") && cp "$W/a/$S" "$W/apres.sh"
echo "lignes ajoutées : $(diff "$W/avant.sh" "$W/apres.sh" | grep -c '^>') ; retirées : $(diff "$W/avant.sh" "$W/apres.sh" | grep -c '^<')"
mkdir "$W/oci" && tar -C "$W/oci" -xf "$HOME/.cache/supply-chain-poc/21/c1/essai-3/image.tar"
SYFT=$(mise which syft)
printf '#!/bin/sh\n[ "$1" = cp ] || exit 9\ncp -r "%s" image\n' "$W/oci" > "$W/bin/oras"
printf '#!/bin/sh\nexec "%s" "$@"\n' "$SYFT" > "$W/bin/syft"
printf '#!/bin/sh\n"%s" "$@" && sed -i "s/caddyserver\\/caddy@v2.11.9#v2/caddyserver\\/caddy#v2/g" sbom-image.json\n' "$SYFT" > "$W/bin-illisible/syft"
chmod +x "$W"/bin/* "$W"/bin-illisible/*
jouer() { # script, dossier de plus dans PATH, PURL attendue : « code|dernière ligne »
  local t; t=$(mktemp -d "$W/t.XXXX")
  env -i PATH="$2:$W/bin:$HOME/.cache/supply-chain-poc/outils/busybox/bin" HOME="$W/maison" SYFT_CHECK_FOR_APP_UPDATE=false TRAVAIL="$t" IMAGE="x/builds/caddy@$D" ${3:+PURL_ATTENDUE="$3"} \
    unshare -rn "$HOME/.cache/supply-chain-poc/outils/busybox/bin/busybox" sh "$W/$1" artefact > "$t.out" 2>&1
  echo "$?|$(tail -1 "$t.out" | cut -c1-160)"
}
A="0|ARTEFACT|image, $(jq -r '[.components[] | select((.purl // "") | test("^pkg:[^@]+@"))] | length' "$HOME/.cache/supply-chain-poc/21/c1/essai-3/sbom.cdx") PURL versionnées dans l'artefact seul"
egal "script actuel" "$(jouer avant.sh "$W/bin" "")" "$A"
egal "corrigé, sans version attendue : inchangé" "$(jouer apres.sh "$W/bin" "")" "$A"
egal "corrigé, version présente" "$(jouer apres.sh "$W/bin" "$BON")" "0|VERSION|$BON présente dans l'artefact seul"
egal "corrigé, autre version attendue" "$(jouer apres.sh "$W/bin" "${BON/2.11.9/2.11.8}")" "1|version de l'application absente du SBOM de l'artefact seul : ${BON/2.11.9/2.11.8}"
egal "script actuel, version illisible : passe" "$(jouer avant.sh "$W/bin-illisible" "" | cut -d'|' -f1,2)" "0|ARTEFACT"
egal "corrigé, version illisible : refusée" "$(jouer apres.sh "$W/bin-illisible" "$BON")" "1|version de l'application absente du SBOM de l'artefact seul : $BON"
find "$HOME/.cache/supply-chain-poc/21/d-scan-banc" -delete
echo "# fin $(date -u +%FT%TZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
