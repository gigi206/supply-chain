#!/usr/bin/env bash
# Bornes des cases N, uv (01/12/2026) : uv export sans --frozen, sur un poste sans interpréteur Python visible.
# Usage : n-uv2.sh sec|lancer
# Même montage que n-uv.sh : PATH réduit au dossier bin d'uv, env -i, UV_PYTHON_DOWNLOADS=never (aucun interpréteur
# téléchargé), HOME et caches privés et neufs.
#   UX1 : hors réseau (unshare -rn, appelé avant env -i) ;
#   UX2 : en ligne (sans unshare) : uv peut joindre l'index, mais ne peut ni trouver ni télécharger d'interpréteur.
# Le contrôle avec interpréteur existe déjà : UV1 (hors réseau, échec sur les métadonnées du sdist) et UV2 (en ligne, uv
# résout à nouveau et remplit son cache), dans le témoin uv (journal cdx-temoin-uv-1).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-uv2; O=$T/sorties
U=/nix/store/4hiil2hmzqxn2hj1mniz5xixqxwmzwhz-uv-0.13.9
REF=$W/uv/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
h "mode $mode"
for p in "$U/bin/uv" "$REF/uv-frozen-hors.cdx.json"; do
  [ -e "$p" ] && echo "  présent : $p" || { echo "  ABSENT : $p"; exit 1; }
done
assembler uv uv_e2e "$T/src" > /dev/null
echo "  uv : $("$U/bin/uv" --version) ; sha256 du verrou : $(sha256sum "$T/src/uv.lock" | cut -c1-16)… ; requires-python : $(grep -m1 'requires-python' "$T/src/pyproject.toml")"
echo "  contenu de $U/bin : $(ls "$U/bin" | tr '\n' ' ')"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

lancer() { # nom réseau(hors|en-ligne) commande…
  local n=$1 r=$2; shift 2
  local c=$T/$n; cp -r "$T/src" "$c"; mkdir -p "$c.home"
  local pre=(); [ "$r" = hors ] && pre=(unshare -rn)
  (cd "$c" && "${pre[@]}" env -i HOME="$c.home" XDG_CACHE_HOME="$c.home/cache" XDG_DATA_HOME="$c.home/data" \
     UV_CACHE_DIR="$c.home/uv-cache" UV_PYTHON_DOWNLOADS=never PATH="$U/bin" LC_ALL=C.UTF-8 "$@" > "$O/$n.log" 2>&1)
  echo "  $n : code $?"
  sed 's/\x1b\[[0-9;]*m//g' "$O/$n.log" | grep -v '^\s*$' | head -6 | cut -c1-220 | sed 's/^/    | /'
  echo "    fichiers du cache d'uv : $(find "$c.home/uv-cache" -type f 2> /dev/null | wc -l) ; interpréteurs dans le HOME : $(find "$c.home" -name 'python3*' -type f 2> /dev/null | wc -l) ; verrou inchangé : $([ "$(sha256sum < "$c/uv.lock")" = "$(sha256sum < "$T/src/uv.lock")" ] && echo oui || echo NON)"
  if jq -e .bomFormat "$O/$n.cdx.json" > /dev/null 2>&1; then
    echo "    SBOM : $(stats "$O/$n.cdx.json")"
    echo "    face à uv-frozen-hors : $(comparer "$REF/uv-frozen-hors.cdx.json" "$O/$n.cdx.json" "$W/uv/uv-frozen-hors" "$c")"
  else
    echo "    SBOM : aucun"
  fi
}
h "UX1 : uv export sans --frozen, hors réseau, sans interpréteur"
lancer ux1 hors uv export --format cyclonedx1.5 -o "$O/ux1.cdx.json"
h "UX2 : uv export sans --frozen, en ligne, sans interpréteur"
lancer ux2 en-ligne uv export --format cyclonedx1.5 -o "$O/ux2.cdx.json"
h "fin"
