#!/usr/bin/env bash
# Bornes restantes, cinquième passe (01/12/2026) : troisième lecture, sans prédiction, sans privilège, sans réseau, demandée
# par le conseiller avant de prédire l'altération avec l'empreinte réelle : prefetch-npm-deps contrôle-t-il lui-même les
# archives reçues ? Lit l'arbre nixpkgs épinglé seulement.
#   P1 : fetchNpmDeps (default.nix) : phase de construction, SSL_CERT_FILE ;
#   P2 : main.rs : chemins d'exécution (--fixup-lockfile, --map-cache, récupération) et récupération des archives ;
#   P3 : util.rs, get_url : ce qui est contrôlé dans la réponse ;
#   P4 : où l'intégrité est comparée à quelque chose, et depuis quel chemin d'exécution.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
P=$S/pkgs/build-support/node/prefetch-npm-deps
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }

h "P1 : fetchNpmDeps, default.nix"
num "$P/default.nix" 268 295
num "$P/default.nix" 316 330

h "P2 : main.rs, chemins d'exécution et récupération"
num "$P/src/main.rs" 356 362
num "$P/src/main.rs" 381 383
num "$P/src/main.rs" 399 400
num "$P/src/main.rs" 410 429
num "$P/src/main.rs" 450 468

h "P3 : util.rs, get_url"
num "$P/src/util.rs" 20 20
num "$P/src/util.rs" 38 38
num "$P/src/util.rs" 64 75

h "P4 : comparaisons d'intégrité dans src"
echo "  lignes qui comparent une intégrité (!= ou ==) :"; grep -n 'integrity.*[!=]=\|[!=]= *integrity\|cache_hash' "$P"/src/*.rs "$P"/src/parse/*.rs | cut -c1-200 | sed "s|$P/||; s/^/    /"
echo "  fonctions qui les portent, et leurs appels :"; grep -n '^fn fixup_lockfile\|^fn fixup_v1_deps\|fixup_lockfile(\|fixup_v1_deps(' "$P/src/main.rs" | sed 's/^/    /'
h "fin"
