#!/usr/bin/env bash
# Entrées file restées dans la racine : existence et empreintes (cadrage-file-racine.md, G1-G5). Projets minimaux de
# file_racine.py : une seule entrée file, aucune dépendance de registre ; tout tourne sous unshare -rn. Sources en dépôt git
# avec « origin » (Hermeto et la façade en tirent le purl de la racine) ; SOURCE_DATE_EPOCH fixe la date du SPDX.
#   closure fetch (G1-G4), npm, pnpm, yarn 1, uv et poetry, variantes ok, absent, altere, dossier : verdict attendu par cas,
#     raison du refus vérifiée ; poetry altere et dossier admis (son lecteur ne garde pas d'empreinte : limite écrite) ;
#   façade (G5), npm et yarn 1 : ok code 0 et bom.json, sinon code 5 sans bom.json ; pnpm : code 8 dans les quatre variantes,
#     avant comme après (entrée hors registre non servie : G5 prédisait à tort le code 5) ; x-uv n'est pas servi, Hermeto ne
#     lit pas poetry ;
#   G1 : si un dossier de référence est donné (même banc joué avec un binaire d'avant), sorties des variantes ok comparées
#     par cmp (closure.json, bom.json, bom.spdx.json) ;
#   Hermeto 0.64.0 (si un exécutable est donné, sinon « - ») : code et première erreur, pour npm, pnpm et x-uv, sans verdict.
# Usage : bash file_racine.sh <binaire closure> <dossier de travail neuf> [exécutable hermeto|-] [dossier de référence]
set -u
B=$1; W=$2; HM=${3:--}; REF=${4:-}
BANC=$(cd "$(dirname "$0")" && pwd)
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/bin"; ln -s "$B" "$W/bin/hermeto"
type_de() { case $1 in yarn1) echo yarn ;; *) echo "$1" ;; esac; }
attendu() {  # $1 gestionnaire, $2 variante : motif du refus attendu, ou « admis »
  case $2 in
    ok) echo admis ;;
    absent) echo "local file missing" ;;
    altere) [ "$1" = poetry ] && echo admis || echo "digest mismatch" ;;
    dossier) [ "$1" = poetry ] && echo admis || echo "is a directory" ;;
  esac
}
for g in npm pnpm yarn1 uv poetry; do
  for v in ok absent altere dossier; do
    d=$W/$g-$v; python3 -I "$BANC/file_racine.py" "$S" "$d/source" "$g" "$v" || exit 1
    (cd "$d/source" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
      git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
    a=$(attendu $g $v)
    SOURCE_DATE_EPOCH=1764547200 timeout 300 unshare -rn "$B" fetch "$d/source" "$d/closure" "[{\"type\": \"$(type_de $g)\"}]" > "$d/closure.log" 2>&1; r=$?
    if [ "$a" = admis ]; then
      [ $r = 0 ] && echo "OK closure $g $v : admis (code 0)" || echo "KO closure $g $v : code $r ; $(grep -m1 -oE 'REFUSED.*' "$d/closure.log" | cut -c1-150)"
      if [ -n "$REF" ] && [ $v = ok ]; then
        for f in closure.json bom.json bom.spdx.json; do
          cmp -s "$d/closure/$f" "$REF/$g-$v/closure/$f" && echo "OK closure $g ok : $f identique à la référence" || echo "KO closure $g ok : $f diffère de la référence"
        done
      fi
    else
      n=$(grep -c "$a" "$d/closure.log")
      [ $r != 0 ] && [ "$n" != 0 ] && [ ! -e "$d/closure/bom.json" ] && echo "OK closure $g $v : refusé ($(grep -m1 -oE "$a[^;]{0,40}" "$d/closure.log"))" \
        || echo "KO closure $g $v : code $r ; attendu « $a » ; $(grep -m1 -oE 'REFUSED.*' "$d/closure.log" | cut -c1-150)"
    fi
    if [ $g = npm ] || [ $g = pnpm ] || [ $g = yarn1 ]; then
      mkdir -p "$d/maison-f"
      env -i HOME="$d/maison-f" PATH=/usr/bin:/bin timeout 300 unshare -rn "$W/bin/hermeto" fetch-deps "{\"type\": \"$(type_de $g)\"}" \
        --source "$d/source" --output "$d/facade" > "$d/facade.log" 2>&1; r=$?
      if [ $g = pnpm ]; then  # la façade ne sert pas les entrées pnpm hors registre (code 8), avant comme après
        [ $r = 8 ] && [ ! -e "$d/facade/bom.json" ] && grep -q 'not served by closure' "$d/facade.log" && echo "OK façade $g $v : code 8, entrée hors registre non servie (inchangé)" \
          || echo "KO façade $g $v : code $r ; $(grep -m1 '^Error' "$d/facade.log" | cut -c1-150)"
      elif [ $v = ok ]; then
        [ $r = 0 ] && [ -f "$d/facade/bom.json" ] && echo "OK façade $g $v : code 0, bom.json écrit" || echo "KO façade $g $v : code $r ; $(grep -m1 '^Error' "$d/facade.log" | cut -c1-150)"
      else
        [ $r = 5 ] && [ ! -e "$d/facade/bom.json" ] && grep -q "$a" "$d/facade.log" && echo "OK façade $g $v : code 5, sans bom.json" \
          || echo "KO façade $g $v : code $r ; $(grep -m1 '^Error' "$d/facade.log" | cut -c1-150)"
      fi
    fi
    if [ "$HM" != - ] && [ $g != yarn1 ] && [ $g != poetry ]; then
      h=$g; [ $g = uv ] && h=x-uv; mkdir -p "$d/maison"
      env -i HOME="$d/maison" PATH=/usr/bin:/bin timeout 300 unshare -rn "$HM" fetch-deps "{\"type\": \"$h\"}" \
        --source "$d/source" --output "$d/hermeto" > "$d/hermeto.log" 2>&1; r=$?
      n=""; [ -f "$d/hermeto/bom.json" ] && n="bom.json écrit"
      echo "Hermeto $g $v : code $r ; $n $(grep -m1 -E '^Error' "$d/hermeto.log" | cut -c1-150)"
    fi
  done
done
