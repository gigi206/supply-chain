#!/usr/bin/env bash
# Témoin pip (PI1 à PI3) : cyclonedx-py requirements, hors réseau puis en ligne, sur le requirements.txt du scénario.
source "$(dirname "$0")/commun.sh"
T=$W/pip; O=$T/sorties
mkdir -p "$O"
h "début du témoin pip"
assembler pip pip_e2e_wheels "$T/src"
X=$(nix build --impure --no-link --print-out-paths --expr "(import $D/pip.nix { }).outils" 2> "$O/outils.log")
echo "  outils : $X ; $(ls "$X/bin" | tr '\n' ' ')"
echo "  version : $("$X/bin/cyclonedx-py" --version 2>&1 | head -1)"
echo "  lignes épinglées : $(grep -c -E '^[a-zA-Z0-9_.-]+==' "$T/src/requirements.txt") ; lignes --hash : $(grep -c -- '--hash' "$T/src/requirements.txt") ; options d'index dans le fichier : $(grep -c -E '^\s*-(i|-index-url|-extra-index-url)' "$T/src/requirements.txt")"

lancer() { # nom réseau(oui|non)
  local c=$T/$1; chmod -R u+w "$c" "$c.home" 2> /dev/null; rm -rf "$c" "$c.home"; cp -r "$T/src" "$c"; mkdir -p "$c.home"
  local pre=(); [ "$2" = non ] && pre=(unshare -rn)
  (cd "$c" && env -i HOME="$c.home" PATH="$X/bin:/usr/bin:/bin" LC_ALL=C.UTF-8 \
     "${pre[@]}" cyclonedx-py requirements --output-format JSON --output-file "$O/$1.cdx.json" requirements.txt > "$O/$1.log" 2>&1)
  echo "  $1 : code $? ; SBOM : $([ -s "$O/$1.cdx.json" ] && echo oui || echo non) ; dernière ligne : $(tail -1 "$O/$1.log" | cut -c1-160)"
}
h "PI1 : hors réseau"; lancer hors non
h "PI1 : en ligne"; lancer enligne oui
h "PI1 : hors réseau contre en ligne : $(comparer "$O/hors.cdx.json" "$O/enligne.cdx.json" "$T/hors" "$T/enligne")"
h "PI2 : contenu"
for f in hors enligne; do echo "  $f : $(stats "$O/$f.cdx.json")"; done
echo "  empreintes : sur les composants $(jq '[.components[] | .hashes[]?] | length' "$O/hors.cdx.json") ; sur les références $(jq '[.components[] | .externalReferences[]? | .hashes[]?] | length' "$O/hors.cdx.json")"
echo "  par composant : $(jq -r '[.components[] | "\(.name)@\(.version // "?"):\([.externalReferences[]? | .hashes[]?] | length)"] | join(" ")' "$O/hors.cdx.json")"
h "PI3 : contre le SBOM attendu de Hermeto"
ecarts "$I/pip/scenarios/pip_e2e_wheels/out/bom.json" "$O/hors.cdx.json"
echo "  racine du témoin : $(jq -r '.metadata.component.purl // .metadata.component.name // "aucune"' "$O/hors.cdx.json") ; projet chez Hermeto : $(jq -r '.components[] | select(.purl | test("vcs_url|download_url|file")) | .purl' "$I/pip/scenarios/pip_e2e_wheels/out/bom.json" | head -3 | tr '\n' ' ')"
h "fin du témoin pip ; sha256 des SBOM gardés"
(cd "$O" && sha256sum ./*.cdx.json) | sed 's/^/  /'
