#!/usr/bin/env bash
# Bornes restantes, quatrième passe (01/12/2026) : relecture faite APRÈS les verdicts, sans prédiction, sans privilège,
# sans réseau. Lit le store, les sorties gardées des essais (sous ~/.cache) et des sources déjà dans le store.
#   R1 : store : sortie de NV3, chemin demandé de NV4 (présent et invalide au journal), chemins de GRJ et GPY ;
#   R2 : go 1.27.4 : la ligne « # get …: 200 OK » est écrite avant la lecture du corps ;
#   R3 : verrou de NY : jetons d'intégrité de chaque entrée (L7 n'avait compté que le premier) ; into_best ;
#   R4 : GPY : demandes sans issue, zip de plus de 30 Mo, octets par tunnel ;
#   R5 : GRJ : lignes « # get » et journal du proxy de banc.
# (Ajouté le 01/12/2026, après le journal n-bornes5-relecture-1 : R4 et R5 lisent les fichiers .gets de n-gosum7.sh, qui
#  comptaient aussi la fin du journal répétée par Nix, et R4 cherche les zip sans lire « %21 » comme « ! ». Leurs comptes sont
#  remplacés par ceux de n-bornes5-relecture2.sh.)
source "$(dirname "$0")/commun.sh"
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
NH=$(grep -o '« got: » sha256-[^ ]*' "$F/resultats/cdx-temoin-n-npm-fetch3-1.log" | head -1 | awk '{print $4}')
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "$2" 2> /dev/null; }
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules

h "R1 : store"
q3=$(fixe "$NH" cdx-temoin-n-npm-nv3-npm-deps); q4=$(fixe "$FAUX" cdx-temoin-n-npm-nv4-npm-deps)
echo "  NV3 sous NH $(echo "$q3" | court) : $([ -e "$q3" ] && echo présente || echo absente), $(nix path-info "$q3" > /dev/null 2>&1 && echo valide || echo invalide) ; NAR $(nix path-info --json "$q3" 2> /dev/null | jq -r '(if type == "array" then .[0] else to_entries[0].value end).narSize') octets ; racines $(nix-store -q --roots "$q3" 2> /dev/null | wc -l) ; référents $(nix-store -q --referrers "$q3" 2> /dev/null | wc -l)"
echo "  NV4, chemin demandé $(echo "$q4" | court) : $([ -e "$q4" ] && echo présent || echo absent), $(nix path-info "$q4" > /dev/null 2>&1 && echo valide || echo invalide)"
if [ -e "$q4" ]; then
  echo "    type $(stat -c %F "$q4") ; $(du -sb "$q4" | cut -f1) octets selon du ; $(find "$q4" -type f | wc -l) fichiers ; $(find "$q4" -type d | wc -l) dossiers"
  echo "    premier niveau : $(find "$q4" -mindepth 1 -maxdepth 1 -printf '%f ' | head -c 300)"
  echo "    sous _cacache/content-v2 : $(find "$q4/_cacache/content-v2" -type f 2> /dev/null | wc -l) fichiers"
fi
for e in grj gpy; do q=$(fixe "$FAUX" "cdx-temoin-n-gosum-$e-go-modules"); echo "  $e, chemin demandé $(echo "$q" | court) : $([ -e "$q" ] && echo présent || echo absent)"; done

h "R2 : go 1.27.4, web/http.go : la ligne d'issue précède la lecture du corps (Body rendu tel quel)"
num /nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src/cmd/go/internal/web/http.go 252 264

h "R3 : verrou de NY, jetons d'intégrité"
L=$W/n-npm-fetch5/src/package-lock.json
echo "  entrées par nombre de jetons : $(jq -r '.packages | to_entries[] | select(.key != "") | .value.integrity // "AUCUNE"' "$L" | awk '{print NF}' | sort | uniq -c | tr -s ' \n' ' ')"
echo "  jetons par algorithme, tous jetons : $(jq -r '.packages | to_entries[] | select(.key != "") | .value.integrity // "AUCUNE"' "$L" | tr ' ' '\n' | cut -d- -f1 | sort | uniq -c | tr -s ' \n' ' ')"
echo "  ordre des jetons des entrées à deux jetons : $(jq -r '.packages | to_entries[] | select(.key != "") | .value.integrity // ""' "$L" | awk 'NF == 2 {split($1, a, "-"); split($2, b, "-"); print a[1] "," b[1]}' | sort | uniq -c | tr -s ' \n' ' ')"
P=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source/pkgs/build-support/node/prefetch-npm-deps/src/parse/lock.rs
echo "  prefetch-npm-deps, parse/lock.rs, into_best et algorithmes reconnus :"; num "$P" 155 165; num "$P" 199 199
if [ -d "$q3/_cacache/content-v2" ]; then
  echo "  cache de NV3, algorithmes des chemins : $(find "$q3/_cacache/content-v2" -mindepth 1 -maxdepth 1 -printf '%f ' ) ; fichiers $(find "$q3/_cacache/content-v2" -type f | wc -l)"
fi

h "R4 : GPY"
G=$W/n-gosum7/sorties/gpy.gets; J=$W/n-gosum7/sorties/journal-gpy.log
grep -v ': ' "$G" | sed 's/^# get //' | sort > "$W/n-gosum7/sorties/gpy.demandes"
grep ': ' "$G" | sed -E 's/^# get //; s/: .*//' | sort > "$W/n-gosum7/sorties/gpy.issues"
echo "  demandes sans issue : $(comm -23 "$W/n-gosum7/sorties/gpy.demandes" "$W/n-gosum7/sorties/gpy.issues" | wc -l)"
comm -23 "$W/n-gosum7/sorties/gpy.demandes" "$W/n-gosum7/sorties/gpy.issues" | while read -r u; do p=${u#https://proxy.golang.org/}; s=$([ -f "$ANCIEN/$p" ] && stat -c %s "$ANCIEN/$p" || echo "?"); echo "    $p ($s octets dans l'ancienne sortie)"; done
echo "  zip de plus de 30 Mo de l'ancienne sortie, et leur sort en GPY :"
find "$ANCIEN" -name '*.zip' -size +30M -printf '%P %s\n' | sort | while read -r p s; do
  d=$(grep -cxF "https://proxy.golang.org/$p" "$W/n-gosum7/sorties/gpy.demandes"); i=$(grep -cxF "https://proxy.golang.org/$p" "$W/n-gosum7/sorties/gpy.issues")
  echo "    $p ($s octets) : demandé $d, issue $i"
done
echo "  tunnels (descendant, octets), dans l'ordre du journal du proxy :"
awk '$2 == "FERMÉ" { printf "    %s %s %s\n", $1, $3, $7 }' "$J" | tr '\n' ';' | sed 's/;    / ; /g; s/^    //'; echo

h "R5 : GRJ"
sed 's/^/    | /' "$W/n-gosum7/sorties/grj.gets"
sed 's/^/    | /' "$W/n-gosum7/sorties/filtre-grj.log"
h "fin"
