#!/usr/bin/env bash
# Bornes restantes, dixième passe, gomod (02/12/2026). Usage : n-gomod11.sh sec|lancer|gt
# Restes de la neuvième passe, sans privilège (recette n-gomod11.nix) :
#   - -mod=mod posé par un crochet du shell, sous attributs structurés (__structuredAttrs = true, comme peirates) :
#       GS0 : source de T1B, modules d'origine (ancienne sortie) : témoin apparié ;
#       GS1 : source de T1B, FOD de T1B (contenu altéré, reconstruite : sa sortie a été effacée le 02/12 à 09:48) ;
#   - nécessité, sous la forme du crochet, des deux conditions qui tiennent au consommateur :
#       GH2 : crochet, FOD de T1B, mais source d'origine (go.sum complet, ligne d'origine du module) ;
#       GH3 : source de T1B, FOD de T1B, sans crochet (même recette, sans -mod=mod) ;
#   - un fichier modifié plutôt qu'ajouté, et une voie qui produit un dossier vendor altéré :
#       GD2 : consommateur en mode vendor, dossier vendor de la FOD en mode vendor sous V0, oauth2adapt.go complété d'une
#             fonction init qui écrit une marque ; la sortie est lancée (traefik version) ;
#       GD3 : source d'origine avec ce même dossier en vendor/, vendorHash = null ; la sortie est lancée ;
#   - peirates elle-même (nixpkgs épinglé, FOD des modules substituée depuis cache.nixos.org, 54,7 Mio annoncés) :
#       PE0 : recette d'origine, plus postConfigure et postBuild d'observation (go.sum et go.mod avant et après) ;
#       PE1 : la même, preBuild vidé (sans -mod=mod) ;
#   - go get hors de Nix, proxy altéré d'abord (GOPROXY=file://<proxy altéré>,file://<ancienne sortie>, sans direct),
#     copie de la source d'origine avec le go.sum de GR, à travers proxy-journal.py :
#       GT2 : GOSUMDB=sum.golang.org (base de sommes consultée) ;
#       GT3 : GOSUMDB=sum.golang.org, GONOSUMDB=cloud.google.com/go/auth/oauth2adapt ;
#       GT4 : GOSUMDB=sum.golang.org, GOPRIVATE=cloud.google.com/go/auth/oauth2adapt, GONOPROXY=none (forme de GC3) ;
#     GOPRIVATE seul n'est pas lancé : le module quitterait le proxy pour un accès direct par le git du poste.
# Le go.sum de GR et le proxy altéré sont refaits par n-gosum4.sh en mode sec. Le mode sec ne construit rien ; il récupère
# (note du 02/12/2026, après la relecture indépendante : « 414 Kio » vient d'une orientation non journalisée ; aux
#  journaux, environ 0,4 Mio : 55,1 Mio annoncés pour la source et la FOD des modules (sec-1), 54,7 pour la FOD seule
#  (sec-2). Les dossiers gt2, gt3 et gt4 sous ~/.cache, lus par aucun script, ont été effacés le 02/12 à 10:54:06 UTC)
# seulement la source de peirates depuis cache.nixos.org (414 Kio annoncés), pour lire son go.mod et son go.sum, et ses
# nix build --dry-run interrogent le cache binaire. Le mode lancer construit GS0, GS1, GH2, GH3, GD2, GD3, PE0 et PE1,
# chacun sous une garde de 1800 s, avec --max-jobs 1 et --cores 6, puis joue GT2, GT3 et GT4. Le mode gt rejoue la
# préparation à sec puis GT2, GT3 et GT4 seuls. Seules comptent les lignes du journal de Nix préfixées par le nom de la
# dérivation sans version.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-gomod11; O=$T/sorties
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
PJ=18474; Q=http://127.0.0.1:$PJ
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
EX="import $D/n-gomod11.nix { vendorHash = \"$VH\"; x = \"$X\"; goSumGr = \"$GR\"; proxyAlt = \"$ALT\"; v0 = \"$V0\"; }"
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
DV[gs0]=$(ev 'consoCrochet { nom = "gs0"; modulesT1B = false; structures = true; }')
DV[gs1]=$(ev 'consoCrochet { nom = "gs1"; modulesT1B = true; structures = true; }')
DV[gh2]=$(ev 'consoCrochet { nom = "gh2"; modulesT1B = true; srcComplete = true; }')
DV[gh3]=$(ev 'consoCrochet { nom = "gh3"; modulesT1B = true; crochet = false; }')
DV[gd2]=$(ev 'consoVendor { nom = "gd2"; }')
DV[gd3]=$(ev 'consoSrcVendor { nom = "gd3"; }')
DV[pe0]=$(ev 'peirates { }')
DV[pe1]=$(ev 'peirates { sansMod = true; }')
DPO=$(ev peiratesOrigine); DFG=$(ev fodGd); DVM=$(ev vendorModifie); DSV=$(ev sourceVendor)
echo "  stderr de nix eval (lignes distinctes) :"; sort -u "$O/eval.err" | court | cut -c1-240 | sed 's/^/    | /'
for n in gs0 gs1 gh2 gh3 gd2 gd3 pe0 pe1; do [ -n "${DV[$n]}" ] || { echo "  $n : ÉVALUATION EN ÉCHEC"; exit 1; }; envj "${DV[$n]}" > "$O/$n.json"; done
envj "$DFG" > "$O/fodgd.json"; envj "$DVM" > "$O/vm.json"; envj "$DSV" > "$O/sv.json"; envj "$DPO" > "$O/peo.json"
PFG=$(nix-store -q --outputs "$DFG"); PVM=$(nix-store -q --outputs "$DVM"); PSV=$(nix-store -q --outputs "$DSV")
gm() { jq -r '(.structuredAttrs.goModules // .env.goModules) // "absente"' "$1"; }
sr() { jq -r '(.structuredAttrs.src // .env.src) // "absente"' "$1"; }
echo "  FOD de GD : $(echo "$DFG" | court) ; empreinte de sortie $(jq -r '.outputs.out.hash' "$O/fodgd.json") (égale à V0 : $([ "$(jq -r '.outputs.out.hash' "$O/fodgd.json")" = "$V0" ] && echo oui || echo NON)) ; sortie $(echo "$PFG" | court) : $(etat "$PFG")"
echo "  dossier vendor modifié : $(echo "$DVM" | court) ; FOD : $([ "$(jq -r '.env.outputHash // ""' "$O/vm.json")" = "" ] && echo non || echo OUI) ; sortie $(echo "$PVM" | court) : $(etat "$PVM")"
echo "  source avec vendor/ : $(echo "$DSV" | court) ; FOD : $([ "$(jq -r '.env.outputHash // ""' "$O/sv.json")" = "" ] && echo non || echo OUI) ; sortie $(echo "$PSV" | court) : $(etat "$PSV")"
for n in gs0 gs1 gh2 gh3; do
  echo "  $n : $(echo "${DV[$n]}" | court) ; attributs structurés : $(jq -r '.structuredAttrs != null' "$O/$n.json") ; clés qui diffèrent de la recette d'origine : $(diffenv "$O/base.json" "$O/$n.json" | cut -c1-200)"
  echo "    goModules : ancienne sortie $([ "$(gm "$O/$n.json")" = "$ANCIEN" ] && echo oui || echo non) ; sortie de T1B $([ "$(gm "$O/$n.json")" = "$P1B" ] && echo oui || echo non) ; src : de T1B $([ "$(sr "$O/$n.json")" = "$SGR" ] && echo oui || echo non), d'origine $([ "$(sr "$O/$n.json")" = "$SRCN" ] && echo oui || echo non) ; GOFLAGS de la dérivation « $(val "$O/$n.json" GOFLAGS) »"
  echo "    fin du preBuild : $(jq -r '(.structuredAttrs.preBuild // .env.preBuild)' "$O/$n.json" | grep -v '^\s*$' | tail -2 | tr '\n' '|' | court)"
done
echo "  GS0 et GS1 ne diffèrent que par : $(diffenv "$O/gs0.json" "$O/gs1.json")"
for n in gd2 gd3; do
  echo "  $n : $(echo "${DV[$n]}" | court) ; clés qui diffèrent de la recette d'origine : $(diffenv "$O/base.json" "$O/$n.json" | cut -c1-200)"
  echo "    goModules : dossier modifié $([ "$(gm "$O/$n.json")" = "$PVM" ] && echo oui || echo non), « $(gm "$O/$n.json" | court) » ; src : d'origine $([ "$(sr "$O/$n.json")" = "$SRCN" ] && echo oui || echo non), avec vendor/ $([ "$(sr "$O/$n.json")" = "$PSV" ] && echo oui || echo non) ; GOFLAGS « $(val "$O/$n.json" GOFLAGS) » ; proxyVendor « $(val "$O/$n.json" proxyVendor) » ; vendorHash « $(val "$O/$n.json" vendorHash) »"
done
echo "  peirates d'origine : $(echo "$DPO" | court) ; FOD des modules $(gm "$O/peo.json" | court)"
for n in pe0 pe1; do
  echo "  $n : $(echo "${DV[$n]}" | court) ; clés qui diffèrent de peirates d'origine : $(diffenv "$O/peo.json" "$O/$n.json") ; FOD des modules égale à celle d'origine (chemin de sortie) : $([ "$(gm "$O/$n.json")" = "$(gm "$O/peo.json")" ] && echo oui || echo NON) ; preBuild « $(jq -r '(.structuredAttrs.preBuild // .env.preBuild)' "$O/$n.json" | tr '\n' '|') »"
done
GMP=$(gm "$O/peo.json")
for n in gs0 gs1 gh2 gh3 gd2 gd3 pe0 pe1; do
  echo "  $n à sec : « $(nix build --dry-run "${DV[$n]}^*" 2>&1 | grep -A8 -E 'will be (built|fetched)' | court | tr '\n' ' ' | cut -c1-500) »"
done

h "peirates : source (récupérée depuis cache.nixos.org si absente), go.mod et go.sum"
PSRC=$(nix eval --raw "$NP#legacyPackages.x86_64-linux.peirates.src.outPath" 2>> "$O/eval.err")
echo "  source $(echo "$PSRC" | court) avant : $(etat "$PSRC")"
nix-store --realise "$PSRC" > /dev/null 2> "$O/pe-src.err"; echo "  nix-store --realise : code $? ; après : $(etat "$PSRC")"
if [ -f "$PSRC/go.mod" ]; then
  echo "  go.mod : $(wc -l < "$PSRC/go.mod") lignes ; directive go « $(awk '$1=="go"{print $2}' "$PSRC/go.mod") » ; toolchain « $(awk '$1=="toolchain"{print $2}' "$PSRC/go.mod") » ; replace : $(grep -c '^\s*replace\|=>' "$PSRC/go.mod") ; vendor/ : $([ -e "$PSRC/vendor" ] && echo PRÉSENT || echo absent)"
  # (corrigé le 02/12/2026 après le passage à sec n-gomod11-sec-1, où chaque grep de cette section échouait : la source de
  #  peirates n'a pas de go.sum ; il est relevé, puis lu comme un fichier vide)
  echo "  fichiers go.* à la racine : $(cd "$PSRC" && ls go.* 2> /dev/null | tr '\n' ' ') ; go.sum ailleurs dans la source : $(find "$PSRC" -name go.sum | wc -l)"
  PSUM=$PSRC/go.sum; [ -f "$PSUM" ] || PSUM=/dev/null
  echo "  go.sum : $([ -f "$PSRC/go.sum" ] && echo "$(wc -l < "$PSUM") lignes ; lignes h1 de zip $(grep -vc '/go.mod h1:' "$PSUM") ; lignes /go.mod $(grep -c '/go.mod h1:' "$PSUM")" || echo ABSENT)"
  awk '/^require \(/{b=1; next} b&&/^\)/{b=0; next} b{print $1, $2} /^require [^(]/{print $2, $3}' "$PSRC/go.mod" > "$O/pe-requis.txt"
  n=0; m=0; : > "$O/pe-sans-h1.txt"
  while read -r p v; do
    [ -n "$p" ] || continue; n=$((n + 1))
    grep -q "^$p $v h1:" "$PSUM" || { m=$((m + 1)); echo "$p $v" >> "$O/pe-sans-h1.txt"; }
  done < "$O/pe-requis.txt"
  echo "  modules requis au go.mod : $n ; sans ligne h1 de zip au go.sum : $m"
  head -10 "$O/pe-sans-h1.txt" | sed 's/^/    | /'
  m2=0; while read -r p v; do grep -q "^$p $v/go.mod h1:" "$PSUM" || m2=$((m2 + 1)); done < "$O/pe-requis.txt"
  echo "  sans ligne /go.mod au go.sum : $m2"
fi

h "GT2, GT3 et GT4 : préparation sans réseau"
for c in gt2 gt3 gt4; do
  d=$T/$c; mkdir -p "$d/home" "$d/gopath" "$d/gocache"
  cp -r "$SRCN" "$d/src"; chmod -R u+w "$d/src"; cp "$GR" "$d/src/go.sum"
  echo "  $c : go.mod égal à l'origine : $(cmp -s "$SRCN/go.mod" "$d/src/go.mod" && echo oui || echo NON) ; go.sum égal à GR : $(cmp -s "$GR" "$d/src/go.sum" && echo oui || echo NON) ; vendor : $([ -e "$d/src/vendor" ] && echo PRÉSENT || echo absent)"
done
GPX="file://$ALT,file://$ANCIEN"
declare -A GV
GV[gt2]="GOSUMDB=sum.golang.org"
GV[gt3]="GOSUMDB=sum.golang.org GONOSUMDB=$MOD"
GV[gt4]="GOSUMDB=sum.golang.org GOPRIVATE=$MOD GONOPROXY=none"
gtx() { # dossier variables commande…
  local d=$1 v=$2; shift 2
  # shellcheck disable=SC2086
  timeout 900 env -i HOME="$d/home" PATH="$GO/bin:/usr/bin:/bin" GOENV=off GOTOOLCHAIN=local GOPATH="$d/gopath" GOCACHE="$d/gocache" GOFLAGS=-modcacherw GOPROXY="$GPX" HTTPS_PROXY="$Q" https_proxy="$Q" HTTP_PROXY="$Q" http_proxy="$Q" $v "$@"
}
for c in gt2 gt3 gt4; do
  echo "  go env de $c :"; (cd "$T/$c/src" && gtx "$T/$c" "${GV[$c]}" go env GOPROXY GOSUMDB GONOSUMDB GOPRIVATE GONOPROXY GOFLAGS GOTOOLCHAIN 2>&1) | sed "s|$W|<cache>|g" | court | tr '\n' ' ' | sed 's/^/    /'; echo
done
echo "  proxy altéré : fichiers sous le module $(find "$ALT/$MOD" -type f 2> /dev/null | wc -l) ; base de sommes servie : altéré $([ -e "$ALT/sumdb" ] && echo OUI || echo non), ancienne sortie $([ -e "$ANCIEN/sumdb" ] && echo OUI || echo non)"
echo "  ports à l'écoute : $PJ $(ss -ltn | grep -c ":$PJ ")"
[ "$mode" = lancer ] || [ "$mode" = gt ] || { h "fin du mode sec"; exit 0; }

releve() { # cas préfixe
  echo "  lignes préfixées par $2 : $(prefixees "$1" "$2" | wc -l)"
  for m in 'gh-env:' 'pe-' 'missing go.sum entry' 'updates to go.mod needed' 'checksum mismatch' 'SECURITY ERROR' 'go: downloading' "$MOD" 'inconsistent vendoring' 'hash mismatch'; do printf '    « %s » : %s\n' "$m" "$(prefixees "$1" "$2" | grep -c -- "$m")"; done
  prefixees "$1" "$2" | grep -E 'gh-env|pe-|missing go.sum|updates to go.mod|verifying|downloaded:|go.sum:|SECURITY|inconsistent|go: downloading '"$MOD"'|error' | awk '!vu[$0]++' | head -16 | court | cut -c1-300 | sed 's/^/    | /'
}
construire() { # cas
  local s r debut
  s=$(nix-store -q --outputs "${DV[$1]}"); echo "  sortie attendue $(echo "$s" | court) : $(etat "$s")"
  debut=$(date +%s)
  timeout 1800 nix build -L --no-link --max-jobs 1 --cores 6 --print-out-paths "${DV[$1]}^*" > "$O/$1.out" 2> "$O/$1.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; durée $(( $(date +%s) - debut )) s ; lignes « building » : $(grep -c "building '/nix/store/" "$O/$1.log") ; dont T1B : $(grep -c "building '/nix/store/[a-z0-9]*-cdx-temoin-n-gosum-t1b-go-modules.drv'" "$O/$1.log") ; dont FOD de GD : $(grep -c "building '$DFG'" "$O/$1.log") ; dont dossier modifié : $(grep -c "building '$DVM'" "$O/$1.log") ; dont source avec vendor/ : $(grep -c "building '$DSV'" "$O/$1.log") ; « copying path » : $(grep -c "copying path '/nix/store/" "$O/$1.log")"
  grep -o "copying path '/nix/store/[^']*'" "$O/$1.log" | court | head -4 | sed 's/^/    | /'
  s=$(nix-store -q --outputs "${DV[$1]}"); echo "  sortie $(echo "$s" | court) : $(etat "$s")"
  for b in "$s"/bin/*; do
    [ -x "$b" ] || continue
    echo "  go version -m $(basename "$b") : lignes dep $("$GO/bin/go" version -m "$b" 2>&1 | grep -c $'^\tdep\t') ; dont avec h1 $("$GO/bin/go" version -m "$b" 2>&1 | grep $'^\tdep\t' | grep -c 'h1:') ; réglages :"
    "$GO/bin/go" version -m "$b" 2>&1 | grep -E $'^\t(build\t(-mod|GOFLAGS|-trimpath)|mod\t)|'"$MOD" | court | sed 's/^/    | /'
  done
}
lancer_marque() { # cas
  local s r; s=$(nix-store -q --outputs "${DV[$1]}")
  if [ -x "$s/bin/traefik" ]; then
    timeout 30 "$s/bin/traefik" version > "$O/$1-version.out" 2> "$O/$1-version.err"; r=$?
    echo "  traefik version : code $r ; lignes de la marque sur la sortie d'erreur : $(grep -c "$MARQUE" "$O/$1-version.err") ; sur la sortie : $(grep -c "$MARQUE" "$O/$1-version.out") ; première ligne de la sortie : $(head -1 "$O/$1-version.out")"
  fi
}
t1b_etat() { echo "  sortie de T1B $(echo "$P1B" | court) : $(etat "$P1B")$([ -e "$P1B" ] && echo " ; zip du module égal au zip altéré : $(cmp -s "$P1B/$MOD/@v/v0.3.1.zip" "$ALT/$MOD/@v/v0.3.1.zip" && echo oui || echo NON) ; .ziphash $(cat "$P1B/$MOD/@v/v0.3.1.ziphash" 2> /dev/null || echo absent)")"; }
if [ "$mode" = lancer ]; then
  for n in gs0 gs1 gh2 gh3; do
    h "$n : consommateur en proxyVendor$( [ "$n" = gh3 ] && echo ', sans crochet' || echo ', -mod=mod posé par un crochet du shell')$( [ "${n:0:2}" = gs ] && echo ', attributs structurés')"
    construire "$n"; releve "$n" "cdx-temoin-n-gomod11-$n"; t1b_etat
  done
  for n in gd2 gd3; do
    h "$n : $( [ "$n" = gd2 ] && echo 'consommateur en mode vendor, fichier existant modifié' || echo 'source avec vendor/, vendorHash = null')"
    construire "$n"; releve "$n" "cdx-temoin-n-gomod11-$n"
    echo "  FOD de GD $(echo "$PFG" | court) : $(etat "$PFG")"
    if [ -e "$PVM" ] && [ -e "$PFG" ]; then
      echo "  dossier modifié $(echo "$PVM" | court) : $(etat "$PVM") ; fichiers qui diffèrent de la FOD : $(diff -rq "$PFG" "$PVM" 2>&1 | sed "s|$PFG|FOD|g; s|$PVM|MOD|g" | tr '\n' ' ' | cut -c1-300) ; fichiers en plus : $(( $(find "$PVM" -type f | wc -l) - $(find "$PFG" -type f | wc -l) ))"
      echo "    oauth2adapt.go : $(stat -c %s "$PFG/$MOD/oauth2adapt.go") octets dans la FOD, $(stat -c %s "$PVM/$MOD/oauth2adapt.go") dans le dossier modifié ; lignes ajoutées : $(diff "$PFG/$MOD/oauth2adapt.go" "$PVM/$MOD/oauth2adapt.go" | grep -c '^>')"
      diff "$PFG/$MOD/oauth2adapt.go" "$PVM/$MOD/oauth2adapt.go" | grep '^>' | sed 's/^/    | /'
    fi
    [ "$n" = gd3 ] && [ -e "$PSV" ] && echo "  source avec vendor/ $(echo "$PSV" | court) : $(etat "$PSV") ; vendor/ égal au dossier modifié : $(diff -rq "$PSV/vendor" "$PVM" > /dev/null 2>&1 && echo oui || echo NON) ; reste égal à la source d'origine : $(diff -rq --exclude=vendor "$PSV" "$SRCN" > /dev/null 2>&1 && echo oui || echo NON)"
    lancer_marque "$n"
  done
  for n in pe0 pe1; do
    h "$n : peirates$( [ "$n" = pe1 ] && echo ', preBuild vidé (sans -mod=mod)' || echo ', recette d origine')"
    echo "  FOD des modules de peirates $(echo "$GMP" | court) avant : $(etat "$GMP")"
    construire "$n"; releve "$n" peirates
    echo "  FOD des modules de peirates après : $(etat "$GMP")"
  done
fi

for c in gt2 gt3 gt4; do
  h "$c : go get google.golang.org/api/internal@v0.316.0, hors de Nix, ${GV[$c]}, GOPROXY « $GPX »" | sed "s|$W|<cache>|g" | court
  LJ=$O/journal-$c.log; : > "$LJ"
  python3 -I "$D/proxy-journal.py" "$PJ" "$LJ" & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PJ " && break; sleep 0.1; done
  echo "  proxy journal : port $PJ à l'écoute : $(ss -ltn | grep -c ":$PJ ")"
  debut=$(date +%s)
  (cd "$T/$c/src" && gtx "$T/$c" "${GV[$c]}" go get -x google.golang.org/api/internal@v0.316.0) > "$O/$c.out" 2> "$O/$c.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; durée $(( $(date +%s) - debut )) s ; lignes de go : $(wc -l < "$O/$c.log")"
  sleep 0.5; kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null
  echo "  tunnels : $(grep -c ' OUVERT ' "$LJ") ; par cible : $(grep -o ' OUVERT [^ ]*' "$LJ" | awk '{print $2}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ') ; ports à l'écoute : $PJ $(ss -ltn | grep -c ":$PJ ")"
  echo "  « # get » : $(grep -c '^# get ' "$O/$c.log") ; dont http(s) : $(grep -c '^# get http' "$O/$c.log") ; « go: downloading » du module : $(grep -c "^go: downloading $MOD " "$O/$c.log") ; « checksum mismatch » : $(grep -c 'checksum mismatch' "$O/$c.log") ; « SECURITY ERROR » : $(grep -c 'SECURITY ERROR' "$O/$c.log")"
  grep -E '^# get https?://' "$O/$c.log" | sed -E 's/ \([0-9.]+m?s\)$//' | awk '!v[$0]++' | head -8 | cut -c1-200 | sed 's/^/    | /'
  grep -vE '^# get |^go: downloading |^(cd |git |/usr/bin/git)' "$O/$c.log" | sed "s|$W|<cache>|g" | court | head -12 | cut -c1-300 | sed 's/^/    | /'
  L=$(grep "^$MOD v0.3.1 h1:" "$T/$c/src/go.sum" | awk '{print $3}')
  echo "  go.sum après $c : égal au go.sum d'origine : $(cmp -s "$SRCN/go.sum" "$T/$c/src/go.sum" && echo oui || echo NON) ; égal à GR : $(cmp -s "$GR" "$T/$c/src/go.sum" && echo oui || echo NON) ; lignes ajoutées à GR : $(diff "$GR" "$T/$c/src/go.sum" | grep -c '^>') ; retirées : $(diff "$GR" "$T/$c/src/go.sum" | grep -c '^<')"
  echo "  ligne du module : ${L:-absente} ; égale à celle du go.sum d'origine : $([ "$L" = "$HORI" ] && echo oui || echo non) ; égale au h1 du zip altéré : $([ "$L" = "$HALT" ] && echo OUI || echo non)"
  echo "  go.mod après $c égal à l'origine : $(cmp -s "$SRCN/go.mod" "$T/$c/src/go.mod" && echo oui || echo NON) ; .ziphash du module au cache : $(cat "$T/$c/gopath/pkg/mod/cache/download/$MOD/@v/v0.3.1.ziphash" 2> /dev/null || echo absent) ; zip du module au cache : $([ -e "$T/$c/gopath/pkg/mod/cache/download/$MOD/@v/v0.3.1.zip" ] && echo présent || echo absent)"
done
h "fin"
