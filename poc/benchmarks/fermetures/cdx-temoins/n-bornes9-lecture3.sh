#!/usr/bin/env bash
# Bornes restantes, huitième passe (01/12/2026) : lectures ajoutées après la relecture indépendante des verdicts, sans
# réseau, sans construction ni évaluation. Chaque section porte le numéro du point relevé.
#   P1  : -mod=mod posé par un crochet dans une recette du nixpkgs épinglé (peirates) ; GN et GV au README ;
#   P2  : lecture parallèle du verrou par prefetch-npm-deps ; hôtes git reconnus ;
#   P4  : version du récupérateur de NR0 ; packuments en version 2 ;
#   P5  : repli de go vers direct sur un « non trouvé » ;
#   P7  : première ligne du journal npm de lancement ;
#   P9  : npm ci hors ligne dans le crochet ; make-fetch-happen, contenu retiré et entrée invalidée ;
#   P11 : les recettes de pkgs qui posent GOFLAGS hors de build-support/go ;
#   P12 : environnement de GG dans n-gomod9.sh ;
#   P13 : comparaisons par préfixe dans n-npm-fetch9.sh ;
#   P14 : lignes imprimées par M5 dans n-bornes9-lecture.sh.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
G=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src/cmd/go/internal
PN=$S/pkgs/build-support/node/prefetch-npm-deps/src
NP=/nix/store/b71pp6v8i9v6cjv6d3qnhbsb29p73bcz-nodejs-24.22.3/lib/node_modules/npm/node_modules
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }

h "P1 : -mod=mod posé par un crochet (nixpkgs épinglé)"
echo "  recettes de pkgs dont un texte exporte GOFLAGS avec -mod= : $(grep -Rl --include='*.nix' 'GOFLAGS=.*-mod=' "$S/pkgs" | grep -v '/build-support/go/' | wc -l)"
grep -Rn --include='*.nix' 'GOFLAGS=.*-mod=' "$S/pkgs" | grep -v '/build-support/go/' | sed "s|$S/||" | head -10 | sed 's/^/    /'
num "$S/pkgs/by-name/pe/peirates/package.nix" 18 28
echo "  au README, GN et GV (troisième passe) :"
grep -n '^| GN \|^| GV ' "$F/README.md" | cut -c1-200 | sed 's/^/    /'

h "P2 : lecture du verrou par prefetch-npm-deps"
num "$PN/parse/mod.rs" 20 35
grep -n '"github.com"\|"bitbucket.org"\|"gitlab.com"\|"git.sr.ht"' "$PN/parse/mod.rs" | sed 's/^/    /'

h "P4 : version du récupérateur et packuments"
DR=$(grep -o '/nix/store/[a-z0-9]*-cdx-temoin-n-npm-nr0-npm-deps.drv' "$W/n-npm-fetch9/sorties/eval.err" 2> /dev/null | head -1)
for d in /nix/store/*-cdx-temoin-n-npm-nr0-npm-deps.drv; do
  echo "  $(echo "$d" | court) : NPM_FETCHER_VERSION $(nix derivation show "$d" 2> /dev/null | jq -r '.derivations | to_entries[0].value.env.NPM_FETCHER_VERSION // "absente"')"
done
num "$PN/main.rs" 140 156
echo "  entrées du verrou de NR0 nommées debug : $(jq -r '.packages | to_entries[] | select(.key | test("(^|/)debug$")) | "\(.key) \(.value.version) \((.value.resolved // "sans resolved") | .[0:40])"' "$W/n-npm-fetch9/src-nr/package-lock.json" | tr '\n' ';')"

h "P5 : repli de go vers direct"
num "$G/modfetch/proxy.go" 160 182
num "$G/modload/query.go" 90 100

h "P7 : journal npm de lancement"
head -2 "$F/resultats/cdx-temoin-n-npm-fetch9-1.log" | sed 's/^/    /'

h "P9 : npm ci hors ligne et make-fetch-happen"
HK=$S/pkgs/build-support/node/build-npm-package/hooks/npm-config-hook.sh
grep -n 'offline\|npmInstallFlags' "$HK" | head -6 | sed 's/^/    /'
grep -Rn 'offline' "$S/pkgs/build-support/node/build-npm-package/default.nix" | head -4 | sed "s|$S/||; s/^/    /"
num "$NP/make-fetch-happen/lib/cache/entry.js" 343 360

h "P11 : recettes de pkgs qui posent GOFLAGS hors de build-support/go"
grep -Rn --include='*.nix' 'GOFLAGS =' "$S/pkgs" | grep -v '/build-support/go/' | sed "s|$S/||" | sed 's/^/    /'

h "P12 : environnement de GG et de GL dans n-gomod9.sh"
grep -n 'cp -r "$SRCN" "$GGD/src"\|cp "$GR" "$GGD/src/go.sum"\|env -i HOME' "$D/n-gomod9.sh" | cut -c1-260 | sed 's/^/    /'

h "P13 : comparaisons par préfixe dans n-npm-fetch9.sh"
grep -n 'cut -d- -f1' "$D/n-npm-fetch9.sh" | cut -c1-220 | sed 's/^/    /'

h "P14 : lignes imprimées par M5 dans n-bornes9-lecture.sh"
sed -n '/^h "M5/,/^h "M6/p' "$D/n-bornes9-lecture.sh" | sed 's/^/    /'
