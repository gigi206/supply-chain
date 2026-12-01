#!/usr/bin/env bash
# Bornes restantes, septième passe (01/12/2026) : lectures faites avant le cadrage, sans prédiction, sans privilège, sans
# réseau. Tout est lu dans le store (nixpkgs épinglé, go de buildGo127Module, nodejs de la dérivation, source de traefik,
# ancienne sortie proxyVendor) ou dans les journaux déjà commités. Deux dérivations sont instanciées pour en relever le go ;
# rien n'est construit.
#   L1 : buildGoModule : l'attribut goModules, l'environnement de la FOD, GOFLAGS, la phase de configuration ;
#   L2 : go de la dérivation : mode -mod par défaut, somme absente de go.sum, somme qui ne concorde pas ;
#   L3 : chaîne d'imports de cmd/traefik jusqu'au module altéré de T1B (lecture approchée, go-chaine-imports.py) ;
#   L4 : T1B tel que mesuré (journal n-gosum4-1) ;
#   L5 : prefetch-npm-deps : entrées du verrou retenues, intégrité exigée ;
#   L6 : importNpmLock : récupération d'un paquet du verrou ;
#   L7 : npm : reprise d'une archive tenue pour corrompue (rappel de n-bornes7-lecture-1) ; verrou du scénario.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
PN=$S/pkgs/build-support/node/prefetch-npm-deps/src
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
somme() { echo "$(basename "$1") : sha256 $(sha256sum < "$1" | cut -c1-64) ; $(wc -l < "$1") lignes"; }

h "L1 : buildGoModule (nixpkgs épinglé $(echo "$S" | court))"
M=$S/pkgs/build-support/go/module.nix
echo "  $(somme "$M")"
num "$M" 74 125
num "$M" 236 290
num "$M" 412 421

h "L2 : go de la dérivation"
GV=$(nix eval --impure --raw --expr "(import $F/test2-temoins/proxyvendor.nix { vendorHash = \"$FAUX\"; }).go.outPath" 2> /dev/null)
echo "  go de proxyvendor.nix (buildGo127Module) : $(echo "$GV" | court) ; présent : $([ -d "$GV" ] && echo oui || echo non) ; $(head -1 "$GV/share/go/VERSION" 2> /dev/null)"
G=$GV/share/go/src/cmd/go/internal
echo "  $(somme "$G/modload/init.go")"; echo "  $(somme "$G/modload/import.go")"; echo "  $(somme "$G/modfetch/fetch.go")"
echo "  mode -mod par défaut :"
num "$G/modload/init.go" 1598 1657
echo "  somme absente de go.sum :"
num "$G/modload/import.go" 180 196
num "$G/modload/import.go" 818 840
num "$G/modfetch/fetch.go" 738 770
echo "  somme qui ne concorde pas :"
num "$G/modfetch/fetch.go" 863 945
grep -n 'SECURITY ERROR' "$G/modfetch/fetch.go" | sed 's/^/    /'
num "$G/modfetch/fetch.go" 1168 1185

h "L3 : chaîne d'imports de cmd/traefik jusqu'au module altéré de T1B"
echo "  source $(echo "$SRC" | court) : dossier vendor $([ -e "$SRC/vendor" ] && echo PRÉSENT || echo absent) ; $(grep -n '^go ' "$SRC/go.mod")"
grep -n 'oauth2adapt' "$SRC/go.mod" "$SRC/go.sum" | sed "s|$SRC/||; s/^/  /"
python3 -I "$D/go-chaine-imports.py" "$SRC" "$ANCIEN" github.com/traefik/traefik/v3/cmd/traefik cloud.google.com/go/auth/oauth2adapt | sed 's/^/  /'

h "L4 : T1B tel que mesuré (journal n-gosum4-1)"
J=$F/resultats/cdx-temoin-n-gosum4-1.log
grep -n 'GR : ligne\|zip altéré : fichier\|h1 du zip altéré' "$J" | sed 's/^/  /'
grep -n -A2 '^\[.*\] t0 :' "$J" | sed 's/^/  /' | cut -c1-260
grep -n -A3 '^\[.*\] t1b :' "$J" | court | sed 's/^/  /' | cut -c1-260
DB=$(nix eval --impure --raw --expr "(import $F/test2-temoins/proxyvendor.nix { vendorHash = \"$(cat "$F/test2-temoins/pv-vendorHash.txt")\"; }).drvPath" 2> /dev/null)
SB=$(nix-store -q --outputs "$DB" 2> /dev/null)
echo "  consommateur de la recette proxyvendor.nix (témoin X3' de test2) : $(echo "$DB" | court) ; sortie $(echo "$SB" | court) : $([ -e "$SB" ] && echo présente || echo absente), $(nix path-info "$SB" > /dev/null 2>&1 && echo valide || echo invalide)"
echo "  goModules de cette dérivation : $(nix derivation show "$DB" 2> /dev/null | jq -r '.derivations | to_entries[0].value.env.goModules' | court) ; égal à l'ancienne sortie : $([ "$(nix derivation show "$DB" 2> /dev/null | jq -r '.derivations | to_entries[0].value.env.goModules')" = "$ANCIEN" ] && echo oui || echo NON) ; GOFLAGS « $(nix derivation show "$DB" 2> /dev/null | jq -r '.derivations | to_entries[0].value.env.GOFLAGS') »"

h "L5 : prefetch-npm-deps, entrées retenues et intégrité"
echo "  $(somme "$PN/parse/lock.rs")"; echo "  $(somme "$PN/parse/mod.rs")"
num "$PN/parse/lock.rs" 44 95
num "$PN/parse/mod.rs" 18 40
num "$PN/parse/mod.rs" 120 187

h "L6 : importNpmLock"
IN=$S/pkgs/build-support/node/import-npm-lock/default.nix
echo "  $(somme "$IN")"
num "$IN" 30 81
grep -n 'fetchModule' "$IN" | sed 's/^/    /'

h "L7 : npm, reprise d'une archive tenue pour corrompue ; verrou du scénario"
J7=$F/resultats/cdx-temoin-n-bornes7-lecture-1.log
echo "  rappel, journal $(basename "$J7") : lignes de pacote/lib/fetcher.js qui nomment EINTEGRITY ou Z_DATA_ERROR :"
grep -n 'EINTEGRITY\|Z_DATA_ERROR' "$J7" | sed 's/^/    /' | cut -c1-220
L=$W/n-npm-fetch7/src/package-lock.json
echo "  verrou du scénario (copie de la sixième passe) : $([ -f "$L" ] && echo présent || echo ABSENT) ; entrées hors racine $(jq -r '[.packages | to_entries[] | select(.key != "")] | length' "$L") ; sans intégrité $(jq -r '[.packages | to_entries[] | select(.key != "" and (.value.integrity // "") == "")] | length' "$L") ; sans resolved $(jq -r '[.packages | to_entries[] | select(.key != "" and (.value.resolved // "") == "")] | length' "$L") ; à deux empreintes $(jq -r '[.packages | to_entries[] | select(.key != "" and ((.value.integrity // "") | contains(" ")))] | length' "$L")"
echo "  entrée de debug : $(jq -c '.packages["node_modules/debug"] | {version, resolved, integrity: (.integrity[0:20] + "…"), dependencies}' "$L")"
