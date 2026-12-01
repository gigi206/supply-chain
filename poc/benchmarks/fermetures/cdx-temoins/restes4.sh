#!/usr/bin/env bash
# Restes, quatrième passe (01/12/2026), sur « continue » : les deux restes encore ouverts qui ne demandent ni sudo ni
# installation, un miroir par empreinte qui exige lui-même des identifiants (MA) et builtins.fetchurl en évaluation pure (BP).
# Journal resultats/cdx-temoin-restes4-<n>.log, sortie masquée. Les noms dans le store portent r4-<n>, et chaque essai dit si
# sa sortie était absente du store avant lui.
# Serveurs locaux, sur 127.0.0.0/8 seulement :
#   serveur-auth.py, HTTPS auto-signé, 127.0.0.1:18443, scénario basique du corpus (essais BP) ;
#   serveur-miroir.py, HTTP, basique du même scénario exigé : 127.0.0.2:18446 (MA1 à MA4) et 127.0.0.1:18449 (MA5) ;
#   serveur-miroir.py sans option, 127.0.0.1:18450 (contrôle MA0 seulement).
#   L'URL principale des essais MA est http://127.0.0.1:18447/…, où rien n'écoute. La liste des miroirs de chaque essai ne
#   nomme que le miroir privé : tarballs.nixos.org n'est pas interrogé.
# Le netrc du client (BP) et celui des contrôles sont dans ~/.cache, dossier 0700, fichiers 0600. Le dossier du flake de BP5
# ne contient que flake.nix, sans identifiant : il est copié dans le store.
# Prédictions, commitées avant le lancement :
#   MA0 (contrôles) : dérivations de GA1, GA3, M1 et M2 inchangées malgré netrcHote ; miroir sans option : HEAD et GET 200 ;
#       miroir qui exige : HEAD sans identifiant 401, avec un basique faux 401, avec le basique juste 200.
#   MA1 : sans identifiant : échec ; le miroir reçoit 1 HEAD, auth absente, 401, et aucun GET ; le journal de construction
#       porte « error checking the existence of » (le code n'est pas 404) ; 0 identifiant dans la dérivation.
#   MA2 : basique par curlOptsList : réussite ; HEAD puis GET, Basic juste, 200.
#   MA3 : netrcPhase qui nomme 127.0.0.2, l'hôte du miroir : réussite ; HEAD puis GET, Basic juste, 200.
#   MA4 : netrcPhase qui ne nomme que 127.0.0.1, l'hôte de l'URL principale : échec ; le miroir reçoit 1 HEAD, auth absente,
#       401, et aucun GET : curl ne donne l'entrée du netrc qu'à l'hôte qu'elle nomme.
#   MA5 : netrcPhase qui nomme 127.0.0.1, miroir sur 127.0.0.1:18449 : réussite ; HEAD puis GET, Basic juste, 200.
#   MA2 à MA5 : identifiants d'essai en clair dans la dérivation.
#   BP0 (contrôle) : sans --impure, builtins ? currentTime vaut false ; avec --impure, true.
#   BP1 : sans --impure, builtins.fetchurl avec sha256, netrc et autorité du témoin côté client : réussite ; 1 GET juste,
#       200 ; chemin égal au chemin fixe attendu, sans dériveur ; 0 identifiant de plus dans les caches de Nix.
#   BP2 : sans --impure et sans sha256, vers le serveur à l'écoute : refus « requires a 'sha256' argument » ; 0 requête.
#   BP3 : BP1 relancé tel quel : réussite, même chemin, 0 requête (le chemin est déjà valide).
#   BP4 : sans --impure, somme fausse : échec sur l'empreinte après 1 GET juste, 200 ; le chemin attendu reste absent. Le
#       chemin de la vraie somme sous le même nom : incertain.
#   BP5 : flake path: sans --impure, --no-write-lock-file : réussite ; 1 GET juste, 200 ; 0 identifiant dans la copie du
#       flake dans le store.
#   BP6a : sbomnix sur le chemin de BP1 : échec, faute de dériveur (incertain sur le message).
#   BP6b : sbomnix --buildtime sur une dérivation qui prend le chemin de BP1 pour src : incertain. Soit le fichier est absent
#       du SBOM, soit il y figure sans version, sans nix:fetch_url ni licence. M3, sur un fetchurl de nixpkgs, avait
#       nix:fetch_url.
source "$(dirname "$0")/commun.sh"
SX=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/sbomnix
OSSL=/home/linuxbrew/.linuxbrew/bin/openssl
E=$D/generic-auth.nix
T=$W/restes4; P=$T/prep; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$P" "$O"; chmod 700 "$P"
assembler generic generic_e2e_basic_auth "$T/basic" > /dev/null
yq -o=json . "$T/basic/artifacts.lock.yaml" | sed 's|127\.0\.0\.1:8443/|127.0.0.1:18443/|' > "$T/basic.json"
JB=$T/basic.json
U=$(jq -r '.artifacts[0].auth.basic.username' "$JB"); PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB")
B64=$(printf '%s:%s' "$U" "$PW" | base64 -w0)
esc() { printf '%s' "$1" | sed 's/[^^]/[&]/g; s/\^/\\^/g'; }
masquer() { sed -e "s#$(esc "$PW")#<masqué>#g; s#$(esc "$B64")#<masqué>#g; s#$(esc "$U")#<nom>#g"; }
compte() { # fichiers ou dossiers : occurrences du mot de passe et du basique encodé
  echo "mot de passe $(grep -r -F -c -- "$PW" "$@" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}') | basique encodé $(grep -r -F -c -- "$B64" "$@" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}')"
}
K=$(jq -r '.artifacts[0].checksum' "$JB"); HEX=${K#sha256:}
UB=$(jq -r '.artifacts[0].download_url' "$JB")
UM=http://127.0.0.1:18447/absent/six-1.17.0-py2.py3-none-any.whl
JM=$T/miroir.json
jq --arg u "$UM" '.artifacts[0].download_url = $u' "$JB" > "$JM"
CN=("$HOME"/.cache/nix/fetcher-cache-v*.sqlite* "$HOME"/.cache/nix/eval-cache-v6)
ZERO=0000000000000000000000000000000000000000000000000000000000000000
ROUE=six-1.17.0-py2.py3-none-any.whl

principal() {
h "préparation : garde-fous, netrc, certificat, roue six, miroirs, serveurs"
echo "  URL du scénario : $UB ; URL principale des essais MA : $UM"
case "$UB" in https://127.0.0.1:18443/*) ;; *) echo "  URL inattendue : arrêt"; exit 1 ;; esac
[ "$(printf '%s' "$U$PW" | tr -d 'A-Za-z0-9._-' | wc -c)" = 0 ] || { echo "  caractères hors [A-Za-z0-9._-] : arrêt"; exit 1; }
for p in 18443 18446 18447 18449 18450; do [ "$(ss -ltn | grep -cE ":$p ")" = 0 ] || { echo "  port $p déjà pris : arrêt"; exit 1; }; done
(umask 077
 printf 'machine 127.0.0.1 login %s password %s\n' "$U" "$PW" > "$P/netrc"
 printf 'machine 127.0.0.1 login %s password %s\nmachine 127.0.0.2 login %s password %s\n' "$U" "$PW" "$U" "$PW" > "$P/netrc-controle")
echo "  $(stat -c '%n %a' "$P" "$P/netrc" "$P/netrc-controle" | sed "s|$T/||" | tr '\n' ' ')"
"$OSSL" req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 \
  -days 2 -keyout "$T/cle.pem" -out "$T/cert.pem" > "$O/openssl.log" 2>&1
echo "  certificat : code $? ; $("$OSSL" x509 -in "$T/cert.pem" -noout -subject -ext subjectAltName 2> /dev/null | tr -s ' \n' ' ')"
R0=$(nix build --impure --no-link --print-out-paths --expr "(builtins.getFlake \"$NP\").legacyPackages.x86_64-linux.fetchurl { url = \"https://files.pythonhosted.org/packages/py2.py3/s/six/$ROUE\"; hash = \"$K\"; name = \"ga-source-$ROUE\"; }" 2> "$O/source.log")
echo "  roue : ${R0:-aucune} ; sha256 $(sha256sum < "$R0" 2> /dev/null | cut -c1-64) ; verrou $HEX"
mkdir -p "$T/miroir/sha256"; cp "$R0" "$T/miroir/sha256/$HEX"; chmod u+w "$T/miroir/sha256/$HEX"
: > "$O/serveur.jsonl"; : > "$O/miroir.jsonl"
python3 -I "$D/serveur-auth.py" 18443 "$JB" "$R0" "$T/cert.pem" "$T/cle.pem" "$O/serveur.jsonl" > "$O/serveur-18443.out" 2>&1 & P1=$!
python3 -I "$D/serveur-miroir.py" 18446 "$T/miroir" "$O/miroir.jsonl" exiger="$JB" hote=127.0.0.2 > "$O/miroir-18446.out" 2>&1 & P2=$!
python3 -I "$D/serveur-miroir.py" 18449 "$T/miroir" "$O/miroir.jsonl" exiger="$JB" > "$O/miroir-18449.out" 2>&1 & P3=$!
python3 -I "$D/serveur-miroir.py" 18450 "$T/miroir" "$O/miroir.jsonl" > "$O/miroir-18450.out" 2>&1 & P4=$!
trap 'kill $P1 $P2 $P3 $P4 2> /dev/null' EXIT
timeout 20 bash -c 'until [ "$(ss -ltn | grep -cE ":18443 |127\.0\.0\.2:18446 |:18449 |:18450 ")" = 4 ]; do sleep 0.2; done'
echo "  serveurs : $(head -1 "$O/serveur-18443.out") | $(head -1 "$O/miroir-18446.out") | $(head -1 "$O/miroir-18449.out") | $(head -1 "$O/miroir-18450.out")"
echo "  à l'écoute : $(ss -ltn | grep -oE '127\.0\.0\.[0-9]+:184(43|46|47|49|50) ' | sort | tr '\n' ' ')"
requetes() { # journal ligne-de-départ
  tail -n +$(($2 + 1)) "$1" | jq -s -r 'if length == 0 then "aucune" else group_by([.port, .methode, .auth, .statut]) | map("\(.[0].port) \(.[0].methode) auth \(.[0].auth) statut \(.[0].statut) ×\(length)") | join(" ; ") end'
}

h "MA0 (contrôles) : dérivations des essais précédents, avec generic-auth.nix étendu"
ctl() { # nom expression-d'appel fichier-de-référence
  local d; d=$(nix eval --impure --raw --expr "(builtins.head (import $E { $2 }).fichiers).drvPath" 2> /dev/null)
  if [ ! -e "$3" ]; then echo "  $1 : référence absente ($3)"
  elif [ -n "$d" ] && [ "$d" = "$(cat "$3")" ]; then echo "  $1 : inchangée ($(basename "$d"))"
  else echo "  $1 : CHANGÉE ($d)"; fi
}
GAJ=$W/generic-auth/generic_e2e_basic_auth.json; R2J=$W/restes2-nix/miroir.json
ctl GA1 "verrou = \"$GAJ\"; mode = \"curl\"; prefixe = \"ga1\";" "$W/generic-auth/sorties/ga1.drv"
ctl GA3 "verrou = \"$GAJ\"; mode = \"netrc\"; prefixe = \"ga3\";" "$W/generic-auth/sorties/ga3.drv"
ctl M1 "verrou = \"$R2J\"; mode = \"aucune\"; prefixe = \"mp1\"; miroirs = [ \"http://127.0.0.1:18446\" ];" "$W/restes2-nix/sorties/m1.drv"
ctl M2 "verrou = \"$R2J\"; mode = \"curl\"; prefixe = \"mp2\"; miroirs = [ \"http://127.0.0.1:18446\" ];" "$W/restes2-nix/sorties/m2.drv"
h "MA0 (contrôles) : serveurs de miroir, curl du poste"
a=$(wc -l < "$O/miroir.jsonl")
echo "  sans option (18450) : HEAD $(curl -s -I -o /dev/null -w '%{http_code}' "http://127.0.0.1:18450/sha256/$HEX") ; GET $(curl -s -o "$T/ma0.whl" -w '%{http_code}' "http://127.0.0.1:18450/sha256/$HEX") ; sha256 $(sha256sum < "$T/ma0.whl" | cut -c1-64)"
echo "  qui exige (127.0.0.2:18446) : HEAD sans identifiant $(curl -s -I -o /dev/null -w '%{http_code}' "http://127.0.0.2:18446/sha256/$HEX") ; basique faux $(curl -s -I -o /dev/null -w '%{http_code}' -H 'Authorization: Basic Zm9vOmJhcg==' "http://127.0.0.2:18446/sha256/$HEX") ; basique juste $(curl -s -I -o /dev/null -w '%{http_code}' --netrc-file "$P/netrc-controle" "http://127.0.0.2:18446/sha256/$HEX")"
echo "  qui exige (127.0.0.1:18449) : HEAD sans identifiant $(curl -s -I -o /dev/null -w '%{http_code}' "http://127.0.0.1:18449/sha256/$HEX") ; basique juste $(curl -s -I -o /dev/null -w '%{http_code}' --netrc-file "$P/netrc-controle" "http://127.0.0.1:18449/sha256/$HEX")"
echo "  requêtes reçues : $(requetes "$O/miroir.jsonl" "$a")"

ma() { # nom mode miroir [netrcHote]
  local n=$1 nh=""
  [ -n "${4:-}" ] && nh="netrcHote = \"$4\";"
  local x="(builtins.head (import $E { verrou = \"$JM\"; mode = \"$2\"; prefixe = \"$n-$TAG\"; miroirs = [ \"$3\" ]; $nh }).fichiers)"
  local d o; d=$(nix eval --impure --raw --expr "$x.drvPath" 2> /dev/null); o=$(nix eval --impure --raw --expr "$x.outPath" 2> /dev/null)
  echo "  sortie attendue $(basename "$o") ; absente du store avant l'essai : $([ -e "$o" ] && echo NON || echo oui)"
  local a; a=$(wc -l < "$O/miroir.jsonl")
  local R; R=$(nix build -L --impure --no-link --print-out-paths --expr "$x" 2> "$O/$n.log"); local r=$?
  echo "  code $r ; sortie ${R:-aucune}"
  [ -n "$R" ] && echo "    sha256 de la sortie $(sha256sum < "$R" | cut -c1-64)"
  echo "    lignes « trying » vers 18447 : $(grep -c 'trying http://127.0.0.1:18447' "$O/$n.log") ; lignes « error checking the existence » : $(grep -c 'error checking the existence' "$O/$n.log")"
  grep -iE 'error checking|curl: \(22\)|cannot download' "$O/$n.log" | head -4 | cut -c1-200 | sed 's/^/    /'
  echo "    requêtes reçues par les miroirs : $(requetes "$O/miroir.jsonl" "$a")"
  for m in $(nix derivation show "$d" 2> /dev/null | jq -r '.. | strings | select(test("^/nix/store/[^/]*-mirrors-list$"))' | sort -u); do
    echo "    liste des miroirs de la dérivation : $(grep -o '_mirror_hashedMirrors=.*' "$m")"
  done
  echo "    dérivation $(basename "$d") : identifiants $(compte "$d") ; curlOptsList $(nix derivation show "$d" 2> /dev/null | jq -r '[.. | objects | .curlOptsList? // empty | length] | unique | join(",")') élément(s) ; netrcPhase $(nix derivation show "$d" 2> /dev/null | jq -r '[.. | objects | .netrcPhase? // empty] | .[0] // "absente"' | grep -oE 'machine [0-9.]+|^absente$')"
  printf '%s' "$d" > "$O/$n.drv"
}
h "MA1 : sans identifiant, miroir qui exige (127.0.0.2:18446)"; ma ma1 aucune http://127.0.0.2:18446
h "MA2 : basique par curlOptsList"; ma ma2 curl http://127.0.0.2:18446
h "MA3 : netrcPhase qui nomme 127.0.0.2, l'hôte du miroir"; ma ma3 netrc http://127.0.0.2:18446 127.0.0.2
h "MA4 : netrcPhase qui ne nomme que 127.0.0.1, l'hôte de l'URL principale"; ma ma4 netrc http://127.0.0.2:18446
h "MA5 : netrcPhase qui nomme 127.0.0.1, miroir sur 127.0.0.1:18449"; ma ma5 netrc http://127.0.0.1:18449

h "BP0 (contrôle du mode pur) : builtins ? currentTime"
echo "  sans --impure : $(nix eval --expr 'builtins ? currentTime' 2>&1) ; avec --impure : $(nix eval --impure --expr 'builtins ? currentTime' 2>&1)"
OPTS=(--option netrc-file "$P/netrc" --option ssl-cert-file "$T/cert.pem")
ENVS=(env -u SSL_CERT_FILE NIX_SSL_CERT_FILE="$T/cert.pem")
fixe() { nix-store --print-fixed-path sha256 "$1" "$2" 2> /dev/null; } # somme nom : chemin fixe attendu
bp() { # nom expression (sans --impure)
  local a; a=$(wc -l < "$O/serveur.jsonl")
  local R; R=$("${ENVS[@]}" nix eval --raw "${OPTS[@]}" --expr "$2" 2> "$O/$1.log"); local r=$?
  echo "  code $r ; ${R:-aucune sortie}"
  grep -v '^\s*$' "$O/$1.log" | grep -vE '^\s+(…|at |[0-9]+\||\|)' | head -4 | cut -c1-200 | sed 's/^/    /'
  echo "    requêtes reçues par 18443 : $(requetes "$O/serveur.jsonl" "$a")"
  printf '%s' "$R" > "$O/$1.sortie"
}
N1=bp1-$TAG-$ROUE; F1=$(fixe "$HEX" "$N1")
X1="builtins.fetchurl { url = \"$UB\"; name = \"$N1\"; sha256 = \"$HEX\"; }"
h "BP1 : sans --impure, builtins.fetchurl avec sha256, netrc et autorité du témoin"
echo "  chemin fixe attendu $(basename "$F1") ; absent du store avant : $([ -e "$F1" ] && echo NON || echo oui)"
echo "  identifiants dans les caches de Nix avant : $(compte "${CN[@]}")"
bp bp1 "$X1"
R=$(cat "$O/bp1.sortie")
[ -n "$R" ] && echo "    égal au chemin attendu : $([ "$R" = "$F1" ] && echo oui || echo NON) ; sha256 $(sha256sum < "$R" | cut -c1-64) ; dériveur : $(nix-store -q --deriver "$R" 2>&1)"
echo "  identifiants dans les caches de Nix après : $(compte "${CN[@]}")"
h "BP2 : sans --impure, sans sha256, vers le serveur à l'écoute"
bp bp2 "builtins.fetchurl { url = \"$UB\"; name = \"bp2-$TAG-$ROUE\"; }"
h "BP3 : BP1 relancé tel quel"
bp bp3 "$X1"
echo "    même chemin que BP1 : $([ "$(cat "$O/bp3.sortie")" = "$(cat "$O/bp1.sortie")" ] && echo oui || echo NON)"
N4=bp4-$TAG-$ROUE; F4Z=$(fixe "$ZERO" "$N4"); F4H=$(fixe "$HEX" "$N4")
h "BP4 : sans --impure, somme fausse"
echo "  avant : chemin de la somme fausse $([ -e "$F4Z" ] && echo PRÉSENT || echo absent) ; chemin de la vraie somme sous ce nom $([ -e "$F4H" ] && echo PRÉSENT || echo absent)"
bp bp4 "builtins.fetchurl { url = \"$UB\"; name = \"$N4\"; sha256 = \"$ZERO\"; }"
grep -iE 'hash mismatch|specified|got' "$O/bp4.log" | head -3 | cut -c1-200 | sed 's/^/    /'
echo "  après : chemin de la somme fausse $([ -e "$F4Z" ] && echo PRÉSENT || echo absent) ; chemin de la vraie somme sous ce nom $([ -e "$F4H" ] && echo PRÉSENT || echo absent)"
N5=bp5-$TAG-$ROUE; F5=$(fixe "$HEX" "$N5"); FL=$T/flake-bp5
mkdir -p "$FL"
printf '{\n  outputs = _: {\n    f = builtins.fetchurl { url = "%s"; name = "%s"; sha256 = "%s"; };\n  };\n}\n' "$UB" "$N5" "$HEX" > "$FL/flake.nix"
h "BP5 : flake path:, sans --impure, --no-write-lock-file"
echo "  contenu du dossier du flake : $(ls -A "$FL" | tr '\n' ' ') ; identifiants : $(compte "$FL")"
echo "  chemin fixe attendu $(basename "$F5") ; absent du store avant : $([ -e "$F5" ] && echo NON || echo oui)"
a=$(wc -l < "$O/serveur.jsonl")
R=$("${ENVS[@]}" nix eval --raw --no-write-lock-file "${OPTS[@]}" "path:$FL#f" 2> "$O/bp5.log"); r=$?
echo "  code $r ; ${R:-aucune sortie}"
grep -v '^\s*$' "$O/bp5.log" | grep -vE '^\s+(…|at |[0-9]+\||\|)' | head -4 | cut -c1-200 | sed 's/^/    /'
echo "    requêtes reçues par 18443 : $(requetes "$O/serveur.jsonl" "$a")"
[ -n "$R" ] && echo "    égal au chemin attendu : $([ "$R" = "$F5" ] && echo oui || echo NON) ; sha256 $(sha256sum < "$R" | cut -c1-64)"
S5=$(nix flake metadata --json --no-write-lock-file "path:$FL" 2> /dev/null | jq -r '.path // empty')
echo "    copie du flake dans le store : $(basename "${S5:-aucune}") ; fichiers : $(ls -A "$S5" 2> /dev/null | tr '\n' ' ') ; identifiants : $(compte "$S5")"
echo "    lock écrit dans le dossier : $([ -e "$FL/flake.lock" ] && echo OUI || echo non)"

sx() { # nom cible [option]
  local c=$T/sbomnix.home; mkdir -p "$c"
  (cd "$c" && env -i HOME="$c" XDG_CACHE_HOME="$c/.cache" PATH="$(dirname "$(readlink -f "$(command -v nix)")"):/usr/bin:/bin" NIX_REMOTE=daemon LC_ALL=C.UTF-8 \
    "$SX" ${3:-} --cdx "$O/$1.cdx.json" "$2" > "$O/$1.log" 2>&1)
}
h "BP6a : sbomnix sur le chemin de BP1, sans dériveur"
R1=$(cat "$O/bp1.sortie")
if [ -n "$R1" ]; then
  sx bp6a "$R1"; echo "  code $? ; SBOM écrit : $([ -s "$O/bp6a.cdx.json" ] && echo oui || echo non)"
  grep -iE 'error|deriver|traceback' "$O/bp6a.log" | tail -3 | cut -c1-220 | sed 's/^/    /'
else echo "  pas de sortie pour BP1"; fi
h "BP6b : sbomnix --buildtime sur une dérivation qui prend le chemin de BP1 pour src"
if [ -n "$R1" ]; then
  X6="let p = $X1; pk = (builtins.getFlake \"$NP\").legacyPackages.x86_64-linux; in pk.runCommand \"bp6-$TAG\" { src = p; } \"cp \$src \$out\""
  a=$(wc -l < "$O/serveur.jsonl")
  R6=$("${ENVS[@]}" nix build --no-link --print-out-paths "${OPTS[@]}" --expr "$X6" 2> "$O/bp6b-construction.log"); r=$?
  echo "  construction sans --impure : code $r ; ${R6:-aucune sortie} ; requêtes reçues par 18443 : $(requetes "$O/serveur.jsonl" "$a")"
  D6=$(nix-store -q --deriver "$R6" 2> /dev/null)
  echo "  entrées sources de la dérivation qui nomment bp1 : $(nix derivation show "$D6" 2> /dev/null | jq -r '[.. | objects | .srcs? // empty | .[] | select(test("bp1-"))] | map(split("/") | last) | join(" ")')"
  sx bp6b "$R6" --buildtime; echo "  sbomnix : code $? ; $(stats "$O/bp6b.cdx.json" 2> /dev/null)"
  echo "  mentions de bp1- dans le SBOM : $(grep -c "bp1-$TAG" "$O/bp6b.cdx.json" 2> /dev/null)"
  jq -r --arg n "bp1-$TAG" '.components // [] | .[] | select((.name // "") + (.purl // "") + (."bom-ref" // "") | contains($n))
    | "  composant : nom \(.name) ; version \(.version // "aucune") ; purl \(.purl // "aucune") ; licences \((.licenses // []) | length) ; nix:fetch_url \([.properties // [] | .[] | select(.name == "nix:fetch_url") | .value] | join(" ") | if . == "" then "absent" else . end)"' "$O/bp6b.cdx.json" 2> /dev/null
  echo "  dépendances qui nomment bp1- : $(jq -r --arg n "bp1-$TAG" '[.dependencies // [] | .[] | select((.ref | contains($n)) or ((.dependsOn // []) | map(contains($n)) | any))] | length' "$O/bp6b.cdx.json" 2> /dev/null)"
else echo "  pas de sortie pour BP1"; fi
echo "  identifiants dans les caches de Nix en fin de passe : $(compte "${CN[@]}") ; dans les SBOM : $(compte "$O"/*.cdx.json)"

kill $P1 $P2 $P3 $P4 2> /dev/null; wait $P1 $P2 $P3 $P4 2> /dev/null
h "fin : ports 18443 à 18450 encore à l'écoute : $(ss -ltn | grep -cE ':184(43|46|47|49|50) ')"
}

n=1; while [ -e "$F/resultats/cdx-temoin-restes4-$n.log" ]; do n=$((n + 1)); done
L=$F/resultats/cdx-temoin-restes4-$n.log
TAG=r4-$n
{ date -u +%Y-%m-%dT%H:%M:%SZ; principal 2>&1 | masquer; echo "CODE DE SORTIE ${PIPESTATUS[0]}"; date -u +%Y-%m-%dT%H:%M:%SZ; } > "$L"
echo "journal : $L"; tail -3 "$L"
