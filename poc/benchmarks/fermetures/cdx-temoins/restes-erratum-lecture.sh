#!/usr/bin/env bash
# Erratum des restes, journal 2 (01/12/2026) : lectures citées par l'erratum et non encore journalisées. Lecture seule.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
h "fetchurl, builder.sh : URL d'un miroir par empreinte"
sed -n '93p;101,102p' "$S/pkgs/build-support/fetchurl/builder.sh" | sed 's/^/  /'
h "assemblage des copies npm des témoins (cp -r de la source, puis cp -a du node_modules de Nix)"
grep -n 'cp -r "\$T/src"\|cp -a "\$M/node_modules"' "$D/npm.sh" "$D/npm-fetch.sh" | sed "s|$D/||; s/^/  /" | cut -c1-200
