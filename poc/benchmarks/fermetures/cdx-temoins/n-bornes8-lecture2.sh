#!/usr/bin/env bash
# Bornes restantes, septième passe (01/12/2026) : deux lectures ajoutées après n-bornes8-lecture-1, avant les prédictions,
# sans réseau ni construction :
#   L8 : prefetch-npm-deps, ordre de main : lecture du verrou (parse::lockfile) avant toute récupération d'archive ou de
#        packument ;
#   L9 : importNpmLock : où le résultat de fetchModule est employé (verrou réécrit, puis toJSON dans une dérivation).
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
somme() { echo "$(basename "$1") : sha256 $(sha256sum < "$1" | cut -c1-64) ; $(wc -l < "$1") lignes"; }
h "L8 : prefetch-npm-deps, ordre de main"
M=$S/pkgs/build-support/node/prefetch-npm-deps/src/main.rs
echo "  $(somme "$M")"
num "$M" 356 430
num "$M" 449 480
h "L9 : importNpmLock, emploi du résultat de fetchModule"
I=$S/pkgs/build-support/node/import-npm-lock/default.nix
echo "  $(somme "$I")"
num "$I" 130 183
