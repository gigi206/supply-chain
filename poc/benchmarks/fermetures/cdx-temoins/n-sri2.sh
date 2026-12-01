#!/usr/bin/env bash
# Bornes restantes, troisième passe (01/12/2026) : texte collé après le « = » final d'une empreinte SRI, sans espace.
# Même montage que n-sri.sh (évaluation seule : nix eval --read-only, sans construction, sans réseau, sans écrire de
# dérivation ; même champ, la première entrée à deux empreintes du verrou de NY). Usage : n-sri2.sh sec|lancer
#   F4 et F5 : fetchurl, le jeton sha1 seul, puis le jeton sha512 seul (repris de n-sri.sh, pour comparer) ;
#   F7 : fetchurl, les deux jetons collés, sha1 puis sha512, sans espace ;
#   F8 : fetchurl, le jeton sha512 suivi, sans espace, de « !!x » (caractères hors de l'alphabet base64) ;
#   N4 et N5 : derivation nue (sans nixpkgs), le jeton sha1 seul, puis comme F7.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
L=$W/n-npm-fetch2/src/package-lock.json
read -r URL I1 I2 < <(jq -r '[.packages | to_entries[] | select(.key != "") | select((.value.integrity // "") | split(" ") | length == 2)][0].value | "\(.resolved) \(.integrity)"' "$L")
h "mode $mode ; champ : $(echo "$URL" | sed -E 's#^(https?://[^/]*/).*#\1…#') ; jetons : ${I1%%-*} (${#I1} caractères, finit par « ${I1: -1} »), ${I2%%-*} (${#I2} caractères, finit par « ${I2: -2} »)"
echo "  adresse : $URL ; même champ que n-sri.sh : verrou gardé de n-npm-fetch2"
f() { # libellé valeur
  local r
  r=$(nix eval --read-only --raw --expr "let p = (builtins.getFlake \"$NP\").legacyPackages.x86_64-linux; in (p.fetchurl { url = \"$URL\"; hash = \"$2\"; }).outPath" 2> "$W/n-sri2.err") \
    && echo "  $1 : $r" || echo "  $1 : ERREUR : $(grep -v '^ *$' "$W/n-sri2.err" | grep -i 'error\|hash' | head -2 | tr -s ' \n' ' ' | cut -c1-220)"
}
n() { # libellé valeur
  local r
  r=$(nix eval --read-only --raw --expr "(derivation { name = \"cdx-temoin-sri\"; system = \"x86_64-linux\"; builder = \"/bin/sh\"; outputHashMode = \"flat\"; outputHash = \"$2\"; }).outPath" 2> "$W/n-sri2.err") \
    && echo "  $1 : $r" || echo "  $1 : ERREUR : $(grep -v '^ *$' "$W/n-sri2.err" | grep -i 'error\|hash' | head -2 | tr -s ' \n' ' ' | cut -c1-220)"
}
echo "  F7 : longueur ${#I1} + ${#I2} = $(( ${#I1} + ${#I2} )) caractères, aucun espace : $(echo "$I1$I2" | grep -c ' ')"
echo "  montage, --read-only et getFlake : $(nix eval --read-only --raw --expr "(builtins.getFlake \"$NP\").legacyPackages.x86_64-linux.hello.outPath" 2>&1 | tail -1 | sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g')"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }
h "fetchurl de nixpkgs 9de57ddb"
f F4 "$I1"; f F5 "$I2"; f F7 "$I1$I2"; f F8 "$I2!!x"
h "derivation nue"
n N4 "$I1"; n N5 "$I1$I2"
rm -f "$W/n-sri2.err"
h "fin"
