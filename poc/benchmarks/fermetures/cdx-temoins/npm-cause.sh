#!/usr/bin/env bash
# Cause des integrity perdues par npm ls dans les copies de Nix (NC0 à NC3), 01/12/2026. Lecture du npm de nixpkgs 9de57ddb
# (arborist, correctif de nixpkgs), puis npm ls hors réseau en journal verbeux. Les copies gardées ne sont pas modifiées :
# NC2 travaille sur des copies à part (cp -a, dates gardées).
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
A=$W/npm; B=$W/npm-fetch; R=$W/npm-cause
C1=$A/enligne; C2=$A/hors-ignorer; C3=$B/hors
chmod -R u+w "$R" 2> /dev/null; rm -rf "$R"; mkdir -p "$R"
X=$(nix build --impure --no-link --print-out-paths --expr "(import $D/npm.nix { src = \"$A/src\"; }).outils" 2> /dev/null)
AR=$(dirname "$(readlink -f "$X/bin/npm")")/../node_modules/@npmcli/arborist/lib

h "NC0 : lectures (K)"
echo "  npm $("$X/bin/npm" --version) ; arborist $(jq -r .version "$AR/../package.json")"
echo "  load-actual.js, verrou caché sauté : $(grep -n "NIX_NODEJS_BUILDNPMPACKAGE" "$AR/arborist/load-actual.js" | tr -s ' ' | cut -c1-120)"
echo "  correctif de nixpkgs qui l'ajoute : $(grep -n "forceActual && !process.env\['NIX_NODEJS_BUILDNPMPACKAGE'\]" "$S/pkgs/development/web/nodejs/node-npm-build-npm-package-logic.patch" | cut -c1-120)"
echo "  crochet qui pose la variable : $(grep -n 'NIX_NODEJS_BUILDNPMPACKAGE' "$S/pkgs/build-support/node/build-npm-package/hooks/npm-config-hook.sh")"
echo "  shrinkwrap.js, rejet du verrou caché : $(grep -n "out of date, updated\|missing from lockfile\|missing from node_modules\|failed to load \${rel}" "$AR/shrinkwrap.js" | tr -s ' ' | tr '\n' '|')"
echo "  environnement de cyclonedx-npm dans les témoins : npm.sh $(grep -n 'node "\$CLI"' "$D/npm.sh" | cut -d: -f1) ; npm-fetch.sh $(grep -n 'node "\$CLI"' "$D/npm-fetch.sh" | cut -d: -f1)"
grep -n -B3 'node "\$CLI"' "$D/npm.sh" "$D/npm-fetch.sh" | grep -E 'env|unshare|run=|pre=' | cut -c1-200 | sed 's/^/    /'
echo "  variable dans les journaux des témoins npm : $(grep -l 'NIX_NODEJS_BUILDNPMPACKAGE' "$A"/sorties/*.log "$B"/sorties/*.log 2> /dev/null | wc -l) fichier(s)"

ls_npm() { # copie nom [VAR=valeur…] : npm ls --all --long hors réseau, HOME neuf, journal verbeux
  local c=$1 n=$2; shift 2; local H=$R/$n.home; mkdir -p "$H"
  (cd "$c" && env -i HOME="$H" npm_config_cache="$H/cache" PATH="$X/bin:/usr/bin:/bin" LC_ALL=C "$@" unshare -rn \
     npm ls --all --long --json --loglevel verbose > "$H/ls.json" 2> "$H/ls.err"); local r=$?
  echo "  $n : code $r | entrées de dependencies $(jq '[.. | objects | .dependencies? // empty | keys[]] | length' "$H/ls.json") | avec integrity $(jq '[.. | objects | select(.integrity)] | length' "$H/ls.json")"
  grep -E 'shrinkwrap' "$H/ls.err" | sed -E 's/^npm (verbose|verb) //' | sort | uniq -c | head -4 | cut -c1-200 | sed 's/^/    /'
}
dates() { # copie : date du verrou caché, et dossiers (hors node_modules) plus récents que lui, au premier niveau
  local L=$1/node_modules/.package-lock.json; local t; t=$(stat -c %Y "$L")
  echo "    verrou caché $t | dossiers d'espaces de travail plus récents : $(for w in $(jq -r '.packages | keys[] | select(test("node_modules") | not) | select(. != "")' "$L" 2> /dev/null; jq -r '.workspaces[]? // empty' "$1/package.json" | sed 's|^\./||; s|/\*$||'); do [ -d "$1/$w" ] && [ "$(stat -c %Y "$1/$w")" -gt "$t" ] && echo "$w"; done | sort -u | tr '\n' ' ')"
}

h "NC1 : motif du rejet, dans les trois copies gardées"
for c in "$C1" "$C2" "$C3"; do ls_npm "$c" "$(basename "$(dirname "$c")")-$(basename "$c")"; dates "$c"; done

h "NC2 : copies à part des deux copies de Nix, verrou caché redaté à maintenant (touch)"
for c in "$C2" "$C3"; do
  n=$(basename "$(dirname "$c")")-$(basename "$c")-redate; cp -a "$c" "$R/$n"; chmod -R u+w "$R/$n"
  touch "$R/$n/node_modules/.package-lock.json"
  ls_npm "$R/$n" "$n"; dates "$R/$n"
done

h "NC3 : copie d'après npm ci, NIX_NODEJS_BUILDNPMPACKAGE=1 (comme dans une construction par buildNpmPackage)"
ls_npm "$C1" npm-enligne-variable NIX_NODEJS_BUILDNPMPACKAGE=1
h "fin"
