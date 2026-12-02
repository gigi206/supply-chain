#!/usr/bin/env bash
# Bornes restantes, neuvième passe (02/12/2026) : lectures ajoutées après la relecture indépendante des verdicts, sans
# réseau ni construction (évaluations seulement en P11). Chaque section porte le numéro du point relevé.
#   P1  : go, ce que go get écrit au go.sum (empreinte du zip reçu) et rôle de la base de sommes ;
#   P2  : README, lignes de NC1, NIC1, NV9, NE1 et NE2 (forme d'altération et refus) ;
#   P3  : dossier n-gomod10/sorties après le rejeu en mode gt ; ligne du script qui refait le dossier ;
#   P7  : go, fin de checkVendorConsistency (vendor.go, l. 200 à 284) ;
#   P8  : go, classement d'un « 404 » (web/api.go) et branche notExistErr de queryPrefixModules ;
#   P9  : binaires de GH0, GH1, GD0 et GD1 : lignes dep de go version -m et empreintes h1 ; marque ; traefik version ;
#   P10 : chemins de sources de importNpmLock pour le scénario NR : dériveur et heure d'enregistrement ;
#   P11 : NR0 et NRC de la huitième passe, comparées en chemin complet ;
#   P16 : ~/.gitconfig, place de la clé helper (numéros de ligne et noms de section seulement, aucune valeur).
source "$(dirname "$0")/commun.sh"
G=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src/cmd/go/internal
GO=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }

h "P1 : go, empreinte écrite au go.sum et base de sommes"
num "$G/modfetch/fetch.go" 470 500
num "$G/modfetch/fetch.go" 863 900
num "$G/modfetch/fetch.go" 946 985

h "P2 : README, NC1, NIC1, NV9, NE1, NE2"
grep -n '^| NC1 \|^| NIC1 \|^| NV9 \|^| NE1 \|^| NE2 ' "$F/README.md" | cut -c1-260 | sed 's/^/    /'
grep -n "contrôle d'intégrité seul n'est pas isolé" "$F/README.md" | cut -c1-200 | sed 's/^/    /'

h "P3 : dossier n-gomod10/sorties après le rejeu en mode gt"
echo "  fichiers : $(ls "$W/n-gomod10/sorties" | tr '\n' ' ')"
grep -n 'rm -rf "\$T"' "$D/n-gomod10.sh" | sed 's/^/    /'

h "P7 : go, fin de checkVendorConsistency"
num "$G/modload/vendor.go" 200 284

h "P8 : go, classement d'un 404 ; branche notExistErr"
num "$G/web/api.go" 66 76
num "$G/modload/query.go" 930 937

h "P9 : binaires de GH0, GH1, GD0 et GD1"
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
X=$(grep -o '« got: » de Nix sha256-[^ ]*' "$F/resultats/cdx-temoin-n-gosum4-1.log" | head -1 | awk '{print $6}')
V0=$(awk '/\] gv3 : construction/{x=1} /\] gv0 : construction/{x=0} x' "$F/resultats/cdx-temoin-n-gomod9-1.log" | grep -o '« got: » au journal[^:]*: sha256-[A-Za-z0-9+/=]*' | grep -o 'sha256-.*' | head -1)
EX="import $D/n-gomod10.nix { vendorHash = \"$VH\"; x = \"$X\"; goSumGr = \"$W/n-gosum4/go.sum-gr\"; proxyAlt = \"$W/n-gosum4/proxy-altere\"; v0 = \"$V0\"; }"
declare -A S
for e in 'gh0:consoCrochet { nom = "gh0"; modulesT1B = false; }' 'gh1:consoCrochet { nom = "gh1"; modulesT1B = true; }' 'gd0:consoVendor { nom = "gd0"; altere = false; }' 'gd1:consoVendor { nom = "gd1"; altere = true; }'; do
  n=${e%%:*}; S[$n]=$(nix-store -q --outputs "$(nix eval --impure --raw --expr "(($EX).${e#*:}).drvPath" 2> /dev/null)")
  b=${S[$n]}/bin/traefik
  "$GO/bin/go" version -m "$b" > "$W/n-bornes10-p9-$n.txt" 2>&1
  echo "  $n : $(echo "${S[$n]}" | court) : $(nix path-info "${S[$n]}" > /dev/null 2>&1 && echo valide || echo INVALIDE) ; lignes dep $(grep -c $'^\tdep\t' "$W/n-bornes10-p9-$n.txt") ; dont avec h1 $(grep $'^\tdep\t' "$W/n-bornes10-p9-$n.txt" | grep -c 'h1:') ; ligne du module : $(grep -P '\tcloud.google.com/go/auth/oauth2adapt\t' "$W/n-bornes10-p9-$n.txt" | tr '\t' ' ' | sed 's/^ *//') ; ligne de l'API : $(grep -P '\tgoogle.golang.org/api\t' "$W/n-bornes10-p9-$n.txt" | tr '\t' ' ' | sed 's/^ *//')"
  echo "    réglages de construction (build) : $(grep -P '^\tbuild\t' "$W/n-bornes10-p9-$n.txt" | cut -f3 | tr '\n' ' ')"
  echo "    occurrences de la marque dans le binaire : $(grep -c -a 'cdx-temoin : code altere execute' "$b")"
done
echo "  go version -m de GD0 et GD1 identiques (chemin du binaire mis à part) : $(diff <(tail -n +2 "$W/n-bornes10-p9-gd0.txt") <(tail -n +2 "$W/n-bornes10-p9-gd1.txt") > /dev/null && echo oui || echo NON)"
for n in gd0 gd1; do
  timeout 30 "${S[$n]}/bin/traefik" version > "$W/n-bornes10-p9-v.out" 2> "$W/n-bornes10-p9-v.err"; r=$?
  echo "  $n : traefik version, code $r ; marque sur la sortie d'erreur : $(grep -c 'cdx-temoin : code altere execute' "$W/n-bornes10-p9-v.err")"
done
rm -f "$W"/n-bornes10-p9-*

h "P10 : sources de importNpmLock pour le scénario NR"
for p in /nix/store/*-npm-yarn-registry-test-1.0.0-sources; do
  echo "  $(echo "$p" | court) : dériveur $(nix-store -q --deriver "$p" 2> /dev/null | court) ; enregistré $(nix path-info --json "$p" 2> /dev/null | jq -r '[.. | objects | .registrationTime? // empty][0] | todate') ; racines $(nix-store -q --roots "$p" 2> /dev/null | wc -l) ; référents $(nix-store -q --referrers "$p" 2> /dev/null | court | tr '\n' ' ')"
done
T=$W/n-npm-fetch10
for s in src src-ir1; do echo "  dérivation des sources de importNpmLock pour $s : $(nix eval --impure --raw --expr "(import $D/npm.nix { src = \"$T/$s\"; }).deps.drvPath" 2> /dev/null | court)"; done

h "P11 : NR0 et NRC de la huitième passe, en chemin complet"
J9=$F/resultats/cdx-temoin-n-npm-fetch9-1.log
GR9=$(awk '/\] NR0 :/{x=1} /\] NRC :/{x=0} x' "$J9" | grep -o '« got: » sha256-[A-Za-z0-9+/=]*' | awk '{print $4}' | head -1)
NH=$(grep -o '« got: » sha256-[^ ]*' "$F/resultats/cdx-temoin-n-npm-fetch3-1.log" | head -1 | awk '{print $4}')
D9R=$(nix eval --impure --raw --expr "(import $D/npm-fetch-proxy.nix { src = \"$W/n-npm-fetch9/src-nr\"; npmDepsHash = \"$FAUX\"; nom = \"nr0\"; proxy = \"http://127.0.0.1:18465\"; }).drvPath" 2> /dev/null)
D9C=$(nix eval --impure --raw --expr "(import $D/npm-consommateur.nix { src = \"$W/n-npm-fetch9/src-nr\"; npmDepsHash = \"$NH\"; nom = \"nrc\"; depsHash = \"$GR9\"; depsNom = \"nr0\"; proxy = \"http://127.0.0.1:18462\"; }).drvPath" 2> /dev/null)
for v in "NR0 $D9R" "NRC $D9C"; do
  set -- $v; p=$(grep -o "$1 : /nix/store/[a-z0-9]\{8\}" "$J9" | head -1 | awk '{print $3}')
  m=$(ls -d "$p"*-cdx-temoin-n-npm-"$(echo "$1" | tr 'A-Z' 'a-z')"*.drv 2> /dev/null)
  echo "  $1 : préfixe au journal $(basename "$J9") $p… ; dérivations du store à ce préfixe : $(echo "$m" | grep -c .) ; égale en chemin complet à la recalculée : $([ -n "$m" ] && [ "$m" = "$2" ] && echo oui || echo NON)"
done

h "P16 : ~/.gitconfig, place de la clé helper (aucune valeur)"
awk '/^\[/{s=$0; sub(/ .*/, "", s)} /^[ \t]*helper[ \t]*=/{print "    ligne " NR " : clé helper dans la section " s}' "$HOME/.gitconfig"
echo "  sections du fichier : $(grep -o '^\[[a-zA-Z]*' "$HOME/.gitconfig" | tr -d '[' | tr '\n' ' ')"
h "fin"
