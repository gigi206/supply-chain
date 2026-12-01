#!/usr/bin/env bash
# Bornes restantes, sixième passe (01/12/2026) : lectures faites avant le cadrage, sans prédiction, sans privilège.
# Seul accès réseau : un fichier source en texte, jamais exécuté, lu sur raw.githubusercontent.com comme dans
# n-bornes6-lecture.sh (Nix 2.34.9, derivation-check.cc), gardé dans ~/.cache/supply-chain-argo-l3/nix-src-2.34.9.
# Le reste est lu dans le store (nixpkgs épinglé, nodejs de la dérivation) ou dans les sources déjà gardées. Une seule
# dérivation est instanciée (modules de npm-fetch.nix sous NH), pour en relever le nodejs ; rien n'est construit.
#   L1 : buildNpmPackage : l'argument npmDeps et le crochet de configuration (contrôle du verrou, --map-cache,
#        --fixup-lockfile, cache écrivable, npm ci hors ligne) ;
#   L2 : prefetch-npm-deps : Cache::put en entier (quelle intégrité va à l'index), fixup_lockfile, map_cache ;
#   L3 : npm de la dérivation : nodejs relevé dans la dérivation modules ; lecture d'une archive depuis le cache (pacote,
#        cacache, make-fetch-happen, ssri) et mode hors ligne ;
#   L4 : Nix 2.34.9 : FOD dont l'empreinte ne concorde pas (copie, enregistrement sous le vrai hash, contrôle, nettoyage) ;
#   L5 : Nix 2.34.9 : valeur par défaut de ssl-cert-file ; ce que le poste en montre sans privilège.
source "$(dirname "$0")/commun.sh"
NS=$HOME/.cache/supply-chain-argo-l3/nix-src-2.34.9
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
BN=$S/pkgs/build-support/node/build-npm-package
P=$S/pkgs/build-support/node/prefetch-npm-deps
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
somme() { echo "$(basename "$1") : sha256 $(sha256sum < "$1" | cut -c1-64) ; $(wc -l < "$1") lignes"; }

h "L1 : buildNpmPackage, argument npmDeps et crochet de configuration"
echo "  nixpkgs épinglé : $(echo "$S" | court) ; présent : $([ -d "$S" ] && echo oui || echo non)"
echo "  $(somme "$BN/default.nix")"; echo "  $(somme "$BN/hooks/npm-config-hook.sh")"
num "$BN/default.nix" 55 95
num "$BN/hooks/npm-config-hook.sh" 30 140

h "L2 : prefetch-npm-deps, Cache::put, fixup_lockfile, map_cache"
echo "  $(somme "$P/src/cacache.rs")"; echo "  $(somme "$P/src/main.rs")"
num "$P/src/cacache.rs" 1 125
num "$P/src/main.rs" 198 277
num "$P/src/main.rs" 325 354
num "$P/src/main.rs" 381 407
num "$P/src/main.rs" 450 468

h "L3 : npm de la dérivation modules"
J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
SRC=$W/n-npm-fetch6/src
echo "  NH (journal $(basename "$J3")) : $NH ; copie du scénario $SRC : $([ -f "$SRC/package-lock.json" ] && echo présente || echo ABSENTE)"
DM=$(nix eval --impure --raw --expr "(import $D/npm-fetch.nix { src = \"$SRC\"; npmDepsHash = \"$NH\"; cacheEcrivable = true; }).modules.drvPath" 2> /dev/null)
echo "  dérivation modules (cacheEcrivable) : $(echo "$DM" | court)"
NJ=$(nix derivation show "$DM" 2> /dev/null | jq -r '.derivations | to_entries[0].value.env | to_entries[] | .value' | grep -o '/nix/store/[a-z0-9]*-nodejs-[0-9][0-9.]*' | sort -u)
echo "  nodejs dans l'environnement de la dérivation : $(echo "$NJ" | court | tr '\n' ' ')"
echo "  makeCacheWritable dans l'environnement : $(nix derivation show "$DM" 2> /dev/null | jq -r '.derivations | to_entries[0].value.env.makeCacheWritable // "absent"')"
echo "  NIX_NPM_FETCHER_VERSION : $(nix derivation show "$DM" 2> /dev/null | jq -r '.derivations | to_entries[0].value.env.NIX_NPM_FETCHER_VERSION // "absent"')"
N1=$(echo "$NJ" | head -1)
M=$N1/lib/node_modules/npm
echo "  nodejs lu : $(echo "$N1" | court) ; présent : $([ -d "$N1" ] && echo oui || echo non)"
echo "  npm $(jq -r .version "$M/package.json") ; $(for p in pacote cacache make-fetch-happen ssri npm-registry-fetch; do printf '%s %s ; ' "$p" "$(jq -r .version "$M/node_modules/$p/package.json")"; done)"
echo "  pacote, lecture d'une archive depuis le cache et reprise :"
num "$M/node_modules/pacote/lib/fetcher.js" 188 200
num "$M/node_modules/pacote/lib/fetcher.js" 246 345
echo "  cacache, lecture d'un contenu et contrôle d'intégrité :"
num "$M/node_modules/cacache/lib/content/read.js" 37 69
num "$M/node_modules/cacache/lib/content/read.js" 107 165
echo "  make-fetch-happen, réponse tirée du cache :"
num "$M/node_modules/make-fetch-happen/lib/cache/entry.js" 330 372
num "$M/node_modules/make-fetch-happen/lib/cache/index.js" 1 40
num "$M/node_modules/make-fetch-happen/lib/cache/errors.js" 1 10
echo "  ssri, erreurs EINTEGRITY :"; grep -n 'EINTEGRITY' "$M/node_modules/ssri/lib/index.js" | sed 's/^/    /'
num "$M/node_modules/ssri/lib/index.js" 105 125
echo "  npm, mode hors ligne :"
num "$M/node_modules/@npmcli/config/lib/definitions/definitions.js" 1593 1601
num "$M/node_modules/npm-registry-fetch/lib/index.js" 200 215

h "L4 : Nix 2.34.9, FOD dont l'empreinte ne concorde pas"
NB=https://raw.githubusercontent.com/NixOS/nix/2.34.9/src/libstore
FC=$NS/build_derivation-check.cc
curl -sS --fail -o "$FC" "$NB/build/derivation-check.cc"; echo "  NixOS/nix/2.34.9/src/libstore/build/derivation-check.cc : code $? ; sha256 $(sha256sum < "$FC" | cut -c1-64) ; $(wc -l < "$FC") lignes"
FB=$NS/unix_build_derivation-builder.cc; FR=$NS/unix_build_chroot-derivation-builder.cc; FG=$NS/build_derivation-building-goal.cc
for f in "$FB" "$FR" "$FG"; do echo "  $(somme "$f") (gardé)"; done
echo "  derivation-check.cc, lignes qui portent « hash mismatch » ou « fixed-output » :"; grep -n 'hash mismatch\|fixed-output\|HashMismatch\|void checkOutputs' "$FC" | sed 's/^/    /'
L=$(grep -n 'hash mismatch' "$FC" | head -1 | cut -d: -f1)
[ -n "$L" ] && num "$FC" $((L - 22)) $((L + 14))
echo "  derivation-builder.cc :"
num "$FB" 137 159
num "$FB" 586 608
num "$FB" 1591 1595
num "$FB" 1751 1767
num "$FB" 1795 1803
num "$FB" 1837 1872
num "$FB" 1926 1959
num "$FB" 2069 2080
echo "  chroot-derivation-builder.cc :"; num "$FR" 157 176
echo "  derivation-building-goal.cc :"; num "$FG" 966 978

h "L5 : Nix 2.34.9, ssl-cert-file"
FT=$NS/libstore_filetransfer.cc; FH=$NS/libstore_include_nix_store_filetransfer.hh
echo "  $(somme "$FT") (gardé)"; echo "  $(somme "$FH") (gardé)"
num "$FT" 37 51
num "$FH" 120 150
echo "  poste, sans privilège :"
echo "    réglage vu par le client : $(nix config show ssl-cert-file 2>&1)"
echo "    unité du démon : $(systemctl show nix-daemon.service -p FragmentPath --value) ; lignes Environment de l'unité : $(grep -c '^Environment' "$(systemctl show nix-daemon.service -p FragmentPath --value)") ; compléments (drop-in) : « $(systemctl show nix-daemon.service -p DropInPaths --value) » ; Environment vu par systemd : $(systemctl show nix-daemon.service -p Environment --value | wc -w) entrée(s)"
echo "    environnement du gestionnaire systemd, noms seulement : $(systemctl show-environment 2>&1 | cut -d= -f1 | tr '\n' ' ')"
echo "    clés ssl ou cert dans /etc/nix/nix.conf et nix.custom.conf : $(cat /etc/nix/nix.conf /etc/nix/nix.custom.conf 2> /dev/null | grep -ciE '^[^#]*(ssl|cert)')"
echo "    inclusions de nix.conf : $(grep -E '^!?include' /etc/nix/nix.conf | tr '\n' ' ')"
for c in /etc/ssl/certs/ca-certificates.crt /nix/var/nix/profiles/default/etc/ssl/certs/ca-bundle.crt; do
  if [ -e "$c" ]; then echo "    candidat $c : présent ; lien vers $(readlink -f "$c" | court) ; $(stat -L -c %s "$c") octets ; sha256 $(sha256sum < "$c" | cut -c1-16)…"
  else echo "    candidat $c : absent"; fi
done
a=/etc/ssl/certs/ca-certificates.crt; b=/nix/var/nix/profiles/default/etc/ssl/certs/ca-bundle.crt
if [ -e "$a" ] && [ -e "$b" ]; then echo "    les deux candidats sont $(cmp -s "$a" "$b" && echo IDENTIQUES || echo différents)"; fi
h "fin"
