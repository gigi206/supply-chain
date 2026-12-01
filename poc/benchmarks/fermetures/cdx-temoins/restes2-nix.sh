#!/usr/bin/env bash
# Restes, deuxième passe : miroir par empreinte privé (M0 à M3) et récupérateur intégré de Nix à l'évaluation, builtins.fetchurl
# avec netrc-file (B1 à B3), 01/12/2026. Serveurs locaux, sur 127.0.0.1 seulement : serveur-auth.py (HTTPS auto-signé, 18443,
# scénario basique du corpus) et serveur-miroir.py (HTTP, 18446). L'URL principale des essais du miroir est
# http://127.0.0.1:18447/…, où rien n'écoute. La liste des miroirs remplace celle de nixpkgs, donc tarballs.nixos.org n'est pas
# interrogé. builtin:fetchurl (construction par le démon, netrc-file du démon) reste hors de cette passe : la session n'est pas
# utilisateur de confiance et /etc/nix/netrc est absent. Toute la sortie passe par masquer(). Prédictions, commitées avant le
# lancement :
#   M0 (contrôle du miroir) : curl du poste, HEAD puis GET sur /sha256/<hex de six> : 200 et 200, somme égale au verrou.
#   M1 : sans identifiant, miroir privé par config.hashedMirrors : construction réussie depuis le miroir ; le miroir reçoit HEAD
#        200 puis GET 200, sans en-tête Authorization ; la liste des miroirs de la dérivation ne nomme que 18446.
#   M2 : basique par curlOptsList, même miroir : construction réussie ; le miroir reçoit HEAD et GET avec un en-tête
#        Authorization Basic : les identifiants prévus pour l'URL principale partent aussi au miroir.
#   M3 : sbomnix sur la sortie de M1 : nix:fetch_url nomme l'URL principale injoignable (18447), pas le miroir.
#   B1 (contrôle positif) : builtins.fetchurl, autorité du témoin et netrc du témoin (--option netrc-file) : réussite ; le
#        serveur reçoit 1 GET, identifiant juste, 200 ; aucune dérivation ; 0 identifiant de plus dans les caches de Nix.
#   B2 : même appel sans l'autorité du témoin : échec TLS ; 0 requête HTTP au serveur, qui note un refus TLS.
#   B3 : autorité du témoin, sans netrc du témoin : échec ; GET sans identifiant, 401 (nombre de requêtes incertain).
source "$(dirname "$0")/commun.sh"
SX=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/sbomnix
OSSL=/home/linuxbrew/.linuxbrew/bin/openssl
E=$D/generic-auth.nix
T=$W/restes2-nix; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
assembler generic generic_e2e_basic_auth "$T/basic" > /dev/null
yq -o=json . "$T/basic/artifacts.lock.yaml" | sed 's|127\.0\.0\.1:8443/|127.0.0.1:18443/|; s|127\.0\.0\.1:8445/|127.0.0.1:18445/|' > "$T/basic.json"
JB=$T/basic.json
U=$(jq -r '.artifacts[0].auth.basic.username' "$JB"); PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB")
B64=$(printf '%s:%s' "$U" "$PW" | base64 -w0)
esc() { printf '%s' "$1" | sed 's/[^^]/[&]/g; s/\^/\\^/g'; }
masquer() { sed -e "s#$(esc "$PW")#<masqué>#g; s#$(esc "$B64")#<masqué>#g; s#$(esc "$U")#<nom>#g"; }
compte() { # fichier ou dossier : occurrences du mot de passe et du basique encodé
  echo "mot de passe $(grep -r -F -c -- "$PW" "$@" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}') | basique encodé $(grep -r -F -c -- "$B64" "$@" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}')"
}
K=$(jq -r '.artifacts[0].checksum' "$JB"); HEX=${K#sha256:}
UB=$(jq -r '.artifacts[0].download_url' "$JB")
UM=http://127.0.0.1:18447/absent/six-1.17.0-py2.py3-none-any.whl
jq --arg u "$UM" '.artifacts[0].download_url = $u' "$JB" > "$T/miroir.json"
CN=("$HOME"/.cache/nix/fetcher-cache-v*.sqlite* "$HOME"/.cache/nix/eval-cache-v6)

principal() {
h "préparation : garde-fous, certificat, roue six, miroir, serveurs"
echo "  URL principale du scénario : $UB ; URL des essais du miroir : $UM"
GA1=$(nix eval --impure --raw --expr "(builtins.head (import $E { verrou = \"$W/generic-auth/generic_e2e_basic_auth.json\"; mode = \"curl\"; prefixe = \"ga1\"; }).fichiers).drvPath" 2> /dev/null)
echo "  generic-auth.nix étendu (miroirs), contrôle : dérivation de GA1 $([ -n "$GA1" ] && [ "$GA1" = "$(cat "$W/generic-auth/sorties/ga1.drv")" ] && echo "inchangée ($(basename "$GA1"))" || echo "CHANGÉE ($GA1)")"
case "$UB" in https://127.0.0.1:18443/*) ;; *) echo "  URL inattendue : arrêt"; exit 1 ;; esac
for p in 18443 18446 18447; do [ "$(ss -ltn | grep -cE ":$p ")" = 0 ] || { echo "  port $p déjà pris : arrêt"; exit 1; }; done
"$OSSL" req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 \
  -days 2 -keyout "$T/cle.pem" -out "$T/cert.pem" > "$O/openssl.log" 2>&1
echo "  certificat : code $? ; $("$OSSL" x509 -in "$T/cert.pem" -noout -subject -ext subjectAltName 2> /dev/null | tr -s ' \n' ' ')"
R0=$(nix build --impure --no-link --print-out-paths --expr "(builtins.getFlake \"$NP\").legacyPackages.x86_64-linux.fetchurl { url = \"https://files.pythonhosted.org/packages/py2.py3/s/six/six-1.17.0-py2.py3-none-any.whl\"; hash = \"$K\"; name = \"ga-source-six-1.17.0-py2.py3-none-any.whl\"; }" 2> "$O/source.log")
echo "  roue : ${R0:-aucune} ; sha256 $(sha256sum < "$R0" 2> /dev/null | cut -c1-64) ; verrou $HEX"
mkdir -p "$T/miroir/sha256"; cp "$R0" "$T/miroir/sha256/$HEX"; chmod u+w "$T/miroir/sha256/$HEX"
: > "$O/serveur.jsonl"; : > "$O/miroir.jsonl"
python3 -I "$D/serveur-auth.py" 18443 "$JB" "$R0" "$T/cert.pem" "$T/cle.pem" "$O/serveur.jsonl" > "$O/serveur-18443.out" 2>&1 & P1=$!
python3 -I "$D/serveur-miroir.py" 18446 "$T/miroir" "$O/miroir.jsonl" > "$O/miroir-18446.out" 2>&1 & P2=$!
trap 'kill $P1 $P2 2> /dev/null' EXIT
timeout 20 bash -c 'until ss -ltn | grep -q ":18443 " && ss -ltn | grep -q ":18446 "; do sleep 0.2; done'
echo "  serveurs : $(head -1 "$O/serveur-18443.out") | $(head -1 "$O/miroir-18446.out")"
requetes() { # journal ligne-de-départ
  tail -n +$(($2 + 1)) "$1" | jq -s -r 'if length == 0 then "aucune" else group_by([.port, .methode, .chemin, .auth, .statut]) | map("\(.[0].port) \(.[0].methode) \(.[0].chemin) auth \(.[0].auth) statut \(.[0].statut) ×\(length)") | join(" ; ") end'
}

h "M0 (contrôle du miroir) : curl du poste"
echo "  HEAD $(curl -s -I -o /dev/null -w '%{http_code}' "http://127.0.0.1:18446/sha256/$HEX") ; GET $(curl -s -o "$T/m0.whl" -w '%{http_code}' "http://127.0.0.1:18446/sha256/$HEX") ; sha256 $(sha256sum < "$T/m0.whl" | cut -c1-64) ; absent : $(curl -s -I -o /dev/null -w '%{http_code}' "http://127.0.0.1:18446/sha256/0000")"
echo "  requêtes reçues par le miroir : $(requetes "$O/miroir.jsonl" 0)"

m_construire() { # nom préfixe mode
  local n=$1
  local a b; a=$(wc -l < "$O/miroir.jsonl"); b=$(wc -l < "$O/serveur.jsonl")
  local x="(builtins.head (import $E { verrou = \"$T/miroir.json\"; mode = \"$3\"; prefixe = \"$2\"; miroirs = [ \"http://127.0.0.1:18446\" ]; }).fichiers)"
  local P; P=$(nix build -L --impure --no-link --print-out-paths --expr "$x" 2> "$O/$n.log"); local r=$?
  local d; d=$(nix eval --impure --raw --expr "$x.drvPath" 2> /dev/null)
  echo "  $n : code $r ; sortie ${P:-aucune}"
  [ -n "$P" ] && echo "    sha256 de la sortie $(sha256sum < "$P" | cut -c1-64)"
  grep -iE 'trying|error|curl: \(|cannot download|warning' "$O/$n.log" | grep -v '^\s*$' | head -8 | cut -c1-200 | sed 's/^/    /'
  echo "    requêtes reçues par le miroir : $(requetes "$O/miroir.jsonl" "$a")"
  echo "    requêtes reçues par 18443 : $(requetes "$O/serveur.jsonl" "$b")"
  for m in $(nix derivation show "$d" 2> /dev/null | jq -r '.. | strings | select(test("^/nix/store/[^/]*-mirrors-list$"))' | sort -u); do
    echo "    liste des miroirs de la dérivation ($(basename "$m")) : $(grep -o '_mirror_hashedMirrors=.*' "$m")"
  done
  echo "    dérivation $(basename "$d") : identifiants $(compte "$d") ; curlOptsList $(nix derivation show "$d" 2> /dev/null | jq -r '[.. | objects | .curlOptsList? // empty | length] | unique | join(",")') élément(s)"
  printf '%s' "$P" > "$O/$n.sortie"; printf '%s' "$d" > "$O/$n.drv"
}
h "M1 : sans identifiant, miroir privé par config.hashedMirrors"; m_construire m1 mp1 aucune
h "M2 : basique par curlOptsList, même miroir"; m_construire m2 mp2 curl

h "M3 : sbomnix sur la sortie de M1"
P=$(cat "$O/m1.sortie"); c=$T/sbomnix.home; mkdir -p "$c"
if [ -n "$P" ]; then
  (cd "$c" && env -i HOME="$c" XDG_CACHE_HOME="$c/.cache" PATH="$(dirname "$(readlink -f "$(command -v nix)")"):/usr/bin:/bin" NIX_REMOTE=daemon LC_ALL=C.UTF-8 \
    "$SX" --cdx "$O/m3.cdx.json" "$P" > "$O/m3.log" 2>&1)
  echo "  code $? ; $(stats "$O/m3.cdx.json" 2> /dev/null)"
  echo "  nix:fetch_url : $(jq -r '[.. | objects | select(.name? == "nix:fetch_url") | .value] | unique | join(" ")' "$O/m3.cdx.json" 2> /dev/null) ; mentions de 18446 dans le SBOM : $(grep -c '18446' "$O/m3.cdx.json")"
else echo "  pas de sortie pour M1"; fi

h "B : builtins.fetchurl à l'évaluation, netrc-file du client"
(umask 077; printf 'machine 127.0.0.1 login %s password %s\n' "$U" "$PW" > "$T/netrc")
echo "  netrc du témoin : droits $(stat -c %a "$T/netrc") ; identifiants dans les caches de Nix avant B : $(compte "${CN[@]}")"
b() { # nom nom-dans-le-store autorité(oui|non) netrc(oui|non)
  local n=$1 nm=$2
  local a; a=$(wc -l < "$O/serveur.jsonl")
  local e; e=$(grep -c -i 'ssl' "$O/serveur-18443.out")
  local opts=(); [ "$4" = oui ] && opts+=(--option netrc-file "$T/netrc")
  local envs=(env -u NIX_SSL_CERT_FILE -u SSL_CERT_FILE)
  [ "$3" = oui ] && { envs+=(NIX_SSL_CERT_FILE="$T/cert.pem"); opts+=(--option ssl-cert-file "$T/cert.pem"); }
  local P; P=$("${envs[@]}" nix eval --impure --raw "${opts[@]}" --expr "builtins.fetchurl { url = \"$UB\"; name = \"$nm\"; sha256 = \"$HEX\"; }" 2> "$O/$n.log"); local r=$?
  echo "  $n : code $r ; ${P:-aucune sortie}"
  [ -n "$P" ] && echo "    sha256 $(sha256sum < "$P" | cut -c1-64) ; dériveur : $(nix-store -q --deriver "$P" 2>&1)"
  grep -v '^\s*$' "$O/$n.log" | head -6 | cut -c1-220 | sed 's/^/    /'
  echo "    requêtes reçues par le serveur : $(requetes "$O/serveur.jsonl" "$a")"
  echo "    lignes « ssl » ajoutées à la sortie du serveur : $(( $(grep -c -i 'ssl' "$O/serveur-18443.out") - e ))"
}
h "B1 (contrôle positif) : autorité et netrc du témoin"; b b1 bf1-six-1.17.0-py2.py3-none-any.whl oui oui
h "B2 : netrc du témoin, sans son autorité"; b b2 bf2-six-1.17.0-py2.py3-none-any.whl non oui
h "B3 : autorité du témoin, sans son netrc"; b b3 bf3-six-1.17.0-py2.py3-none-any.whl oui non
echo "  identifiants dans les caches de Nix après B : $(compte "${CN[@]}")"

kill $P1 $P2 2> /dev/null; wait $P1 $P2 2> /dev/null
h "fin : ports 18443, 18446 et 18447 encore à l'écoute : $(ss -ltn | grep -cE ':1844[367] ')"
}

principal 2>&1 | masquer
