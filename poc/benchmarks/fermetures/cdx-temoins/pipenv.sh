#!/usr/bin/env bash
# Témoin pip en mode environment (PE1 à PE4) : environnement Python 3.12 de nixpkgs rempli par pip en ligne, roues seules et
# empreintes exigées, puis cyclonedx-py environment hors réseau et en ligne ; témoin négatif sur un environnement vide.
source "$(dirname "$0")/commun.sh"
T=$W/pipenv; O=$T/sorties
mkdir -p "$O"
h "début du témoin pip environment"
assembler pip pip_e2e_wheels "$T/src"
E=$D/outils-restes.nix
o() { nix build --impure --no-link --print-out-paths --expr "(import $E { src = \"$T/src\"; }).$1" 2> "$O/outil-$1.log"; }
PY=$(o python); CX=$(o cyclonedx-py)
echo "  $("$PY/bin/python3" --version) ; cyclonedx-py $("$CX/bin/cyclonedx-py" --version 2>&1 | head -1)"
venv() { # dossier
  chmod -R u+w "$1" "$1.home" 2> /dev/null; rm -rf "$1" "$1.home"; mkdir -p "$1.home"
  env -i HOME="$1.home" PATH="$PY/bin:/usr/bin:/bin" "$PY/bin/python3" -m venv "$1"
  echo "  environnement $1 : pip $("$1/bin/python" -m pip --version 2>&1 | cut -d' ' -f2)"
}
h "PE1 : environnement rempli en ligne (pip install --require-hashes --only-binary=:all:)"
venv "$T/venv"
(cd "$T/src" && env -i HOME="$T/venv.home" PIP_CACHE_DIR="$T/venv.home/pip-cache" PIP_NO_INPUT=1 PATH="$T/venv/bin:/usr/bin:/bin" \
  pip install --require-hashes --only-binary=:all: -r requirements.txt > "$O/pe1-install.log" 2>&1)
echo "  code $? ; $(tail -1 "$O/pe1-install.log" | cut -c1-240)"
echo "  roues téléchargées : $(grep -c -E 'Downloading .*\.whl' "$O/pe1-install.log") ; sdists : $(grep -c -E 'Downloading .*\.tar\.gz' "$O/pe1-install.log") ; constructions : $(grep -c -i -E 'Building wheel|setup.py' "$O/pe1-install.log")"
"$T/venv/bin/python" -m pip list --format=freeze 2> /dev/null | tr '\n' ' ' | sed 's/^/  installés : /'; echo

lancer() { # nom réseau(oui|non) environnement
  local pre=(); [ "$2" = non ] && pre=(unshare -rn)
  mkdir -p "$T/$1.home"
  (cd "$T/src" && env -i HOME="$T/$1.home" PATH="$CX/bin:/usr/bin:/bin" LC_ALL=C.UTF-8 "${pre[@]}" \
     cyclonedx-py environment --output-format JSON --output-file "$O/$1.cdx.json" "$3/bin/python" > "$O/$1.log" 2>&1)
  echo "  $1 : code $? ; SBOM : $([ -s "$O/$1.cdx.json" ] && echo oui || echo non) ; $(tail -1 "$O/$1.log" | cut -c1-160)"
}
h "PE2 : cyclonedx-py environment, hors réseau"; lancer hors non "$T/venv"
h "PE3 : cyclonedx-py environment, en ligne"; lancer enligne oui "$T/venv"
h "témoin négatif : environnement vide, hors réseau"; venv "$T/vide"; lancer negatif non "$T/vide"
h "comparaisons"
echo "  hors contre en ligne : $(comparer "$O/hors.cdx.json" "$O/enligne.cdx.json" x y)"
h "contenu"
for f in hors negatif; do echo "  $f : $(stats "$O/$f.cdx.json")"; done
jq -r '.components[] | "    \(.name)@\(.version) | \([.licenses[]? | .license.id // .license.name // .expression] | join(",") | .[0:60]) | empreintes \([.hashes[]?, (.externalReferences[]? | .hashes[]?)] | length)"' "$O/hors.cdx.json"
echo "  composants du témoin négatif : $(jq -r '[.components[] | "\(.name)@\(.version)"] | join(" ")' "$O/negatif.cdx.json")"
h "PE4 : contre le SBOM attendu de Hermeto, puis contre le mode requirements"
ecarts "$I/pip/scenarios/pip_e2e_wheels/out/bom.json" "$O/hors.cdx.json"
echo " contre requirements (témoin pip) :"; ecarts "$W/pip/sorties/hors.cdx.json" "$O/hors.cdx.json"
h "fin ; sha256 des SBOM gardés"
(cd "$O" && sha256sum ./*.cdx.json) | sed 's/^/  /'
