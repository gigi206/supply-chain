#!/usr/bin/env bash
# Bornes restantes, onzième passe, gomod (02/12/2026). Usage : n-gomod12.sh sec|lancer
# Restes de la dixième passe, sans privilège (recette n-gomod12.nix) :
#   - nécessité des deux conditions du consommateur sous attributs structurés (GH2 et GH3 de la dixième passe refaits
#     avec __structuredAttrs = true) :
#       GH2S : crochet -mod=mod, FOD de T1B, source d'origine (ligne d'origine du module au go.sum) ;
#       GH3S : source de T1B, FOD de T1B, sans crochet ;
#   - la FOD sous le crochet :
#       GK   : la FOD de T1B, nom propre, crochet à la fin du preBuild, sous l'empreinte X ;
#   - la FOD des modules de peirates reconstruite, et peirates sur une FOD altérée (nom propre à chaque cas, empreinte
#     de la recette, HTTPS_PROXY vers proxy-journal.py) :
#       PF0  : la FOD telle quelle (GOPROXY impure, donc le défaut de go), avec -x : depuis le réseau ;
#       PF1  : GOPROXY=file://<proxy altéré de peirates>,file://<sortie de PF0>, base de sommes par défaut ;
#       PF2  : la même, GOSUMDB=off ;
#     le proxy altéré de peirates est fait après PF0 : le plus petit zip de module à version vX.Y.Z de la sortie de PF0
#     (ou de la FOD d'origine, substituée, si PF0 n'a pas de sortie valide), une ligne de commentaire ajoutée au premier
#     fichier .go hors test, .info et .mod recopiés ;
#   - une source à dossier vendor/ :
#       GDF  : la FOD des modules de la recette d'origine (proxyVendor) sur la source avec vendor/ modifié, nom propre ;
#       GDT  : fetchzip, sur un serveur HTTP de banc (127.0.0.1:18480), de l'archive de la source d'origine plus vendor/ de
#              fodGd, sous son empreinte (hOrig) : témoin ;
#       GD5  : fetchzip de l'archive de la source avec vendor/ modifié (sourceVendor) sous hOrig ;
#       GD4C : consommateur à vendorHash = null de fetchzip(sourceVendor) sous le « got: » de GD5 ; la sortie est lancée ;
#       GDP  : la recette d'origine (proxyVendor, vendorHash de X3') sur la source avec vendor/ modifié, rien d'autre : sa
#              FOD garde le chemin de l'ancienne sortie, déjà valide ; la sortie est lancée.
# Le mode sec ne construit rien et n'ouvre aucune connexion hors de 127.0.0.1, sauf les nix build --dry-run, qui
# interrogent le cache binaire ; il évalue PF1 et PF2 sur un dossier vide à la place du proxy altéré de peirates. Le
# mode lancer construit chaque cas sous une garde de 1800 s, avec --max-jobs 1 et --cores 6. Seules comptent les lignes
# du journal de Nix préfixées par le nom de la dérivation sans version.
# (note du 02/12/2026, après la relecture indépendante, sans changement de code : la colonne -mod de lancer_marque, tirée
#  de go version -m, ne prouve rien du mode de construction ; le code de sortie du script est celui de sa dernière
#  commande, h « fin ». GDT a récupéré glibc-locales et unzip depuis cache.nixos.org, 535,9 Kio, ce que l'en-tête ne
#  disait pas. Les dossiers http/ et http-essai/, lus par aucun script, ont été effacés le 02/12 à 20:07:34 UTC)
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-gomod12; O=$T/sorties; HT=$T/http
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$HT"
J=$F/resultats/cdx-temoin-n-gosum4-1.log; JG=$F/resultats/cdx-temoin-n-gomod9-1.log
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
SRCN=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
GO=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
X=$(grep -o '« got: » de Nix sha256-[^ ]*' "$J" | head -1 | awk '{print $6}')
V0=$(awk '/\] gv3 : construction/{x=1} /\] gv0 : construction/{x=0} x' "$JG" | grep -o '« got: » au journal[^:]*: sha256-[A-Za-z0-9+/=]*' | grep -o 'sha256-.*' | head -1)
GR=$W/n-gosum4/go.sum-gr; ALT=$W/n-gosum4/proxy-altere
MOD=cloud.google.com/go/auth/oauth2adapt
MARQUE="cdx-temoin : code altere execute"
PJ=18477; Q=http://127.0.0.1:$PJ; PH=18480
ALTPE=$T/proxy-altere-pe-vide; mkdir -p "$ALTPE"; BASEO=false; HORIG=$FAUX; HGOT=$FAUX
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
ex() { echo "import $D/n-gomod12.nix { vendorHash = \"$VH\"; x = \"$X\"; goSumGr = \"$GR\"; proxyAlt = \"$ALT\"; v0 = \"$V0\"; proxyAltPe = \"$ALTPE\"; proxy = \"$Q\"; baseOrigine = $BASEO; hOrig = \"$HORIG\"; hGot = \"$HGOT\"; }"; }
ev() { nix eval --impure --raw --expr "(($(ex)).$1).drvPath" 2>> "$O/eval.err"; }
evo() { nix eval --impure --raw --expr "(($(ex)).$1).outPath" 2>> "$O/eval.err"; }
envj() { nix derivation show "$1" | jq -S '.derivations | to_entries[0].value'; }
cles() { nix derivation show "$1" | jq -S '.derivations | to_entries[0].value | ((.structuredAttrs // {}) | del(.env)) + ((.structuredAttrs // {}).env // {}) + (.env // {}) + {nom_drv: .name}'; }
diffcles() { jq -rn --slurpfile a "$1" --slurpfile b "$2" '$a[0] as $x | $b[0] as $y | [($x + $y) | keys[] | select($x[.] != $y[.])] | join(" ")'; }
val() { jq -r "(.structuredAttrs.env.$2 // .structuredAttrs.$2 // .env.$2) // \"absente\"" "$1" | court; }
etat() { if nix path-info "$1" > /dev/null 2>&1; then echo "$([ -e "$1" ] && echo présente || echo absente), valide"; else echo "$([ -e "$1" ] && echo présente || echo absente), invalide"; fi; }
nar() { nix hash convert --hash-algo sha256 --to sri "$(nix-store -q --hash "$1")" 2> /dev/null; }
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "$2" 2> /dev/null; }
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep "^$2> " | sed "s/^$2> //"; }
journal_lancer() { # journal
  : > "$1"; python3 -I "$D/proxy-journal.py" "$PJ" "$1" & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PJ " && break; sleep 0.1; done
  echo "  proxy journal (tunnel, TLS de bout en bout) : port $PJ à l'écoute : $(ss -ltn | grep -c ":$PJ ")"
}
arreter() { sleep 0.5; kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null; echo "  proxy arrêté ; port $PJ à l'écoute : $(ss -ltn | grep -c ":$PJ ")"; }
tunnels() { echo "$(grep -c ' OUVERT ' "$1") ; par cible : $(grep -o ' OUVERT [^ ]*' "$1" | awk '{print $2}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"; }
octets() { grep ' FERMÉ ' "$1" | awk '{for(i=1;i<=NF;i++){if($i=="FERMÉ")c=$(i+1); if($i=="descendant")d=$(i+1)}; s[c]+=d} END {for (k in s) print k " " s[k]}' | sort | tr '\n' ' '; }
http_lancer() { # dossier journal
  python3 -I -m http.server "$PH" --bind 127.0.0.1 --directory "$1" > /dev/null 2> "$2" & HPID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PH " && break; sleep 0.1; done
  echo "  serveur HTTP de banc : port $PH à l'écoute : $(ss -ltn | grep -c ":$PH ")"
}
http_arreter() { sleep 0.3; kill "$HPID" 2> /dev/null; wait "$HPID" 2> /dev/null; echo "  serveur HTTP arrêté ; port $PH à l'écoute : $(ss -ltn | grep -c ":$PH ")"; }

h "mode $mode ; X (journal $(basename "$J")) : $X ; V0 (GV3, journal $(basename "$JG")) : ${V0:-ABSENTE} ; vendorHash de X3' : $VH"
[ -n "$V0" ] || { echo "  ARRÊT : V0 absente"; exit 1; }
h "go.sum de GR et proxy altéré refaits par n-gosum4.sh sec"
bash "$D/n-gosum4.sh" sec > "$O/gosum4-sec.log" 2>&1; echo "  code $?"
grep -E 'GR : ligne|zip altéré : fichier|h1 du zip altéré' "$O/gosum4-sec.log" | court | cut -c1-220 | sed 's/^/  /'

h "dérivations"
declare -A DV
for n in t1b base gh2s gh3s gk pf0 pf1 pf2 peOrigine gdf gdp gdtSource sourceVendor fodGd gdt gd5 gd4c; do DV[$n]=$(ev "$n"); done
echo "  stderr de nix eval (lignes distinctes) :"; sort -u "$O/eval.err" | court | cut -c1-240 | sed 's/^/    | /'
for n in "${!DV[@]}"; do [ -n "${DV[$n]}" ] || { echo "  $n : ÉVALUATION EN ÉCHEC"; exit 1; }; done
A1B=$(grep -o 'dérivation : /nix/store/[a-z0-9]*-cdx-temoin-n-gosum-t1b-go-modules.drv' "$J" | head -1 | awk '{print $3}')
P1B=$(nix-store -q --outputs "${DV[t1b]}")
echo "  T1B recalculée égale à celle du journal $(basename "$J") : $([ "${DV[t1b]}" = "$A1B" ] && echo oui || echo NON) ; sortie $(echo "$P1B" | court) : $(etat "$P1B")"
for n in t1b gk pf0 pf1 pf2 peOrigine gdf; do cles "${DV[$n]}" > "$O/cles-$n.json"; envj "${DV[$n]}" > "$O/$n.json"; done
for n in base gh2s gh3s gdp gdt gd5 gd4c gdtSource sourceVendor fodGd; do envj "${DV[$n]}" > "$O/$n.json"; done
gm() { jq -r '(.structuredAttrs.goModules // .env.goModules) // "absente"' "$1"; }
sr() { jq -r '(.structuredAttrs.src // .env.src) // "absente"' "$1"; }
hs() { jq -r '.outputs.out.hash // "absente"' "$1"; }
PSV=$(nix-store -q --outputs "${DV[sourceVendor]}"); PGS=$(nix-store -q --outputs "${DV[gdtSource]}"); PFG=$(nix-store -q --outputs "${DV[fodGd]}")
for n in gh2s gh3s; do
  echo "  $n : $(echo "${DV[$n]}" | court) ; attributs structurés : $(jq -r '.structuredAttrs != null' "$O/$n.json") ; goModules = sortie de T1B : $([ "$(gm "$O/$n.json")" = "$P1B" ] && echo oui || echo non) ; src d'origine : $([ "$(sr "$O/$n.json")" = "$SRCN" ] && echo oui || echo non) ; GOFLAGS « $(val "$O/$n.json" GOFLAGS) »"
  echo "    fin du preBuild : $(jq -r '(.structuredAttrs.preBuild // .env.preBuild)' "$O/$n.json" | grep -v '^\s*$' | tail -2 | tr '\n' '|' | court)"
done
PGK=$(fixe "$X" cdx-temoin-n-gomod12-gk-go-modules)
echo "  gk : $(echo "${DV[gk]}" | court) ; empreinte $(hs "$O/gk.json") (égale à X : $([ "$(hs "$O/gk.json")" = "$X" ] && echo oui || echo NON)) ; clés qui diffèrent de T1B : $(diffcles "$O/cles-t1b.json" "$O/cles-gk.json") ; sortie attendue $(echo "$PGK" | court) : $(etat "$PGK")"
echo "    fin du preBuild : $(jq -r '.structuredAttrs.preBuild // .env.preBuild' "$O/gk.json" | grep -v '^\s*$' | tail -2 | tr '\n' '|' | court)"
HPE=$(hs "$O/peOrigine.json"); POR=$(nix-store -q --outputs "${DV[peOrigine]}")
echo "  FOD d'origine de peirates : empreinte $HPE ; sortie $(echo "$POR" | court) : $(etat "$POR")"
for n in pf0 pf1 pf2; do
  echo "  $n : $(echo "${DV[$n]}" | court) ; empreinte égale à celle de peirates : $([ "$(hs "$O/$n.json")" = "$HPE" ] && echo oui || echo NON) ; clés qui diffèrent de la FOD d'origine : $(diffcles "$O/cles-peOrigine.json" "$O/cles-$n.json")"
  echo "    GOPROXY « $(val "$O/$n.json" GOPROXY | sed "s|$T|<banc>|g") » ; GOSUMDB « $(val "$O/$n.json" GOSUMDB) » ; GOFLAGS « $(val "$O/$n.json" GOFLAGS) » ; HTTPS_PROXY « $(val "$O/$n.json" HTTPS_PROXY) » ; https_proxy « $(val "$O/$n.json" https_proxy) »"
done
PF0=$(fixe "$HPE" cdx-temoin-n-gomod12-pf0-go-modules); echo "  sortie attendue de PF0 $(echo "$PF0" | court) : $(etat "$PF0") ; sortie de pf0 selon nix : $([ "$(nix-store -q --outputs "${DV[pf0]}")" = "$PF0" ] && echo égale || echo DIFFÉRENTE)"
echo "  dérivation de PF0 parmi les entrées de PF1 : $(nix-store -q --references "${DV[pf1]}" | grep -c -- "$(basename "${DV[pf0]}")")"
GDPM=$(gm "$O/gdp.json")
echo "  gdf : nom « $(jq -r .name "$O/gdf.json") » ; empreinte égale à celle de X3' : $([ "$(hs "$O/gdf.json")" = "$VH" ] && echo oui || echo NON) ; src = source avec vendor/ : $([ "$(sr "$O/gdf.json")" = "$PSV" ] && echo oui || echo NON) ; GOPROXY « $(val "$O/gdf.json" GOPROXY) »"
echo "  gdp : $(echo "${DV[gdp]}" | court) ; goModules = ancienne sortie : $([ "$GDPM" = "$ANCIEN" ] && echo OUI || echo non) ; src = source avec vendor/ : $([ "$(sr "$O/gdp.json")" = "$PSV" ] && echo oui || echo NON) ; clés qui diffèrent de la recette d'origine : $(jq -rn --slurpfile a "$O/base.json" --slurpfile b "$O/gdp.json" '($a[0].structuredAttrs // $a[0].env) as $x | ($b[0].structuredAttrs // $b[0].env) as $y | [($x + $y) | keys[] | select($x[.] != $y[.])] | join(" ")') ; GOFLAGS « $(val "$O/gdp.json" GOFLAGS) »"
echo "  gdtSource $(echo "$PGS" | court) : $(etat "$PGS") ; sourceVendor $(echo "$PSV" | court) : $(etat "$PSV") ; fodGd $(echo "$PFG" | court) : $(etat "$PFG")"
for n in gdt gd5; do echo "  $n : nom « $(jq -r .name "$O/$n.json") » ; url « $(jq -r '(.structuredAttrs.urls // .env.urls // .env.url // "?") | if type == "array" then join(" ") else . end' "$O/$n.json") » ; empreinte $(hs "$O/$n.json") ; mode « $(jq -r '.outputs.out.method // .env.outputHashMode // "?"' "$O/$n.json") »"; done
echo "  gd4c : src « $(sr "$O/gd4c.json" | court) » ; vendorHash « $(val "$O/gd4c.json" vendorHash) » ; GOFLAGS « $(val "$O/gd4c.json" GOFLAGS) »"
for n in gh2s gh3s gk pf0 gdf gdp; do
  echo "  $n à sec : « $(nix build --dry-run "${DV[$n]}^*" 2>&1 | grep -A8 -E 'will be (built|fetched)' | court | tr '\n' ' ' | cut -c1-500) »"
done
echo "  serveur HTTP de banc, essai sans réseau :"
mkdir -p "$T/http-essai"; echo essai > "$T/http-essai/present.txt"
http_lancer "$T/http-essai" "$O/http-essai.log"
echo "  présent : $(curl -s -o /dev/null -w '%{http_code}' --noproxy '*' "http://127.0.0.1:$PH/present.txt") ; absent : $(curl -s -o /dev/null -w '%{http_code}' --noproxy '*' "http://127.0.0.1:$PH/absent.tar.gz")"
http_arreter; echo "  lignes du journal du serveur : $(wc -l < "$O/http-essai.log")"
echo "  ports à l'écoute : $PJ $(ss -ltn | grep -c ":$PJ ") ; $PH $(ss -ltn | grep -c ":$PH ")"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

releve() { # cas préfixe
  echo "  lignes préfixées par $2 : $(prefixees "$1" "$2" | wc -l)"
  for m in 'gh-env:' 'gk-env:' 'pf-env:' 'gp-env:' 'missing go.sum entry' 'checksum mismatch' 'SECURITY ERROR' 'verifying' 'hash mismatch' 'vendor folder exists' 'flag provided but not defined' 'inconsistent vendoring' 'go: downloading'; do
    printf '    « %s » : %s\n' "$m" "$(prefixees "$1" "$2" | grep -c -- "$m")"
  done
  prefixees "$1" "$2" | grep -E 'gh-env|gk-env|pf-env|pf-proxy|pf-gosum|pf-sumdb|gp-env|missing go.sum|verifying|downloaded:|sum.golang.org:|go.sum:|SECURITY|vendor folder|flag provided|inconsistent|error' | awk '!vu[$0]++' | head -22 | sed "s|$T|<banc>|g" | court | cut -c1-300 | sed 's/^/    | /'
}
construire() { # cas
  local s r debut
  s=$(nix-store -q --outputs "${DV[$1]}"); echo "  sortie attendue $(echo "$s" | court) : $(etat "$s")"
  debut=$(date +%s)
  timeout 1800 nix build -L --no-link --max-jobs 1 --cores 6 --print-out-paths "${DV[$1]}^*" > "$O/$1.out" 2> "$O/$1.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; durée $(( $(date +%s) - debut )) s ; « got: » $(empreinte_obtenue "$O/$1.log" || true) ; lignes « building » : $(grep -c "building '/nix/store/" "$O/$1.log") ; « copying path » : $(grep -c "copying path '/nix/store/" "$O/$1.log")"
  grep -o -E "(building|copying path) '/nix/store/[^']*'" "$O/$1.log" | court | head -8 | sed 's/^/    | /'
  s=$(nix-store -q --outputs "${DV[$1]}"); echo "  sortie $(echo "$s" | court) : $(etat "$s")"
}
lancer_marque() { # cas
  local s r; s=$(nix-store -q --outputs "${DV[$1]}")
  if [ -x "$s/bin/traefik" ]; then
    timeout 30 "$s/bin/traefik" version > "$O/$1-version.out" 2> "$O/$1-version.err"; r=$?
    echo "  traefik version : code $r ; lignes de la marque sur la sortie d'erreur : $(grep -c "$MARQUE" "$O/$1-version.err") ; sur la sortie : $(grep -c "$MARQUE" "$O/$1-version.out") ; première ligne de la sortie : $(head -1 "$O/$1-version.out")"
    echo "  go version -m : -mod « $("$GO/bin/go" version -m "$s/bin/traefik" 2>&1 | awk -F'\t' '$2=="build" && $3 ~ /^-mod=/ {print $3}') » ; lignes dep $("$GO/bin/go" version -m "$s/bin/traefik" 2>&1 | grep -c $'^\tdep\t') ; dont avec h1 $("$GO/bin/go" version -m "$s/bin/traefik" 2>&1 | grep $'^\tdep\t' | grep -c 'h1:')"
  else
    echo "  aucun binaire traefik à lancer"
  fi
}
gets() { # cas préfixe : lignes « # get » de go -x
  prefixees "$1" "$2" | grep '^# get ' > "$O/$1.gets"
  local G=$O/$1.gets
  echo "  « # get » : $(wc -l < "$G") ; vers proxy.golang.org : $(grep -c '^# get https://proxy.golang.org/' "$G") ; vers sum.golang.org : $(grep -c '^# get https://sum.golang.org/' "$G") ; autres hôtes : $(grep -vcE '^# get (https://proxy.golang.org/|https://sum.golang.org/|file://)' "$G") ; file:// : $(grep -c '^# get file://' "$G")"
  echo "  dont /sumdb/ : $(grep -c '/sumdb/' "$G") (supported $(grep -c '/sumdb/sum.golang.org/supported' "$G"), lookup $(grep -c '/sumdb/sum.golang.org/lookup/' "$G"), tile $(grep -c '/sumdb/sum.golang.org/tile/' "$G")) ; issues : $(grep -E '^# get [^ ]+: ' "$G" | sed -E 's/^# get [^ ]+: //; s/ \([0-9.]+m?s\)$//' | sort | uniq -c | awk '{c=$1; $1=""; print c$0}' | tr '\n' ';')"
  grep -E '/sumdb/' "$G" | sed -E 's/ \([0-9.]+m?s\)$//; s|(lookup/[^@]*@)[^:]*|\1…|' | awk '!v[$0]++' | head -4 | cut -c1-160 | sed 's/^/    | /'
}

h "t1b : FOD de T1B (pour GH2S et GH3S ; sa sortie a été effacée le 02/12 à 19:32)"
construire t1b; releve t1b cdx-temoin-n-gosum-t1b-go-modules
echo "  NAR de T1B : $(nar "$P1B") ; égal à X : $([ "$(nar "$P1B")" = "$X" ] && echo oui || echo NON)"
for n in gh2s gh3s; do
  h "$n : consommateur en proxyVendor, attributs structurés, $( [ "$n" = gh2s ] && echo 'crochet, source d origine (go.sum complet)' || echo 'source de T1B, sans crochet')"
  construire "$n"; releve "$n" "cdx-temoin-n-gomod11-$n"
done
h "gk : FOD de T1B sous le crochet, nom propre, empreinte X"
construire gk; releve gk cdx-temoin-n-gomod12-gk-go-modules
echo "  NAR de GK : $(nar "$PGK" || echo absent) ; égal à X : $([ "$(nar "$PGK")" = "$X" ] && echo oui || echo NON) ; contenu égal à la sortie de T1B : $(diff -rq "$P1B" "$PGK" > /dev/null 2>&1 && echo oui || echo NON)"

h "pf0 : FOD des modules de peirates, nom propre, à travers le proxy journal, -x"
journal_lancer "$O/journal-pf0.log"
construire pf0; arreter
echo "  tunnels : $(tunnels "$O/journal-pf0.log") ; octets descendants par cible : $(octets "$O/journal-pf0.log")"
releve pf0 cdx-temoin-n-gomod12-pf0-go-modules; gets pf0 cdx-temoin-n-gomod12-pf0-go-modules
echo "  sortie de PF0 $(echo "$PF0" | court) : $(etat "$PF0")$([ -e "$PF0" ] && echo " ; NAR $(nar "$PF0") ; égal à l'empreinte de peirates : $([ "$(nar "$PF0")" = "$HPE" ] && echo oui || echo NON) ; zip $(find "$PF0" -name '*.zip' | wc -l), .ziphash $(find "$PF0" -name '*.ziphash' | wc -l), dossier sumdb : $([ -e "$PF0/sumdb" ] && echo PRÉSENT || echo absent)")"
if nix path-info "$PF0" > /dev/null 2>&1; then BASE=$PF0
else
  BASEO=true; echo "  PF0 sans sortie valide : PF1 et PF2 prennent la FOD d'origine, substituée"
  nix-store --realise "$POR" > /dev/null 2> "$O/peo-realise.err"; echo "  nix-store --realise : code $? ; $(etat "$POR")"; BASE=$POR
fi

h "proxy altéré de peirates (plus petit zip à version vX.Y.Z de $(echo "$BASE" | court))"
ALTPE=$T/proxy-altere-pe
python3 -I - "$BASE" "$ALTPE" > "$O/choix-pe.txt" << 'FIN'
import base64, hashlib, io, os, re, shutil, sys, zipfile
base, alt = sys.argv[1:3]
def h1(zbytes):  # dirhash.Hash1 de go sur les fichiers d'un zip de module
    z = zipfile.ZipFile(io.BytesIO(zbytes))
    noms = sorted(i.filename for i in z.infolist() if not i.filename.endswith("/"))
    resume = "".join(f"{hashlib.sha256(z.read(n)).hexdigest()}  {n}\n" for n in noms)
    return "h1:" + base64.b64encode(hashlib.sha256(resume.encode()).digest()).decode()
def unesc(p): return re.sub(r"!([a-z])", lambda m: m.group(1).upper(), p)
cands = []
for racine, _, fichiers in os.walk(base):
    if not racine.endswith("/@v"):
        continue
    for f in fichiers:
        v = f[:-4]
        if f.endswith(".zip") and re.fullmatch(r"v\d+\.\d+\.\d+", v) and os.path.isfile(os.path.join(racine, v + ".mod")) \
                and os.path.isfile(os.path.join(racine, v + ".info")):
            cands.append((os.path.getsize(os.path.join(racine, f)), os.path.relpath(racine, base)[:-3], v))
cands.sort()
print(f"zip candidats : {len(cands)}")
for taille, m, v in cands:
    orig = open(os.path.join(base, m, "@v", v + ".zip"), "rb").read()
    za = zipfile.ZipFile(io.BytesIO(orig))
    if not any(i.filename.endswith(".go") and not i.filename.endswith("_test.go") for i in za.infolist()):
        continue
    zh = open(os.path.join(base, m, "@v", v + ".ziphash")).read().strip() if os.path.isfile(os.path.join(base, m, "@v", v + ".ziphash")) else "absent"
    sortie = io.BytesIO(); cible = None
    with zipfile.ZipFile(sortie, "w") as zb:
        for info in za.infolist():
            data = za.read(info.filename)
            if cible is None and info.filename.endswith(".go") and not info.filename.endswith("_test.go"):
                cible = info.filename; data += b"\n// cdx-temoin : contenu altere\n"
            zb.writestr(info, data)
    d = os.path.join(alt, m, "@v"); os.makedirs(d)
    open(os.path.join(d, v + ".zip"), "wb").write(sortie.getvalue())
    for ext in (".info", ".mod"):
        shutil.copyfile(os.path.join(base, m, "@v", v + ext), os.path.join(d, v + ext))
    print(f"module : {unesc(m)}@{v} ; chemin échappé : {m}")
    print(f"zip d'origine : {taille} octets ; .ziphash {zh} ; h1 recalculé {h1(orig)} ; égal : {'oui' if h1(orig) == zh else 'NON'}")
    print(f"zip altéré : fichier {cible}, une ligne de commentaire ajoutée ; {len(za.infolist())} entrées")
    print(f"h1 du zip altéré : {h1(sortie.getvalue())}")
    break
FIN
echo "  code $?"; sed 's/^/  /' "$O/choix-pe.txt"
PEM=$(awk '/^module : /{print $3}' "$O/choix-pe.txt"); PEE=$(awk '/^module : /{print $NF}' "$O/choix-pe.txt"); PEV=${PEM##*@}; HALTPE=$(awk '/^h1 du zip altéré/{print $NF}' "$O/choix-pe.txt")
echo "  module altéré : ${PEM:-AUCUN} ; version $PEV ; h1 du zip altéré $HALTPE"
[ -n "$PEM" ] || { echo "  ARRÊT : aucun module à altérer"; exit 1; }
echo "  fichiers du proxy altéré : $(find "$ALTPE" -type f | wc -l) ; base de sommes servie : $([ -e "$ALTPE/sumdb" ] && echo OUI || echo non)"
DV[pf1]=$(ev pf1); DV[pf2]=$(ev pf2)
for n in pf1 pf2; do cles "${DV[$n]}" > "$O/cles-$n.json"; echo "  $n réévaluée : $(echo "${DV[$n]}" | court) ; GOPROXY « $(jq -r '.GOPROXY' "$O/cles-$n.json" | sed "s|$T|<banc>|g" | court) »"; done
echo "  PF1 et PF2 ne diffèrent que par : $(diffcles "$O/cles-pf1.json" "$O/cles-pf2.json")"
for n in pf1 pf2; do
  h "$n : FOD de peirates, proxy altéré en tête, $( [ "$n" = pf1 ] && echo 'base de sommes par défaut' || echo 'GOSUMDB=off'), à travers le proxy journal"
  journal_lancer "$O/journal-$n.log"
  construire "$n"; arreter
  echo "  tunnels : $(tunnels "$O/journal-$n.log") ; octets descendants par cible : $(octets "$O/journal-$n.log")"
  releve "$n" "cdx-temoin-n-gomod12-$n-go-modules"; gets "$n" "cdx-temoin-n-gomod12-$n-go-modules"
  echo "  lignes du module altéré ($PEM) : $(prefixees "$n" "cdx-temoin-n-gomod12-$n-go-modules" | grep -c -- "$PEM")"
  prefixees "$n" "cdx-temoin-n-gomod12-$n-go-modules" | grep -F -- "$PEM" | grep -v '^# get' | awk '!v[$0]++' | head -6 | court | cut -c1-260 | sed 's/^/    | /'
  q=$(fixe "$HPE" "cdx-temoin-n-gomod12-$n-go-modules"); echo "  chemin demandé sous l'empreinte de peirates $(echo "$q" | court) : $(etat "$q")"
  G=$(empreinte_obtenue "$O/$n.log" || true)
  if [ -n "$G" ]; then
    C=$(fixe "$G" "cdx-temoin-n-gomod12-$n-go-modules"); echo "  copie sous « got: » $(echo "$C" | court) : $(etat "$C")"
    [ -e "$C" ] && echo "    zip du module égal au zip altéré : $(cmp -s "$C/$PEE/@v/$PEV.zip" "$ALTPE/$PEE/@v/$PEV.zip" && echo oui || echo NON) ; .ziphash du module : $(cat "$C/$PEE/@v/$PEV.ziphash" 2> /dev/null || echo absent) ; égal au h1 du zip altéré : $([ "$(cat "$C/$PEE/@v/$PEV.ziphash" 2> /dev/null)" = "$HALTPE" ] && echo oui || echo NON) ; fichiers qui diffèrent de la base : $(diff -rq "$BASE" "$C" 2>&1 | sed "s|$BASE|BASE|g; s|$C|COPIE|g" | court | tr '\n' ' ' | cut -c1-300)"
  fi
done

h "gdf : FOD des modules de la recette d'origine sur la source avec vendor/ modifié, nom propre"
construire gdf; releve gdf cdx-temoin-n-gomod12-gdf

h "sources de GDT, GD5 et GD4C : fodGd (V0), dossier modifié, source avec vendor/, source d'origine plus vendor/"
for n in gdtSource sourceVendor; do construire "$n"; done
echo "  fodGd $(echo "$PFG" | court) : $(etat "$PFG") ; NAR $(nar "$PFG") ; égal à V0 : $([ "$(nar "$PFG")" = "$V0" ] && echo oui || echo NON)"
HORIG=$(nar "$PGS"); HMOD=$(nar "$PSV")
echo "  NAR de la source d'origine plus vendor/ (hOrig) : $HORIG ; de la source avec vendor/ modifié : $HMOD"
echo "  les deux ne diffèrent que par : $(diff -rq "$PGS" "$PSV" 2>&1 | sed "s|$PGS|ORIG|g; s|$PSV|MODIF|g" | tr '\n' ' ' | cut -c1-300)"
for p in origine:"$PGS" modifie:"$PSV"; do
  tar -C "${p#*:}" --sort=name --transform 's|^\.|traefik-src|' -czf "$HT/${p%%:*}.tar.gz" . ; echo "  archive ${p%%:*}.tar.gz : code $? ; $(stat -c %s "$HT/${p%%:*}.tar.gz") octets ; membres de premier niveau : $(tar -tzf "$HT/${p%%:*}.tar.gz" | cut -d/ -f1 | sort -u | tr '\n' ' ')"
done
for n in gdt gd5; do DV[$n]=$(ev "$n"); envj "${DV[$n]}" > "$O/$n.json"; echo "  $n réévaluée sous hOrig : empreinte $(hs "$O/$n.json")"; done
http_lancer "$HT" "$O/http.log"
h "gdt : fetchzip de l'archive d'origine sous hOrig (témoin)"
construire gdt; releve gdt cdx-temoin-n-gomod12-gdt-source
S0=$(nix-store -q --outputs "${DV[gdt]}"); [ -e "$S0" ] && echo "  contenu égal à la source d'origine plus vendor/ : $(diff -rq "$PGS" "$S0" > /dev/null 2>&1 && echo oui || echo NON)"
h "gd5 : fetchzip de l'archive de la source avec vendor/ modifié, sous hOrig"
construire gd5; releve gd5 cdx-temoin-n-gomod12-gd5-source
HGOT=$(empreinte_obtenue "$O/gd5.log" || true)
echo "  « got: » ${HGOT:-absent} ; égal au NAR de la source avec vendor/ modifié : $([ "$HGOT" = "$HMOD" ] && echo oui || echo NON) ; égal à hOrig : $([ "$HGOT" = "$HORIG" ] && echo OUI || echo non)"
if [ -n "$HGOT" ]; then
  C5=$(fixe "$HGOT" cdx-temoin-n-gomod12-gd5-source); echo "  copie sous « got: » $(echo "$C5" | court) : $(etat "$C5")"
  h "gd4c : consommateur à vendorHash = null de fetchzip(source avec vendor/ modifié) sous le « got: » de GD5"
  DV[gd4c]=$(ev gd4c); envj "${DV[gd4c]}" > "$O/gd4c.json"
  echo "  gd4c réévaluée : src = copie de GD5 : $([ "$(sr "$O/gd4c.json")" = "$C5" ] && echo oui || echo NON) ; à sec : « $(nix build --dry-run "${DV[gd4c]}^*" 2>&1 | grep -A4 -E 'will be (built|fetched)' | court | tr '\n' ' ' | cut -c1-300) »"
  construire gd4c; releve gd4c cdx-temoin-n-gomod12-gd4c; lancer_marque gd4c
fi
http_arreter
echo "  requêtes au serveur HTTP : $(grep -c '"GET ' "$O/http.log") ; $(grep -o '"GET [^"]*" [0-9]*' "$O/http.log" | sort | uniq -c | tr '\n' ';')"

h "gdp : recette d'origine sur la source avec vendor/ modifié, FOD inchangée (chemin de l'ancienne sortie)"
echo "  ancienne sortie : $(etat "$ANCIEN") ; goModules de gdp = ancienne sortie : $([ "$GDPM" = "$ANCIEN" ] && echo oui || echo NON)"
construire gdp; releve gdp traefik; lancer_marque gdp
echo "  lignes « building » de la FOD des modules : $(grep -c "building '/nix/store/[a-z0-9]*-traefik-3.0.0-nix-proxyvendor-go-modules.drv'" "$O/gdp.log")"
h "fin"
