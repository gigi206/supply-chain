#!/usr/bin/env bash
# Bornes restantes, quatrième passe (01/12/2026) : seconde relecture, après la relecture du conseiller, sans prédiction, sans
# privilège, sans réseau. Les comptes « # get » de n-gosum7.sh (fonction gets) et de la relecture R4 prenaient TOUTES les
# lignes du journal de construction, y compris la fin du journal que Nix répète dans son message d'erreur (lignes « > »).
# Ici, seules les lignes préfixées par le nom de la dérivation (« cdx-temoin-n-gosum-<essai>-go-modules> ») sont comptées.
#   Q1 : GRJ et GPY : lignes « # get » préfixées et lignes de la copie de fin ;
#   Q2 : GPY recompté sur les lignes préfixées : hôtes, genres, statuts, zip du module refusé, demandes sans issue ;
#   Q3 : GPY : zip rendus « 200 OK » retrouvés dans l'ancienne sortie, « %21 » des adresses lu comme le « ! » des chemins.
source "$(dirname "$0")/commun.sh"
S=$W/n-gosum7/sorties
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$S/$1.log" | grep "^cdx-temoin-n-gosum-$1-go-modules> # get " | sed "s/^cdx-temoin-n-gosum-$1-go-modules> //" | sed -E 's/\?[^ "]*/?…/g'; }

h "Q1 : lignes « # get » préfixées et copies de fin"
for e in grj gpy; do
  echo "  $e : préfixées $(sed 's/\x1b\[[0-9;]*m//g' "$S/$e.log" | grep -c "^cdx-temoin-n-gosum-$e-go-modules> # get ") ; dans la copie de fin (« > ») $(sed 's/\x1b\[[0-9;]*m//g' "$S/$e.log" | grep -c '^ *> # get ') ; toutes $(sed 's/\x1b\[[0-9;]*m//g' "$S/$e.log" | grep -c '# get ')"
done
prefixees grj > "$S/grj.prefixees"
echo "  GRJ, lignes préfixées :"; sed 's/^/    | /' "$S/grj.prefixees" | cut -c1-300

h "Q2 : GPY, lignes préfixées"
prefixees gpy > "$S/gpy.prefixees"
G=$S/gpy.prefixees
grep -v ': ' "$G" | sed 's/^# get //' | sort > "$S/gpy.dem2"
grep ': ' "$G" | sed -E 's/^# get //; s/: .*//' | sort > "$S/gpy.iss2"
echo "  lignes $(wc -l < "$G") ; demandes $(wc -l < "$S/gpy.dem2") ; issues $(wc -l < "$S/gpy.iss2")"
echo "  hôtes : $(sed -E 's|^# get https?://([^/]*)/.*|\1|' "$G" | sort | uniq -c | tr -s ' \n' ' ')"
echo "  demandes par genre : .info $(grep -c '\.info$' "$S/gpy.dem2") ; .mod $(grep -c '\.mod$' "$S/gpy.dem2") ; .zip $(grep -c '\.zip$' "$S/gpy.dem2") ; /sumdb/ $(grep -c '/sumdb/' "$S/gpy.dem2") ; autres $(grep -vc '\.info$\|\.mod$\|\.zip$\|/sumdb/' "$S/gpy.dem2")"
echo "  statuts des issues : $(grep ': ' "$G" | sed -E 's/^# get [^ ]*: //; s/ \([0-9.]+s\)$//' | sort | uniq -c | tr -s ' \n' ' ')"
echo "  demandes répétées : $(uniq -d "$S/gpy.dem2" | wc -l)"
Z=https://proxy.golang.org/cloud.google.com/go/auth/@v/v0.24.1-0.20261001053825-dbc26066f70a.zip
echo "  zip du module refusé : demandes $(grep -cxF "$Z" "$S/gpy.dem2"), issues $(grep -cxF "$Z" "$S/gpy.iss2") ($(grep -F "$Z:" "$G" | sed -E 's/^[^ ]* [^ ]* //; s/ \([0-9.]+s\)$//'))"
echo "  demandes sans issue : $(comm -23 "$S/gpy.dem2" "$S/gpy.iss2" | wc -l) ; issues sans demande : $(comm -13 "$S/gpy.dem2" "$S/gpy.iss2" | wc -l)"
comm -23 "$S/gpy.dem2" "$S/gpy.iss2" | sed 's|^https://proxy.golang.org/||; s/^/    /'

h "Q3 : GPY, zip rendus « 200 OK » face à l'ancienne sortie (« %21 » lu « ! »)"
grep '\.zip: 200 OK' "$G" | sed -E 's|^# get https://proxy.golang.org/||; s|: 200 OK.*||; s/%21/!/g' > "$S/gpy.zip200-2"
n=0; t=0; absents=0; gros=""
while read -r p; do
  if [ -f "$ANCIEN/$p" ]; then s=$(stat -c %s "$ANCIEN/$p"); n=$((n + 1)); t=$((t + s)); [ "$s" -gt 31457280 ] && gros="$gros $p ($s)"
  else absents=$((absents + 1)); fi
done < "$S/gpy.zip200-2"
echo "  zip « 200 OK » : $(wc -l < "$S/gpy.zip200-2") ; présents dans l'ancienne sortie : $n ($t octets) ; absents : $absents"
echo "  de plus de 30 Mo :${gros:- aucun}"
h "fin"
