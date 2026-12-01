#!/usr/bin/env bash
# Bornes restantes, sixième passe (01/12/2026) : seconde lecture, après les verdicts, sans prédiction, sans privilège, sans
# réseau, demandée par une relecture indépendante (le conseiller étant indisponible) pour porter au journal ce que les
# verdicts disaient sans journal. Rien n'est construit ; deux dérivations sont seulement évaluées.
#   S1 : Nix 2.34.9, derivation-builder.cc : fonctions qui contiennent les lignes citées (586 à 608, 1959) ;
#   S2 : la NV7 du premier passage à sec, réévaluée : SSL_CERT_FILE et outputHash ; lib.fakeHash du nixpkgs épinglé ;
#   S3 : intégrité de debug en hexadécimal, face au chemin du fichier altéré relevé dans n-npm-fetch7-1 ;
#   S4 : journal brut de NC1 : EINTEGRITY, Z_DATA_ERROR, zlib ;
#   S5 : ~/.cache, dossiers de cette passe.
source "$(dirname "$0")/commun.sh"
NS=$HOME/.cache/supply-chain-argo-l3/nix-src-2.34.9
FB=$NS/unix_build_derivation-builder.cc
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }

h "S1 : Nix 2.34.9, fonctions qui contiennent les lignes citées"
echo "  $(basename "$FB") : sha256 $(sha256sum < "$FB" | cut -c1-64) (gardé)"
echo "  définitions de méthodes de DerivationBuilderImpl hors classe :"
grep -nE '^[A-Za-z].*DerivationBuilderImpl::[A-Za-z]+\(' "$FB" | cut -c1-160 | sed 's/^/    /'
for l in 592 604 606 1959; do
  d=$(awk -v n="$l" 'NR <= n && /^[A-Za-z].*DerivationBuilderImpl::[A-Za-z]+\(/ {x = NR ": " $0} NR == n {print x; exit}' "$FB")
  echo "  ligne $l ($(sed -n "${l}p" "$FB" | sed 's/^ *//' | cut -c1-80)) : dans la définition ouverte à la ligne $d" | cut -c1-260
done

h "S2 : la NV7 du premier passage à sec, réévaluée"
SRC=$W/n-npm-fetch7/src
J6=$F/resultats/cdx-temoin-n-npm-fetch6-1.log
G5=$(grep -o '« got: » sha256-[^ ]*' "$J6" | head -1 | awk '{print $4}')
dv() { nix eval --impure --raw --expr "(import $D/npm-fetch-proxy.nix { src = \"$SRC\"; npmDepsHash = \"$1\"; nom = \"$2\"; proxy = \"http://127.0.0.1:18462\"; }).drvPath" 2> /dev/null; }
D7=$(dv "$FAUX" nv7); D8=$(dv "$G5" nv5)
echo "  NV7 : $D7 ; égale à celle du journal n-npm-fetch7-sec-1 : $(grep -qF "NV7 : $D7" "$F/resultats/cdx-temoin-n-npm-fetch7-sec-1.log" && echo oui || echo NON)"
for x in "NV7 $D7" "NV8 $D8"; do
  set -- $x
  echo "  $1 : SSL_CERT_FILE $(nix derivation show "$2" | jq -r '.derivations | to_entries[0].value.env.SSL_CERT_FILE' | court) ; outputHash $(nix derivation show "$2" | jq -r '.derivations | to_entries[0].value.env.outputHash')"
done
FK=$(nix eval --raw --impure --expr "(builtins.getFlake \"$NP\").lib.fakeHash" 2> /dev/null)
echo "  lib.fakeHash du nixpkgs épinglé : $FK ; égal à l'empreinte fausse de commun.sh : $([ "$FK" = "$FAUX" ] && echo oui || echo NON)"

h "S3 : intégrité de debug, en hexadécimal, face au fichier altéré du cache"
I=$(jq -r '.packages["node_modules/debug"].integrity' "$SRC/package-lock.json")
X=$(echo "${I#sha512-}" | base64 -d | od -An -tx1 | tr -d ' \n')
C=$(grep -o 'empreinte différente du chemin : sha512/[0-9a-f]*' "$F/resultats/cdx-temoin-n-npm-fetch7-1.log" | head -1 | awk '{print $NF}')
echo "  intégrité au verrou, en hexadécimal : ${X:0:16}… ($(( ${#X} / 2 )) octets)"
echo "  fichier du cache dont l'empreinte n'est pas celle du chemin (n-npm-fetch7-1) : $C…"
echo "  le chemin commence par cette intégrité : $([ -n "$C" ] && [ "${X#"${C#sha512/}"}" != "$X" ] && echo oui || echo NON)"

h "S4 : journal brut de NC1"
L1=$W/n-npm-fetch7/sorties/nc1.log
echo "  nc1.log : sha256 $(sha256sum < "$L1" | cut -c1-16)… ; lignes « EINTEGRITY » $(grep -c EINTEGRITY "$L1") ; « Z_DATA_ERROR » $(grep -c Z_DATA_ERROR "$L1") ; « zlib » $(grep -c zlib "$L1") ; « ENOTCACHED » $(grep -c ENOTCACHED "$L1")"

h "S5 : ~/.cache, dossiers de cette passe"
for d in n-npm-fetch7/certificat n-npm-fetch7/sorties n-npm-fetch7/src n-nix-mismatch; do
  echo "  $d : $([ -e "$W/$d" ] && echo présent || echo absent)"
done
h "fin"
