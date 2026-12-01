#!/usr/bin/env bash
# Bornes restantes, npm (01/12/2026) : vraie construction fetchNpmDeps (npm-construction.nix, voie fetch) sur le scénario de NY,
# npm_yarn_registry_lockfile3 (72 entrées, 66 nom@version distincts, tous avec integrity : 65 sha1 et 1 sha512 ; resolved sur
# registry.yarnpkg.com et registry.npmjs.org ; ni lien, ni espace de travail, ni remplacement).
# (corrigé après le journal n-bornes2-relecture-2 : « 65 sha1 et 1 sha512 » ne lisait que la première empreinte de chaque
#  champ integrity ; les 66 nom@version portent tous une sha512, et 65 portent aussi une sha1)
# Usage : n-npm-fetch2.sh sec|lancer
#   NF0 : sommes, par un premier passage de fetchNpmDeps à empreinte fausse (« got: ») ;
#   NF1 : construction, variable NIX_NODEJS_BUILDNPMPACKAGE telle que la pose le crochet ;
#   NF1e : variable effacée avant npm ls et cyclonedx-npm (effacerVariable) ;
#   NF2e : verrou caché redaté et variable effacée (redater, effacerVariable).
# Relève, pour chacune : variable, dates, npm ls (code, integrity, resolved par préfixe), cyclonedx-npm (code, composants,
# références distribution, leurs empreintes et leurs algorithmes), nom@version face au SBOM attendu de Hermeto. Si la
# construction échoue avant le constat (npm ci, crochet), le script relève les lignes d'erreur du journal de Nix.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
E=$D/npm-construction.nix
T=$W/n-npm-fetch2; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
OUTIL=$W/npm/outil
HB=$I/npm/scenarios/npm_yarn_registry_lockfile3/out/bom.json
h "mode $mode ; outil : cyclonedx-npm $(jq -r .version "$OUTIL/node_modules/@cyclonedx/cyclonedx-npm/package.json")"
assembler npm npm_yarn_registry_lockfile3 "$T/src" | sed 's/^/  /'
L=$T/src/package-lock.json
echo "  verrou : entrées $(jq '[.packages | keys[] | select(. != "")] | length' "$L") ; nom@version distincts avec integrity $(jq -r '.packages | to_entries[] | select(.key != "") | select(.value.integrity) | "\(.key | sub(".*node_modules/"; ""))@\(.value.version)"' "$L" | sort -u | wc -l)"
echo "  SBOM attendu de Hermeto : $(stats "$HB")"
D0=$(nix eval --impure --raw --expr "(import $D/npm-fetch.nix { src = \"$T/src\"; npmDepsHash = \"$FAUX\"; }).deps.drvPath" 2>> "$O/eval.err")
nix build --dry-run "$D0^*" > "$O/dry-nf0.txt" 2>&1
echo "  NF0 : $D0 ; à construire $(sed -n '/will be built/,/will be fetched/p' "$O/dry-nf0.txt" | grep -c '^  /nix/store') ; à télécharger $(sed -n '/will be fetched/,$p' "$O/dry-nf0.txt" | grep -c '^  /nix/store')"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "NF0 : fetchNpmDeps, empreinte fausse"
nix build -L --no-link "$D0^*" > /dev/null 2> "$O/nf0.log"; r=$?
NH=$(empreinte_obtenue "$O/nf0.log")
echo "  code $r ; « got: » ${NH:-absent} ; lignes du journal qui nomment registry.yarnpkg.com $(grep -c 'registry.yarnpkg.com' "$O/nf0.log"), registry.npmjs.org $(grep -c 'registry.npmjs.org' "$O/nf0.log")"
[ -n "$NH" ] || { tail -8 "$O/nf0.log" | cut -c1-220 | sed 's/^/    /'; h "fin, sans empreinte"; exit 0; }

base="voie = \"fetch\"; src = \"$T/src\"; npmDepsHash = \"$NH\"; outil = \"$OUTIL\";"
drv() { nix eval --impure --raw --expr "(import $E { $base $1 }).drvPath" 2>> "$O/eval.err"; }
declare -A DV
DV[nf1]=$(drv ""); DV[nf1e]=$(drv "effacerVariable = true;"); DV[nf2e]=$(drv "redater = true; effacerVariable = true;")
for e in nf1 nf1e nf2e; do echo "  $e : ${DV[$e]}"; done

court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
constat() { # sortie
  local c=$1/constat
  sed 's/^/    /' "$c/variable.txt"
  [ -f "$c/redatage.txt" ] && sed 's/^/    /' "$c/redatage.txt"
  local L; L=$(awk '$2 == "node_modules/.package-lock.json" {print $1}' "$c/dates.txt")
  echo "    dates : verrou caché ${L:-absent} ; dossiers à package.json $(awk '$2 ~ /^\./' "$c/dates.txt" | wc -l), plus récents que le verrou caché $(awk -v l="${L:-0}" '$2 ~ /^\./ && $1 > l' "$c/dates.txt" | wc -l), de même seconde $(awk -v l="${L:-0}" '$2 ~ /^\./ && $1 == l' "$c/dates.txt" | wc -l)"
  echo "    npm ls : code $(cat "$c/npm-ls.code") | avec integrity $(jq '[.. | objects | select(.integrity)] | length' "$c/npm-ls.json" 2> /dev/null) | nom@version distincts avec integrity $(jq -r '.. | objects | select(.integrity) | "\(.name)@\(.version)"' "$c/npm-ls.json" 2> /dev/null | sort -u | wc -l) | problems $(jq -r '(.problems // []) | length' "$c/npm-ls.json" 2> /dev/null) | invalid $(jq '[.. | objects | select(.invalid)] | length' "$c/npm-ls.json" 2> /dev/null) | missing $(jq '[.. | objects | select(.missing)] | length' "$c/npm-ls.json" 2> /dev/null)"
  jq -r '(.problems // [])[]' "$c/npm-ls.json" 2> /dev/null | court | head -4 | cut -c1-200 | sed 's/^/      | /'
  grep -E 'shrinkwrap|missing from lockfile|out of date|hidden' "$c/npm-ls.err" | sed -E 's/^npm (verbose|verb) //' | court | sort | uniq -c | head -4 | cut -c1-200 | sed 's/^/      /'
  echo "    npm ls, resolved par préfixe :"
  jq -r '.. | objects | select(.resolved) | .resolved' "$c/npm-ls.json" 2> /dev/null | sed -E 's#^file:(\.\./)*/?nix/store/.*#vers le store (file:…/nix/store/…)#; t; s#^file:.*#file: hors du store#; t; s#^(https?://[^/]*/).*#\1…#; t; s#^(git\+[a-z]*://[^/]*/).*#\1…#' | sort | uniq -c | sed 's/^/      /'
  echo "    cyclonedx-npm : code $(cat "$c/cdx.code")"
  if [ -s "$c/cdx.json" ]; then
    echo "      $(stats "$c/cdx.json")"
    jq -r '[.components[], (.components[] | .components[]?)] | "      composants, imbriqués compris \(length) | avec référence distribution \([.[] | select([.externalReferences[]? | select(.type == "distribution")] | length > 0)] | length) | distribution avec empreinte \([.[] | select([.externalReferences[]? | select(.type == "distribution") | select((.hashes // []) | length > 0)] | length > 0)] | length)"' "$c/cdx.json"
    jq -r '[.components[], (.components[] | .components[]?)] | .[] | .externalReferences[]? | select(.type == "distribution") | .url' "$c/cdx.json" | sed -E 's#^(https?://[^/]*/).*#\1…#; s#^file:.*#file:…#' | sort | uniq -c | sed 's/^/      distribution : /'
    jq -r '[.components[], (.components[] | .components[]?)] | .[] | .externalReferences[]? | select(.type == "distribution") | .hashes[]?.alg' "$c/cdx.json" | sort | uniq -c | sed 's/^/      algorithme des empreintes de référence : /'
    ecarts "$HB" "$c/cdx.json" | sed 's/^/    /'
  else
    tail -2 "$c/cdx.log" | court | cut -c1-200 | sed 's/^/      journal de cyclonedx-npm : /'
  fi
}
for e in nf1 nf1e nf2e; do
  h "$e : vraie construction fetchNpmDeps$(case $e in nf2*) echo ', verrou caché redaté';; esac)$(case $e in *e) echo ', variable effacée';; esac)"
  p=$(nix build -L --no-link --print-out-paths "${DV[$e]}^*" 2> "$O/$e.log"); echo "  code $? ; ${p:-aucune sortie}"
  if [ -n "$p" ]; then constat "$p"
  else
    sed 's/\x1b\[[0-9;]*m//g' "$O/$e.log" | grep -iE 'npm (error|err)|EINTEGRITY|ENOTCACHED|corrupt|error:' | court | head -8 | cut -c1-220 | sed 's/^/    | /'
    tail -4 "$O/$e.log" | court | cut -c1-220 | sed 's/^/    /'
  fi
done
h "fin"
