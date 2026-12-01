#!/usr/bin/env bash
# Restes, deuxième passe, compléments après la relecture du conseiller (C4 à C6), 01/12/2026. Prédictions, commitées avant le
# lancement :
#   C4 (contrôle) : sans effacerVariable, la dérivation de N1 ne change pas.
#   C5 (N1 bis) : fetchNpmDeps, vraie construction, NIX_NODEJS_BUILDNPMPACKAGE effacée dans la phase d'installation avant
#      npm ls et cyclonedx-npm : le verrou caché est rejeté sur la date, comme en N2, car le crochet par défaut lance aussi
#      patchShebangs et npm rebuild après npm ci (npm-config-hook.sh, l. 125, 139-143) ; npm ls rapporte 0 integrity et
#      cyclonedx-npm 0 empreinte de référence. Incertain : si le verrou caché était accepté, on attendrait autour de 112
#      integrity sans is-positive (NC2, G1) et autour de 69 empreintes (E3).
#   C6 (lecture) : la dérivation de GA5 n'a pas de fichier de certificats : SSL_CERT_FILE vaut /no-cert-file.crt, et
#      builder.sh ajoute alors --insecure ; la requête probable vers tarballs.nixos.org ne vérifiait donc pas le certificat.
source "$(dirname "$0")/commun.sh"
T=$W/restes2-complements-2; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
E=$D/npm-construction.nix; OUTIL=$W/npm/outil; SF=$W/npm-fetch/src
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
# somme relevée au journal cdx-temoin-restes2-npm-1 (N0) ; sortie de N1 au même journal
NH=sha256-wPzw+IXw/kAsDnwX5/6TdfqwO1fSGfuh/0XSLMhxEtc=
N1=/nix/store/s25s64yv4qhagfs5xil38cdrfncbjk09-cdx-temoin-npm-fetch-construction-0
AF="voie = \"fetch\"; src = \"$SF\"; npmDepsHash = \"$NH\"; outil = \"$OUTIL\";"

h "C4 : contrôle de l'ajout effacerVariable"
d=$(nix eval --impure --raw --expr "(import $E { $AF }).drvPath" 2> "$O/c4.log")
echo "  N1 : dérivation $([ -n "$d" ] && [ "$d" = "$(nix-store -q --deriver "$N1")" ] && echo "inchangée ($(basename "$d"))" || echo "CHANGÉE ($d)")"

h "C5 (N1 bis) : fetchNpmDeps, vraie construction, variable effacée avant npm ls et cyclonedx-npm"
M=$(nix build -L --impure --no-link --print-out-paths --expr "import $E { $AF effacerVariable = true; }" 2> "$O/c5.log")
echo "  code $? ; ${M:-aucune sortie}"
if [ -n "$M" ]; then
  c=$M/constat
  echo "  variable : $(tr '\n' ' ' < "$c/variable.txt")"
  L=$(awk '$2 == "node_modules/.package-lock.json" {print $1}' "$c/dates.txt")
  echo "  dates : verrou caché $L ; dossiers du projet $(awk '$2 ~ /^\./' "$c/dates.txt" | wc -l), plus récents que le verrou caché $(awk -v l="${L:-0}" '$2 ~ /^\./ && $1 > l' "$c/dates.txt" | wc -l)"
  echo "  npm ls : code $(cat "$c/npm-ls.code") | entrées de dependencies $(jq '[.. | objects | .dependencies? // empty | keys[]] | length' "$c/npm-ls.json") | avec integrity $(jq '[.. | objects | select(.integrity)] | length' "$c/npm-ls.json") | is-positive avec integrity $(jq '[.. | objects | .dependencies? // empty | to_entries[] | select(.key == "is-positive") | select(.value.integrity)] | length' "$c/npm-ls.json")"
  grep -E 'shrinkwrap' "$c/npm-ls.err" | sed -E 's/^npm (verbose|verb) //' | sort | uniq -c | head -3 | cut -c1-200 | sed 's/^/    /'
  echo "  cyclonedx-npm : code $(cat "$c/cdx.code") ; $(stats "$c/cdx.json" 2> /dev/null)"
  jq -r '[.components[], (.components[] | .components[]?)] | "  composants \(length) | avec référence distribution \([.[] | select([.externalReferences[]? | select(.type == "distribution")] | length > 0)] | length) | distribution avec empreinte \([.[] | select(([.externalReferences[]? | select(.type == "distribution") | (.hashes // []) | length] | add // 0) > 0)] | length)"' "$c/cdx.json" 2> /dev/null
else tail -5 "$O/c5.log" | cut -c1-200 | sed 's/^/    /'; fi

h "C6 : lecture, certificats de la dérivation de GA5"
D5=$(cat "$W/generic-auth/sorties/ga5.drv")
echo "  $(basename "$D5") : SSL_CERT_FILE $(nix derivation show "$D5" 2> /dev/null | jq -r '[.. | objects | .SSL_CERT_FILE? // empty] | unique | join(",")') ; netrcPhase $(nix derivation show "$D5" 2> /dev/null | jq -r '[.. | objects | select(has("netrcPhase")) | .netrcPhase | if . == null or . == "" then "non" else "oui" end] | unique | join(",")')"
echo "  builder.sh :"; sed -n '36,38p' "$S/pkgs/build-support/fetchurl/builder.sh" | sed 's/^/    /'
h "fin"
