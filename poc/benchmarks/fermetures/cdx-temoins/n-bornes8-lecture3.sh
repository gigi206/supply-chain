#!/usr/bin/env bash
# Bornes restantes, septième passe (01/12/2026) : lectures faites après la relecture indépendante des verdicts (conseiller
# indisponible), sans réseau ni construction. Elles journalisent ce que la relecture a montré, ou ce que les verdicts
# affirmaient sans journal commité :
#   S1 : verrou du scénario : hôtes des adresses resolved, entrées git ;
#   S2 : prefetch-npm-deps : entrée git récupérée pendant la lecture du verrou ; intégrité None pour git ; packuments ;
#   S3 : importNpmLock : arguments (fetchGit n'y est pas, c'est donc le builtin) ;
#   S4 : pacote : conditions des deux avertissements « seems to be corrupted », et journalisation d'une erreur tar ;
#   S5 : journal brut de Nix de NIC1 : lignes « npm warn » distinctes, lignes qui nomment tar ;
#   S6 : sha512 complets : corps ALTÉRÉ de T8 et de NV9, archive reçue par curl, fichier altéré du cache de NV9 ;
#   S7 : dossier du certificat de banc de n-npm-fetch8.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
PN=$S/pkgs/build-support/node/prefetch-npm-deps/src
N=/nix/store/b71pp6v8i9v6cjv6d3qnhbsb29p73bcz-nodejs-24.22.3/lib/node_modules/npm/node_modules
T=$W/n-npm-fetch8; O=$T/sorties
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }

h "S1 : verrou du scénario ($T/src/package-lock.json)"
L=$T/src/package-lock.json
jq -r '.packages | to_entries[] | select(.key != "") | .value.resolved' "$L" | sed -E 's|^([a-z+]+://[^/]+).*|\1|' | sort | uniq -c | sed 's/^/  /'
echo "  entrées dont resolved commence par git ou nomme github : $(jq -r '.packages | to_entries[] | select(.key != "") | .value.resolved' "$L" | grep -c -E '^git|github')"

h "S2 : prefetch-npm-deps"
num "$PN/parse/mod.rs" 25 33
num "$PN/parse/mod.rs" 140 142
num "$PN/parse/mod.rs" 212 217
num "$PN/main.rs" 155 168

h "S3 : importNpmLock, arguments"
num "$S/pkgs/build-support/node/import-npm-lock/default.nix" 1 12

h "S4 : pacote, avertissements et erreur tar"
num "$N/pacote/lib/fetcher.js" 248 280
num "$N/pacote/lib/fetcher.js" 388 398

h "S5 : journal brut de Nix de NIC1 ($O/nic1.log)"
p=cdx-temoin-n-npm-nic1
l=$(sed 's/\x1b\[[0-9;]*m//g' "$O/nic1.log" | grep "^$p> " | sed "s/^$p> //")
echo "  lignes préfixées : $(printf '%s\n' "$l" | grep -c '') ; « npm warn » : $(printf '%s\n' "$l" | grep -c '^npm warn') ; « npm warn tar » : $(printf '%s\n' "$l" | grep -c '^npm warn tar ') ; lignes qui contiennent « tar » hors « tarball » : $(printf '%s\n' "$l" | sed 's/tarball//g' | grep -c -w 'tar')"
printf '%s\n' "$l" | grep '^npm warn' | grep -v 'Unknown env config' | cut -c1-200 | sed 's/^/    | /'
echo "  journal complet de npm nommé par l'erreur : $(printf '%s\n' "$l" | grep -o '/build/cache/_logs/[^ ]*' | head -1) ; dans le bac à sable de la construction, non gardé"

h "S6 : sha512 complets"
a8=$(grep ' ALTÉRÉ ' "$O/mitm-t8.log" | awk '{print $NF}'); a9=$(grep ' ALTÉRÉ ' "$O/mitm-nv9.log" | awk '{print $NF}')
c8=$(openssl dgst -sha512 -r "$O/t8-alt.tgz" | cut -d' ' -f1)
G9=$(grep -o '^  G9 : sha256-[^ ]*' "$F/resultats/cdx-temoin-n-npm-fetch8-1.log" | head -1 | awk '{print $3}')
g9=$(nix-store --print-fixed-path --recursive sha256 "$G9" cdx-temoin-n-npm-ni1-npm-deps)
I=$(jq -r '.packages["node_modules/debug"].integrity' "$L"); ih=$(echo "${I#sha512-}" | base64 -d | od -An -tx1 | tr -d ' \n')
f=$g9/_cacache/content-v2/sha512/${ih:0:2}/${ih:2:2}/${ih:4}
cf=$(openssl dgst -sha512 -r "$f" 2> /dev/null | cut -d' ' -f1)
echo "  ALTÉRÉ de T8 : $a8"
echo "  ALTÉRÉ de NV9 : $a9"
echo "  archive reçue par curl (T8) : $c8"
echo "  fichier du cache de NV9 sous l'intégrité du verrou ($(echo "$f" | court | sed "s|$ih|${ih:0:16}…|")) : $cf"
echo "  égaux deux à deux : T8 et NV9 $([ "$a8" = "$a9" ] && echo oui || echo NON) ; T8 et curl $([ "$a8" = "$c8" ] && echo oui || echo NON) ; T8 et cache $([ "$a8" = "$cf" ] && echo oui || echo NON) ; intégrité du verrou face au fichier : $([ "$ih" = "$cf" ] && echo égale || echo différente)"

h "S7 : dossier du certificat de banc"
echo "  $T/certificat : $([ -e "$T/certificat" ] && echo PRÉSENT || echo absent)"
