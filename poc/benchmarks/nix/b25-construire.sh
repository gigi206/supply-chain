#!/usr/bin/env bash
# Jalon B25 (27/11/2026) : construit un attribut de b25/flake.nix dans le store de banc ~/.cache/supply-chain-poc/nix-b25
# (seul substitut : cache-openbao ; bac à sable sans repli ; dossier de construction sur disque), au commit courant (arbre
# propre exigé). Contrôle intermédiaire : rustc à graine de nixpkgs. Prédictions : resultats/b25-predictions.md.
# Usage (racine du dépôt) : poc/benchmarks/nix/b25-construire.sh <attribut> [options de nix build…] > resultats/b25-<nom>.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
cd "$ICI" || exit 1
A=${1:?attribut}; shift
DEPOT=$(git rev-parse --show-toplevel)
[ -z "$(git status --porcelain)" ] || { echo "KO   arbre non propre : rien n'est lancé"; git status --short; exit 1; }
REV=$(git rev-parse HEAD)
W=$HOME/.cache/supply-chain-poc/nix-b25
mkdir -p "$W/racine" "$W/build" "$W/xdg"
export XDG_CACHE_HOME=$W/xdg
PUB=$(cat cache/cle-publique-openbao.txt)
F="git+file://$DEPOT?dir=poc/benchmarks/nix/b25&rev=$REV"
echo "début : $(date -u +%FT%TZ) ; b25-construire.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)… ; commit $REV ; attribut $A ; $(nix --version) ; ${INVOCATION_ID:+unité $INVOCATION_ID}"
nix build --store "local?root=$W/racine" --option substituters "file://$HOME/.cache/supply-chain-poc/nix-cache/cache-openbao" \
  --option trusted-public-keys "$PUB" --option sandbox true --option sandbox-fallback false --option build-dir "$W/build" \
  --no-link --print-out-paths -L "$@" "$F#$A"
c=$?
echo "code : $c ; fin : $(date -u +%FT%TZ)"
exit $c
