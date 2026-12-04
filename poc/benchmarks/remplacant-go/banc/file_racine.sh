#!/usr/bin/env bash
# Entrées file restées dans la racine : existence et empreinte (cadrage-file-racine.md). Projets minimaux de file_racine.py,
# une seule entrée file, aucune dépendance de registre ; tout tourne sous unshare -rn.
#   closure fetch : code et raison du refus, pour npm, pnpm, yarn 1, uv et poetry, variantes ok, absent, altere, dossier ;
#   Hermeto 0.64.0 (si un exécutable est donné) : code et première ligne d'erreur, pour npm, pnpm et uv (yarn 1 exige
#   yarn 1.22, absent du cache corepack ; Hermeto ne lit pas poetry).
# Usage : bash file_racine.sh <binaire closure> <dossier de travail neuf> [exécutable hermeto]
set -u
B=$1; W=$2; HM=${3:-}
BANC=$(cd "$(dirname "$0")" && pwd)
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
type_de() { case $1 in yarn1) echo yarn ;; *) echo "$1" ;; esac; }
for g in npm pnpm yarn1 uv poetry; do
  for v in ok absent altere dossier; do
    d=$W/$g-$v; python3 -I "$BANC/file_racine.py" "$S" "$d/source" "$g" "$v" || exit 1
    timeout 300 unshare -rn "$B" fetch "$d/source" "$d/closure" "[{\"type\": \"$(type_de $g)\"}]" > "$d/closure.log" 2>&1; r=$?
    echo "closure $g $v : code $r ; $(grep -m1 -oE 'REFUSED.*|Error.*' "$d/closure.log" | cut -c1-170)"
    if [ -n "$HM" ] && [ "$g" != yarn1 ] && [ "$g" != poetry ]; then
      # Hermeto exige un dépôt git avec « origin » (purl de la racine) ; uv s'appelle x-uv en 0.64.0
      mkdir -p "$d/maison"; h=$g; [ $g = uv ] && h=x-uv
      (cd "$d/source" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
        git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
      env -i HOME="$d/maison" PATH=/usr/bin:/bin timeout 300 unshare -rn "$HM" fetch-deps "{\"type\": \"$h\"}" \
        --source "$d/source" --output "$d/hermeto" > "$d/hermeto.log" 2>&1; r=$?
      n=""; [ -f "$d/hermeto/bom.json" ] && n="bom.json écrit"
      echo "hermeto $g $v : code $r ; $n $(grep -m1 -E '^Error|ERROR|Traceback' "$d/hermeto.log" | cut -c1-170)"
    fi
  done
done
