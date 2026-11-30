#!/usr/bin/env bash
# Témoin npm (NP1 à NP6) : importNpmLock et node_modules par Nix, puis cyclonedx-npm 7.0.1 hors réseau, en ligne,
# en mode verrou seul, et sans node_modules.
source "$(dirname "$0")/commun.sh"
T=$W/npm; O=$T/sorties
mkdir -p "$O"
h "début du témoin npm"
assembler npm npm_smoketest_lockfile3 "$T/src"
E=$D/npm.nix
nb() { nix build --impure --no-link --print-out-paths --expr "(import $E { src = \"$T/src\"; $1 }).$2" 2> "$O/$3.log"; }

h "NP1, passe 1 : importNpmLock suit le verrou tel quel"
P1=$(nb "" deps np1-passe1); echo "  code $? ; $P1 ; dernières lignes d'erreur :"; grep -i -E 'error|fatal|ssh' "$O/np1-passe1.log" | tail -4 | cut -c1-220 | sed 's/^/    /'
# (journal 1 : la passe 1 échouait déjà sur l'entrée file: ; journal 2 : une passe de plus, avec is-number remplacé)
h "NP1, passe 1 bis : is-number remplacé par l'archive locale du scénario"
P1=$(nb "isNumberLocal = true;" deps np1-passe1b); echo "  code $? ; $P1 ; dernières lignes d'erreur :"; grep -i -E 'error|fatal|ssh|denied' "$O/np1-passe1b.log" | tail -5 | cut -c1-220 | sed 's/^/    /'
A="isNumberLocal = true;"
if [ -z "$P1" ]; then
  h "NP1, passe 2 : is-positive remplacé par sa source GitHub, empreinte inconnue (fakeHash)"
  nb "$A isPositiveHash = \"$FAUX\";" deps np1-passe2 > /dev/null; GH=$(empreinte_obtenue "$O/np1-passe2.log")
  echo "  empreinte obtenue au premier téléchargement : $GH"
  A="$A isPositiveHash = \"$GH\";"
  h "NP1, passe 3 : dépendances"
  P1=$(nb "$A" deps np1-passe3); echo "  dépendances : $P1"
fi
M=$(nb "$A" modules np1-modules); echo "  code $? ; node_modules : $M"
tail -3 "$O/np1-modules.log" | cut -c1-200 | sed 's/^/    /'
echo "  paquets sous node_modules (package.json à un ou deux niveaux) : $(find -L "$M/node_modules" -mindepth 2 -maxdepth 3 -name package.json 2> /dev/null | wc -l) ; liens : $(find "$M/node_modules" -maxdepth 1 -type l | wc -l)"
echo "  entrées du verrou sans integrity hors liens et paquets locaux : $(jq '[.packages | to_entries[] | select(.key | startswith("node_modules")) | select((.value.link // false) | not) | select(.value.integrity == null)] | length' "$T/src/package-lock.json")"
X=$(nb "" outils outils); echo "  node $("$X/bin/node" --version), npm $("$X/bin/npm" --version)"

h "installation de @cyclonedx/cyclonedx-npm 7.0.1 (registre npm, sans scripts)"
chmod -R u+w "$T/outil" "$T/outil.home" 2> /dev/null; rm -rf "$T/outil" "$T/outil.home"; mkdir -p "$T/outil" "$T/outil.home"
env -i HOME="$T/outil.home" npm_config_cache="$T/outil.home/cache" PATH="$X/bin:/usr/bin:/bin" \
  npm install --ignore-scripts --no-audit --no-fund --prefix "$T/outil" @cyclonedx/cyclonedx-npm@7.0.1 > "$O/outil.log" 2>&1
echo "  code $? ; $(tail -1 "$O/outil.log")"
echo "  integrity du paquet installé : $(jq -r '.packages["node_modules/@cyclonedx/cyclonedx-npm"] | "\(.version) \(.integrity)"' "$T/outil/package-lock.json")"
echo "  paquets de l'outil : $(jq '.packages | length' "$T/outil/package-lock.json")"
CLI=$T/outil/node_modules/@cyclonedx/cyclonedx-npm/bin/cyclonedx-npm-cli.js

lancer() { # nom réseau(oui|non) modules(nix|npmci|non) mode(defaut|verrou|ignorer)
  # (journal 3 : sur le node_modules de Nix, npm ls refuse is-positive, installé depuis le dossier de sa source GitHub :
  #  « invalid », et ses dépendances de développement « missing ». Journal 4 : mode « ignorer » = --ignore-npm-errors.)
  local c=$T/$1; chmod -R u+w "$c" "$c.home" 2> /dev/null; rm -rf "$c" "$c.home"; cp -r "$T/src" "$c"; mkdir -p "$c.home"
  local run=(env -i HOME="$c.home" npm_config_cache="$c.home/cache" PATH="$X/bin:/usr/bin:/bin" LC_ALL=C)
  [ "$3" = nix ] && { cp -a "$M/node_modules" "$c/"; chmod -R u+w "$c/node_modules"; }
  [ "$3" = npmci ] && (cd "$c" && "${run[@]}" npm ci --ignore-scripts --no-audit --no-fund > "$O/$1-npmci.log" 2>&1; echo "  npm ci : code $?")
  local pre=(); [ "$2" = non ] && pre=(unshare -rn)
  local opt=(); [ "$4" = verrou ] && opt=(--package-lock-only); [ "$4" = ignorer ] && opt=(--ignore-npm-errors)
  (cd "$c" && "${run[@]}" "${pre[@]}" node "$CLI" --output-format JSON --output-file "$O/$1.cdx.json" "${opt[@]}" > "$O/$1.log" 2>&1)
  echo "  $1 : code $? ; SBOM : $([ -s "$O/$1.cdx.json" ] && echo oui || echo non) ; dernière ligne : $(tail -1 "$O/$1.log" | cut -c1-200)"
}
h "NP2 : hors réseau, node_modules de Nix"; lancer hors non nix defaut
h "NP3 : hors réseau, verrou seul, sans node_modules"; lancer verrou-hors non non verrou
h "NP4 : témoin négatif, hors réseau, sans node_modules, mode par défaut"; lancer negatif non non defaut
h "NP2 bis : hors réseau, node_modules de Nix, erreurs de npm ls ignorées"; lancer hors-ignorer non nix ignorer
h "NP4 bis : témoin négatif, hors réseau, sans node_modules, erreurs de npm ls ignorées"; lancer negatif-ignorer non non ignorer
h "NP2 : en ligne, npm ci puis SBOM"; lancer enligne oui npmci defaut
h "NP2 bis : en ligne, npm ci, erreurs ignorées"; lancer enligne-ignorer oui npmci ignorer
h "NP3 : en ligne, verrou seul"; lancer verrou-enligne oui non verrou

h "comparaisons (chemins des copies de travail remplacés)"
echo "  hors contre en ligne : $(comparer "$O/hors.cdx.json" "$O/enligne.cdx.json" "$T/hors" "$T/enligne")"
echo "  erreurs ignorées, hors (Nix) contre en ligne (npm ci) : $(comparer "$O/hors-ignorer.cdx.json" "$O/enligne-ignorer.cdx.json" "$T/hors-ignorer" "$T/enligne-ignorer")"
echo "  en ligne, erreurs ignorées contre défaut : $(comparer "$O/enligne-ignorer.cdx.json" "$O/enligne.cdx.json" "$T/enligne-ignorer" "$T/enligne")"
echo "  écarts, erreurs ignorées, Nix contre npm ci (40 premières lignes) :"
diff <(normaliser "$O/hors-ignorer.cdx.json" | sed "s|$T/hors-ignorer|COPIE|g") <(normaliser "$O/enligne-ignorer.cdx.json" | sed "s|$T/enligne-ignorer|COPIE|g") | head -40 | cut -c1-200 | sed 's/^/    /'
echo "  verrou seul, hors contre en ligne : $(comparer "$O/verrou-hors.cdx.json" "$O/verrou-enligne.cdx.json" "$T/verrou-hors" "$T/verrou-enligne")"
h "contenu"
for f in hors hors-ignorer enligne enligne-ignorer verrou-hors verrou-enligne negatif negatif-ignorer; do [ -s "$O/$f.cdx.json" ] && echo "  $f : $(stats "$O/$f.cdx.json")"; done
echo "  licences en mode verrou seul : $(jq -r '[.components[] | select(.licenses) | .name] | join(" ")' "$O/verrou-hors.cdx.json" 2> /dev/null)"
h "NP6 : contre le SBOM attendu de Hermeto"
echo " erreurs ignorées, hors réseau, node_modules de Nix :"; ecarts "$I/npm/scenarios/npm_smoketest_lockfile3/out/bom.json" "$O/hors-ignorer.cdx.json"
echo " en ligne, npm ci, mode par défaut :"; ecarts "$I/npm/scenarios/npm_smoketest_lockfile3/out/bom.json" "$O/enligne.cdx.json"
echo "  ms dans le verrou : $(jq -r '.packages | to_entries[] | select(.key | test("(^|/)ms$")) | "\(.key)@\(.value.version)"' "$T/src/package-lock.json" | tr '\n' ' ')"
echo " verrou seul, hors réseau :"; ecarts "$I/npm/scenarios/npm_smoketest_lockfile3/out/bom.json" "$O/verrou-hors.cdx.json"
h "fin du témoin npm ; sha256 des SBOM gardés"
(cd "$O" && sha256sum ./*.cdx.json) | sed 's/^/  /'
