#!/usr/bin/env bash
# Bornes restantes, huitième passe, gomod (01/12/2026). Usage : n-gomod9.sh sec|lancer
# Trois restes de la septième passe, sans privilège :
#   - le mode vendor (proxyVendor = false) : la FOD fait go mod vendor, que go 1.27.4 lance en -mod=readonly (init.go,
#     l. 1586 à 1588 ; lecture M2 de n-bornes9-lecture-2) ;
#       GV3 : témoin, source d'origine, modules d'origine (file:// sur l'ancienne sortie), GOSUMDB=off, empreinte fausse ;
#       GV0 : voie de T1B : source de T1B (go.sum sans la ligne du zip), proxy altéré d'abord, GOSUMDB=off, empreinte fausse ;
#       GV2 : source d'origine (go.sum avec la ligne), proxy altéré d'abord, GOSUMDB=off, empreinte fausse ;
#   - une recette dont GOFLAGS porte -mod=mod (module.nix la laisse passer avec un avertissement, l. 243 et 244), en
#     proxyVendor, consommateur de la FOD :
#     (corrigé le 01/12/2026 après le passage à sec n-gomod9-sec-1 : l'argument GOFLAGS fait échouer l'évaluation, voir
#      n-gomod9.nix ; GE1 et GE2 sont des témoins d'évaluation, sans construction, et GM0 à GM2 reçoivent -mod=mod par
#      overrideAttrs de env.GOFLAGS)
#       GE1 : recette avec l'argument GOFLAGS = [ "-mod=mod" ] ; GE2 : recette avec env.GOFLAGS = "-mod=mod" ;
#       GM0 : source de T1B, modules d'origine (ancienne sortie) : témoin apparié ;
#       GM1 : source de T1B, FOD de T1B (contenu altéré) ;
#       GM2 : source d'origine, FOD de T1B ;
#     sur un binaire produit, go version -m relève l'empreinte du module écrite par go (load/pkg.go, l. 2391 et 2392 :
#     le .ziphash du cache de modules, lecture M3) ;
#   - la commande que go propose (« go get google.golang.org/api/internal@v0.316.0 »), jouée hors de Nix dans une copie de
#     la source de T1B, avec la configuration par défaut de go (GOENV=off, GOPROXY et GOSUMDB par défaut, HOME de banc),
#     à travers proxy-journal.py, TLS de bout en bout (GG) ;
#   - le lien entre une redirection de proxy.golang.org et une connexion vers storage.googleapis.com : go mod download du
#     module google.golang.org/api@v0.316.0, hors module, à travers proxy-mitm.py (MITM_REDIR=1, sans altération), go
#     faisant confiance au seul certificat de banc par SSL_CERT_FILE (GL). Témoin T9 avant GL : curl à travers le même proxy.
#   (GG et GL séparés le 01/12/2026, avant tout lancement : un go get de paquet interroge aussi comme modules les préfixes
#    de son chemin, et un « non trouvé » de proxy.golang.org renvoie go vers « direct », vers des hôtes que le certificat
#    de banc ne couvre pas ; go mod download d'un chemin de module n'a pas de candidats)
# Le go.sum de GR et le proxy altéré sont refaits par n-gosum4.sh en mode sec. Le mode sec n'a ni réseau ni construction.
# Le mode lancer construit GV3, GV0, GV2, GM0, GM1 et GM2, chacun sous une garde de 1800 s, avec --max-jobs 1 et --cores 6,
# puis joue T9, GL et GG. Seules comptent les lignes du journal de Nix préfixées par le nom de la dérivation sans version.
# Le certificat de banc et sa clé sont faits par openssl sous ~/.cache (dossier 700, clé 600), jamais écrits au journal ni
# dans git, et effacés en fin de script (heure au journal).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-gomod9; O=$T/sorties; C=$T/certificat; GGD=$T/gg; GLD=$T/gl
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$C" "$GGD" "$GLD"; chmod 700 "$C"
J=$F/resultats/cdx-temoin-n-gosum4-1.log
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
SRCN=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
GO=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
X=$(grep -o '« got: » de Nix sha256-[^ ]*' "$J" | head -1 | awk '{print $6}')
GR=$W/n-gosum4/go.sum-gr; ALT=$W/n-gosum4/proxy-altere
MOD=cloud.google.com/go/auth/oauth2adapt
API=google.golang.org/api/@v/v0.316.0.zip
PM=18466; P=http://127.0.0.1:$PM; PJ=18467; Q=http://127.0.0.1:$PJ
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
EX="import $D/n-gomod9.nix { vendorHash = \"$VH\"; x = \"$X\"; goSumGr = \"$GR\"; proxyAlt = \"$ALT\"; }"
ev() { nix eval --impure --raw --expr "(($EX).$1).drvPath" 2>> "$O/eval.err"; }
envj() { nix derivation show "$1" | jq -S '.derivations | to_entries[0].value'; }
diffenv() { jq -rn --slurpfile a "$1" --slurpfile b "$2" '($a[0].structuredAttrs // $a[0].env) as $x | ($b[0].structuredAttrs // $b[0].env) as $y | [($x + $y) | keys[] | select($x[.] != $y[.])] | join(" ")'; }
val() { jq -r "(.structuredAttrs.$2 // .env.$2 // .structuredAttrs.env.$2) // \"absente\"" "$1" | court; }
etat() { if nix path-info "$1" > /dev/null 2>&1; then echo "$([ -e "$1" ] && echo présente || echo absente), valide"; else echo "$([ -e "$1" ] && echo présente || echo absente), invalide"; fi; }
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep "^$2> " | sed "s/^$2> //"; }

h "mode $mode ; X, « got: » de T0 (journal $(basename "$J")) : $X ; vendorHash de X3' : $VH"
h "go.sum de GR et proxy altéré refaits par n-gosum4.sh sec"
bash "$D/n-gosum4.sh" sec > "$O/gosum4-sec.log" 2>&1; echo "  code $?"
grep -E 'GR : ligne|zip altéré : fichier|h1 du zip altéré' "$O/gosum4-sec.log" | court | cut -c1-220 | sed 's/^/  /'
echo "  go.sum de GR : $([ -f "$GR" ] && echo présent || echo ABSENT) ; lignes du module dans go.sum de GR : $(grep -c "^$MOD " "$GR") ; dans go.sum d'origine : $(grep -c "^$MOD " "$SRCN/go.sum")"
echo "  ligne retirée par GR (diff du go.sum d'origine et de GR) : $(diff "$SRCN/go.sum" "$GR" | grep '^<' | sed 's/^< //')"

h "dérivations"
D1B=$(ev t1b); DB=$(ev base)
A1B=$(grep -o 'dérivation : /nix/store/[a-z0-9]*-cdx-temoin-n-gosum-t1b-go-modules.drv' "$J" | head -1 | awk '{print $3}')
echo "  T1B recalculée : $(echo "$D1B" | court) ; égale à celle du journal : $([ "$D1B" = "$A1B" ] && echo oui || echo NON)"
P1B=$(nix-store -q --outputs "$D1B"); echo "  sortie de T1B $(echo "$P1B" | court) : $(etat "$P1B")"
echo "  recette d'origine : $(echo "$DB" | court) ; goModules de la recette d'origine : $(nix-store -q --outputs "$(envj "$DB" | jq -r .env.goModules | sed 's/$//')" 2> /dev/null | court)"
SGR=$(nix eval --impure --raw --expr "($EX).srcGr.outPath" 2>> "$O/eval.err")
echo "  source de T1B : $(echo "$SGR" | court) : $(etat "$SGR") ; go.sum égal à GR : $(cmp -s "$SGR/go.sum" "$GR" && echo oui || echo NON)"
envj "$DB" > "$O/base.json"; envj "$D1B" > "$O/t1b.json"
declare -A DV
DV[gv3]=$(ev 'fodVendor { nom = "gv3"; sourceGr = false; alterne = false; envSup = { GOSUMDB = "off"; }; vendorHash = "'"$FAUX"'"; }')
DV[gv0]=$(ev 'fodVendor { nom = "gv0"; sourceGr = true; alterne = true; envSup = { GOSUMDB = "off"; }; vendorHash = "'"$FAUX"'"; }')
DV[gv2]=$(ev 'fodVendor { nom = "gv2"; sourceGr = false; alterne = true; envSup = { GOSUMDB = "off"; }; vendorHash = "'"$FAUX"'"; }')
DV[gm0]=$(ev 'consoMod { nom = "gm0"; sourceGr = true; modulesT1B = false; }')
DV[gm1]=$(ev 'consoMod { nom = "gm1"; sourceGr = true; modulesT1B = true; }')
DV[gm2]=$(ev 'consoMod { nom = "gm2"; sourceGr = false; modulesT1B = true; }')
echo "  stderr de nix eval (lignes distinctes) :"
sort -u "$O/eval.err" | court | cut -c1-240 | sed 's/^/    | /'
h "GE1, GE2 : témoins d'évaluation de GOFLAGS (sans construction)"
nix eval --impure --raw --expr "(($EX).ge1).drvPath" > "$O/ge1.out" 2> "$O/ge1.err"; r=$?
echo "  GE1 (argument GOFLAGS = [ \"-mod=mod\" ]) : code $r ; drvPath « $(court < "$O/ge1.out") » ; « cannot contain any attributes passed to derivation » : $(grep -c 'cannot contain any attributes passed to derivation' "$O/ge1.err") ; avertissement « use proxyVendor » : $(grep -c 'use .proxyVendor. to control' "$O/ge1.err")"
grep -E 'GOFLAGS: in|^error:|evaluation warning' "$O/ge1.err" | sed 's/^ *//' | court | sed 's/^/    | /'
nix eval --impure --raw --expr "(($EX).ge2).drvPath" > "$O/ge2.out" 2> "$O/ge2.err"; r=$?
G2=$(cat "$O/ge2.out")
echo "  GE2 (env.GOFLAGS = \"-mod=mod\" dans la recette) : code $r ; $(echo "$G2" | court) ; GOFLAGS de la dérivation « $([ -n "$G2" ] && envj "$G2" | jq -r '.env.GOFLAGS // "absente"') » ; stderr : $(grep -c . "$O/ge2.err") ligne(s)"
NPK=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source/pkgs
echo "  fichiers .nix de pkgs (nixpkgs épinglé) avec « GOFLAGS = [ » : $(grep -Rl --include='*.nix' 'GOFLAGS = \[' "$NPK" | wc -l) ; avec « GOFLAGS = » hors build-support/go : $(grep -Rl --include='*.nix' 'GOFLAGS =' "$NPK" | grep -vc '/build-support/go/')"
for n in gv3 gv0 gv2; do
  [ -n "${DV[$n]}" ] || { echo "  $n : ÉVALUATION EN ÉCHEC"; continue; }
  envj "${DV[$n]}" > "$O/$n.json"
  echo "  $n : $(echo "${DV[$n]}" | court) ; nom $(jq -r .name "$O/$n.json") ; FOD : outputHash $(val "$O/$n.json" outputHash | cut -c1-16)… ; GOPROXY « $(val "$O/$n.json" GOPROXY) » ; GOSUMDB « $(val "$O/$n.json" GOSUMDB) » ; GOFLAGS « $(val "$O/$n.json" GOFLAGS) »"
  echo "    src égale à celle de T1B : $([ "$(val "$O/$n.json" src)" = "$(val "$O/t1b.json" src)" ] && echo oui || echo non) ; à celle d'origine : $([ "$(val "$O/$n.json" src)" = "$(echo "$SRCN" | court)" ] && echo oui || echo non) ; phase de construction : $(jq -r '(.structuredAttrs.buildPhase // .env.buildPhase)' "$O/$n.json" | grep -o 'go mod [a-z]*' | sort -u | tr '\n' ' ')"
done
for n in gm0 gm1 gm2; do
  [ -n "${DV[$n]}" ] || { echo "  $n : ÉVALUATION EN ÉCHEC"; continue; }
  envj "${DV[$n]}" > "$O/$n.json"
  echo "  $n : $(echo "${DV[$n]}" | court) ; clés d'env qui diffèrent de la recette d'origine : $(diffenv "$O/base.json" "$O/$n.json")"
  echo "    goModules $(val "$O/$n.json" goModules) (ancienne sortie : $([ "$(jq -r .env.goModules "$O/$n.json")" = "$ANCIEN" ] && echo oui || echo non) ; sortie de T1B : $([ "$(jq -r .env.goModules "$O/$n.json")" = "$P1B" ] && echo oui || echo non)) ; src égale à celle de T1B : $([ "$(jq -r .env.src "$O/$n.json")" = "$SGR" ] && echo oui || echo non) ; à celle d'origine : $([ "$(jq -r .env.src "$O/$n.json")" = "$SRCN" ] && echo oui || echo non) ; GOFLAGS « $(val "$O/$n.json" GOFLAGS) »"
done
for n in gv3 gv0 gv2 gm0 gm1 gm2; do
  [ -n "${DV[$n]}" ] || continue
  echo "  $n à sec : « $(nix build --dry-run "${DV[$n]}^*" 2>&1 | grep -A6 -E 'will be (built|fetched)' | court | tr '\n' ' ' | cut -c1-400) »"
done

h "GG et GL : préparation sans réseau"
cp -r "$SRCN" "$GGD/src"; chmod -R u+w "$GGD/src"; cp "$GR" "$GGD/src/go.sum"; mkdir -p "$GGD/home" "$GGD/gopath" "$GGD/gocache"
echo "  copie de la source d'origine : go.mod égal : $(cmp -s "$SRCN/go.mod" "$GGD/src/go.mod" && echo oui || echo NON) ; go.sum égal à GR : $(cmp -s "$GR" "$GGD/src/go.sum" && echo oui || echo NON) ; dossier vendor : $([ -e "$GGD/src/vendor" ] && echo PRÉSENT || echo absent) ; go.work : $([ -e "$GGD/src/go.work" ] && echo PRÉSENT || echo absent)"
AZ=$ANCIEN/$API
echo "  zip de l'API dans l'ancienne sortie : $(stat -c %s "$AZ") octets ; sha512 $(sha512sum "$AZ" | cut -c1-16)…"
gox() { env -i HOME="$GGD/home" PATH="$GO/bin:/usr/bin:/bin" GOENV=off GOTOOLCHAIN=local GOPATH="$GGD/gopath" GOCACHE="$GGD/gocache" GOFLAGS=-modcacherw "$@"; }
echo "  go env de GG (sans réseau) :"
(cd "$GGD/src" && gox go env GOPROXY GOSUMDB GONOSUMDB GOPRIVATE GONOPROXY GOINSECURE GOFLAGS GOMODCACHE GOTOOLCHAIN GOWORK GOVERSION 2>&1) | sed "s|$GGD|<gg>|; s/^/    /"
[ "$mode" = lancer ] || { h "fin du mode sec"; chmod -R u+w "$T"; rm -rf "$C"; exit 0; }

releve() { # cas préfixe
  echo "  lignes préfixées par $2 : $(prefixees "$1" "$2" | wc -l)"
  for m in 'missing go.sum entry' 'checksum mismatch' 'SECURITY ERROR' 'downloaded:' 'go: downloading' "$MOD" 'hash mismatch' 'got:'; do printf '    « %s » : %s\n' "$m" "$(prefixees "$1" "$2" | grep -c -- "$m")"; done
  prefixees "$1" "$2" | grep -E 'gs-env|missing go.sum|verifying|downloaded:|go.sum:|SECURITY|imported by|go: downloading '"$MOD"'|error|to add' | awk '!vu[$0]++' | head -12 | court | cut -c1-300 | sed 's/^/    | /'
  echo "  « got: » au journal (y compris la fin répétée par Nix) : $(grep -o 'got: *sha256-[A-Za-z0-9+/=]*' "$O/$1.log" | awk '{print $2}' | sort -u | tr '\n' ' ')"
}
construire() { # cas
  s=$(nix-store -q --outputs "${DV[$1]}"); echo "  sortie attendue $(echo "$s" | court) : $(etat "$s")"
  debut=$(date +%s)
  timeout 1800 nix build -L --no-link --max-jobs 1 --cores 6 --print-out-paths "${DV[$1]}^*" > "$O/$1.out" 2> "$O/$1.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; durée $(( $(date +%s) - debut )) s ; lignes « building » : $(grep -c "building '/nix/store/" "$O/$1.log") ; dont T1B : $(grep -c "building '/nix/store/[a-z0-9]*-cdx-temoin-n-gosum-t1b-go-modules.drv'" "$O/$1.log")"
}
for n in gv3 gv0 gv2; do
  h "$n : construction de la FOD en mode vendor"
  construire "$n"
  releve "$n" "cdx-temoin-n-gomod9-$n"
  g=$(grep -o 'got: *sha256-[A-Za-z0-9+/=]*' "$O/$n.log" | awk '{print $2}' | tail -1)
  if [ -n "$g" ]; then
    c=$(nix-store --print-fixed-path --recursive sha256 "$g" "$(jq -r .name "$O/$n.json")" 2> /dev/null)
    echo "  copie sous « got: » $(echo "$c" | court) : $(etat "$c")$([ -e "$c" ] && echo " ; modules.txt : $(grep -c '^# ' "$c/modules.txt") modules ; fichier altéré du module présent : $(grep -rl 'cdx-temoin : contenu altere' "$c/$MOD" 2> /dev/null | wc -l) ; dossier du module : $([ -d "$c/$MOD" ] && echo présent || echo absent)")"
    echo "$c" > "$O/$n.copie"
  fi
done
for n in gm0 gm1 gm2; do
  h "$n : construction du consommateur (GOFLAGS -mod=mod)"
  construire "$n"
  releve "$n" "cdx-temoin-n-gomod9-$n"
  s=$(nix-store -q --outputs "${DV[$n]}")
  echo "  sortie $(echo "$s" | court) : $(etat "$s")"
  if [ -x "$s/bin/traefik" ]; then
    echo "  go version -m (lignes du module, de l'API et réglages -mod, GOFLAGS) :"
    "$GO/bin/go" version -m "$s/bin/traefik" 2>&1 | grep -E "$MOD|google.golang.org/api |-mod|GOFLAGS|^\s+path|^\s+mod" | court | sed 's/^/    | /'
  fi
  echo "  sortie de T1B $(echo "$P1B" | court) : $(etat "$P1B")$([ -e "$P1B" ] && echo " ; zip du module égal au zip altéré : $(cmp -s "$P1B/$MOD/@v/v0.3.1.zip" "$ALT/$MOD/@v/v0.3.1.zip" && echo oui || echo NON) ; .ziphash $(cat "$P1B/$MOD/@v/v0.3.1.ziphash" 2> /dev/null || echo absent)")"
done

h "T9 : témoin réseau, curl à travers proxy-mitm.py"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$C/bon-cle.pem" -out "$C/bon.pem" -days 2 \
  -subj "/CN=banc-mitm-fermetures" -addext "subjectAltName=DNS:proxy.golang.org,DNS:sum.golang.org,DNS:storage.googleapis.com" > "$O/openssl.out" 2>&1
echo "  certificat de banc : openssl code $? ; $(openssl x509 -in "$C/bon.pem" -noout -ext subjectAltName 2>&1 | tail -1 | sed 's/^ *//') ; clé : droits $(stat -c %a "$C/bon-cle.pem") ; dossier : droits $(stat -c %a "$C")"
LM=$O/mitm-gl.log; : > "$LM"
MITM_REDIR=1 python3 -I "$D/proxy-mitm.py" "$PM" "$LM" "$C/bon.pem" "$C/bon-cle.pem" & PID=$!
for _ in $(seq 1 50); do ss -ltn | grep -q ":$PM " && break; sleep 0.1; done
echo "  proxy à terminaison TLS, MITM_REDIR=1, sans altération : port $PM à l'écoute : $(ss -ltn | grep -c ":$PM ")"
code=$(curl -sS -o "$O/t9.info" -w '%{http_code}' --cacert "$C/bon.pem" -x "$P" "https://proxy.golang.org/google.golang.org/api/@v/v0.316.0.info" 2> "$O/t9.err")
echo "  curl : HTTP $code ; erreur « $(head -c 200 "$O/t9.err") » ; corps : $(head -c 120 "$O/t9.info")"
sleep 0.5; echo "  journal du proxy :"; sed 's/ sha1 .*//' "$LM" | sed 's/^/    | /'
OK9=$([ "$code" = 200 ] && grep -q "REQ GET proxy.golang.org /google.golang.org/api/@v/v0.316.0.info" "$LM" && echo oui || echo non)
echo "  T9 conforme (200 et requête relevée par le proxy) : $OK9"

if [ "$OK9" = oui ]; then
  h "GL : go mod download google.golang.org/api@v0.316.0, hors de Nix, hors module, à travers proxy-mitm.py"
  echo "--- après T9 ---" >> "$LM"
  mkdir -p "$GLD/vide" "$GLD/home" "$GLD/gopath" "$GLD/gocache"
  debut=$(date +%s)
  (cd "$GLD/vide" && timeout 900 env -i HOME="$GLD/home" PATH="$GO/bin:/usr/bin:/bin" GOENV=off GOTOOLCHAIN=local GOPATH="$GLD/gopath" GOCACHE="$GLD/gocache" GOFLAGS=-modcacherw HTTPS_PROXY="$P" https_proxy="$P" SSL_CERT_FILE="$C/bon.pem" go mod download -x -json google.golang.org/api@v0.316.0) > "$O/gl.json" 2> "$O/gl.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; durée $(( $(date +%s) - debut )) s ; lignes de go : $(wc -l < "$O/gl.log")"
  echo "  JSON : Error « $(jq -r '.Error // "aucune"' "$O/gl.json" 2> /dev/null) » ; Sum $(jq -r '.Sum // "absente"' "$O/gl.json" 2> /dev/null) ; ligne de go.sum d'origine : $(grep '^google.golang.org/api v0.316.0 h1:' "$SRCN/go.sum" | awk '{print $3}')"
  echo "  « # get » : $(grep -c '^# get ' "$O/gl.log") ; par issue : $(grep -o '^# get .*: [0-9]* [A-Za-z ]*' "$O/gl.log" | sed -E 's/.*: ([0-9]+ [A-Za-z ]+)$/\1/' | sort | uniq -c | awk '{c=$1; $1=""; print substr($0,2) " " c}' | tr '\n' ';')"
  grep '^# get ' "$O/gl.log" | sed -E 's/ \([0-9.]+m?s\)$//' | court | cut -c1-200 | sed 's/^/    | /'
  awk '/--- après T9 ---/{x=1;next} x' "$LM" > "$O/mitm-gl-seul.log"
  echo "  proxy : CONNECT par cible : $(grep -o ' CONNECT [^ ]*' "$O/mitm-gl-seul.log" | awk '{print $2}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"
  echo "  proxy : RÉP par statut : $(grep -o ' RÉP .* statut [0-9]*' "$O/mitm-gl-seul.log" | awk '{print $NF}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"
  for m in TLS-CLIENT-ÉCHEC RUPTURE ÉCHEC REFUS ERREUR ALTÉRÉ; do printf '    « %s » : %s\n' "$m" "$(grep -c " $m " "$O/mitm-gl-seul.log")"; done
  echo "  proxy : requêtes et réponses (sans empreintes) :"
  grep -E ' (REQ|RÉP|REDIR) ' "$O/mitm-gl-seul.log" | sed 's/ sha1 .*//' | cut -d' ' -f2- | sed -E 's|(storage.googleapis.com )/[^ ]*|\1<chemin>|' | cut -c1-200 | sed 's/^/    | /'
  H=$(sha512sum "$ANCIEN/$API" | cut -d' ' -f1)
  ZL=$GLD/gopath/pkg/mod/cache/download/$API
  echo "  zip de l'API au cache de GL : $([ -f "$ZL" ] && echo "$(stat -c %s "$ZL") octets ; égal au zip de l'ancienne sortie : $(cmp -s "$ZL" "$ANCIEN/$API" && echo oui || echo NON)" || echo absent)"
  echo "  réponses 200 de storage.googleapis.com au sha512 du zip de l'ancienne sortie : $(grep ' RÉP storage.googleapis.com ' "$O/mitm-gl-seul.log" | grep -c "statut 200 .* sha512 $H$")"
fi
kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null
echo "  proxy arrêté ; port $PM à l'écoute : $(ss -ltn | grep -c ":$PM ")"
rm -rf "$C"; echo "  dossier du certificat de banc effacé à $(date -u +%FT%TZ) : $([ -e "$C" ] && echo NON || echo oui)"

h "GG : go get google.golang.org/api/internal@v0.316.0, hors de Nix, dans la copie de la source de T1B, à travers proxy-journal.py"
LJ=$O/journal-gg.log; : > "$LJ"
python3 -I "$D/proxy-journal.py" "$PJ" "$LJ" & PID=$!
for _ in $(seq 1 50); do ss -ltn | grep -q ":$PJ " && break; sleep 0.1; done
echo "  proxy journal (tunnel, TLS de bout en bout) : port $PJ à l'écoute : $(ss -ltn | grep -c ":$PJ ")"
debut=$(date +%s)
(cd "$GGD/src" && timeout 900 env -i HOME="$GGD/home" PATH="$GO/bin:/usr/bin:/bin" GOENV=off GOTOOLCHAIN=local GOPATH="$GGD/gopath" GOCACHE="$GGD/gocache" GOFLAGS=-modcacherw HTTPS_PROXY="$Q" https_proxy="$Q" go get -x google.golang.org/api/internal@v0.316.0) > "$O/gg.out" 2> "$O/gg.log"; r=$?
echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; durée $(( $(date +%s) - debut )) s ; lignes de go : $(wc -l < "$O/gg.log")"
sleep 0.5; kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null
echo "  proxy arrêté ; port $PJ à l'écoute : $(ss -ltn | grep -c ":$PJ ")"
echo "  « # get » : $(grep -c '^# get ' "$O/gg.log") ; par hôte : $(grep -o '^# get https://[^/]*' "$O/gg.log" | sort | uniq -c | awk '{print $4 " " $1}' | sed 's|https://||' | tr '\n' ' ')"
echo "  issues des « # get » : $(grep -o '^# get .*: [0-9]* [A-Za-z ]*' "$O/gg.log" | sed -E 's/.*: ([0-9]+ [A-Za-z ]+)$/\1/' | sort | uniq -c | awk '{c=$1; $1=""; print substr($0,2) " " c}' | tr '\n' ';')"
echo "  « # get » d'issue autre que 200 :"; grep '^# get .*: [0-9]' "$O/gg.log" | grep -v ': 200 OK' | sed -E 's/ \([0-9.]+m?s\)$//' | court | cut -c1-200 | sed 's/^/    | /'
echo "  requêtes vers la base de sommes : $(grep -c '^# get https://[^ ]*sumdb/sum.golang.org/[^ ]*$' "$O/gg.log") ; lookup du module : $(grep -c "^# get https://[^ ]*sumdb/sum.golang.org/lookup/$MOD@v0.3.1$" "$O/gg.log")"
echo "  commandes externes lancées par go (git, etc.) : $(grep -cE '^(cd |git |/usr/bin/git)' "$O/gg.log")"
grep -E '^(cd |git |/usr/bin/git)' "$O/gg.log" | court | head -8 | cut -c1-200 | sed 's/^/    | /'
echo "  autres lignes de go (hors « # get » et « go: downloading ») :"
grep -vE '^# get |^go: downloading |^(cd |git |/usr/bin/git)' "$O/gg.log" | court | head -12 | cut -c1-300 | sed 's/^/    | /'
echo "  « go: downloading » : $(grep -c '^go: downloading ' "$O/gg.log") ; dont le module : $(grep -c "^go: downloading $MOD " "$O/gg.log")"
echo "  tunnels : $(grep -c ' OUVERT ' "$LJ") ; par cible : $(grep -o ' OUVERT [^ ]*' "$LJ" | awk '{print $2}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"
echo "  octets descendants par cible : $(grep ' FERMÉ ' "$LJ" | awk '{for(i=1;i<=NF;i++){if($i=="FERMÉ")c=$(i+1); if($i=="descendant")d=$(i+1)}; s[c]+=d} END {for (k in s) print k " " s[k]}' | sort | tr '\n' ' ')"
for m in ÉCHEC REFUS ERREUR; do printf '    « %s » : %s\n' "$m" "$(grep -c " $m " "$LJ")"; done
echo "  go.sum après GG égal au go.sum d'origine : $(cmp -s "$SRCN/go.sum" "$GGD/src/go.sum" && echo oui || echo NON) ; lignes qui diffèrent de l'origine : $(diff "$SRCN/go.sum" "$GGD/src/go.sum" | grep -c '^[<>]') ; ajoutées à GR : $(diff "$GR" "$GGD/src/go.sum" | grep '^>' | sed 's/^> //' | tr '\n' ' ')"
echo "  go.mod après GG égal à l'origine : $(cmp -s "$SRCN/go.mod" "$GGD/src/go.mod" && echo oui || echo NON)"
echo "  .ziphash du module au cache de GG : $(cat "$GGD/gopath/pkg/mod/cache/download/$MOD/@v/v0.3.1.ziphash" 2> /dev/null || echo absent)"
h "fin"
