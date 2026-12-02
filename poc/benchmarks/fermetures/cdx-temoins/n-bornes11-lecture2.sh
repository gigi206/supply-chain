#!/usr/bin/env bash
# Bornes restantes, dixième passe (02/12/2026) : lectures après la relecture indépendante, sans réseau ni construction.
# Chaque point Pn vérifie le point n du relecteur.
#   P1  : packument de npm-without-deps demandé à registry.npmjs.org (journal du proxy de NA20), niveau des messages de
#         prefetch-npm-deps sur les packuments, RUST_LOG ;
#   P2  : taille des dossiers de go get sous ~/.cache/…/n-gomod11, et qui les lit ;
#   P4  : lignes de go.sum écrites par PE0 (journal) contre les .ziphash de la FOD des modules de peirates ;
#   P7  : go mod download et cfg.BuildMod ;
#   P8  : go get, origine des drapeaux resolved, hasPkg, named et direct ;
#   P11 : version 2 et cache inscriptible (crochet npm) ;
#   P12 : taille annoncée de la source de peirates dans les passages à sec ;
#   P13 : lignes de source citées au cadrage hors du journal de lecture 1, et plage de L8 après l'ajout de MITM_SUFFIXE ;
#   P15 : commits en clair dans les journaux de lancement npm ;
#   P16 : resolved chez registry.npmjs.org au verrou NR de la neuvième passe ;
#   P17 : sources mises au store par les évaluations npm.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
G=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src/cmd/go/internal
PN=$S/pkgs/build-support/node/prefetch-npm-deps/src
ON=$W/n-npm-fetch11/sorties; OG=$W/n-gomod11/sorties
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$1" | grep "^$2> " | sed "s/^$2> //"; }

h "P1 : packuments hors registre, niveau des messages"
for j in mitm-nh0 mitm-nab mitm-na20; do
  echo "  $j : réponses de registry.npmjs.org par statut : $(grep -o 'RÉP registry.npmjs.org [^ ]* statut [0-9]*' "$ON/$j.log" | awk '{print $NF}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"
  grep -E 'registry.npmjs.org /(npm-without-deps|is-positive)( |$)' "$ON/$j.log" | cut -d' ' -f2- | sed 's/ sha1 .*//' | sed 's/^/    | /'
done
num "$PN/main.rs" 142 142
num "$PN/main.rs" 188 191
num "$PN/main.rs" 355 358
for c in nvt na2t na20; do
  echo "  $c : RUST_LOG dans l'env de la FOD : $(jq -r '.env.RUST_LOG // "absente"' "$ON/$c.json" 2> /dev/null || echo 'json absent') ; dans impureEnvVars : $(jq -r '.env.impureEnvVars // ""' "$ON/$c.json" 2> /dev/null | tr ' ' '\n' | grep -c RUST_LOG) ; lignes « Fetching » au journal : $(prefixees "$ON/$c.log" "cdx-temoin-n-npm-$c-npm-deps" | grep -c 'Fetching')"
done

h "P2 : dossiers de go get sous ~/.cache/…/n-gomod11"
for d in gt2 gt3 gt4 sorties; do echo "  $d : $(du -sb "$W/n-gomod11/$d" 2> /dev/null | cut -f1) octets selon du"; done
echo "  scripts qui nomment n-gomod11 : $(grep -l 'n-gomod11' "$D"/*.sh | xargs -n1 basename | tr '\n' ' ')"
echo "  lignes de ces scripts qui lisent sous n-gomod11 hors de sorties/ : $(grep -h 'n-gomod11/' "$D"/n-bornes11-*.sh | grep -v 'n-gomod11/sorties' | grep -c .)"

h "P4 : lignes de go.sum de PE0 contre les .ziphash de la FOD de peirates"
GM=/nix/store/57yym906rdsw8lxhfvv8z71a7z8nwyfs-peirates-1.29a-go-modules
[ -d "$GM" ] || GM=$(ls -d /nix/store/57yym906*-peirates-1.29a-go-modules 2> /dev/null | head -1)
echo "  FOD des modules : $(echo "$GM" | court) ; présente : $([ -d "$GM" ] && echo oui || echo NON)"
n=0; e=0
while read -r m v h1; do
  [ -n "$m" ] || continue
  case $v in */go.mod) continue;; esac
  z=$GM/$(echo "$m" | sed -E 's/([A-Z])/!\L\1/g')/@v/$v.ziphash
  n=$((n + 1)); [ "$(cat "$z" 2> /dev/null)" = "$h1" ] && e=$((e + 1))
done < <(prefixees "$OG/pe0.log" peirates | grep '^pe-gosum-ligne: > ' | sed 's/^pe-gosum-ligne: > //')
echo "  lignes de zip au journal (les 20 premières lignes ajoutées seulement) : $n ; égales au .ziphash de la FOD : $e"

h "P7 : go mod download et cfg.BuildMod"
num "$G/modload/init.go" 1574 1578

h "P8 : go get, drapeaux"
num "$G/modget/get.go" 1663 1667
num "$G/modget/get.go" 1707 1723
num "$G/modload/load.go" 243 245
num "$G/modload/load.go" 502 505

h "P11 : version 2 et cache inscriptible"
num "$S/pkgs/build-support/node/build-npm-package/hooks/npm-config-hook.sh" 104 113
num "$PN/main.rs" 476 479

h "P12 : taille annoncée de la source de peirates"
for j in n-gomod11-sec-1 n-gomod11-sec-2; do
  echo "  $j :"; grep -E 'pe0 à sec' "$F/resultats/cdx-temoin-$j.log" | grep -o 'will be fetched ([^)]*)' | sed 's/^/    | /'
done

h "P13 : lignes citées hors du journal de lecture 1"
num "$PN/parse/mod.rs" 189 191
num "$G/modfetch/fetch.go" 455 482
echo "  proxy-mitm.py, alterer_gzip après l'ajout de MITM_SUFFIXE :"
num "$D/proxy-mitm.py" 190 200

h "P15 : commits en clair dans le journal npm de lancement"
J=$F/resultats/cdx-temoin-n-npm-fetch11-1.log
echo "  lignes avec un commit de 40 caractères en clair : $(grep -cE '[0-9a-f]{40}' "$J") ; dont lignes MEMBRE : $(grep -E '[0-9a-f]{40}' "$J" | grep -c 'MEMBRE')"

h "P16 : resolved chez registry.npmjs.org, verrou NR de la neuvième passe"
LR=$W/n-npm-fetch10/src-nr/package-lock.json
echo "  verrou NR : $(jq -r '[.packages[] | .resolved // "" | select(startswith("https://registry.npmjs.org/"))] | length' "$LR") ; entrées qui diffèrent du verrou d'origine : $(jq -rn --slurpfile a "$LR" --slurpfile b "$W/n-npm-fetch11/src/package-lock.json" '[$a[0].packages | keys[] as $k | select($a[0].packages[$k] != $b[0].packages[$k]) | $k] | join(" ")')"

h "P17 : sources mises au store par les évaluations npm"
for c in nat nvt na2t; do
  prefixees "$ON/$c.log" "cdx-temoin-n-npm-$c-npm-deps" | grep -o 'unpacking source archive /nix/store/[^ ]*' | awk '{print $4}' | while read -r p; do
    echo "  $c : $(echo "$p" | court) : $(nix path-info "$p" > /dev/null 2>&1 && echo valide || echo invalide)"
  done
done
h "fin"
