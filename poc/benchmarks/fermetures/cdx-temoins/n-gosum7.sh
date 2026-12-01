#!/usr/bin/env bash
# Bornes restantes, quatrième passe, gomod dans la FOD (01/12/2026) : n-gosum.nix sans changement.
# Usage : n-gosum7.sh sec|lancer
#   GRJ : GRI refait (go.sum de GR, ligne h1 du zip de cloud.google.com/go/auth/oauth2adapt@v0.3.1 retirée, contenu intact,
#         GOPROXY = l'ancienne sortie seule, base par défaut, donc voie de GR : sonde « supported » sur file://, puis
#         sum.golang.org), avec HTTPS_PROXY vers le proxy de banc qui RETIENT sum.golang.org:443 (proxy-filtre.py) au lieu
#         d'un port fermé, et GOFLAGS « -trimpath -x » (lignes « # get » de go). Figure un pare-feu qui jette les paquets,
#         au niveau du proxy. Empreinte fausse.
#   GPY : GPX refait (GP à travers le proxy CONNECT de banc proxy-journal.py), avec GOFLAGS « -trimpath -x » en plus : les
#         adresses demandées par go et leur statut final (les redirections ne sont pas écrites par go). Empreinte fausse.
# Le mode sec vérifie les entrées gardées, recalcule les dérivations de GRI et de GPX (égales à celles des journaux
# n-gosum4-1 et n-gosum6-1), relève les clés qui diffèrent entre GRJ et GRI, puis entre GPY et GPX, et joue les témoins des
# deux proxys de banc sans réseau (cible retenue, port fermé, méthode autre que CONNECT).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
E=$D/n-gosum.nix
T=$W/n-gosum7; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
GR=$W/n-gosum4/go.sum-gr; GSA=$W/n-gosum/go.sum-altere
MOD=cloud.google.com/go/auth/oauth2adapt
FERME=18459; FERME2=18465; PF=18463; PJ=18464
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
sansreq() { sed -E 's/\?[^ "]*/?…/g'; }
drv() { nix eval --impure --raw --expr "(import $E { nom = \"$1\"; vendorHash = \"$2\"; $3 }).drvPath" 2>> "$O/eval.err"; }
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "cdx-temoin-n-gosum-$2-go-modules" 2> /dev/null; }
cles() { nix derivation show "$1" | jq -S '.derivations | to_entries[0].value | ((.structuredAttrs // {}) | del(.env)) + ((.structuredAttrs // {}).env // {}) + (.env // {}) + {nom_drv: .name}'; }
diffcles() { jq -rn --slurpfile a "$1" --slurpfile b "$2" '$a[0] as $x | $b[0] as $y | [($x + $y) | keys[] | select($x[.] != $y[.])] | join(" ")'; }
banc_lancer() { # script port journal [cible retenue]
  : > "$3"; python3 -I "$D/$1" "$2" "$3" ${4:+"$4"} & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$2 " && break; sleep 0.1; done
  echo "  $1 : port $2 à l'écoute : $(ss -ltn | grep -c ":$2 ")"
}
banc_arreter() { kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null; echo "  proxy de banc arrêté ; port $1 à l'écoute : $(ss -ltn | grep -c ":$1 ")"; }

h "mode $mode"
echo "  go.sum de GR : $([ -f "$GR" ] && echo présent || echo ABSENT), lignes h1 du zip du module : $(grep -c "^$MOD v0.3.1 h1:" "$GR") ; go.sum de GS2 : $([ -f "$GSA" ] && echo présent || echo ABSENT)"
R="goSumAltere = \"$GR\"; releverSumdb = true; releveTolerant = true;"
declare -A DV
DV[gri]=$(drv gri "$FAUX" "$R releverProxy = true; envSup = { HTTPS_PROXY = \"http://127.0.0.1:$FERME\"; };")
DV[gpx]=$(drv gpx "$FAUX" "goSumAltere = \"$GSA\"; releverProxy = true; envSup = { GOPROXY = \"https://proxy.golang.org,direct\"; HTTPS_PROXY = \"http://127.0.0.1:18460\"; https_proxy = \"http://127.0.0.1:18460\"; };")
DV[grj]=$(drv grj "$FAUX" "$R releverProxy = true; envSup = { HTTPS_PROXY = \"http://127.0.0.1:$PF\"; GOFLAGS = \"-trimpath -x\"; };")
DV[gpy]=$(drv gpy "$FAUX" "goSumAltere = \"$GSA\"; releverProxy = true; envSup = { GOPROXY = \"https://proxy.golang.org,direct\"; HTTPS_PROXY = \"http://127.0.0.1:$PJ\"; https_proxy = \"http://127.0.0.1:$PJ\"; GOFLAGS = \"-trimpath -x\"; };")
echo "  GRI recalculée égale à celle du journal n-gosum4-1 : $([ "${DV[gri]}" = "$(grep -o 'gri : /nix/store/[^ ]*' "$F/resultats/cdx-temoin-n-gosum4-1.log" | head -1 | awk '{print $3}')" ] && echo oui || echo NON)"
echo "  GPX recalculée égale à celle du journal n-gosum6-1 : $([ "${DV[gpx]}" = "$(grep -o 'gpx : /nix/store/[^ ]*' "$F/resultats/cdx-temoin-n-gosum6-1.log" | head -1 | awk '{print $3}')" ] && echo oui || echo NON)"
for e in gri gpx grj gpy; do cles "${DV[$e]}" > "$O/cles-$e.json"; done
echo "  clés qui diffèrent entre GRI et GRJ : $(diffcles "$O/cles-gri.json" "$O/cles-grj.json")"
echo "  clés qui diffèrent entre GPX et GPY : $(diffcles "$O/cles-gpx.json" "$O/cles-gpy.json")"
for e in grj gpy; do
  d=${DV[$e]}; nix build --dry-run "$d^*" > "$O/dry-$e.txt" 2>&1
  echo "  $e : $d ; à construire $(sed -n '/will be built/,/will be fetched/p' "$O/dry-$e.txt" | grep -c '^  /nix/store') ; GOFLAGS « $(jq -r '.GOFLAGS' "$O/cles-$e.json") » ; HTTPS_PROXY « $(jq -r '.HTTPS_PROXY' "$O/cles-$e.json") » ; https_proxy « $(jq -r '.https_proxy // "non posée"' "$O/cles-$e.json") »"
  q=$(fixe "$FAUX" "$e"); echo "    chemin demandé $(echo "$q" | court) : $([ -e "$q" ] && echo PRÉSENT || echo absent)"
done
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
GS=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src
echo "  lu (go 1.27.4, ajouté après le passage sec-1) : cmd/go/internal/web/http.go, adresse écrite par -x (celle demandée) et ligne d'erreur :"; num "$GS/cmd/go/internal/web/http.go" 194 200
echo "  net/http/transport.go, fin du délai du CONNECT (erreur du contexte, sans préfixe) :"; num "$GS/net/http/transport.go" 2015 2026
echo "  ports à l'écoute : $FERME $(ss -ltn | grep -c ":$FERME ") ; $FERME2 $(ss -ltn | grep -c ":$FERME2 ") ; $PF $(ss -ltn | grep -c ":$PF ") ; $PJ $(ss -ltn | grep -c ":$PJ ")"

h "témoins de proxy-filtre.py, sans réseau (cible retenue : 127.0.0.1:$FERME)"
banc_lancer proxy-filtre.py "$PF" "$O/filtre-temoin.log" "127.0.0.1:$FERME"
d0=$(date +%s); curl -sS -o /dev/null --max-time 3 -x "http://127.0.0.1:$PF" "https://127.0.0.1:$FERME/" 2> "$O/c1.err"; r=$?
echo "  CONNECT vers la cible retenue, curl --max-time 3 : code $r ; $(( $(date +%s) - d0 )) s ; $(head -1 "$O/c1.err" | cut -c1-120)"
curl -sS -o /dev/null -x "http://127.0.0.1:$PF" "https://127.0.0.1:$FERME2/" 2> "$O/c2.err"; echo "  CONNECT vers 127.0.0.1:$FERME2 (fermé, non retenu) : curl code $? ; $(head -1 "$O/c2.err" | cut -c1-120)"
curl -sS -o /dev/null -w '%{http_code}' -x "http://127.0.0.1:$PF" "http://127.0.0.1:$FERME2/" > "$O/c3.out" 2> "$O/c3.err"; echo "  GET par le proxy : curl code $? ; statut $(cat "$O/c3.out")"
sleep 1; banc_arreter "$PF"
sed 's/^/    | /' "$O/filtre-temoin.log"
h "témoins de proxy-journal.py, sans réseau"
banc_lancer proxy-journal.py "$PJ" "$O/journal-temoin.log"
curl -sS -o /dev/null -x "http://127.0.0.1:$PJ" "https://127.0.0.1:$FERME/" 2> "$O/c4.err"; echo "  CONNECT vers 127.0.0.1:$FERME (fermé) : curl code $? ; $(head -1 "$O/c4.err" | cut -c1-120)"
banc_arreter "$PJ"
sed 's/^/    | /' "$O/journal-temoin.log"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

nettoye() { sed 's/\x1b\[[0-9;]*m//g' "$1"; }
releve() { # nom
  local l=$O/$1.log
  echo "  « checksum mismatch » : $(grep -c 'checksum mismatch' "$l") ; « SECURITY ERROR » : $(grep -c 'SECURITY ERROR' "$l") ; « hash mismatch in fixed-output » : $(grep -c 'hash mismatch in fixed-output' "$l") ; « context deadline exceeded » : $(grep -c 'context deadline exceeded' "$l") ; « proxyconnect » : $(grep -c 'proxyconnect' "$l") ; « Bad Gateway » : $(grep -c 'Bad Gateway' "$l") ; lignes « building » : $(grep -c "building '/nix/store/" "$l")"
  nettoye "$l" | grep -o 'gs-\(env\|proxy\|sumdb\): .*' | awk '!vu[$0]++' | sed 's/^/  /'
  nettoye "$l" | grep -E 'verifying|downloaded:|go.sum:|SECURITY|deadline|proxyconnect|Gateway|specified:|got:' | grep -v 'gs-\|# get' | awk '!vu[$0]++' | head -8 | court | sansreq | cut -c1-300 | sed 's/^/    | /'
}
gets() { # nom : lignes « # get » de go -x, partie requête retirée
  # (corrigé le 01/12/2026 après le journal n-gosum7-1, sur relecture du conseiller : grep -o prenait aussi la fin du journal
  #  que Nix répète dans son message d'erreur, lignes « > », et doublait des lignes ; seules les lignes préfixées par le nom
  #  de la dérivation sont gardées désormais ; voir n-bornes5-relecture2.sh)
  nettoye "$O/$1.log" | grep "^cdx-temoin-n-gosum-$1-go-modules> # get " | sed "s/^cdx-temoin-n-gosum-$1-go-modules> //" | grep -o '# get https\?://.*' | sansreq > "$O/$1.gets"
  echo "  lignes « # get » : $(wc -l < "$O/$1.gets") ; demandes (sans issue) : $(grep -cv ': ' "$O/$1.gets") ; issues : $(grep -c ': ' "$O/$1.gets")"
}
echec() { # nom
  local e=$1 debut r got q; debut=$(date +%s)
  nix build -L --no-link "${DV[$e]}^*" > /dev/null 2> "$O/$e.log"; r=$?
  got=$(empreinte_obtenue "$O/$e.log"); echo "  code $r ; « got: » de Nix ${got:-absent} ; durée $(( $(date +%s) - debut )) s"
  releve "$e"
  q=$(fixe "$FAUX" "$e"); echo "  chemin demandé $(echo "$q" | court) : $([ -e "$q" ] && echo présent || echo absent), $(nix path-info "$q" > /dev/null 2>&1 && echo valide || echo invalide)"
}

h "grj : voie de GR, sum.golang.org:443 retenu par le proxy de banc"
banc_lancer proxy-filtre.py "$PF" "$O/filtre-grj.log" "sum.golang.org:443"
echec grj
sleep 1; banc_arreter "$PF"
gets grj
echo "  « # get » vers /sumdb/sum.golang.org/supported : $(grep -c '/sumdb/sum.golang.org/supported' "$O/grj.gets") ; vers https://sum.golang.org/ : $(grep -c '# get https://sum.golang.org/' "$O/grj.gets") ; vers un autre hôte : $(grep -vc '# get https://sum.golang.org/' "$O/grj.gets")"
sed 's/^/    | /' "$O/grj.gets" | head -6 | cut -c1-300
echo "  proxy-filtre : $(grep -c ' RETENU ' "$O/filtre-grj.log") retenus, $(grep -c ' ABANDON ' "$O/filtre-grj.log") abandons, $(grep -c ' PLAFOND ' "$O/filtre-grj.log") plafonds, $(grep -c ' OUVERT ' "$O/filtre-grj.log") tunnels ouverts, $(grep -c ' ÉCHEC ' "$O/filtre-grj.log") échecs, $(grep -c ' REFUS ' "$O/filtre-grj.log") refus, $(grep -c ' ERREUR ' "$O/filtre-grj.log") erreurs"
sed 's/^/    | /' "$O/filtre-grj.log"

h "gpy : GP à travers le proxy de banc, GOFLAGS « -trimpath -x »"
banc_lancer proxy-journal.py "$PJ" "$O/journal-gpy.log"
echec gpy
banc_arreter "$PJ"
PJL=$O/journal-gpy.log
echo "  proxy : $(grep -c ' OUVERT ' "$PJL") ouverts, $(grep -c ' FERMÉ ' "$PJL") fermés, $(grep -c ' ÉCHEC ' "$PJL") échecs, $(grep -c ' REFUS ' "$PJL") refus, $(grep -c ' ERREUR ' "$PJL") erreurs"
awk '$2 == "FERMÉ" { n[$3]++; m[$3] += $5; d[$3] += $7 } END { for (k in n) printf "    %s : %d tunnels, montant %d octets, descendant %d octets\n", k, n[k], m[k], d[k] }' "$PJL" | sort
awk '$2 == "FERMÉ" { printf "    tunnel %s %s : descendant %d octets\n", $1, $3, $7 }' "$PJL" | sort -k6,6n | tail -6
gets gpy
G=$O/gpy.gets
echo "  hôtes des « # get » : $(sed -E 's|^# get https?://([^/]*)/.*|\1|' "$G" | sort | uniq -c | tr -s ' \n' ' ')"
echo "  demandes par genre : .info $(grep -v ': ' "$G" | grep -c '\.info$') ; .mod $(grep -v ': ' "$G" | grep -c '\.mod$') ; .zip $(grep -v ': ' "$G" | grep -c '\.zip$') ; @v/list $(grep -v ': ' "$G" | grep -c '/@v/list$') ; /sumdb/ $(grep -v ': ' "$G" | grep -c '/sumdb/') ; autres $(grep -v ': ' "$G" | grep -vc '\.info$\|\.mod$\|\.zip$\|/@v/list$\|/sumdb/')"
echo "  statuts des issues : $(grep ': ' "$G" | sed -E 's/^# get [^ ]*: //; s/ \([0-9.]+s\)$//' | sort | uniq -c | tr -s ' \n' ' ')"
Z=cloud.google.com/go/auth/@v/v0.24.1-0.20261001053825-dbc26066f70a.zip
echo "  zip du module refusé ($Z) : $(grep -F "$Z" "$G" | sed -E 's/ \([0-9.]+s\)$//' | tr '\n' ';' | cut -c1-300)"
# (corrigé le 01/12/2026 après le journal n-gosum7-1 : les adresses écrivent « %21 » là où les chemins de l'ancienne sortie
#  ont « ! » ; sans la conversion, ces zip étaient comptés absents de l'ancienne sortie)
grep ': 200 OK' "$G" | grep '\.zip: ' | sed -E 's|^# get https://proxy.golang.org/||; s|: 200 OK.*||; s/%21/!/g' > "$O/gpy.zip200"
taille=0; gros=""; n=0
while read -r p; do
  f=$ANCIEN/$p
  if [ -f "$f" ]; then s=$(stat -c %s "$f"); taille=$((taille + s)); n=$((n + 1)); [ "$s" -gt 31457280 ] && gros="$gros $p ($s)"
  fi
done < "$O/gpy.zip200"
echo "  zip rendus 200 OK : $(wc -l < "$O/gpy.zip200"), dont $n présents dans l'ancienne sortie, $taille octets à la taille de l'ancienne sortie"
echo "  parmi eux, de plus de 30 Mo :${gros:- aucun}"
h "fin"
