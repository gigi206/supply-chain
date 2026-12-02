#!/usr/bin/env bash
# Bornes restantes, neuvième passe (02/12/2026) : relecture des sorties brutes des lancements, sans réseau ni construction.
#   R1 : hôtes des adresses du verrou SA (scénario npm_smoketest_lockfile3), et entrées dont l'adresse est chez github.com
#        ou codeload.github.com (chemins masqués) : origine du tunnel vers github.com de NAT et NA0 ;
#   R2 : réponses de github.com et de codeload.github.com relevées par proxy-mitm.py pendant NA0 (chemins masqués) ;
#   R3 : lignes de go de GT0 et GT1 (journal n-gomod10-2) hors « go: downloading » ;
#   R4 : membres de l'archive de codeload mise au cache par NAT et par NA0 (noms), et octet changé.
source "$(dirname "$0")/commun.sh"
N=$W/n-npm-fetch10; G=$W/n-gomod10/sorties
masque() { sed -E 's|[0-9a-f]{40}|<commit>|g; s|(github\.com )/[^ ]*|\1<chemin>|; s|(codeload\.github\.com )/[^ ]*|\1<chemin>|'; }
h "R1 : hôtes des adresses du verrou SA"
LA=$N/src-sa/package-lock.json
echo "  par hôte : $(jq -r '.packages | to_entries[] | .value.resolved // empty' "$LA" | grep -o '^[a-z+]*://[^/]*' | sed -E 's|^[a-z+]*://([^@]*@)?||' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"
echo "  entrées chez github.com (https) : $(jq -r '[.packages | to_entries[] | select((.value.resolved // "") | test("^https://github\\.com/"))] | map("\(.key) (intégrité \(.value.integrity // "absente" | .[0:7]))") | join(" ; ")' "$LA")"
echo "  entrées git : $(jq -r '[.packages | to_entries[] | select((.value.resolved // "") | startswith("git"))] | map(.key) | join(" ")' "$LA")"
h "R2 : réponses de github.com et de codeload.github.com pendant NA0"
grep -E ' RÉP (github\.com|codeload\.github\.com) ' "$N/sorties/mitm-na0.log" | sed 's/ sha1 .*//' | cut -d' ' -f2- | masque | sed 's/^/    | /'
echo "  tunnels vers github.com : NAT $(grep -c ' OUVERT github.com' "$N/sorties/journal-nat.log") ; NA0 (CONNECT) $(grep -c ' CONNECT github.com' "$N/sorties/mitm-na0.log")"
h "R3 : lignes de go de GT0 et GT1 hors « go: downloading »"
for c in gt0 gt1; do echo "  $c : $(wc -l < "$G/$c.log") lignes ; hors « go: downloading » : $(grep -vc '^go: downloading ' "$G/$c.log")"; grep -v '^go: downloading ' "$G/$c.log" | head -5 | sed 's/^/    | /'; done
h "R4 : archive de codeload au cache de NAT et de NA0"
HS=$(grep -o 'premier téléchargement : sha256-[^ ]*' "$F/resultats/cdx-temoin-npm-fetch-2.log" | head -1 | awk '{print $NF}')
GA=$(awk '/\] NA0 :/{x=1} /\] NATC :/{x=0} x' "$F/resultats/cdx-temoin-n-npm-fetch10-1.log" | grep -o '« got: » sha256-[A-Za-z0-9+/=]*' | awk '{print $4}' | head -1)
for v in "nat $HS" "na0 $GA"; do
  set -- $v; c=$(nix-store --print-fixed-path --recursive sha256 "$2" "cdx-temoin-n-npm-$1-npm-deps")
  # (corrigé le 02/12/2026 après la relecture indépendante : le journal relecture-1 passait le suffixe « .json » et
  #  n'affichait que package.json ; l'en-tête annonce index.js, le membre altéré par NA0)
  for m in index.js package.json; do
    echo "  $1 : membre $m de l'archive de codeload :"
    python3 -I "$D/npm-cache-lire.py" "$c/_cacache" membre codeload.github.com/kevva "$m" | masque | sed 's/^/    | /'
  done
done
h "fin"
