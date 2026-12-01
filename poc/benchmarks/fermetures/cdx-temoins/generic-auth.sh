#!/usr/bin/env bash
# Témoin generic, authentification et URL injoignable (GA0 à GA9), 01/12/2026 : les quatre scénarios generic restants du corpus
# de Hermeto 0.64.0 (generic_e2e_basic_auth, generic_e2e_bearer_auth, generic_e2e_auth_wrong_creds,
# generic_file_not_reachable), récupérés par fetchurl de nixpkgs 9de57ddb (generic-auth.nix). Le Nexus des essais de Hermeto
# est remplacé par serveur-auth.py (HTTPS auto-signé, 127.0.0.1 seulement) ; le port 8443 du corpus étant pris sur le poste, les
# URL des copies passent à 18443 et 18445. Aucun identifiant n'est affiché : toute la sortie passe par masquer().
source "$(dirname "$0")/commun.sh"
T=$W/generic-auth; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
E=$D/generic-auth.nix
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
SX=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/sbomnix
OSSL=/home/linuxbrew/.linuxbrew/bin/openssl
HM=$HOME/.cache/supply-chain-argo-l3/hermeto/src/hermeto/core/package_managers/generic
G=$I/generic/scenarios

# copies des scénarios, verrous en JSON, ports réécrits ; identifiants lus ici et jamais affichés
for s in generic_e2e_basic_auth generic_e2e_bearer_auth generic_e2e_auth_wrong_creds generic_file_not_reachable; do
  assembler generic "$s" "$T/$s" > /dev/null
  yq -o=json . "$T/$s/artifacts.lock.yaml" | sed 's|127\.0\.0\.1:8443/|127.0.0.1:18443/|; s|127\.0\.0\.1:8445/|127.0.0.1:18445/|' > "$T/$s.json"
done
JB=$T/generic_e2e_basic_auth.json; JP=$T/generic_e2e_bearer_auth.json; JF=$T/generic_e2e_auth_wrong_creds.json; JN=$T/generic_file_not_reachable.json
U=$(jq -r '.artifacts[0].auth.basic.username' "$JB"); PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB")
UF=$(jq -r '.artifacts[0].auth.basic.username' "$JF"); PWF=$(jq -r '.artifacts[0].auth.basic.password' "$JF")
TOK=$(jq -r '.artifacts[0].auth.bearer.value' "$JP")
B64=$(printf '%s:%s' "$U" "$PW" | base64 -w0)
esc() { printf '%s' "$1" | sed 's/[^^]/[&]/g; s/\^/\\^/g'; }
masquer() { sed -e "s#$(esc "$PW")#<masqué>#g; s#$(esc "$PWF")#<masqué>#g; s#$(esc "$TOK")#<masqué>#g; s#$(esc "${TOK#Bearer }")#<masqué>#g; s#$(esc "$B64")#<masqué>#g; s#$(esc "$U")#<nom>#g; s#$(esc "$UF")#<nom>#g"; }
compte() { # fichier : occurrences des identifiants du corpus (mot de passe juste, faux, jeton, basique encodé)
  echo "mot de passe $(grep -c -F -- "$PW" "$1" 2> /dev/null) | faux $(grep -c -F -- "$PWF" "$1" 2> /dev/null) | jeton $(grep -c -F -- "${TOK#Bearer }" "$1" 2> /dev/null) | basique encodé $(grep -c -F -- "$B64" "$1" 2> /dev/null)"
}

principal() {
h "GA0 : relevés du poste et lectures (K)"
echo "  ports à l'écoute : 8443 $(ss -ltn | grep -cE ':8443 ') | 8445 $(ss -ltn | grep -cE ':8445 ') | 18443 $(ss -ltn | grep -cE ':18443 ') | 18445 $(ss -ltn | grep -cE ':18445 ')"
echo "  roue six 1.17.0 déjà dans le store : $(ls /nix/store | grep -c 'six-1\.17\.0-py2\.py3-none-any\.whl$')"
for j in "$JB" "$JP" "$JF" "$JN"; do
  echo "  $(basename "$j" .json) : $(jq -r '.metadata.version as $v | .artifacts[] | "verrou v\($v) | \(.download_url) | \(.checksum) | authentification \((.auth // {}) | keys | join(",") | if . == "" then "aucune" else . end)"' "$j") | URL vers 8443 ou 8445 après réécriture : $(grep -cE '127\.0\.0\.1:844[35]/' "$j")"
done
echo "  fetchurl (default.nix) :"; grep -n 'SSL_CERT_FILE =\|no-cert-file\|netrcPhase != null\|netrcImpureEnvVars ++\|"NIX_CURL_FLAGS"' "$S/pkgs/build-support/fetchurl/default.nix" | sed 's/^/    /'
echo "  fetchurl (builder.sh) :"; grep -n 'insecure\|netrc-file\|curlOptsList\|NIX_CURL_FLAGS\|retry\|tryHashedMirrors$\|cannot download' "$S/pkgs/build-support/fetchurl/builder.sh" | sed 's/^/    /'
echo "  miroirs par empreinte par défaut (config.nix) : $(grep -n -A2 'hashedMirrors = mkOption' "$S/pkgs/top-level/config.nix" | grep -o 'default = .*')"
echo "  Hermeto, variables d'environnement dans les champs d'authentification (models.py) : $(grep -n 'def _expand_env_vars\|template.substitute(os.environ)' "$HM/models.py" | tr '\n' ' ')"
for s in generic_e2e_basic_auth generic_e2e_bearer_auth; do echo "  SBOM attendu de Hermeto, $s : $(stats "$G/$s/out/bom.json") ; identifiants : $(compte "$G/$s/out/bom.json")"; done
HELLO=$(grep -o 'sha256-[A-Za-z0-9+/=]*' "$S/pkgs/by-name/he/hello/package.nix" | head -1)
echo "  somme de la source de hello (nixpkgs, by-name/he/hello) : $HELLO ; $(grep -o 'version = "[^"]*"' "$S/pkgs/by-name/he/hello/package.nix" | head -1)"

h "préparation : certificat auto-signé, roue six depuis PyPI avec la somme du verrou, serveurs"
"$OSSL" req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 \
  -days 2 -keyout "$T/cle.pem" -out "$T/cert.pem" > "$O/openssl.log" 2>&1
echo "  certificat : code $? ; $("$OSSL" x509 -in "$T/cert.pem" -noout -subject -issuer 2> /dev/null | tr '\n' ' ')"
K=$(jq -r '.artifacts[0].checksum' "$JB")
R0=$(nix build --impure --no-link --print-out-paths --expr "(builtins.getFlake \"$NP\").legacyPackages.x86_64-linux.fetchurl { url = \"https://files.pythonhosted.org/packages/py2.py3/s/six/six-1.17.0-py2.py3-none-any.whl\"; hash = \"$K\"; name = \"ga-source-six-1.17.0-py2.py3-none-any.whl\"; }" 2> "$O/source.log")
echo "  roue : code $? ; ${R0:-aucune} ; sha256 $(sha256sum < "$R0" 2> /dev/null | cut -c1-64) ; verrou ${K#sha256:}"
: > "$O/serveur.jsonl"
python3 -I "$D/serveur-auth.py" 18443 "$JB" "$R0" "$T/cert.pem" "$T/cle.pem" "$O/serveur.jsonl" > "$O/serveur-18443.out" 2>&1 & P1=$!
python3 -I "$D/serveur-auth.py" 18445 "$JP" "$R0" "$T/cert.pem" "$T/cle.pem" "$O/serveur.jsonl" > "$O/serveur-18445.out" 2>&1 & P2=$!
trap 'kill $P1 $P2 2> /dev/null' EXIT
timeout 20 bash -c 'until ss -ltn | grep -q ":18443 " && ss -ltn | grep -q ":18445 "; do sleep 0.2; done'
echo "  serveurs : $(cat "$O/serveur-18443.out" "$O/serveur-18445.out" | tr '\n' ' ')"
UB=$(jq -r '.artifacts[0].download_url' "$JB"); UP=$(jq -r '.artifacts[0].download_url' "$JP")
echo "  contrôle par curl du poste : sans -k, code de curl $(curl -s -o /dev/null "$UB"; echo $?) ; avec -k sans identifiant, HTTP $(curl -sk -o /dev/null -w '%{http_code}' "$UB") ; avec -k et identifiant juste, HTTP $(curl -sk -o /dev/null -w '%{http_code}' -u "$U:$PW" "$UB") ; porteur juste, HTTP $(curl -sk -o /dev/null -w '%{http_code}' -H "Authorization: $TOK" "$UP")"

construire() { # nom (journaux) préfixe (nom dans le store) verrou mode [arguments nix en plus]
  local n=$1; shift
  local a; a=$(wc -l < "$O/serveur.jsonl")
  local x="(builtins.head (import $E { verrou = \"$2\"; mode = \"$3\"; prefixe = \"$1\"; ${4:-} }).fichiers)"
  local P; P=$(nix build -L --impure --no-link --print-out-paths --expr "$x" 2> "$O/$n.log"); local r=$?
  local d; d=$(nix eval --impure --raw --expr "$x.drvPath" 2> /dev/null)
  echo "  $n : code $r ; sortie ${P:-aucune}"
  [ -n "$P" ] && echo "    sha256 de la sortie $(sha256sum < "$P" | cut -c1-64)"
  grep -iE 'trying|error|curl: \(|warning|cannot download|certificate|SSL|hash mismatch|got:|specified:' "$O/$n.log" | grep -v '^\s*$' | head -8 | cut -c1-200 | sed 's/^/    /'
  echo "    requêtes reçues par le serveur : $(tail -n +$((a + 1)) "$O/serveur.jsonl" | jq -s -r 'if length == 0 then "aucune" else group_by([.port, .methode, .auth, .statut]) | map("\(.[0].port) \(.[0].methode) auth \(.[0].auth) statut \(.[0].statut) ×\(length)") | join(" ; ") end')"
  echo "    dérivation $(basename "$d") : droits $(stat -c %A "$d") ; identifiants dans le .drv : $(compte "$d") ; SSL_CERT_FILE $(nix derivation show "$d" 2> /dev/null | jq -r '[.. | objects | .SSL_CERT_FILE? // empty] | unique | join(",")') ; netrcPhase $(nix derivation show "$d" 2> /dev/null | jq -r '[.. | objects | select(has("netrcPhase")) | .netrcPhase | if . == null or . == "" then "non" else "oui" end] | unique | join(",")') ; curlOptsList $(nix derivation show "$d" 2> /dev/null | jq -r '[.. | objects | .curlOptsList? // empty | length] | unique | join(",")') élément(s)"
  printf '%s' "$P" > "$O/$n.sortie"; printf '%s' "$d" > "$O/$n.drv"
}

h "GA1 : basique par curlOptsList (generic_e2e_basic_auth, port 18443)"; construire ga1 ga1 "$JB" curl
h "GA2 : porteur par curlOptsList (generic_e2e_bearer_auth, port 18445)"; construire ga2 ga2 "$JP" curl
h "GA3 : basique par netrcPhase, certificats de nixpkgs (cacert)"; construire ga3 ga3 "$JB" netrc
h "GA3b : basique par netrcPhase, certificat du serveur posé par env.SSL_CERT_FILE (choix du témoin)"; construire ga3b ga3b "$JB" netrc "ca = \"$T/cert.pem\";"
h "GA4 : aucun identifiant dans la dérivation, NIX_CURL_FLAGS posé dans l'environnement du client nix"
NIX_CURL_FLAGS="-u $U:$PW" construire ga4 ga4 "$JB" aucune
h "GA5 : identifiants faux (generic_e2e_auth_wrong_creds, port 18443), par curlOptsList"; construire ga5 ga5 "$JF" curl
h "GA6 : URL injoignable (generic_file_not_reachable, somme du corpus)"; construire ga6 ga6 "$JN" aucune
h "GA7 : même URL injoignable, somme de la source de hello (témoin des miroirs par empreinte, hors corpus)"; construire ga7 ga7 "$JN" aucune "somme = \"$HELLO\";"
echo "    somme de hello en base16 : $(nix hash convert --hash-algo sha256 --to base16 "$HELLO" 2> /dev/null)"
h "GA8 : même nom et même somme que GA1, sans identifiant (sortie déjà dans le store)"; construire ga8 ga1 "$JB" aucune

h "GA9 : sbomnix 1.10.0 sur les sorties (mode par défaut) et les dérivations (--buildtime)"
for v in ga1 ga2 ga3b ga7; do
  P=$(cat "$O/$v.sortie"); [ -n "$P" ] || { echo "  $v : pas de sortie"; continue; }
  d=$(cat "$O/$v.drv"); c=$T/sbomnix.home; mkdir -p "$c"
  for m in run build; do
    opt=(); cible=$P; [ $m = build ] && { opt=(--buildtime); cible=$d; }
    (cd "$c" && env -i HOME="$c" XDG_CACHE_HOME="$c/.cache" PATH="$(dirname "$(readlink -f "$(command -v nix)")"):/usr/bin:/bin" NIX_REMOTE=daemon LC_ALL=C.UTF-8 \
      "$SX" "${opt[@]}" --cdx "$O/$v-$m.cdx.json" --spdx "$O/$v-$m.spdx.json" --csv "$O/$v-$m.csv" "$cible" > "$O/$v-$m.log" 2>&1)
    echo "  $v $m : code $? ; $(stats "$O/$v-$m.cdx.json" 2> /dev/null)"
    echo "    identifiants : cdx $(compte "$O/$v-$m.cdx.json") ; spdx $(compte "$O/$v-$m.spdx.json") ; csv $(compte "$O/$v-$m.csv")"
    echo "    nix:fetch_url : $(jq -r '[.. | objects | select(.name? == "nix:fetch_url") | .value] | length' "$O/$v-$m.cdx.json" 2> /dev/null) au total ; vers 127.0.0.1 ou example.com : $(jq -r '[.. | objects | select(.name? == "nix:fetch_url") | .value | select(test("127[.]0[.]0[.]1|example[.]com"))] | unique | join(" ")' "$O/$v-$m.cdx.json" 2> /dev/null) ; racine $(jq -r '.metadata.component | "\(.name)@\(.version // "")"' "$O/$v-$m.cdx.json" 2> /dev/null)"
  done
done
h "fin : requêtes reçues au total $(wc -l < "$O/serveur.jsonl") ; dérivations et sorties restent dans le store, sans racine"
}

principal 2>&1 | masquer
