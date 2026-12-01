#!/usr/bin/env bash
# Cases N, uv (01/12/2026) : uv export --frozen et cdxgen sur uv_e2e, sur un poste sans interpréteur Python visible.
# Usage : n-uv.sh sec|lancer
# Le témoin uv.sh avait /usr/bin dans le PATH et a trouvé /usr/bin/python3. Ici, le PATH ne contient que le dossier bin de
# l'outil ; unshare est appelé avant env -i, donc trouvé par le PATH du poste ; UV_PYTHON_DOWNLOADS=never interdit le
# téléchargement d'un interpréteur (ce serait une installation) ; réseau coupé ; HOME et caches privés et neufs.
#   UP : uv python find, qui doit ne rien trouver ;
#   UV5 : uv export --frozen --format cyclonedx1.5, comparé à uv-frozen-hors du témoin uv ;
#   UV6 : cdxgen -t python --no-install-deps, comparé à cdxgen-hors du témoin uv.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-uv; O=$T/sorties
U=/nix/store/4hiil2hmzqxn2hj1mniz5xixqxwmzwhz-uv-0.13.9
C=/nix/store/i7n0j2ap2s0n3csxbn6gz55nrmb57p4j-cdxgen-13.7.0
REF=$W/uv/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
h "mode $mode"
for p in "$U/bin/uv" "$C/bin/cdxgen" "$REF/uv-frozen-hors.cdx.json" "$REF/cdxgen-hors.cdx.json"; do
  [ -e "$p" ] && echo "  présent : $p" || { echo "  ABSENT : $p"; exit 1; }
done
E=$D/outils-restes.nix
assembler uv uv_e2e "$T/src" > /dev/null
for o in uv cdxgen; do
  echo "  $o de outils-restes.nix : $(nix eval --impure --raw --expr "(import $E { src = \"$T/src\"; }).$o.outPath" 2>> "$O/eval.err")"
done
echo "  uv : $("$U/bin/uv" --version) ; sha256 du verrou : $(sha256sum "$T/src/uv.lock" | cut -c1-16)…"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

lancer() { # nom dossier-bin commande…
  local n=$1 b=$2; shift 2
  local c=$T/$n; chmod -R u+w "$c" "$c.home" 2> /dev/null; rm -rf "$c" "$c.home"; cp -r "$T/src" "$c"; mkdir -p "$c.home"
  (cd "$c" && unshare -rn env -i HOME="$c.home" XDG_CACHE_HOME="$c.home/cache" XDG_DATA_HOME="$c.home/data" \
     UV_CACHE_DIR="$c.home/uv-cache" UV_PYTHON_DOWNLOADS=never PATH="$b" LC_ALL=C.UTF-8 "$@" > "$O/$n.log" 2>&1)
  echo "  $n : code $?"
  sed 's/\x1b\[[0-9;]*m//g' "$O/$n.log" | grep -v '^\s*$' | head -4 | cut -c1-220 | sed 's/^/    | /'
  echo "    interpréteurs dans le HOME : $(find "$c.home" -name 'python3*' -type f 2> /dev/null | wc -l) ; verrou inchangé : $([ "$(sha256sum < "$c/uv.lock")" = "$(sha256sum < "$T/src/uv.lock")" ] && echo oui || echo NON)"
}
h "UP : uv python find"
lancer up "$U/bin" uv python find
h "UV5 : uv export --frozen, sans interpréteur"
lancer uv5 "$U/bin" uv export --frozen --format cyclonedx1.5 -o "$O/uv5.cdx.json"
h "UV6 : cdxgen, sans interpréteur"
lancer uv6 "$C/bin" cdxgen -t python --no-install-deps -o "$O/uv6.cdx.json" "$T/uv6"
h "comparaisons"
cmp_sbom() { # nouveau référence copie-nouvelle copie-référence
  if jq -e .bomFormat "$1" > /dev/null 2>&1; then
    echo "  $(basename "$1") : $(stats "$1")"
    echo "  $(basename "$2") : $(stats "$2")"
    echo "  lignes différentes (normalisées, chemins des copies remplacés) : $(diff <(normaliser "$2" | sed "s|$4|COPIE|g") <(normaliser "$1" | sed "s|$3|COPIE|g") | grep -c '^[<>]')"
    diff <(normaliser "$2" | sed "s|$4|COPIE|g") <(normaliser "$1" | sed "s|$3|COPIE|g") | head -8 | cut -c1-200 | sed 's/^/    /'
  else
    echo "  $(basename "$1") : aucun SBOM"
  fi
}
cmp_sbom "$O/uv5.cdx.json" "$REF/uv-frozen-hors.cdx.json" "$T/uv5" "$W/uv/uv-frozen-hors"
cmp_sbom "$O/uv6.cdx.json" "$REF/cdxgen-hors.cdx.json" "$T/uv6" "$W/uv/cdxgen-hors"
h "fin"
