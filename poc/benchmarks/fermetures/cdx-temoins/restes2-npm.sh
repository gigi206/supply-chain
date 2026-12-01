#!/usr/bin/env bash
# Restes, deuxième passe : npm dans une vraie construction (N1, N2) et relectures de NC2 (G1, G2), 01/12/2026.
# npm-construction.nix reprend les dérivations modules de npm.nix (importNpmLock) et de npm-fetch.nix (fetchNpmDeps) ; seule
# l'installation change, et elle écrit un constat dans $out. Les sommes viennent d'un premier passage à empreinte fausse, comme
# dans npm.sh et npm-fetch.sh. G1 et G2 ne font que relire les copies et journaux de NC2. Prédictions, commitées avant le
# lancement :
#   N1 (fetchNpmDeps) : NIX_NODEJS_BUILDNPMPACKAGE=1 dans la construction ; le verrou caché est plus récent que les dossiers du
#      projet (le dépaquetage garde les dates du store) ; npm ls : 0 integrity, car la variable fait sauter le verrou caché
#      (comme NC3) ; cyclonedx-npm : 0 empreinte de référence.
#   N2 (importNpmLock) : variable absente (son crochet ne la pose pas) ; verrou caché plus récent que les dossiers ; npm ls :
#      0 integrity, rejet par le second motif de NC2, un lien vers une source du store absent du verrou caché (incertain) ;
#      cyclonedx-npm : 0 empreinte de référence (incertain).
#   G1 : l'écart 112 contre 113 tient à une entrée nommée par la différence des deux ensembles (aucune prédiction sur
#      laquelle).
#   G2 : le lien vers le store de la copie importNpmLock est l'un des deux paquets remplacés par le témoin, is-positive ou
#      is-number (incertain).
source "$(dirname "$0")/commun.sh"
E=$D/npm-construction.nix
T=$W/restes2-npm; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
OUTIL=$W/npm/outil
SF=$W/npm-fetch/src; SI=$W/npm/src

h "N0 : sommes, par un premier passage à empreinte fausse"
nix build -L --impure --no-link --expr "(import $D/npm-fetch.nix { src = \"$SF\"; npmDepsHash = \"$FAUX\"; }).deps" 2> "$O/n0-fetch.log"
NH=$(empreinte_obtenue "$O/n0-fetch.log"); echo "  fetchNpmDeps : $NH"
nix build -L --impure --no-link --expr "(import $D/npm.nix { src = \"$SI\"; isNumberLocal = true; isPositiveHash = \"$FAUX\"; }).deps" 2> "$O/n0-import.log"
GH=$(empreinte_obtenue "$O/n0-import.log"); echo "  importNpmLock, source GitHub d'is-positive : $GH"
echo "  outil : cyclonedx-npm $(jq -r .version "$OUTIL/node_modules/@cyclonedx/cyclonedx-npm/package.json")"

constat() { # nom sortie
  local c=$2/constat
  echo "  $1 : $(cat "$c/variable.txt" 2> /dev/null)"
  local L; L=$(awk '$2 == "node_modules/.package-lock.json" {print $1}' "$c/dates.txt")
  echo "    dates : verrou caché ${L:-absent} ; package-lock.json $(awk '$2 == "package-lock.json" {print $1}' "$c/dates.txt") ; dossiers du projet $(awk '$2 ~ /^\./' "$c/dates.txt" | wc -l), plus récents que le verrou caché $(awk -v l="${L:-0}" '$2 ~ /^\./ && $1 > l' "$c/dates.txt" | wc -l), dates distinctes $(awk '$2 ~ /^\./ {print $1}' "$c/dates.txt" | sort -u | tr '\n' ' ')"
  echo "    npm ls : code $(cat "$c/npm-ls.code") | entrées de dependencies $(jq '[.. | objects | .dependencies? // empty | keys[]] | length' "$c/npm-ls.json") | avec integrity $(jq '[.. | objects | select(.integrity)] | length' "$c/npm-ls.json")"
  grep -E 'shrinkwrap' "$c/npm-ls.err" | sed -E 's/^npm (verbose|verb) //; s|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g' | sort | uniq -c | head -4 | cut -c1-220 | sed 's/^/    /'
  echo "    cyclonedx-npm : code $(cat "$c/cdx.code") ; $(stats "$c/cdx.json" 2> /dev/null)"
  jq -r '[.components[], (.components[] | .components[]?)] | "    composants \(length) | avec référence distribution \([.[] | select([.externalReferences[]? | select(.type == "distribution")] | length > 0)] | length) | distribution avec empreinte \([.[] | select(([.externalReferences[]? | select(.type == "distribution") | (.hashes // []) | length] | add // 0) > 0)] | length)"' "$c/cdx.json" 2> /dev/null
  tail -3 "$c/cdx.log" | cut -c1-200 | sed 's/^/    journal de cyclonedx-npm : /'
}
h "N1 : vraie construction, fetchNpmDeps"
M1=$(nix build -L --impure --no-link --print-out-paths --expr "import $E { voie = \"fetch\"; src = \"$SF\"; npmDepsHash = \"$NH\"; outil = \"$OUTIL\"; }" 2> "$O/n1.log")
echo "  code $? ; ${M1:-aucune sortie}"; [ -n "$M1" ] && constat n1 "$M1" || tail -5 "$O/n1.log" | cut -c1-200 | sed 's/^/    /'
h "N2 : vraie construction, importNpmLock"
M2=$(nix build -L --impure --no-link --print-out-paths --expr "import $E { voie = \"import\"; src = \"$SI\"; isNumberLocal = true; isPositiveHash = \"$GH\"; outil = \"$OUTIL\"; }" 2> "$O/n2.log")
echo "  code $? ; ${M2:-aucune sortie}"; [ -n "$M2" ] && constat n2 "$M2" || tail -5 "$O/n2.log" | cut -c1-200 | sed 's/^/    /'

h "G1 : écart 112 contre 113 (NC2), entrée par entrée"
A1=$W/npm-cause/npm-enligne.home/ls.json; A2=$W/npm-cause/npm-fetch-hors-redate.home/ls.json
liste() { jq -r 'def w(p): (.dependencies // {}) | to_entries[] | (p + "/" + .key) as $q | "\($q)@\(.value.version // "") \(if .value.integrity then "integrity" else "sans" end)", (.value | w($q)); w("")' "$1" | sort; }
liste "$A1" > "$T/g1-enligne.txt"; liste "$A2" > "$T/g1-fetch-redate.txt"
for f in "$T/g1-enligne.txt" "$T/g1-fetch-redate.txt"; do
  echo "  $(basename "$f" .txt) : entrées $(wc -l < "$f") | avec integrity $(grep -c ' integrity$' "$f") | contrôle, compte de NC2 $(jq '[.. | objects | select(.integrity)] | length' "$([ "$f" = "$T/g1-enligne.txt" ] && echo "$A1" || echo "$A2")")"
done
echo "  entrées qui diffèrent (< après npm ci, > fetchNpmDeps redaté) :"
diff "$T/g1-enligne.txt" "$T/g1-fetch-redate.txt" | grep '^[<>]' | head -12 | sed 's/^/    /'

h "G2 : lien vers le store de la copie importNpmLock (NC2)"
C=$W/npm-cause/npm-hors-ignorer-redate
echo "  motif de NC2 : $(grep -o 'missing from lockfile: [^ ]*' "$W/npm-cause/npm-hors-ignorer-redate.home/ls.err" | sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g' | sort -u | head -3 | tr '\n' ' ')"
echo "  liens de node_modules vers le store :"; find "$C/node_modules" -maxdepth 2 -type l -lname '/nix/store/*' -printf '%P -> %l\n' | sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g' | head -8 | sed 's/^/    /'
echo "  verrou caché, clés qui nomment le store : $(jq -r '.packages | keys[] | select(test("nix/store"))' "$C/node_modules/.package-lock.json" | sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g' | head -5 | tr '\n' ' ')"
echo "  verrou caché, resolved qui nomment le store : $(jq -r '.packages | to_entries[] | select((.value.resolved // "") | test("nix/store")) | "\(.key) -> \(.value.resolved)"' "$C/node_modules/.package-lock.json" | sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g' | head -5 | tr '\n' ' ')"
echo "  package-lock.json de la copie, entrées d'is-positive et d'is-number : $(jq -c '.packages | with_entries(select(.key | test("is-positive|is-number"))) | map_values({version, resolved, integrity: (.integrity != null)})' "$C/package-lock.json")"
h "fin"
