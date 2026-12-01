#!/usr/bin/env bash
# Bornes restantes, huitième passe (01/12/2026) : lectures faites avant le cadrage, sans prédiction, sans privilège, sans
# réseau, sans construction. Tout est lu dans le store (nixpkgs épinglé, go 1.27.4 de buildGo127Module, npm de nodejs 24)
# ou dans les copies de travail gardées de la septième passe.
#   M1 : buildGoModule : FOD en mode vendor (go mod vendor) et en proxyVendor (go mod download), GOFLAGS, configuration ;
#   M2 : go : mode -mod par défaut selon la commande, -mod dans GOFLAGS pour une commande qui ne le définit pas ;
#   M3 : go : empreinte d'un module écrite dans les informations de construction du binaire ;
#   M4 : prefetch-npm-deps : entrées sans resolved, entrées git, paquets mis au cache, packuments, réécriture du verrou ;
#   M5 : importNpmLock : entrée sans resolved, entrée git ;
#   M6 : crochet de configuration de npm (validation, réécriture du verrou, npm ci) ;
#   M7 : npm : où le code EINTEGRITY est produit, ce que pacote en écrit, journal complet de npm ;
#   M8 : FOD de npm de la septième passe : version du récupérateur, SSL_CERT_FILE ;
#   M9 : proxy-mitm.py : ce qu'il écrit d'une réponse de redirection.
# (corrigé le 01/12/2026 après le journal n-bornes9-lecture-1 : dans nodejs, les fichiers de npm sont des liens
#  symboliques vers nodejs-slim-…-npm, que grep -r ne suit pas ; M7 n'y trouvait donc rien. Les recherches récursives
#  passent à grep -R.)
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
GO=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4
G=$GO/share/go/src/cmd/go/internal
PN=$S/pkgs/build-support/node/prefetch-npm-deps/src
N=/nix/store/b71pp6v8i9v6cjv6d3qnhbsb29p73bcz-nodejs-24.22.3/lib/node_modules/npm
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
somme() { echo "$(echo "$1" | court) : sha256 $(sha256sum < "$1" | cut -c1-64) ; $(wc -l < "$1") lignes"; }

h "M1 : buildGoModule (nixpkgs épinglé $(echo "$S" | court))"
M=$S/pkgs/build-support/go/module.nix
echo "  $(somme "$M")"
echo "  FOD : phase de construction et d'installation (go mod vendor ou go mod download) :"
num "$M" 136 199
echo "  GOFLAGS de la dérivation (hérité par la FOD : env = finalAttrs.env, l. 119) :"
num "$M" 119 119
num "$M" 240 250
echo "  configuration du consommateur :"
num "$M" 258 288

h "M2 : go $(head -1 "$GO/share/go/VERSION"), mode -mod par défaut selon la commande"
echo "  $(somme "$G/modload/init.go")"
num "$G/modload/init.go" 1551 1597
num "$G/modload/import.go" 818 832
echo "  -mod dans GOFLAGS pour une commande qui ne définit pas ce drapeau :"
echo "  $(somme "$G/base/goflags.go")"
num "$G/base/goflags.go" 100 135
echo "  drapeaux de go mod vendor :"
num "$G/modcmd/vendor.go" 58 66
num "$G/base/flag.go" 75 79
echo "  drapeaux de go mod download :"
grep -n 'cmdDownload.Flag\|AddModCommonFlags(&cmdDownload' "$G/modcmd/download.go" | sed 's/^/    /'

h "M3 : go, empreinte d'un module dans les informations de construction"
num "$G/load/pkg.go" 2380 2395
num "$G/modfetch/fetch.go" 986 1005

h "M4 : prefetch-npm-deps"
echo "  $(somme "$PN/parse/lock.rs")"; echo "  $(somme "$PN/parse/mod.rs")"; echo "  $(somme "$PN/main.rs")"
echo "  entrées sans resolved :"
num "$PN/parse/lock.rs" 14 40
num "$PN/parse/lock.rs" 44 73
echo "  entrée git : récupérée pendant la lecture du verrou, sans intégrité :"
num "$PN/parse/mod.rs" 126 218
num "$PN/parse/mod.rs" 221 252
echo "  mise au cache et packuments :"
num "$PN/main.rs" 431 480
num "$PN/main.rs" 122 148
echo "  réécriture du verrou (--fixup-lockfile) :"
num "$PN/main.rs" 198 278
echo "  SSL_CERT_FILE de fetchNpmDeps :"
grep -Rn 'no-cert-file' "$S/pkgs/build-support/node" | court | sed 's/^/    /'

h "M5 : importNpmLock"
IN=$S/pkgs/build-support/node/import-npm-lock/default.nix
echo "  $(somme "$IN")"
num "$IN" 29 81
grep -n 'fetchModule' "$IN" | sed 's/^/    /'
num "$IN" 125 150

h "M6 : crochet de configuration de npm"
HK=$S/pkgs/build-support/node/build-npm-package/hooks/npm-config-hook.sh
echo "  $(somme "$HK")"
num "$HK" 55 132

h "M7 : npm $(jq -r .version "$N/package.json"), code EINTEGRITY"
P=$N/node_modules
echo "  où le code est posé :"
grep -Rn "EINTEGRITY" "$P/ssri/lib" "$P/cacache/lib" "$P/pacote/lib" "$P/make-fetch-happen/lib" "$P/minipass-fetch/lib" 2> /dev/null | court | sed 's/^/    /'
echo "  lectures du cache par empreinte (cacache) :"
grep -n "integrityError\|function readStream\|function read \|const read = \|byDigest" "$P/cacache/lib/content/read.js" "$P/cacache/lib/get.js" 2> /dev/null | court | sed 's/^/    /'
echo "  ce que pacote écrit (fetcher.js) :"
grep -n "log\.\(warn\|silly\|verbose\|http\|notice\|error\)" "$P/pacote/lib/fetcher.js" | sed 's/^/    /'
num "$P/pacote/lib/fetcher.js" 290 340
echo "  lecture du cache par empreinte et erreur posée (cacache, ssri, pacote) :"
num "$P/cacache/lib/content/read.js" 12 35
num "$P/cacache/lib/content/read.js" 159 165
num "$P/ssri/lib/index.js" 110 120
num "$P/ssri/lib/index.js" 470 480
num "$P/pacote/lib/fetcher.js" 185 195
num "$P/pacote/lib/fetcher.js" 248 280
num "$P/pacote/lib/registry.js" 155 170
echo "  journal complet de npm (fichier) :"
num "$N/lib/utils/log-file.js" 100 125
grep -Rln "_logs" "$N/lib/utils" 2> /dev/null | court | sed 's/^/    /'
grep -n "logs-max\|_logs\|level" "$N/lib/utils/log-file.js" 2> /dev/null | head -20 | sed 's/^/    /'

h "M8 : FOD de npm de la septième passe (copie de travail gardée n-npm-fetch8)"
for c in ns0 nv9; do
  j=$W/n-npm-fetch8/sorties/$c.json
  if [ -f "$j" ]; then
    echo "  $c : NPM_FETCHER_VERSION $(jq -r '.env.NPM_FETCHER_VERSION // "absente"' "$j") ; fetcherVersion $(jq -r '.env.fetcherVersion // "absente"' "$j") ; SSL_CERT_FILE $(jq -r '.env.SSL_CERT_FILE // "absente"' "$j" | court) ; outputHash $(jq -r '.env.outputHash // "absente"' "$j" | cut -c1-20)…"
  else echo "  $c : fichier absent"; fi
done

h "M9 : proxy-mitm.py, réponses de redirection"
echo "  $(somme "$D/proxy-mitm.py")"
echo "  lignes qui lisent l'en-tête Location : $(grep -ci 'location' "$D/proxy-mitm.py")"
grep -n 'RÉP ' "$D/proxy-mitm.py" | sed 's/^/    /'
