#!/usr/bin/env bash
# Bornes restantes, troisième passe (01/12/2026) : lectures faites avant le cadrage, sans prédiction, sans privilège.
# Lit le store, l'arbre nixpkgs épinglé, les sources de Nix 2.34.9 déjà gardées (~/.cache/supply-chain-argo-l3/nix-src-2.34.9,
# lues sans réseau), la copie de travail gardée du verrou de NY et l'ancienne sortie proxyVendor. Seul accès réseau : une
# résolution du nom sumdb.invalid par le résolveur de l'hôte (L6). Rien n'est écrit ni effacé.
#   L1 : go 1.27.4, GOSUMDB avec une URL explicite (dbDial) ;
#   L2 : go 1.27.4, délai de connexion du client HTTP par défaut ;
#   L3 : go 1.27.4, GONOSUMDB et GOPRIVATE (useSumDB, checkModSum, cfg) ;
#   L4 : Nix 2.34.9, base64::decode (texte après le premier « = ») ;
#   L5 : fetchNpmDeps et prefetch-npm-deps : variables, crochet preBuild, certificats, journal ;
#   L6 : le poste : route vers 192.0.2.1, résolveur, nom sumdb.invalid ;
#   L7 : hôtes des adresses resolved du verrou de NY ; taille de l'ancienne sortie proxyVendor.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
GS=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src
G=$GS/cmd/go/internal
NS=$HOME/.cache/supply-chain-argo-l3/nix-src-2.34.9
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }

h "L1 : go 1.27.4, GOSUMDB avec une URL explicite"
echo "  modfetch/sumdb.go, dbDial :"; num "$G/modfetch/sumdb.go" 130 142
echo "  modfetch/sumdb.go, initBase (sonde « supported » seulement si base est vide) :"; num "$G/modfetch/sumdb.go" 176 179

h "L2 : go 1.27.4, délai de connexion"
echo "  net/http/transport.go, DefaultTransport :"; num "$GS/net/http/transport.go" 47 58
echo "  cmd/go/internal/web/http.go, client choisi hors GOINSECURE :"; num "$G/web/http.go" 120 127

h "L3 : go 1.27.4, GONOSUMDB et GOPRIVATE"
echo "  cfg/cfg.go :"; num "$G/cfg/cfg.go" 481 483
echo "  modfetch/sumdb.go, fin de useSumDB :"; num "$G/modfetch/sumdb.go" 64 65
echo "  modfetch/fetch.go, checkModSum (ligne de go.sum lue avant la base de sommes) :"; num "$G/modfetch/fetch.go" 876 893

h "L4 : Nix 2.34.9, base64::decode"
BN=$NS/libutil_base-n.cc
echo "  base-n.cc (sha256 $(sha256sum < "$BN" | cut -c1-16)…) :"; num "$BN" 93 106

h "L5 : fetchNpmDeps et prefetch-npm-deps"
P=$S/pkgs/build-support/node/prefetch-npm-deps
echo "  default.nix, fetchNpmDeps (args // …, buildPhase, impureEnvVars, env, SSL_CERT_FILE) :"
grep -n 'stdenvNoCC.mkDerivation ($\|^      args$\|runHook preBuild\|impureEnvVars = \|^        env = {\|SSL_CERT_FILE =\|"/no-cert-file.crt"\|__structuredAttrs' "$P/default.nix" | sed 's/^/    /'
echo "  src/util.rs, get_url (certificats) :"; num "$P/src/util.rs" 40 52
echo "  src/util.rs : lignes eprintln! ou info! qui nomment une adresse : $(grep -c 'eprintln!("Replaced URL\|info!("Found npm token' "$P/src/util.rs") (remplacement par un miroir, jeton) ; client HTTP : $(grep -o '^isahc = .*' "$P/Cargo.toml")"
echo "  lib/fetchers.nix, proxyImpureEnvVars : $(sed -n '/proxyImpureEnvVars = \[/,/\];/p' "$S/lib/fetchers.nix" | grep -o '"[A-Za-z_]*"' | tr -d '"' | tr '\n' ' ')"

h "L6 : le poste"
r=$(ip route get 192.0.2.1 2>&1 | head -1)
echo "  route vers 192.0.2.1 : $(echo "$r" | grep -q ' via ' && echo 'par la passerelle par défaut' || echo "$r")"
echo "  /etc/resolv.conf : $(grep -c '^nameserver' /etc/resolv.conf) ligne nameserver, dont 127.0.0.53 : $(grep '^nameserver' /etc/resolv.conf | grep -c '127.0.0.53')"
getent hosts sumdb.invalid > /dev/null; echo "  getent hosts sumdb.invalid : code $?"

h "L7 : verrou de NY et ancienne sortie"
L=$W/n-npm-fetch3/src/package-lock.json
echo "  verrou (copie de n-npm-fetch3) : hôtes des adresses resolved :"
jq -r '.packages | to_entries[] | select(.key != "") | .value.resolved // "AUCUNE"' "$L" | sed -E 's#^(https?://[^/]*)/.*#\1#' | sort | uniq -c | sed 's/^/    /'
echo "  ancienne sortie : $(find "$ANCIEN" -name '*.zip' | wc -l) zip, $(find "$ANCIEN" -name '*.zip' -printf '%s\n' | awk '{s += $1} END {print s}') octets ; tous fichiers $(find "$ANCIEN" -type f -printf '%s\n' | awk '{s += $1} END {print s}') octets"
h "fin"
