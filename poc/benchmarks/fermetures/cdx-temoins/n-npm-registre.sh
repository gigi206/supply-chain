#!/usr/bin/env bash
# Bornes des cases N, npm (01/12/2026) : vraie construction importNpmLock (npm-construction.nix, voie import) sur un scénario
# du corpus de Hermeto sans dépendance hors registre, npm_yarn_registry_lockfile3 : 72 paquets, tous résolus sur
# registry.yarnpkg.com (71) ou registry.npmjs.org (1), tous avec integrity, sans espace de travail ni remplacement.
# Usage : n-npm-registre.sh sec|lancer
#   NY1 : sans redatage ; NY1i : sans redatage, --ignore-npm-errors ;
#   NY2 : verrou caché redaté (redater = true) ; NY2i : redaté, --ignore-npm-errors.
# Relève, pour chacune : dates, npm ls (code, integrity, problems, invalid et missing, resolved par préfixe), cyclonedx-npm
# (code, composants, références distribution et leurs empreintes), et les nom@version face au SBOM attendu de Hermeto.
# Les dossiers foo, bar, baz et spam-packages du scénario ne sont ni dans package.json ni dans le verrou ; le relevé de dates,
# qui prend tout dossier à package.json hors de node_modules, les compte quand même.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
E=$D/npm-construction.nix
T=$W/n-npm-registre; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
OUTIL=$W/npm/outil
HB=$I/npm/scenarios/npm_yarn_registry_lockfile3/out/bom.json
h "mode $mode ; outil : cyclonedx-npm $(jq -r .version "$OUTIL/node_modules/@cyclonedx/cyclonedx-npm/package.json")"
assembler npm npm_yarn_registry_lockfile3 "$T/src" | sed 's/^/  /'
L=$T/src/package-lock.json
echo "  verrou : lockfileVersion $(jq .lockfileVersion "$L") ; paquets $(jq '[.packages | keys[] | select(. != "")] | length' "$L") ; avec integrity $(jq '[.packages | to_entries[] | select(.key != "") | select(.value.integrity)] | length' "$L") ; liens $(jq '[.packages[] | select(.link)] | length' "$L")"
jq -r '.packages | to_entries[] | select(.key != "") | .value.resolved // "SANS" | sub("^(?<a>[a-z+]+://[^/]+).*"; "\(.a)")' "$L" | sort | uniq -c | sed 's/^/    resolved : /'
jq -r '.packages | to_entries[] | select(.key != "") | .value.integrity // "" | sub("-.*"; "")' "$L" | sort | uniq -c | sed 's/^/    integrity : /'
echo "  espaces de travail dans package.json : $(jq '.workspaces // [] | length' "$T/src/package.json") ; dossiers à package.json hors de la racine : $(find "$T/src" -mindepth 2 -name package.json | wc -l)"
echo "  SBOM attendu de Hermeto : $(stats "$HB")"

base="voie = \"import\"; src = \"$T/src\"; outil = \"$OUTIL\";"
drv() { nix eval --impure --raw --expr "(import $E { $base $1 }).drvPath" 2>> "$O/eval.err"; }
declare -A DV
DV[ny1]=$(drv ""); DV[ny1i]=$(drv "ignorer = true;"); DV[ny2]=$(drv "redater = true;"); DV[ny2i]=$(drv "redater = true; ignorer = true;")
for e in ny1 ny1i ny2 ny2i; do echo "  $e : ${DV[$e]}"; done
nix build --dry-run "${DV[ny1]}^*" > "$O/dry-ny1.txt" 2>&1
echo "  dry-run ny1 : à construire $(sed -n '/will be built/,/will be fetched/p' "$O/dry-ny1.txt" | grep -c '^  /nix/store') ; à télécharger $(sed -n '/will be fetched/,$p' "$O/dry-ny1.txt" | grep -c '^  /nix/store')"
sed -n '/will be built/,/will be fetched/p' "$O/dry-ny1.txt" | grep '^  /nix/store' | sed -E 's|^  /nix/store/[a-z0-9]{32}-||' | sed -E 's/-[0-9][^ ]*\.(tgz|drv)$/.\1/' | awk '{n[$0]++} END {for (k in n) print n[k], k}' | sort -rn | head -6 | sed 's/^/    construit : /'
grep -c 'registry.yarnpkg.com\|registry.npmjs.org' "$O/dry-ny1.txt" | sed 's/^/    lignes du dry-run qui nomment un registre : /'
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
constat() { # sortie
  local c=$1/constat
  [ -f "$c/redatage.txt" ] && sed 's/^/    /' "$c/redatage.txt"
  local L; L=$(awk '$2 == "node_modules/.package-lock.json" {print $1}' "$c/dates.txt")
  echo "    dates : verrou caché ${L:-absent} ; dossiers à package.json $(awk '$2 ~ /^\./' "$c/dates.txt" | wc -l), plus récents que le verrou caché $(awk -v l="${L:-0}" '$2 ~ /^\./ && $1 > l' "$c/dates.txt" | wc -l), de même seconde $(awk -v l="${L:-0}" '$2 ~ /^\./ && $1 == l' "$c/dates.txt" | wc -l)"
  echo "    npm ls : code $(cat "$c/npm-ls.code") | avec integrity $(jq '[.. | objects | select(.integrity)] | length' "$c/npm-ls.json" 2> /dev/null) | problems $(jq -r '(.problems // []) | length' "$c/npm-ls.json" 2> /dev/null) | invalid $(jq '[.. | objects | select(.invalid)] | length' "$c/npm-ls.json" 2> /dev/null) | missing $(jq '[.. | objects | select(.missing)] | length' "$c/npm-ls.json" 2> /dev/null)"
  jq -r '(.problems // [])[]' "$c/npm-ls.json" 2> /dev/null | court | head -4 | cut -c1-200 | sed 's/^/      | /'
  grep -E 'shrinkwrap|missing from lockfile|out of date|hidden' "$c/npm-ls.err" | sed -E 's/^npm (verbose|verb) //' | court | sort | uniq -c | head -4 | cut -c1-200 | sed 's/^/      /'
  echo "    npm ls, resolved par préfixe :"
  jq -r '.. | objects | select(.resolved) | .resolved' "$c/npm-ls.json" 2> /dev/null | sed -E 's#^file:(\.\./)*/?nix/store/.*#vers le store (file:…/nix/store/…)#; t; s#^file:.*#file: hors du store#; t; s#^(https?://[^/]*/).*#\1…#; t; s#^(git\+[a-z]*://[^/]*/).*#\1…#' | sort | uniq -c | sed 's/^/      /'
  echo "    cyclonedx-npm : code $(cat "$c/cdx.code")"
  if [ -s "$c/cdx.json" ]; then
    echo "      $(stats "$c/cdx.json")"
    jq -r '[.components[], (.components[] | .components[]?)] | "      composants, imbriqués compris \(length) | avec référence distribution \([.[] | select([.externalReferences[]? | select(.type == "distribution")] | length > 0)] | length) | distribution avec empreinte \([.[] | select([.externalReferences[]? | select(.type == "distribution") | select((.hashes // []) | length > 0)] | length > 0)] | length)"' "$c/cdx.json"
    jq -r '[.components[], (.components[] | .components[]?)] | .[] | .externalReferences[]? | select(.type == "distribution") | .url' "$c/cdx.json" | sed -E 's#^(https?://[^/]*/).*#\1…#; s#^file:.*#file:…#' | sort | uniq -c | sed 's/^/      distribution : /'
    ecarts "$HB" "$c/cdx.json" | sed 's/^/    /'
  else
    tail -2 "$c/cdx.log" | court | cut -c1-200 | sed 's/^/      journal de cyclonedx-npm : /'
  fi
}
for e in ny1 ny1i ny2 ny2i; do
  h "$e : vraie construction importNpmLock$(case $e in ny2*) echo ', verrou caché redaté';; esac)$(case $e in *i) echo ', --ignore-npm-errors';; esac)"
  p=$(nix build -L --no-link --print-out-paths "${DV[$e]}^*" 2> "$O/$e.log"); echo "  code $? ; ${p:-aucune sortie}"
  [ -n "$p" ] && constat "$p" || tail -5 "$O/$e.log" | cut -c1-200 | sed 's/^/    /'
done
h "fin"
