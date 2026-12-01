#!/usr/bin/env bash
# Bornes restantes, deuxième passe (01/12/2026) : ce qui écarte la seconde empreinte d'un champ integrity à deux empreintes
# quand importNpmLock le passe à fetchurl (hash = module.integrity). Évaluation seule : nix eval --read-only, sans
# construction, sans réseau, sans écrire de dérivation. Usage : n-sri.sh sec|lancer
# Champ : la première entrée à deux empreintes du verrou du scénario de NY (copie gardée de n-npm-fetch2).
# On compare le chemin de sortie (fonction du nom, de l'algorithme et de la valeur de l'empreinte) :
#   F1 : fetchurl, le champ tel quel (sha1 puis sha512) ;     F4 : fetchurl, le jeton sha1 seul ;
#   F2 : fetchurl, les deux jetons dans l'ordre inverse ;       F5 : fetchurl, le jeton sha512 seul ;
#   F3 : fetchurl, le jeton sha1 suivi d'un texte quelconque, sans « : » ;
#   F6 : fetchurl, le jeton sha1 tronqué de quatre caractères (témoin de refus) ;
#   N1 et N4 : derivation nue (sans nixpkgs), comme F1 et F4.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
L=$W/n-npm-fetch2/src/package-lock.json
read -r URL I1 I2 < <(jq -r '[.packages | to_entries[] | select(.key != "") | select((.value.integrity // "") | split(" ") | length == 2)][0].value | "\(.resolved) \(.integrity)"' "$L")
h "mode $mode ; champ : $(echo "$URL" | sed -E 's#^(https?://[^/]*/).*#\1…#') ; jetons : ${I1%%-*} (${#I1} caractères, finit par « ${I1: -1} »), ${I2%%-*} (${#I2} caractères, finit par « ${I2: -2} »)"
echo "  adresse : $URL"
f() { # libellé valeur
  local r
  r=$(nix eval --read-only --raw --expr "let p = (builtins.getFlake \"$NP\").legacyPackages.x86_64-linux; in (p.fetchurl { url = \"$URL\"; hash = \"$2\"; }).outPath" 2> "$W/n-sri.err") \
    && echo "  $1 : $r" || echo "  $1 : ERREUR : $(grep -v '^ *$' "$W/n-sri.err" | grep -i 'error\|hash' | head -2 | tr -s ' \n' ' ' | cut -c1-220)"
}
n() { # libellé valeur
  local r
  r=$(nix eval --read-only --raw --expr "(derivation { name = \"cdx-temoin-sri\"; system = \"x86_64-linux\"; builder = \"/bin/sh\"; outputHashMode = \"flat\"; outputHash = \"$2\"; }).outPath" 2> "$W/n-sri.err") \
    && echo "  $1 : $r" || echo "  $1 : ERREUR : $(grep -v '^ *$' "$W/n-sri.err" | grep -i 'error\|hash' | head -2 | tr -s ' \n' ' ' | cut -c1-220)"
}
# (ajouté après le journal n-sri-sec-1 : contrôle du montage, sans rapport avec les empreintes sondées, que getFlake et
#  --read-only s'évaluent ensemble)
echo "  montage, --read-only et getFlake : $(nix eval --read-only --raw --expr "(builtins.getFlake \"$NP\").legacyPackages.x86_64-linux.hello.outPath" 2>&1 | tail -1 | sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g')"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }
h "fetchurl de nixpkgs 9de57ddb"
f F1 "$I1 $I2"; f F4 "$I1"; f F2 "$I2 $I1"; f F5 "$I2"; f F3 "$I1 ceci-n-est-pas-une-empreinte"; f F6 "${I1:0:$(( ${#I1} - 5 ))}="
h "derivation nue"
n N1 "$I1 $I2"; n N4 "$I1"
rm -f "$W/n-sri.err"
h "fin"
