#!/usr/bin/env bash
# Témoins uv (UV1 à UV4) et cdxgen sur uv (CY5) : uv export --format cyclonedx1.5 et cdxgen --no-install-deps, hors réseau
# puis en ligne, caches et HOME privés, sur le scénario uv_e2e. Pas de récupération par Nix (aucun lecteur de uv.lock).
source "$(dirname "$0")/commun.sh"
T=$W/uv; O=$T/sorties
mkdir -p "$O"
h "début du témoin uv"
assembler uv uv_e2e "$T/src"
E=$D/outils-restes.nix
o() { nix build --impure --no-link --print-out-paths --expr "(import $E { src = \"$T/src\"; }).$1" 2> "$O/outil-$1.log"; }
U=$(o uv); C=$(o cdxgen)
echo "  uv : $("$U/bin/uv" --version) ; cdxgen : $("$C/bin/cdxgen" --version 2>&1 | tail -1)"
echo "  sha256 du verrou avant : $(sha256sum "$T/src/uv.lock" | cut -c1-16)"

lancer() { # nom réseau(oui|non) outil(uv|uv-frozen|cdxgen) sortie
  local c=$T/$1; chmod -R u+w "$c" "$c.home" 2> /dev/null; rm -rf "$c" "$c.home"; cp -r "$T/src" "$c"; mkdir -p "$c.home"
  local pre=(); [ "$2" = non ] && pre=(unshare -rn)
  local run=(env -i HOME="$c.home" XDG_CACHE_HOME="$c.home/cache" XDG_DATA_HOME="$c.home/data" UV_CACHE_DIR="$c.home/uv-cache" PATH="$U/bin:$C/bin:/usr/bin:/bin" LC_ALL=C.UTF-8)
  case "$3" in
    uv) (cd "$c" && "${run[@]}" "${pre[@]}" uv export --format cyclonedx1.5 -o "$O/$1.cdx.json" > "$O/$1.log" 2>&1) ;;
    uv-frozen) (cd "$c" && "${run[@]}" "${pre[@]}" uv export --frozen --format cyclonedx1.5 -o "$O/$1.cdx.json" > "$O/$1.log" 2>&1) ;;
    cdxgen) (cd "$c" && "${run[@]}" "${pre[@]}" cdxgen -t python --no-install-deps -o "$O/$1.cdx.json" "$c" > "$O/$1.log" 2>&1) ;;
  esac
  echo "  $1 : code $? ; SBOM : $(jq -e .bomFormat "$O/$1.cdx.json" > /dev/null 2>&1 && echo oui || echo non) ; verrou inchangé : $([ "$(sha256sum < "$c/uv.lock")" = "$(sha256sum < "$T/src/uv.lock")" ] && echo oui || echo NON)"
  grep -i -E 'warn|error|download|resolv|python|http|fetch' "$O/$1.log" | sort | uniq -c | sort -rn | head -6 | cut -c1-220 | sed 's/^/    /'
  echo "    interpréteurs téléchargés dans le HOME : $(find "$c.home" -path '*python*' -name 'python3*' -type f 2> /dev/null | wc -l) ; fichiers du cache uv : $(find "$c.home/uv-cache" -type f 2> /dev/null | wc -l)"
}
h "UV1 : uv export hors réseau, sans --frozen"; lancer uv-hors non uv
h "UV1 : uv export hors réseau, --frozen"; lancer uv-frozen-hors non uv-frozen
h "UV2 : uv export en ligne, sans --frozen"; lancer uv-enligne oui uv
h "UV2 : uv export en ligne, --frozen"; lancer uv-frozen-enligne oui uv-frozen
h "CY5 : cdxgen -t python --no-install-deps, hors réseau puis en ligne"; lancer cdxgen-hors non cdxgen; lancer cdxgen-enligne oui cdxgen

h "comparaisons"
for p in "uv-hors uv-enligne" "uv-frozen-hors uv-frozen-enligne" "uv-frozen-hors uv-hors" "cdxgen-hors cdxgen-enligne"; do
  set -- $p; jq -e .bomFormat "$O/$1.cdx.json" > /dev/null 2>&1 && jq -e .bomFormat "$O/$2.cdx.json" > /dev/null 2>&1 \
    && echo "  $1 contre $2 : $(comparer "$O/$1.cdx.json" "$O/$2.cdx.json" "$T/$1" "$T/$2")" || echo "  $1 contre $2 : un SBOM manque"
done
diff <(normaliser "$O/cdxgen-hors.cdx.json" 2> /dev/null | sed "s|$T/cdxgen-hors|COPIE|g") <(normaliser "$O/cdxgen-enligne.cdx.json" 2> /dev/null | sed "s|$T/cdxgen-enligne|COPIE|g") | head -16 | cut -c1-200 | sed 's/^/    /'
h "UV3 : contenu"
for f in uv-hors uv-frozen-hors uv-enligne cdxgen-hors cdxgen-enligne; do jq -e .bomFormat "$O/$f.cdx.json" > /dev/null 2>&1 && echo "  $f : $(stats "$O/$f.cdx.json") ; specVersion $(jq -r .specVersion "$O/$f.cdx.json")"; done
for f in uv-frozen-hors cdxgen-hors; do jq -e .bomFormat "$O/$f.cdx.json" > /dev/null 2>&1 && jq -r '.components[] | "    '"$f"' : \(.purl) | licences \([.licenses[]? | .license.id // .license.name // .expression] | join(",")) | empreintes \([.hashes[]?, (.externalReferences[]? | .hashes[]?)] | length)"' "$O/$f.cdx.json"; done
h "UV4 : contre le SBOM attendu de Hermeto"
for f in uv-frozen-hors cdxgen-hors; do jq -e .bomFormat "$O/$f.cdx.json" > /dev/null 2>&1 && { echo " $f :"; ecarts "$I/uv/scenarios/uv_e2e/out/bom.json" "$O/$f.cdx.json"; }; done
h "fin ; sha256 des SBOM gardés"
(cd "$O" && sha256sum ./*.cdx.json 2> /dev/null) | sed 's/^/  /'
