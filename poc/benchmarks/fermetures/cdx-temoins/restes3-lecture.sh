#!/usr/bin/env bash
# Restes qui demandent sudo, préparation à sec : lectures (P0a à P0e), 01/12/2026. Aucune modification du poste, aucun sudo.
# Seul accès réseau : quatre fichiers source de Nix 2.34.9, lus sur raw.githubusercontent.com (NixOS/nix, étiquette 2.34.9) et
# gardés dans ~/.cache/supply-chain-argo-l3/nix-src-2.34.9 (texte, jamais exécuté).
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
NS=$HOME/.cache/supply-chain-argo-l3/nix-src-2.34.9
mkdir -p "$NS"

h "P0a : démon Nix du poste"
echo "  $(nix --version) ; magasin : $(nix store info --json 2>&1)"
echo "  unités : $(systemctl is-active nix-daemon.service nix-daemon.socket | tr '\n' ' ') ; $(systemctl show nix-daemon -p KillMode -p DropInPaths -p Environment -p EnvironmentFiles | tr '\n' ' ')"
echo "  ExecStart : $(systemctl cat nix-daemon.service 2> /dev/null | grep '^ExecStart=')"
echo "  /etc/nix : $(ls /etc/nix | tr '\n' ' ') ; netrc $(if [ -e /etc/nix/netrc ]; then echo présent; else echo absent; fi)"
echo "  nix.conf du démon (sans commentaires) : $(grep -v '^#' /etc/nix/nix.conf /etc/nix/nix.custom.conf | grep -v ':$' | cut -d: -f2- | tr '\n' ';')"
echo "  réglages vus par le client : $(nix config show 2> /dev/null | grep -E '^(trusted-users|allowed-users|netrc-file|ssl-cert-file|hashed-mirrors|experimental-features|sandbox) ' | tr '\n' ';')"
echo "  impure-env : $(nix config show --json 2> /dev/null | jq -r '."impure-env".description' | grep -i 'trusted\|impureEnvVars' | tr -s ' \n' ' ')"

h "P0b : sources de Nix 2.34.9 (texte)"
B=https://raw.githubusercontent.com/NixOS/nix/2.34.9/src/libstore
for f in builtins/fetchurl.cc unix/build/derivation-builder.cc filetransfer.cc include/nix/store/filetransfer.hh; do
  o=$NS/$(echo "$f" | tr / _)
  curl -sS --fail -o "$o" "$B/$f"; echo "  $f : code $? ; sha256 $(sha256sum < "$o" | cut -c1-64) ; $(wc -l < "$o") lignes"
done
F1=$NS/builtins_fetchurl.cc; F2=$NS/unix_build_derivation-builder.cc; F3=$NS/filetransfer.cc; F4=$NS/include_nix_store_filetransfer.hh
echo "  fetchurl.cc, netrc, autorité, miroirs, URL :"; grep -n 'netrcData\|netrcFile\|caFile\|Try the hashed mirrors\|hashedMirrors\|fetch(mainUrl)' "$F1" | sed 's/^/    /'
echo "  derivation-builder.cc, données passées à builtin:fetchurl :"; grep -n 'netrcData\|caFileData' "$F2" | sed 's/^/    /'
echo "  derivation-builder.cc, variables impures :"; grep -n 'Only\* if this is a fixed-output\|isSandboxed()\|impureEnvVars\|impureEnv.find\|getEnv(i)' "$F2" | sed 's/^/    /'
echo "  filetransfer.cc, vérification TLS et netrc :"; grep -n 'SSL_VERIFYPEER\|SSL_VERIFYHOST\|CAINFO\|verifyTLS\|NETRC' "$F3" | sed 's/^/    /'
echo "  filetransfer.hh, réglages :"; grep -n -A1 '"tries"\|"netrc-file"\|"ssl-cert-file"\|"connect-timeout"' "$F4" | sed 's/^/    /'

h "P0c : fetchurl de nixpkgs, netrcImpureEnvVars"
sed -n '/netrcImpureEnvVars ? \[ \]/p' "$S/pkgs/build-support/fetchurl/default.nix" | sed 's/^/  /'
grep -n 'netrcImpureEnvVars\|netrcPhase != null\|SSL_CERT_FILE =' "$S/pkgs/build-support/fetchurl/default.nix" | sed 's/^/  /'
grep -rn -B2 -A8 'netrcImpureEnvVars' "$S/doc/build-helpers/fetchers.chapter.md" 2> /dev/null | head -30 | cut -c1-200 | sed 's/^/  /'

h "P0d : récupérateur intégré, <nix/fetchurl.nix>"
nix-instantiate --eval -E 'builtins.readFile <nix/fetchurl.nix>' 2> /dev/null | sed 's/\\n/\n/g' | grep -n 'builder =\|impureEnvVars\|preferLocalBuild\|system =' | sed 's/^/  /'
h "fin"
