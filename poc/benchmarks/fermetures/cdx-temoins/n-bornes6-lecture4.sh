#!/usr/bin/env bash
# Bornes restantes, cinquième passe (01/12/2026) : quatrième lecture, demandée par le conseiller après les verdicts, sans
# prédiction, sans privilège, sans réseau. Elle journalise trois passages cités dans les verdicts ou utiles à leurs bornes.
#   Q1 : Nix 2.34.9, fichier de ssl-cert-file monté dans une FOD (source gardée par n-bornes6-lecture.sh) ;
#   Q2 : prefetch-npm-deps, Cache::init, appelé avant toute récupération (main.rs, l. 428 et 429) ;
#   Q3 : buildGoModule, FOD goModules : où $out est créé.
source "$(dirname "$0")/commun.sh"
NS=$HOME/.cache/supply-chain-argo-l3/nix-src-2.34.9
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
P=$S/pkgs/build-support/node/prefetch-npm-deps
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
FL=$NS/unix_build_linux-derivation-builder.cc
echo "  $(basename "$FL") : sha256 $(sha256sum < "$FL" | cut -c1-64)"

h "Q1 : Nix 2.34.9, fichier de ssl-cert-file dans une FOD"
num "$FL" 661 661; num "$FL" 675 679
echo "  réglage vu par le client : $(nix config show 2> /dev/null | grep '^ssl-cert-file ')"
echo "  clé ssl-cert-file posée dans /etc/nix/nix.conf : $(grep -c '^ssl-cert-file' /etc/nix/nix.conf)"

h "Q2 : prefetch-npm-deps, Cache::init"
num "$P/src/cacache.rs" 55 60
num "$P/src/main.rs" 428 429

h "Q3 : buildGoModule, FOD goModules"
num "$S/pkgs/build-support/go/module.nix" 136 137
num "$S/pkgs/build-support/go/module.nix" 155 172
num "$S/pkgs/build-support/go/module.nix" 177 198
h "fin"
