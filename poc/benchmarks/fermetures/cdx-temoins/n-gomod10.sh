#!/usr/bin/env bash
# Bornes restantes, neuvième passe, gomod (02/12/2026). Usage : n-gomod10.sh sec|lancer
# Trois restes de la huitième passe, sans privilège ni réseau (recette n-gomod10.nix) :
#   - -mod=mod posé par un crochet du shell, sous la forme de peirates, sur le consommateur de la recette de banc :
#       GH0 : source de T1B, modules d'origine (ancienne sortie) : témoin apparié ;
#       GH1 : source de T1B, FOD de T1B (contenu altéré, reconstruite : sa sortie a été effacée le 02/12 à 07:08) ;
#   - un consommateur en mode vendor d'un dossier vendor altéré (dérivation ordinaire, voir n-gomod10.nix) :
#       GD0 : dossier vendor de la FOD en mode vendor, sous V0 : témoin ;
#       GD1 : le même dossier, plus un fichier du paquet oauth2adapt dont init écrit une marque ; la sortie est lancée
#             (traefik version) pour relever la marque ;
#   - go get aux conditions de T1B, hors de Nix, dans une copie de la source d'origine avec le go.sum de GR, GOSUMDB=off,
#     GOPROXY en file:// seulement (sans direct), à travers proxy-journal.py pour relever qu'aucun tunnel ne s'ouvre :
#       GT0 : GOPROXY=file://<ancienne sortie> : témoin ;
#       GT1 : GOPROXY=file://<proxy altéré>,file://<ancienne sortie>, comme la FOD de T1B.
# Le go.sum de GR et le proxy altéré sont refaits par n-gosum4.sh en mode sec. Le mode sec n'a ni réseau ni construction.
# Le mode lancer construit GH0, GH1, GD0 et GD1, chacun sous une garde de 1800 s, avec --max-jobs 1 et --cores 6, puis
# joue GT0 et GT1. Seules comptent les lignes du journal de Nix préfixées par le nom de la dérivation sans version.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-gomod10; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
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
PJ=18471; Q=http://127.0.0.1:$PJ
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
EX="import $D/n-gomod10.nix { vendorHash = \"$VH\"; x = \"$X\"; goSumGr = \"$GR\"; proxyAlt = \"$ALT\"; v0 = \"$V0\"; }"
ev() { nix eval --impure --raw --expr "(($EX).$1).drvPath" 2>> "$O/eval.err"; }
envj() { nix derivation show "$1" | jq -S '.derivations | to_entries[0].value'; }
diffenv() { jq -rn --slurpfile a "$1" --slurpfile b "$2" '($a[0].structuredAttrs // $a[0].env) as $x | ($b[0].structuredAttrs // $b[0].env) as $y | [($x + $y) | keys[] | select($x[.] != $y[.])] | join(" ")'; }
val() { jq -r "(.structuredAttrs.$2 // .env.$2 // .structuredAttrs.env.$2) // \"absente\"" "$1" | court; }
etat() { if nix path-info "$1" > /dev/null 2>&1; then echo "$([ -e "$1" ] && echo présente || echo absente), valide"; else echo "$([ -e "$1" ] && echo présente || echo absente), invalide"; fi; }
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep "^$2> " | sed "s/^$2> //"; }

h "mode $mode ; X (journal $(basename "$J")) : $X ; V0 (GV3, journal $(basename "$JG")) : ${V0:-ABSENTE} ; vendorHash de X3' : $VH"
[ -n "$V0" ] || { echo "  ARRÊT : V0 absente"; exit 1; }
h "go.sum de GR et proxy altéré refaits par n-gosum4.sh sec"
bash "$D/n-gosum4.sh" sec > "$O/gosum4-sec.log" 2>&1; echo "  code $?"
grep -E 'GR : ligne|zip altéré : fichier|h1 du zip altéré' "$O/gosum4-sec.log" | court | cut -c1-220 | sed 's/^/  /'
HALT=$(grep -o 'h1 du zip altéré : h1:[^ ]*' "$O/gosum4-sec.log" | awk '{print $NF}')
HORI=$(grep "^$MOD v0.3.1 h1:" "$SRCN/go.sum" | awk '{print $3}')
echo "  h1 du zip altéré : $HALT ; ligne du module dans le go.sum d'origine : $HORI ; lignes du module dans le go.sum de GR : $(grep -c "^$MOD v0.3.1 h1:" "$GR")"

h "dérivations"
D1B=$(ev t1b); DB=$(ev base)
A1B=$(grep -o 'dérivation : /nix/store/[a-z0-9]*-cdx-temoin-n-gosum-t1b-go-modules.drv' "$J" | head -1 | awk '{print $3}')
echo "  T1B recalculée : $(echo "$D1B" | court) ; égale à celle du journal $(basename "$J") : $([ "$D1B" = "$A1B" ] && echo oui || echo NON)"
P1B=$(nix-store -q --outputs "$D1B"); echo "  sortie de T1B $(echo "$P1B" | court) : $(etat "$P1B")"
SGR=$(nix eval --impure --raw --expr "($EX).srcGr.outPath" 2>> "$O/eval.err")
echo "  source de T1B : $(echo "$SGR" | court) : $(etat "$SGR") ; go.sum égal à GR : $(cmp -s "$SGR/go.sum" "$GR" && echo oui || echo NON)"
envj "$DB" > "$O/base.json"
declare -A DV
DV[gh0]=$(ev 'consoCrochet { nom = "gh0"; modulesT1B = false; }')
DV[gh1]=$(ev 'consoCrochet { nom = "gh1"; modulesT1B = true; }')
DV[gd0]=$(ev 'consoVendor { nom = "gd0"; altere = false; }')
DV[gd1]=$(ev 'consoVendor { nom = "gd1"; altere = true; }')
DFG=$(ev fodGd); DVA=$(ev vendorAltere)
echo "  stderr de nix eval (lignes distinctes) :"; sort -u "$O/eval.err" | court | cut -c1-240 | sed 's/^/    | /'
for n in gh0 gh1 gd0 gd1; do [ -n "${DV[$n]}" ] || { echo "  $n : ÉVALUATION EN ÉCHEC"; exit 1; }; envj "${DV[$n]}" > "$O/$n.json"; done
envj "$DFG" > "$O/fodgd.json"; envj "$DVA" > "$O/va.json"
PFG=$(nix-store -q --outputs "$DFG"); PVA=$(nix-store -q --outputs "$DVA")
# (corrigé le 02/12/2026 après le passage à sec n-gomod10-sec-1, qui écrivait « égal à V0 : NON » : cette FOD a des
#  attributs structurés, sans env.outputHash ; l'empreinte se lit dans .outputs.out.hash)
echo "  FOD de GD : $(echo "$DFG" | court) ; nom $(jq -r .name "$O/fodgd.json") ; empreinte de sortie $(jq -r '.outputs.out.hash' "$O/fodgd.json") (égale à V0 : $([ "$(jq -r '.outputs.out.hash' "$O/fodgd.json")" = "$V0" ] && echo oui || echo NON)) ; GOPROXY « $(val "$O/fodgd.json" GOPROXY) » ; GOSUMDB « $(val "$O/fodgd.json" GOSUMDB) » ; sortie $(echo "$PFG" | court) : $(etat "$PFG")"
echo "  dossier vendor altéré : $(echo "$DVA" | court) ; FOD : $([ "$(jq -r '.env.outputHash // ""' "$O/va.json")" = "" ] && echo non || echo OUI) ; sortie $(echo "$PVA" | court) : $(etat "$PVA")"
for n in gh0 gh1; do
  echo "  $n : $(echo "${DV[$n]}" | court) ; clés d'env qui diffèrent de la recette d'origine : $(diffenv "$O/base.json" "$O/$n.json")"
  echo "    goModules $(val "$O/$n.json" goModules) (ancienne sortie : $([ "$(jq -r .env.goModules "$O/$n.json")" = "$ANCIEN" ] && echo oui || echo non) ; sortie de T1B : $([ "$(jq -r .env.goModules "$O/$n.json")" = "$P1B" ] && echo oui || echo non)) ; src égale à celle de T1B : $([ "$(jq -r .env.src "$O/$n.json")" = "$SGR" ] && echo oui || echo non) ; GOFLAGS de la dérivation « $(val "$O/$n.json" GOFLAGS) » ; GOFLAGS de la recette d'origine « $(val "$O/base.json" GOFLAGS) »"
  echo "    fin du preBuild : $(jq -r .env.preBuild "$O/$n.json" | grep -v '^\s*$' | tail -2 | tr '\n' '|' | court)"
done
for n in gd0 gd1; do
  echo "  $n : $(echo "${DV[$n]}" | court) ; clés d'env qui diffèrent de la recette d'origine : $(diffenv "$O/base.json" "$O/$n.json")"
  echo "    goModules : FOD de GD $([ "$(jq -r .env.goModules "$O/$n.json")" = "$PFG" ] && echo oui || echo non) ; dossier altéré $([ "$(jq -r .env.goModules "$O/$n.json")" = "$PVA" ] && echo oui || echo non) ; src d'origine : $([ "$(jq -r .env.src "$O/$n.json")" = "$SRCN" ] && echo oui || echo non) ; GOFLAGS « $(val "$O/$n.json" GOFLAGS) » ; proxyVendor « $(val "$O/$n.json" proxyVendor) »"
done
echo "  GD0 et GD1 ne diffèrent que par : $(diffenv "$O/gd0.json" "$O/gd1.json")"
for n in gh0 gh1 gd0 gd1; do
  echo "  $n à sec : « $(nix build --dry-run "${DV[$n]}^*" 2>&1 | grep -A8 -E 'will be (built|fetched)' | court | tr '\n' ' ' | cut -c1-500) »"
done

h "GT0 et GT1 : préparation sans réseau"
for c in gt0 gt1; do
  d=$T/$c; mkdir -p "$d/home" "$d/gopath" "$d/gocache"
  cp -r "$SRCN" "$d/src"; chmod -R u+w "$d/src"; cp "$GR" "$d/src/go.sum"
  echo "  $c : go.mod égal à l'origine : $(cmp -s "$SRCN/go.mod" "$d/src/go.mod" && echo oui || echo NON) ; go.sum égal à GR : $(cmp -s "$GR" "$d/src/go.sum" && echo oui || echo NON) ; vendor : $([ -e "$d/src/vendor" ] && echo PRÉSENT || echo absent)"
done
declare -A GP; GP[gt0]="file://$ANCIEN"; GP[gt1]="file://$ALT,file://$ANCIEN"
# (corrigé le 02/12/2026 après le journal de lancement n-gomod10-1 : « timeout 900 gtx … » échouait, code 127, « No such
#  file or directory », timeout ne pouvant lancer une fonction du shell ; GT0 et GT1 n'ont pas tourné. La garde passe dans
#  la fonction, et un mode « gt » rejoue la préparation à sec puis GT0 et GT1 seuls, sans reconstruire GH ni GD)
gtx() { # dossier proxy commande…
  timeout 900 env -i HOME="$1/home" PATH="$GO/bin:/usr/bin:/bin" GOENV=off GOTOOLCHAIN=local GOPATH="$1/gopath" GOCACHE="$1/gocache" GOFLAGS=-modcacherw GOSUMDB=off GOPROXY="$2" HTTPS_PROXY="$Q" https_proxy="$Q" HTTP_PROXY="$Q" http_proxy="$Q" "${@:3}"
}
for c in gt0 gt1; do
  echo "  go env de $c :"; (cd "$T/$c/src" && gtx "$T/$c" "${GP[$c]}" go env GOPROXY GOSUMDB GONOSUMDB GOPRIVATE GONOPROXY GOFLAGS GOTOOLCHAIN 2>&1) | sed "s|$W|<cache>|g" | court | sed 's/^/    /'
done
# (note du 02/12/2026, après la relecture indépendante : cette ligne a été réécrite après n-gomod10-sec-1 sans note ; elle
#  comptait mal les modules du proxy altéré)
echo "  proxy altéré : fichiers sous le module $(find "$ALT/$MOD" -type f 2> /dev/null | wc -l) ; modules servis (dossiers @v) : $(find "$ALT" -type d -name '@v' | sed "s|^$ALT/||; s|/@v$||" | tr '\n' ' ')"
echo "  ports à l'écoute : $PJ $(ss -ltn | grep -c ":$PJ ")"
[ "$mode" = lancer ] || [ "$mode" = gt ] || { h "fin du mode sec"; exit 0; }

releve() { # cas préfixe
  echo "  lignes préfixées par $2 : $(prefixees "$1" "$2" | wc -l)"
  for m in 'gh-env:' 'missing go.sum entry' 'checksum mismatch' 'SECURITY ERROR' 'go: downloading' "$MOD" 'inconsistent vendoring' 'hash mismatch'; do printf '    « %s » : %s\n' "$m" "$(prefixees "$1" "$2" | grep -c -- "$m")"; done
  prefixees "$1" "$2" | grep -E 'gh-env|missing go.sum|verifying|downloaded:|go.sum:|SECURITY|inconsistent|go: downloading '"$MOD"'|error' | awk '!vu[$0]++' | head -10 | court | cut -c1-300 | sed 's/^/    | /'
}
construire() { # cas
  s=$(nix-store -q --outputs "${DV[$1]}"); echo "  sortie attendue $(echo "$s" | court) : $(etat "$s")"
  debut=$(date +%s)
  timeout 1800 nix build -L --no-link --max-jobs 1 --cores 6 --print-out-paths "${DV[$1]}^*" > "$O/$1.out" 2> "$O/$1.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; durée $(( $(date +%s) - debut )) s ; lignes « building » : $(grep -c "building '/nix/store/" "$O/$1.log") ; dont T1B : $(grep -c "building '/nix/store/[a-z0-9]*-cdx-temoin-n-gosum-t1b-go-modules.drv'" "$O/$1.log") ; dont FOD de GD : $(grep -c "building '$DFG'" "$O/$1.log") ; dont dossier altéré : $(grep -c "building '$DVA'" "$O/$1.log")"
  s=$(nix-store -q --outputs "${DV[$1]}"); echo "  sortie $(echo "$s" | court) : $(etat "$s")"
  # (note du 02/12/2026, après la relecture indépendante : ce filtre prend gnostic-models par « -mod », et son motif de
  #  l'API, avec une espace, ne voit pas les lignes séparées par des tabulations ; les lignes dep et leurs empreintes sont
  #  relevées en entier par n-bornes10-lecture3-1, P9. Le filtre est laissé tel quel, le journal n-gomod10-1 en dépend)
  if [ -x "$s/bin/traefik" ]; then
    echo "  go version -m (lignes du module, de l'API, mode et GOFLAGS) :"
    "$GO/bin/go" version -m "$s/bin/traefik" 2>&1 | grep -E "$MOD|google.golang.org/api |-mod|GOFLAGS|^\s+mod" | court | sed 's/^/    | /'
  fi
}
[ "$mode" = gt ] && GHGD="" || GHGD="gh0 gh1"
for n in $GHGD; do
  h "$n : consommateur, -mod=mod posé par un crochet du shell"
  construire "$n"; releve "$n" "cdx-temoin-n-gomod10-$n"
  echo "  sortie de T1B $(echo "$P1B" | court) : $(etat "$P1B")$([ -e "$P1B" ] && echo " ; zip du module égal au zip altéré : $(cmp -s "$P1B/$MOD/@v/v0.3.1.zip" "$ALT/$MOD/@v/v0.3.1.zip" && echo oui || echo NON) ; .ziphash $(cat "$P1B/$MOD/@v/v0.3.1.ziphash" 2> /dev/null || echo absent)")"
done
[ "$mode" = gt ] && GHGD="" || GHGD="gd0 gd1"
for n in $GHGD; do
  h "$n : consommateur en mode vendor"
  construire "$n"; releve "$n" "cdx-temoin-n-gomod10-$n"
  echo "  FOD de GD $(echo "$PFG" | court) : $(etat "$PFG")$([ -e "$PFG" ] && echo " ; modules.txt : $(grep -c '^# ' "$PFG/modules.txt") modules ; fichier de la marque : $(ls "$PFG/$MOD"/zz_cdx_temoin.go 2> /dev/null | wc -l)")"
  echo "  dossier altéré $(echo "$PVA" | court) : $(etat "$PVA")$([ -e "$PVA" ] && echo " ; fichier de la marque : $(ls "$PVA/$MOD"/zz_cdx_temoin.go 2> /dev/null | wc -l) ; paquet $(grep -m1 '^package ' "$PVA/$MOD/zz_cdx_temoin.go" 2> /dev/null | awk '{print $2}') ; autres fichiers égaux à la FOD : $(diff -rq --exclude=zz_cdx_temoin.go "$PFG" "$PVA" > /dev/null 2>&1 && echo oui || echo NON)")"
  s=$(nix-store -q --outputs "${DV[$n]}")
  if [ -x "$s/bin/traefik" ]; then
    timeout 30 "$s/bin/traefik" version > "$O/$n-version.out" 2> "$O/$n-version.err"; r=$?
    echo "  traefik version : code $r ; lignes de la marque sur la sortie d'erreur : $(grep -c "$MARQUE" "$O/$n-version.err") ; sur la sortie : $(grep -c "$MARQUE" "$O/$n-version.out") ; première ligne de la sortie : $(head -1 "$O/$n-version.out")"
  fi
done

for c in gt0 gt1; do
  h "$c : go get google.golang.org/api/internal@v0.316.0, hors de Nix, GOSUMDB=off, GOPROXY « ${GP[$c]} »" | sed "s|$W|<cache>|g" | court
  LJ=$O/journal-$c.log; : > "$LJ"
  python3 -I "$D/proxy-journal.py" "$PJ" "$LJ" & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PJ " && break; sleep 0.1; done
  echo "  proxy journal : port $PJ à l'écoute : $(ss -ltn | grep -c ":$PJ ")"
  debut=$(date +%s)
  (cd "$T/$c/src" && gtx "$T/$c" "${GP[$c]}" go get -x google.golang.org/api/internal@v0.316.0) > "$O/$c.out" 2> "$O/$c.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; durée $(( $(date +%s) - debut )) s ; lignes de go : $(wc -l < "$O/$c.log")"
  sleep 0.5; kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null
  echo "  tunnels : $(grep -c ' OUVERT ' "$LJ") ; ports à l'écoute : $PJ $(ss -ltn | grep -c ":$PJ ")"
  echo "  « # get » : $(grep -c '^# get ' "$O/$c.log") ; dont http(s) : $(grep -c '^# get http' "$O/$c.log") ; « go: downloading » du module : $(grep -c "^go: downloading $MOD " "$O/$c.log")"
  grep -vE '^# get |^go: downloading |^(cd |git |/usr/bin/git)' "$O/$c.log" | sed "s|$W|<cache>|g" | court | head -10 | cut -c1-300 | sed 's/^/    | /'
  L=$(grep "^$MOD v0.3.1 h1:" "$T/$c/src/go.sum" | awk '{print $3}')
  echo "  go.sum après $c : égal au go.sum d'origine : $(cmp -s "$SRCN/go.sum" "$T/$c/src/go.sum" && echo oui || echo NON) ; lignes ajoutées à GR : $(diff "$GR" "$T/$c/src/go.sum" | grep -c '^>') ; retirées : $(diff "$GR" "$T/$c/src/go.sum" | grep -c '^<')"
  echo "  ligne du module : ${L:-absente} ; égale à celle du go.sum d'origine : $([ "$L" = "$HORI" ] && echo oui || echo non) ; égale au h1 du zip altéré : $([ "$L" = "$HALT" ] && echo OUI || echo non)"
  echo "  go.mod après $c égal à l'origine : $(cmp -s "$SRCN/go.mod" "$T/$c/src/go.mod" && echo oui || echo NON) ; .ziphash du module au cache : $(cat "$T/$c/gopath/pkg/mod/cache/download/$MOD/@v/v0.3.1.ziphash" 2> /dev/null || echo absent)"
done
h "fin"
