#!/usr/bin/env bash
# Cases N, npm (01/12/2026) : verrou caché redaté dans une vraie construction importNpmLock (npm-construction.nix,
# redater = true). C'est un témoin de cause : il dit si le rejet sur la date est le seul obstacle aux integrity dans cette voie.
# Ce n'est pas une étape proposée pour l'usage. Usage : n-npm.sh sec|lancer
#   sec    : C0 (redater = false ne change pas la dérivation de N2), dry-run de NS1 et NS2.
#   lancer : NS1 (redater, sans --ignore-npm-errors) ; NS2 (redater, avec).
# L'empreinte de la source GitHub d'is-positive est relue dans le journal de N2 (cdx-temoin-restes2-npm-1), sans retéléchargement.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
E=$D/npm-construction.nix
T=$W/n-npm; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
OUTIL=$W/npm/outil; SI=$W/npm/src
GH=$(grep -o "importNpmLock, source GitHub d'is-positive : sha256-[A-Za-z0-9+/=]*" "$F/resultats/cdx-temoin-restes2-npm-1.log" | awk '{print $NF}')
N2=/nix/store/9dd2yvhw1bq0wcvr7x835v1scp1nc5wm-cdx-temoin-npm-construction-0
h "mode $mode ; source GitHub d'is-positive : $GH ; outil : cyclonedx-npm $(jq -r .version "$OUTIL/node_modules/@cyclonedx/cyclonedx-npm/package.json")"
base="voie = \"import\"; src = \"$SI\"; isNumberLocal = true; isPositiveHash = \"$GH\"; outil = \"$OUTIL\";"
sortie() { nix eval --impure --raw --expr "(import $E { $base $1 }).outPath" 2>> "$O/eval.err"; }
drv() { nix eval --impure --raw --expr "(import $E { $base $1 }).drvPath" 2>> "$O/eval.err"; }
h "C0 : redater = false"
s0=$(sortie ""); s0b=$(sortie "redater = false;")
echo "  sans le paramètre : $s0"; echo "  redater = false : $s0b"
echo "  égales entre elles : $([ "$s0" = "$s0b" ] && echo oui || echo NON) ; égales à la sortie de N2 : $([ "$s0" = "$N2" ] && echo oui || echo NON)"
D1=$(drv "redater = true;"); D2=$(drv "redater = true; ignorer = true;")
for d in "$D1" "$D2"; do
  nix build --dry-run "$d^*" > "$O/dry-$(basename "$d").txt" 2>&1
  echo "  dry-run $(basename "$d") : à construire $(sed -n '/will be built/,/will be fetched/p' "$O/dry-$(basename "$d").txt" | grep -c '^  /nix/store') ; à télécharger $(sed -n '/will be fetched/,$p' "$O/dry-$(basename "$d").txt" | grep -c '^  /nix/store')"
  sed -n '/will be built/,$p' "$O/dry-$(basename "$d").txt" | grep '^  /nix/store' | sed -E 's|^  /nix/store/[a-z0-9]{32}-|    |'
done
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

constat() { # nom sortie (forme de restes2-npm.sh)
  local c=$2/constat
  sed 's/^/    /' "$c/redatage.txt"
  local L; L=$(awk '$2 == "node_modules/.package-lock.json" {print $1}' "$c/dates.txt")
  echo "    dates : verrou caché ${L:-absent} ; dossiers du projet $(awk '$2 ~ /^\./' "$c/dates.txt" | wc -l), plus récents que le verrou caché $(awk -v l="${L:-0}" '$2 ~ /^\./ && $1 > l' "$c/dates.txt" | wc -l), de même seconde $(awk -v l="${L:-0}" '$2 ~ /^\./ && $1 == l' "$c/dates.txt" | wc -l)"
  echo "    npm ls : code $(cat "$c/npm-ls.code") | entrées de dependencies $(jq '[.. | objects | .dependencies? // empty | keys[]] | length' "$c/npm-ls.json" 2> /dev/null) | avec integrity $(jq '[.. | objects | select(.integrity)] | length' "$c/npm-ls.json" 2> /dev/null)"
  grep -E 'shrinkwrap|missing from lockfile|out of date' "$c/npm-ls.err" | sed -E 's/^npm (verbose|verb) //; s|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g' | sort | uniq -c | head -4 | cut -c1-220 | sed 's/^/    /'
  echo "    cyclonedx-npm : code $(cat "$c/cdx.code") ; $(stats "$c/cdx.json" 2> /dev/null)"
  tail -2 "$c/cdx.log" | cut -c1-200 | sed 's/^/    journal de cyclonedx-npm : /'
}
for e in "ns1 $D1" "ns2 $D2"; do
  set -- $e
  h "$1 : vraie construction importNpmLock, verrou caché redaté$([ "$1" = ns2 ] && echo ', --ignore-npm-errors')"
  p=$(nix build -L --no-link --print-out-paths "$2^*" 2> "$O/$1.log"); echo "  code $? ; ${p:-aucune sortie}"
  [ -n "$p" ] && constat "$1" "$p" || tail -5 "$O/$1.log" | cut -c1-200 | sed 's/^/    /'
done
h "fin"
