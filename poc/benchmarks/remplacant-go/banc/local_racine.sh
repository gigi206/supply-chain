#!/usr/bin/env bash
# Entrées local hors des sources (cadrage-local-racine.md, L1-L4, L7). Projets minimaux de local_racine.py : une seule entrée
# local, aucune dépendance de registre ; tout tourne sous unshare -rn. Sources en dépôt git avec « origin » (Hermeto et la
# façade en tirent le purl de la racine) ; SOURCE_DATE_EPOCH fixe la date du SPDX.
#   closure fetch (L1, L2), uv (editable, directory, virtual), poetry, pipfile, composer, bundler, variantes dedans, point,
#     absent (admis), hors, lien (« path outside the sources »), absolu, vide (« plain relative form ») : raison vérifiée ;
#   témoins (L3), npm, pnpm, yarn 1 : dedans admis, hors refusé « path outside the sources » (inchangé) ;
#   façade (L4), bundler, les sept variantes : admis code 0 et bom.json, refusé code 5 sans bom.json ; x-uv : code 8, dedans
#     comme hors (non servi) ;
#   L1 : si un dossier de référence est donné (même banc joué avec un binaire d'avant), sorties de toutes les variantes admises
#     (témoins compris) comparées par cmp (closure.json, bom.json, bom.spdx.json) ;
#   Hermeto 0.64.0 (si un exécutable est donné, sinon « - ») : code et première erreur, pour npm, x-uv et bundler, sans verdict.
# Usage : bash local_racine.sh <binaire closure> <dossier de travail neuf> [exécutable hermeto|-] [dossier de référence]
set -u
B=$1; W=$2; HM=${3:--}; REF=${4:-}
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/bin"; ln -s "$B" "$W/bin/hermeto"
type_de() { case $1 in yarn1) echo yarn ;; uv-*) echo uv ;; *) echo "$1" ;; esac; }
attendu() {  # $1 variante : motif du refus attendu, ou « admis »
  case $1 in
    dedans|point|absent) echo admis ;;
    hors|lien) echo "path outside the sources" ;;
    absolu|vide) echo "plain relative form" ;;
  esac
}
for g in uv-editable uv-directory uv-virtual poetry pipfile composer bundler npm pnpm yarn1; do
  case $g in npm|pnpm|yarn1) vs="dedans hors" ;; *) vs="dedans point absent hors lien absolu vide" ;; esac
  for v in $vs; do
    d=$W/$g-$v; python3 -I "$BANC/local_racine.py" "$d" "$g" "$v" || exit 1
    (cd "$d/source" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
      git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
    a=$(attendu $v)
    SOURCE_DATE_EPOCH=1764547200 timeout 300 unshare -rn "$B" fetch "$d/source" "$d/closure" "[{\"type\": \"$(type_de $g)\"}]" > "$d/closure.log" 2>&1; r=$?
    if [ "$a" = admis ]; then
      [ $r = 0 ] && echo "OK closure $g $v : admis (code 0)" || echo "KO closure $g $v : code $r ; $(grep -m1 -oE 'REFUSED.*' "$d/closure.log" | cut -c1-150)"
      if [ -n "$REF" ]; then
        for f in closure.json bom.json bom.spdx.json; do
          cmp -s "$d/closure/$f" "$REF/$g-$v/closure/$f" && echo "OK closure $g $v : $f identique à la référence" || echo "KO closure $g $v : $f diffère de la référence"
        done
      fi
    else
      n=$(grep -c "$a" "$d/closure.log")
      [ $r != 0 ] && [ "$n" != 0 ] && [ ! -e "$d/closure/bom.json" ] && echo "OK closure $g $v : refusé ($(grep -m1 -oE "$a[^;]{0,60}" "$d/closure.log"))" \
        || echo "KO closure $g $v : code $r ; attendu « $a » ; $(grep -m1 -oE 'REFUSED.*' "$d/closure.log" | cut -c1-150)"
    fi
    if [ $g = bundler ] || { [ $g = uv-editable ] && { [ $v = dedans ] || [ $v = hors ]; }; }; then
      h=$g; [ $g = uv-editable ] && h=x-uv; mkdir -p "$d/maison-f"
      env -i HOME="$d/maison-f" PATH=/usr/bin:/bin timeout 300 unshare -rn "$W/bin/hermeto" fetch-deps "{\"type\": \"$h\"}" \
        --source "$d/source" --output "$d/facade" > "$d/facade.log" 2>&1; r=$?
      if [ $h = x-uv ]; then  # la façade ne sert pas x-uv (code 8), dedans comme hors
        [ $r = 8 ] && [ ! -e "$d/facade/bom.json" ] && grep -q 'not served by closure' "$d/facade.log" && echo "OK façade x-uv $v : code 8, non servi (inchangé)" \
          || echo "KO façade x-uv $v : code $r ; $(grep -m1 '^Error' "$d/facade.log" | cut -c1-150)"
      elif [ "$a" = admis ]; then
        [ $r = 0 ] && [ -f "$d/facade/bom.json" ] && echo "OK façade $g $v : code 0, bom.json écrit" || echo "KO façade $g $v : code $r ; $(grep -m1 '^Error' "$d/facade.log" | cut -c1-150)"
      else
        [ $r = 5 ] && [ ! -e "$d/facade/bom.json" ] && grep -q "$a" "$d/facade.log" && echo "OK façade $g $v : code 5, sans bom.json" \
          || echo "KO façade $g $v : code $r ; $(grep -m1 '^Error' "$d/facade.log" | cut -c1-150)"
      fi
    fi
    if [ "$HM" != - ] && { [ $g = npm ] || [ $g = bundler ] || [ ${g%%-*} = uv ]; }; then
      h=$g; [ ${g%%-*} = uv ] && h=x-uv; mkdir -p "$d/maison"
      env -i HOME="$d/maison" PATH=/usr/bin:/bin timeout 300 unshare -rn "$HM" fetch-deps "{\"type\": \"$h\"}" \
        --source "$d/source" --output "$d/hermeto" > "$d/hermeto.log" 2>&1; r=$?
      n=""; [ -f "$d/hermeto/bom.json" ] && n="bom.json écrit"
      echo "Hermeto $g $v : code $r ; $n $(grep -m1 -oE '(Error|ERROR).*' "$d/hermeto.log" | cut -c1-150)"
    fi
  done
done
