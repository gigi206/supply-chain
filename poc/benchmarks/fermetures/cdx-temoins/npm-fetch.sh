#!/usr/bin/env bash
# Témoin npm par fetchNpmDeps (NB1 à NB4) : node_modules de Nix sans remplacement, puis cyclonedx-npm 7.0.1 (déjà installé
# par npm.sh) hors réseau, comparé aux SBOM en ligne gardés du témoin npm (journal cdx-temoin-npm-4).
source "$(dirname "$0")/commun.sh"
T=$W/npm-fetch; O=$T/sorties; A=$W/npm
mkdir -p "$O"
h "début du témoin npm par fetchNpmDeps"
assembler npm npm_smoketest_lockfile3 "$T/src"
E=$D/npm-fetch.nix
nb() { nix build -L --impure --no-link --print-out-paths --expr "(import $E { src = \"$T/src\"; npmDepsHash = \"$1\"; }).$2" 2> "$O/$3.log"; }
h "NB1, passe 1 : empreinte inconnue (fakeHash)"
nb "$FAUX" deps nb1-passe1 > /dev/null; NH=$(empreinte_obtenue "$O/nb1-passe1.log"); echo "  empreinte obtenue au premier téléchargement : $NH"
grep -i -E 'error|ssh|git|file:|warn' "$O/nb1-passe1.log" | grep -v 'hash mismatch' | head -8 | cut -c1-220 | sed 's/^/    /'
h "NB1, passe 2 : dépendances"
P=$(nb "$NH" deps nb1-passe2); echo "  code $? ; $P"
echo "  fichiers de la sortie : $(ls -A "$P" 2> /dev/null | tr '\n' ' ')"
[ -f "$P/package-lock.json" ] && echo "  verrou corrigé dans la sortie : is-positive resolved=$(jq -r '.packages["node_modules/is-positive"].resolved' "$P/package-lock.json") integrity=$(jq -r '.packages["node_modules/is-positive"].integrity // "retirée"' "$P/package-lock.json")"
h "NB2 : node_modules par le crochet par défaut"
M=$(nb "$NH" modules nb2-modules); echo "  code $? ; ${M:-aucune sortie}"
grep -E 'npm (ERR|error) (code|path)|ERROR' "$O/nb2-modules.log" | head -4 | cut -c1-220 | sed 's/^/    /'
if [ -z "$M" ]; then
  h "NB2 bis : même chose avec makeCacheWritable = true"
  M=$(nix build -L --impure --no-link --print-out-paths --expr "(import $E { src = \"$T/src\"; npmDepsHash = \"$NH\"; cacheEcrivable = true; }).modules" 2> "$O/nb2-modules-ecrivable.log")
  echo "  code $? ; ${M:-aucune sortie}"
  grep -E 'npm (ERR|error) (code|path|command)|ERROR|git' "$O/nb2-modules-ecrivable.log" | head -6 | cut -c1-220 | sed 's/^/    /'
fi
echo "  paquets sous node_modules : $(find -L "$M/node_modules" -mindepth 2 -maxdepth 3 -name package.json 2> /dev/null | wc -l) ; liens : $(find "$M/node_modules" -maxdepth 1 -type l 2> /dev/null | wc -l)"
echo "  is-positive installé : $(jq -r '"\(.name)@\(.version)"' "$M/node_modules/is-positive/package.json" 2> /dev/null) ; dans le verrou caché : $(jq -r '.packages["node_modules/is-positive"] | "\(.resolved) \(.integrity // "sans integrity")"' "$M/node_modules/.package-lock.json" 2> /dev/null)"

X=$(nix build --impure --no-link --print-out-paths --expr "(import $D/npm.nix { src = \"$A/src\"; }).outils" 2> "$O/outils.log")
CLI=$A/outil/node_modules/@cyclonedx/cyclonedx-npm/bin/cyclonedx-npm-cli.js
echo "  outil : $(jq -r .version "$A/outil/node_modules/@cyclonedx/cyclonedx-npm/package.json") ; node $("$X/bin/node" --version)"
lancer() { # nom mode(defaut|ignorer)
  local c=$T/$1; chmod -R u+w "$c" "$c.home" 2> /dev/null; rm -rf "$c" "$c.home"; cp -r "$T/src" "$c"; mkdir -p "$c.home"
  cp -a "$M/node_modules" "$c/"; chmod -R u+w "$c/node_modules"
  local opt=(); [ "$2" = ignorer ] && opt=(--ignore-npm-errors)
  (cd "$c" && env -i HOME="$c.home" npm_config_cache="$c.home/cache" PATH="$X/bin:/usr/bin:/bin" LC_ALL=C unshare -rn \
     node "$CLI" --output-format JSON --output-file "$O/$1.cdx.json" "${opt[@]}" > "$O/$1.log" 2>&1)
  echo "  $1 : code $? ; SBOM : $([ -s "$O/$1.cdx.json" ] && echo oui || echo non) ; $(grep -E 'npm error (invalid|missing)' "$O/$1.log" | head -3 | tr '\n' ' ' | cut -c1-220)"
}
h "NB3 : hors réseau, mode par défaut"; lancer hors defaut
h "NB3 bis : hors réseau, erreurs ignorées"; lancer hors-ignorer ignorer
h "NB4 : comparaisons avec les SBOM en ligne du témoin npm (sha256 relevés au journal cdx-temoin-npm-4)"
echo "  sha256 : enligne $(sha256sum "$A/sorties/enligne.cdx.json" | cut -c1-16) ; enligne-ignorer $(sha256sum "$A/sorties/enligne-ignorer.cdx.json" | cut -c1-16)"
[ -s "$O/hors.cdx.json" ] && echo "  hors contre enligne : $(comparer "$O/hors.cdx.json" "$A/sorties/enligne.cdx.json" "$T/hors" "$A/enligne")"
echo "  hors-ignorer contre enligne-ignorer : $(comparer "$O/hors-ignorer.cdx.json" "$A/sorties/enligne-ignorer.cdx.json" "$T/hors-ignorer" "$A/enligne-ignorer")"
B=$O/hors.cdx.json; [ -s "$B" ] || B=$O/hors-ignorer.cdx.json
diff <(normaliser "$B" | sed -E "s|$T/hors(-ignorer)?|COPIE|g") <(normaliser "$A/sorties/enligne.cdx.json" | sed "s|$A/enligne|COPIE|g") | head -30 | cut -c1-200 | sed 's/^/    /'
h "contenu"
for f in hors hors-ignorer; do [ -s "$O/$f.cdx.json" ] && echo "  $f : $(stats "$O/$f.cdx.json")"; done
echo "  face à Hermeto :"; ecarts "$I/npm/scenarios/npm_smoketest_lockfile3/out/bom.json" "$B"
h "fin ; sha256 des SBOM gardés"
(cd "$O" && sha256sum ./*.cdx.json) | sed 's/^/  /'
