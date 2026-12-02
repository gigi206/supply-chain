#!/usr/bin/env bash
# Bornes restantes, onzième passe (02/12/2026) : relecture des sorties brutes des journaux n-gomod12-1 et n-npm-fetch12-1,
# sans réseau ni construction.
#   R1 : PF0 : requêtes de go vers sum.golang.org (lookup, tile), sonde « supported » de proxy.golang.org, go.sum et
#        caches de la base de sommes après go mod download, zip de plus de 10 Mio de la sortie (tunnel vers
#        storage.googleapis.com relevé sans prédiction) ;
#   R2 : PF1 : message de refus complet, requêtes vers sum.golang.org ;
#   R3 : PF2 : fichiers qui diffèrent entre la sortie de PF0 et la copie, go.sum après go mod download ;
#   R4 : NF1 et NF1C : membre ajouté dans l'archive du cache de la copie de NF1, champ files de is-positive, et pacote
#        (npm de nodejs 24.22.3) : une dépendance git refaite par DirFetcher et npm-packlist, sans intégrité ;
#   R5 : NF5 : message d'extraction ;
#   R6 : chemins demandés laissés présents et invalides (PF2, NF1, NF3, GD5).
# (note du 02/12/2026, après la relecture indépendante, sans changement de code : les rangs de R1 sont ceux des lignes du
#  journal de construction préfixées par le nom de la dérivation, et non des seules lignes de go)
source "$(dirname "$0")/commun.sh"
OG=$W/n-gomod12/sorties; ON=$W/n-npm-fetch12/sorties
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g; s|(tar\.gz/)[0-9a-f]{7,40}|\1<commit>|g; s|(is-positive-)[0-9a-f]{7,40}|\1<commit>|g'; }
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
pref() { sed 's/\x1b\[[0-9;]*m//g' "$1" | grep "^$2> " | sed "s/^$2> //"; }
etat() { if nix path-info "$1" > /dev/null 2>&1; then echo "$([ -e "$1" ] && echo présent || echo absent), valide"; else echo "$([ -e "$1" ] && echo présent || echo absent), invalide"; fi; }

h "R1 : PF0"
P0=cdx-temoin-n-gomod12-pf0-go-modules
pref "$OG/pf0.log" "$P0" > "$OG/pf0.pref"
echo "  requêtes (lignes « # get » sans issue) : $(grep -cE '^# get [^ ]+$' "$OG/pf0.pref") ; vers sum.golang.org : lookup $(grep -cE '^# get https://sum.golang.org/lookup/[^ ]+$' "$OG/pf0.pref"), tile $(grep -cE '^# get https://sum.golang.org/tile/[^ ]+$' "$OG/pf0.pref"), autres $(grep -E '^# get https://sum.golang.org/[^ ]+$' "$OG/pf0.pref" | grep -vcE '/(lookup|tile)/') ; vers proxy.golang.org : .mod $(grep -cE '^# get https://proxy.golang.org/.*\.mod$' "$OG/pf0.pref"), .zip $(grep -cE '^# get https://proxy.golang.org/.*\.zip$' "$OG/pf0.pref"), .info $(grep -cE '^# get https://proxy.golang.org/.*\.info$' "$OG/pf0.pref"), autres $(grep -E '^# get https://proxy.golang.org/[^ ]+$' "$OG/pf0.pref" | grep -vcE '\.(mod|zip|info)$')"
grep -E 'sumdb/sum.golang.org/supported' "$OG/pf0.pref" | sed -E 's/ \([0-9.]+m?s\)$//' | sed 's/^/    | /'
echo "  première requête vers sum.golang.org : rang $(grep -nE '^# get https://sum.golang.org/' "$OG/pf0.pref" | head -1 | cut -d: -f1) ; sonde supported : rang $(grep -n 'sumdb/sum.golang.org/supported$' "$OG/pf0.pref" | head -1 | cut -d: -f1)"
grep -E '^pf-(gosum|sumdb)' "$OG/pf0.pref" | sed 's/^/    | /'
PF0=$(nix-store --print-fixed-path --recursive sha256 sha256-QwESK8ZTlb0boI+PCvoXYbVG6a47Ws1k8nrc7yQWPtE= $P0)
echo "  sortie de PF0 $(echo "$PF0" | court) : $(etat "$PF0") ; zip de plus de 10 Mio :"
find "$PF0" -name '*.zip' -size +10M -printf '%s %P\n' 2> /dev/null | sort -rn | sed 's/^/    | /'
echo "  octets des zip de la sortie : $(find "$PF0" -name '*.zip' -printf '%s\n' | awk '{s+=$1} END {print s}')"

h "R2 : PF1"
P1=cdx-temoin-n-gomod12-pf1-go-modules
pref "$OG/pf1.log" "$P1" > "$OG/pf1.pref"
echo "  requêtes vers sum.golang.org : lookup $(grep -cE '^# get https://sum.golang.org/lookup/[^ ]+$' "$OG/pf1.pref"), tile $(grep -cE '^# get https://sum.golang.org/tile/[^ ]+$' "$OG/pf1.pref") ; issues autres que 200 : $(grep -E '^# get [^ ]+: ' "$OG/pf1.pref" | grep -vc ': 200 OK')"
grep -vE '^# get |^pf-' "$OG/pf1.pref" | court | sed 's/^/    | /'

h "R3 : PF2"
P2=cdx-temoin-n-gomod12-pf2-go-modules
G2=$(grep -o -E 'got: +sha256-[A-Za-z0-9+/=]+' "$OG/pf2.log" | awk '{print $2}' | tail -1)
C2=$(nix-store --print-fixed-path --recursive sha256 "$G2" $P2)
echo "  copie sous « got: » $G2 $(echo "$C2" | court) : $(etat "$C2") ; fichiers qui diffèrent de la sortie de PF0 :"
diff -rq "$PF0" "$C2" 2>&1 | sed "s|$PF0|PF0|g; s|$C2|COPIE|g" | sed 's/^/    | /'
pref "$OG/pf2.log" "$P2" | grep -E '^pf-' | sed 's/^/    | /'

h "R4 : NF1 et NF1C"
JN=$F/resultats/cdx-temoin-n-npm-fetch12-1.log
G1=$(awk '/\] NF1 :/{x=1} /\] NF1C :/{x=0} x' "$JN" | grep -o '« got: » sha256-[A-Za-z0-9+/=]*' | awk '{print $4}' | head -1)
HS=$(grep -o 'premier téléchargement : sha256-[^ ]*' "$F/resultats/cdx-temoin-npm-fetch-2.log" | head -1 | awk '{print $NF}')
S1=$(nix-store --print-fixed-path --recursive sha256 "$G1" cdx-temoin-n-npm-nf1-npm-deps); ST=$(nix-store --print-fixed-path --recursive sha256 "$HS" cdx-temoin-n-npm-nat-npm-deps)
for p in "copie de NF1:$S1:cdx-temoin-ajout.js" "copie de NF1:$S1:index.js" "sortie de NAT:$ST:index.js" "sortie de NAT:$ST:cdx-temoin-ajout.js"; do
  echo "  ${p%%:*} ($(echo "$p" | cut -d: -f2 | court)), membre finissant par $(echo "$p" | cut -d: -f3) :"
  python3 -I "$D/npm-cache-lire.py" "$(echo "$p" | cut -d: -f2)/_cacache" membre codeload.github.com "$(echo "$p" | cut -d: -f3)" 2>&1 | court | sed 's/^/    | /'
done
NC=$(ls -d /nix/store/*-cdx-temoin-n-npm-nf1c-0 2> /dev/null | head -1)
echo "  sortie de NF1C $(echo "$NC" | court) : $(etat "$NC") ; package.json de is-positive : $(jq -c '{name, version, files}' "$NC/node_modules/is-positive/package.json")"
N=/nix/store/b71pp6v8i9v6cjv6d3qnhbsb29p73bcz-nodejs-24.22.3
echo "  nodejs de NF1C : $(nix-store -q --references "$(nix-store -q --deriver "$NC")" | grep -c 'nodejs-24.22.3.drv') dérivation(s) nodejs-24.22.3 parmi ses entrées ; $(echo "$N" | court) : $(etat "$N")"
PC=$N/lib/node_modules/npm/node_modules/pacote
echo "  versions : npm $(jq -r .version "$N/lib/node_modules/npm/package.json"), pacote $(jq -r .version "$PC/package.json"), npm-packlist $(jq -r .version "$N/lib/node_modules/npm/node_modules/npm-packlist/package.json")"
echo "  pacote/lib/git.js : archive d'une dépendance git refaite par DirFetcher :"
num "$PC/lib/git.js" 218 241
echo "  pacote/lib/git.js : archive hébergée récupérée par RemoteFetcher, sans intégrité :"
num "$PC/lib/git.js" 254 274
echo "  pacote/lib/dir.js : liste des fichiers par npm-packlist :"
num "$PC/lib/dir.js" 71 82
echo "  git.js diffère de git.js.orig (correctif de nixpkgs) par : $(diff "$PC/lib/git.js.orig" "$PC/lib/git.js" | grep -c '^>') ligne(s) ajoutée(s), $(diff "$PC/lib/git.js.orig" "$PC/lib/git.js" | grep -c '^<') retirée(s) ; plage : $(diff "$PC/lib/git.js.orig" "$PC/lib/git.js" | grep -E '^[0-9]' | tr '\n' ' ')"

h "R5 : NF5"
sed 's/\x1b\[[0-9;]*m//g' "$ON/nf5.log" | grep '^cdx-temoin-n-npm-nf5-npm-deps> ' | sed 's/^cdx-temoin-n-npm-nf5-npm-deps> //' | grep -vE '^warning' | court | sed 's/^/    | /'

h "R6 : chemins demandés laissés sur le disque"
for e in "PF2:sha256-QwESK8ZTlb0boI+PCvoXYbVG6a47Ws1k8nrc7yQWPtE=:$P2" "NF1:$HS:cdx-temoin-n-npm-nf1-npm-deps" "NF3:$HS:cdx-temoin-n-npm-nf3-npm-deps" "GD5:$(grep -o 'hOrig) : sha256-[^ ]*' "$F/resultats/cdx-temoin-n-gomod12-1.log" | awk '{print $3}'):cdx-temoin-n-gomod12-gd5-source"; do
  IFS=: read -r c hh nn <<< "$e"
  p=$(nix-store --print-fixed-path --recursive sha256 "$hh" "$nn")
  echo "  $c : $(echo "$p" | court) : $(etat "$p") ; nix path-info : $(nix path-info "$p" 2>&1 | head -1 | court | cut -c1-120)"
done
h "fin"
