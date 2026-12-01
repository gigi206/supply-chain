#!/usr/bin/env bash
# Bornes restantes, troisième passe, gomod (01/12/2026), dans la FOD de GS et GR (n-gosum.nix, sans changement).
# Usage : n-gosum6.sh sec|lancer
#   GD  : go.sum de GR (ligne h1 du zip de cloud.google.com/go/auth/oauth2adapt@v0.3.1 retirée), contenu intact,
#         GOSUMDB="sum.golang.org https://sumdb.invalid" : URL explicite, donc voie de GB (pas de sonde « supported »),
#         nom qui ne se résout pas (RFC 6761). Empreinte fausse.
#   GT  : idem avec « https://192.0.2.1 » (adresse de documentation, RFC 5737) : une adresse qui ne répond pas.
#   GLN : go.sum d'origine (ligne présente), zip altéré (proxy file:// gardé de n-gosum4), GONOSUMDB = le module.
#   GLV : idem avec GOPRIVATE = le module et GONOPROXY=none (réglage de GC3).
#   GN  : go.sum de GR (ligne absente), zip altéré, GONOSUMDB = le module, base par défaut, empreinte X relevée par T0
#         (journal n-gosum4-1), nom neuf.
#   GV  : idem avec GOPRIVATE = le module et GONOPROXY=none.
#   GPX : GP refait (go.sum de GS2, GOPROXY=https://proxy.golang.org,direct) à travers le proxy CONNECT de banc
#         (proxy-journal.py) posé par HTTPS_PROXY et https_proxy : hôtes joints et octets relayés. Empreinte fausse.
# Le mode sec vérifie les entrées gardées, calcule les dérivations, vérifie que les sorties de GN et GV n'existent pas, et
# joue deux témoins du proxy de banc sans réseau (CONNECT vers un port local fermé, puis une méthode autre que CONNECT).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
E=$D/n-gosum.nix
T=$W/n-gosum6; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
GR=$W/n-gosum4/go.sum-gr; ALT=$W/n-gosum4/proxy-altere; GSA=$W/n-gosum/go.sum-altere
MOD=cloud.google.com/go/auth/oauth2adapt
PORT=18459; PP=18460; P=http://127.0.0.1:$PP
X=$(grep -o 'got: » de Nix sha256-[^ ]*' "$F/resultats/cdx-temoin-n-gosum4-1.log" | head -1 | awk '{print $5}')
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
drv() { nix eval --impure --raw --expr "(import $E { nom = \"$1\"; vendorHash = \"$2\"; $3 }).drvPath" 2>> "$O/eval.err"; }
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "cdx-temoin-n-gosum-$2-go-modules" 2> /dev/null; }
proxy_lancer() { # journal
  : > "$1"; python3 -I "$D/proxy-journal.py" "$PP" "$1" & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PP " && break; sleep 0.1; done
  echo "  proxy de banc : pid lancé, port $PP à l'écoute : $(ss -ltn | grep -c ":$PP ")"
}
proxy_arreter() { kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null; echo "  proxy de banc arrêté ; port $PP à l'écoute : $(ss -ltn | grep -c ":$PP ")"; }
proxy_resume() { # journal
  echo "  proxy : $(grep -c ' OUVERT ' "$1") ouverts, $(grep -c ' FERMÉ ' "$1") fermés, $(grep -c ' ÉCHEC ' "$1") échecs, $(grep -c ' REFUS ' "$1") refus, $(grep -c ' ERREUR ' "$1") erreurs"
  awk '$2 == "FERMÉ" { n[$3]++; m[$3] += $5; d[$3] += $7 } END { for (k in n) printf "    %s : %d tunnels, montant %d octets, descendant %d octets\n", k, n[k], m[k], d[k] }' "$1" | sort
  grep -E ' (ÉCHEC|REFUS|ERREUR) ' "$1" | head -5 | sed 's/^/    | /'
}

h "mode $mode ; X (T0, journal n-gosum4-1) : $X"
echo "  go.sum de GR : $([ -f "$GR" ] && echo présent || echo ABSENT), lignes h1 du zip du module : $(grep -c "^$MOD v0.3.1 h1:" "$GR") ; go.sum d'origine : $(grep -c "^$MOD v0.3.1 h1:" "$SRC/go.sum") ; go.sum de GS2 : $([ -f "$GSA" ] && echo présent || echo ABSENT)"
echo "  proxy altéré gardé : $([ -d "$ALT" ] && echo présent || echo ABSENT), zip $(sha256sum < "$ALT/$MOD/@v/v0.3.1.zip" | cut -c1-16)…"
R="goSumAltere = \"$GR\"; releverSumdb = true; releveTolerant = true;"
L0="releverSumdb = true; releveTolerant = true; proxyAlt = \"$ALT\";"
declare -A DV
DV[gd]=$(drv gd "$FAUX" "$R envSup = { GOSUMDB = \"sum.golang.org https://sumdb.invalid\"; };")
DV[gt]=$(drv gt "$FAUX" "$R envSup = { GOSUMDB = \"sum.golang.org https://192.0.2.1\"; };")
DV[gln]=$(drv gln "$FAUX" "$L0 envSup = { GONOSUMDB = \"$MOD\"; };")
DV[glv]=$(drv glv "$FAUX" "$L0 envSup = { GOPRIVATE = \"$MOD\"; GONOPROXY = \"none\"; };")
DV[gn]=$(drv gn "$X" "$R proxyAlt = \"$ALT\"; envSup = { GONOSUMDB = \"$MOD\"; };")
DV[gv]=$(drv gv "$X" "$R proxyAlt = \"$ALT\"; envSup = { GOPRIVATE = \"$MOD\"; GONOPROXY = \"none\"; };")
DV[gpx]=$(drv gpx "$FAUX" "goSumAltere = \"$GSA\"; releverProxy = true; envSup = { GOPROXY = \"https://proxy.golang.org,direct\"; HTTPS_PROXY = \"$P\"; https_proxy = \"$P\"; };")
for e in gd gt gln glv gn gv gpx; do
  d=${DV[$e]}; nix build --dry-run "$d^*" > "$O/dry-$e.txt" 2>&1
  echo "  $e : $d ; à construire $(sed -n '/will be built/,/will be fetched/p' "$O/dry-$e.txt" | grep -c '^  /nix/store')"
done
echo "  proxy altéré dans les dérivations de GLN, GLV, GN, GV : $(for e in gln glv gn gv; do nix-store -q --references "${DV[$e]}" | grep -- '-proxy-altere$'; done | sort -u | court | tr '\n' ' ')"
for e in gn gv; do q=$(fixe "$X" "$e"); echo "  sortie de $e sous X : $(echo "$q" | court), $([ -e "$q" ] && echo PRÉSENTE || echo absente) ; égale à celle de la dérivation : $([ "$q" = "$(nix-store -q --outputs "${DV[$e]}")" ] && echo oui || echo NON)"; done
echo "  ports à l'écoute : $PORT $(ss -ltn | grep -c ":$PORT ") ; $PP $(ss -ltn | grep -c ":$PP ")"
h "témoins du proxy de banc, sans réseau"
proxy_lancer "$O/proxy-temoin.log"
curl -sS -o /dev/null -x "$P" "https://127.0.0.1:$PORT/" 2> "$O/curl1.err"; echo "  CONNECT vers 127.0.0.1:$PORT (fermé) : curl code $? ; $(head -1 "$O/curl1.err" | cut -c1-120)"
curl -sS -o /dev/null -w '%{http_code}' -x "$P" "http://127.0.0.1:$PORT/" > "$O/curl2.out" 2> "$O/curl2.err"; echo "  GET par le proxy : curl code $? ; statut $(cat "$O/curl2.out")"
proxy_arreter
sed 's/^/    | /' "$O/proxy-temoin.log"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

releve() { # nom
  local l=$O/$1.log
  echo "  « checksum mismatch » : $(grep -c 'checksum mismatch' "$l") ; « SECURITY ERROR » : $(grep -c 'SECURITY ERROR' "$l") ; « hash mismatch in fixed-output » : $(grep -c 'hash mismatch in fixed-output' "$l") ; « no such host » : $(grep -c 'no such host' "$l") ; « i/o timeout » : $(grep -c 'i/o timeout' "$l") ; « unreachable » : $(grep -c 'unreachable' "$l") ; « connection refused » : $(grep -c 'connection refused' "$l") ; lignes « building » : $(grep -c "building '/nix/store/" "$l")"
  sed 's/\x1b\[[0-9;]*m//g' "$l" | grep -o 'gs-\(env\|proxy\|sumdb\): .*' | awk '!vu[$0]++' | sed 's/^/  /'
  sed 's/\x1b\[[0-9;]*m//g' "$l" | grep -E 'verifying|downloaded:|go.sum:|SECURITY|dial tcp|lookup|timeout|unreachable|specified:|got:' | grep -v 'gs-' | awk '!vu[$0]++' | head -8 | court | cut -c1-300 | sed 's/^/    | /'
}
contenu() { # sortie
  local p=$1
  echo "  sortie $(echo "$p" | court) : $([ -e "$p" ] && echo présente || echo absente), $(nix path-info "$p" > /dev/null 2>&1 && echo valide || echo invalide) ; dériveur $(nix-store -q --deriver "$p" 2> /dev/null | court)"
  [ -e "$p" ] || return 0
  echo "    .ziphash du module : $(cat "$p/$MOD/@v/v0.3.1.ziphash" 2> /dev/null || echo absent) ; zip égal au zip altéré : $(cmp -s "$p/$MOD/@v/v0.3.1.zip" "$ALT/$MOD/@v/v0.3.1.zip" && echo oui || echo NON)"
}
echec() { # nom : essai à empreinte fausse qui doit échouer
  local e=$1 debut r got q; debut=$(date +%s)
  nix build -L --no-link "${DV[$e]}^*" > /dev/null 2> "$O/$e.log"; r=$?
  got=$(empreinte_obtenue "$O/$e.log"); echo "  code $r ; « got: » de Nix ${got:-absent} ; durée $(( $(date +%s) - debut )) s"
  releve "$e"
  q=$(fixe "$FAUX" "$e"); echo "  chemin demandé $(echo "$q" | court) : $([ -e "$q" ] && echo présent || echo absent), $(nix path-info "$q" > /dev/null 2>&1 && echo valide || echo invalide)"
}
accepte() { # nom : essai à empreinte X
  local e=$1 p r got
  p=$(nix build -L --no-link --print-out-paths "${DV[$e]}^*" 2> "$O/$e.log"); r=$?
  got=$(empreinte_obtenue "$O/$e.log")
  echo "  code $r ; $(echo "${p:-aucune sortie}" | court) ; « got: » de Nix ${got:-absent}$([ -n "$got" ] && echo " ; BRANCHE : go accepte, empreinte différente de X")"
  releve "$e"; contenu "$(fixe "$X" "$e")"
}

h "gd : URL explicite, nom qui ne se résout pas"; echec gd
h "gt : URL explicite, adresse de documentation"; echec gt
h "gln : ligne d'origine présente, zip altéré, GONOSUMDB"; echec gln
h "glv : ligne d'origine présente, zip altéré, GOPRIVATE et GONOPROXY=none"; echec glv
h "gn : ligne absente, zip altéré, GONOSUMDB, empreinte X, nom neuf"; accepte gn
h "gv : ligne absente, zip altéré, GOPRIVATE et GONOPROXY=none, empreinte X, nom neuf"; accepte gv
h "gpx : GP à travers le proxy de banc"
proxy_lancer "$O/proxy-gpx.log"
echec gpx
proxy_arreter
proxy_resume "$O/proxy-gpx.log"
echo "  hôtes des tunnels ouverts :"; grep ' OUVERT ' "$O/proxy-gpx.log" | awk '{print $3}' | sort | uniq -c | sed 's/^/    /'
h "fin"
