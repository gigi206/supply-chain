#!/usr/bin/env bash
# Bornes restantes, cinquième passe (01/12/2026) : seconde lecture, sans prédiction, sans privilège, sans réseau. Elle écrit
# en entier les passages que n-bornes6-lecture.sh n'avait que repérés, dans les sources gardées par celle-ci (sommes
# relevées dans son journal, recalculées ici).
#   N1 : Nix 2.34.9, chemin demandé après l'échec du constructeur dans le bac à sable, et avant une nouvelle construction ;
#   N2 : Nix 2.34.9, /etc d'une FOD ;
#   N3 : isahc 1.7.2, option TLS de prefetch-npm-deps et classement des erreurs ;
#   N4 : curl 8.23.0, nom d'hôte vérifié même quand le pair ne l'est pas.
source "$(dirname "$0")/commun.sh"
NS=$HOME/.cache/supply-chain-argo-l3/nix-src-2.34.9
ST=$HOME/.cache/supply-chain-argo-l3/sources-tierces
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
somme() { echo "  $(basename "$1") : sha256 $(sha256sum < "$1" | cut -c1-64)"; }
FC=$NS/unix_build_chroot-derivation-builder.cc; FL=$NS/unix_build_linux-derivation-builder.cc; FG=$NS/build_derivation-building-goal.cc
I1=$ST/isahc-1.7.2/config_ssl.rs; I2=$ST/isahc-1.7.2/error.rs; CO=$ST/curl-8.23.0/vtls_openssl.c
for f in "$FC" "$FL" "$FG" "$I1" "$I2" "$CO"; do somme "$f"; done

h "N1 : Nix 2.34.9, chemin demandé après l'échec du constructeur"
echo "  chroot-derivation-builder.cc, dossier du bac à sable dans le store :"; num "$FC" 56 73
echo "  chroot-derivation-builder.cc, store du bac à sable :"; num "$FC" 108 116
echo "  chroot-derivation-builder.cc, realPathInHost et cleanupBuild :"; num "$FC" 150 176
echo "  derivation-building-goal.cc, avant la construction :"; num "$FG" 433 443

h "N2 : Nix 2.34.9, /etc d'une FOD"
echo "  chroot-derivation-builder.cc, /etc/hosts d'une dérivation dans le bac à sable :"; num "$FC" 103 105
echo "  linux-derivation-builder.cc, /etc d'une FOD :"; num "$FL" 658 673

h "N3 : isahc 1.7.2"
echo "  config/ssl.rs, effet de SslOption sur curl :"; num "$I1" 391 399
echo "  error.rs, classement des erreurs de curl :"; num "$I2" 229 241
echo "  error.rs, is_network et is_timeout :"; num "$I2" 331 336; num "$I2" 360 362
echo "  error.rs, message de BadServerCertificate :"; num "$I2" 110 110

h "N4 : curl 8.23.0, vtls/openssl.c"
echo "  contrôle du certificat du pair, nom d'hôte d'abord :"; num "$CO" 4803 4827
echo "  ossl_verifyhost, nom absent du certificat :"; num "$CO" 2129 2138
h "fin"
