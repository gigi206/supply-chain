#!/usr/bin/env bash
# Chapitre C6 + C2, L8 : les octets natifs ne changent pas. closure fetch natif avec deux binaires (avant, après) sur la même
# source, SOURCE_DATE_EPOCH fixé, puis cmp de closure.json, bom.json et bom.spdx.json. Sources : celle de c2_backends.sh (npm,
# pnpm et un maven d'artifacts.lock.yaml) et generic_e2e de Hermeto (copiée en dépôt git avec origin). Avec réseau.
# Usage : bash c2_natif_identique.sh <binaire avant> <binaire après> <source de c2_backends.sh> <dossier de travail neuf>
set -u
A=$1; P=$2; SRC=$3; W=$4
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/generic/scenarios
cp -r "$S/generic_e2e/in" "$W/e2e"
(cd "$W/e2e" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
  git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
run() {  # $1 nom, $2 source, $3 paquets
  for x in avant apres; do
    B=$A; [ $x = apres ] && B=$P
    SOURCE_DATE_EPOCH=1764547200 "$B" fetch "$2" "$W/$1-$x" "$3" > "$W/$1-$x.log" 2>&1
    echo "$1 $x : code $? ; $(head -1 "$W/$1-$x.log")"
  done
  for f in closure.json bom.json bom.spdx.json; do
    cmp -s "$W/$1-avant/$f" "$W/$1-apres/$f" && echo "OK $1 : $f identique" || echo "KO $1 : $f diffère"
  done
}
run c2 "$SRC" '[{"type": "npm", "path": "a"}, {"type": "pnpm", "path": "b"}, {"type": "generic"}]'
run e2e "$W/e2e" '[{"type": "generic"}]'
