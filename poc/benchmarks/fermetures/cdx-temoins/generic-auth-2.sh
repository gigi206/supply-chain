#!/usr/bin/env bash
# Témoin generic, authentification, journal 2 (01/12/2026) : fins de journaux de GA3, GA5, GA6 et GA7 (coupées à 8 lignes au
# journal 1), URL des miroirs par empreinte, et deux variantes refaites après correction du montage :
#   GA3b bis : le certificat du serveur passe par derivationArgs (journal 1 : fusionné dans le résultat de fetchurl, sans effet) ;
#   GA7 bis : la somme de hello sous la forme du verrou (sha256:<hex>) ; au journal 1, la forme SRI laissait outputHashAlgo vide.
# Prédictions inchangées (commit d41a9d73). Copies, certificat et sorties du journal 1 réutilisés ; aucun identifiant affiché.
source "$(dirname "$0")/commun.sh"
T=$W/generic-auth; O=$T/sorties
E=$D/generic-auth.nix
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
SX=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/sbomnix
JB=$T/generic_e2e_basic_auth.json; JP=$T/generic_e2e_bearer_auth.json; JF=$T/generic_e2e_auth_wrong_creds.json; JN=$T/generic_file_not_reachable.json
U=$(jq -r '.artifacts[0].auth.basic.username' "$JB"); PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB")
UF=$(jq -r '.artifacts[0].auth.basic.username' "$JF"); PWF=$(jq -r '.artifacts[0].auth.basic.password' "$JF")
TOK=$(jq -r '.artifacts[0].auth.bearer.value' "$JP")
B64=$(printf '%s:%s' "$U" "$PW" | base64 -w0)
esc() { printf '%s' "$1" | sed 's/[^^]/[&]/g; s/\^/\\^/g'; }
masquer() { sed -e "s#$(esc "$PW")#<masqué>#g; s#$(esc "$PWF")#<masqué>#g; s#$(esc "$TOK")#<masqué>#g; s#$(esc "${TOK#Bearer }")#<masqué>#g; s#$(esc "$B64")#<masqué>#g; s#$(esc "$U")#<nom>#g; s#$(esc "$UF")#<nom>#g"; }
compte() { echo "mot de passe $(grep -c -F -- "$PW" "$1" 2> /dev/null) | faux $(grep -c -F -- "$PWF" "$1" 2> /dev/null) | jeton $(grep -c -F -- "${TOK#Bearer }" "$1" 2> /dev/null) | basique encodé $(grep -c -F -- "$B64" "$1" 2> /dev/null)"; }

principal() {
h "fins des journaux de construction du journal 1 (6 dernières lignes)"
for v in ga3 ga5 ga6 ga7; do echo "  $v :"; tail -6 "$O/$v.log" | cut -c1-200 | sed 's/^/    /'; done

h "URL des miroirs par empreinte : outputHashAlgo et outputHash des dérivations, puis HEAD sur tarballs.nixos.org"
HELLO=$(grep -o 'sha256-[A-Za-z0-9+/=]*' "$S/pkgs/by-name/he/hello/package.nix" | head -1)
HX=$(nix hash convert --hash-algo sha256 --to base16 "$HELLO")
for v in ga6 ga7; do
  d=$(cat "$O/$v.drv")
  nix derivation show "$d" 2> /dev/null | jq -r --arg v "$v" '.derivations[] | "  \($v) : hash \(.structuredAttrs.hash) | outputHashAlgo \(.structuredAttrs.outputHashAlgo) | outputHash \(.structuredAttrs.outputHash) | URL composée https://tarballs.nixos.org/\(.structuredAttrs.outputHashAlgo // "")/\(.structuredAttrs.outputHash)"'
done
for u in "https://tarballs.nixos.org/sha256/$HX" "https://tarballs.nixos.org//$HELLO" "https://tarballs.nixos.org/sha256/$(jq -r '.artifacts[0].checksum | sub("^sha256:"; "")' "$JN")" "https://tarballs.nixos.org/sha256/$(jq -r '.artifacts[0].checksum | sub("^sha256:"; "")' "$JB")"; do
  echo "  HEAD $u : HTTP $(curl -s -o /dev/null --head --max-time 30 -w '%{http_code}' "$u")"
done

h "serveurs relancés (certificat et roue du journal 1)"
K=$(jq -r '.artifacts[0].checksum' "$JB")
R0=$(nix build --impure --no-link --print-out-paths --expr "(builtins.getFlake \"$NP\").legacyPackages.x86_64-linux.fetchurl { url = \"https://files.pythonhosted.org/packages/py2.py3/s/six/six-1.17.0-py2.py3-none-any.whl\"; hash = \"$K\"; name = \"ga-source-six-1.17.0-py2.py3-none-any.whl\"; }" 2> /dev/null)
echo "  roue ${R0:-aucune} ; sha256 $(sha256sum < "$R0" | cut -c1-64)"
echo "  ports à l'écoute avant : 18443 $(ss -ltn | grep -cE ':18443 ') | 18445 $(ss -ltn | grep -cE ':18445 ')"
a0=$(wc -l < "$O/serveur.jsonl")
python3 -I "$D/serveur-auth.py" 18443 "$JB" "$R0" "$T/cert.pem" "$T/cle.pem" "$O/serveur.jsonl" > "$O/serveur-18443-2.out" 2>&1 & P1=$!
trap 'kill $P1 2> /dev/null' EXIT
timeout 20 bash -c 'until ss -ltn | grep -q ":18443 "; do sleep 0.2; done'
echo "  $(cat "$O/serveur-18443-2.out")"

construire() { # nom préfixe verrou mode [arguments nix en plus]
  local n=$1; shift
  local a; a=$(wc -l < "$O/serveur.jsonl")
  local x="(builtins.head (import $E { verrou = \"$2\"; mode = \"$3\"; prefixe = \"$1\"; ${4:-} }).fichiers)"
  local P; P=$(nix build -L --impure --no-link --print-out-paths --expr "$x" 2> "$O/$n.log"); local r=$?
  local d; d=$(nix eval --impure --raw --expr "$x.drvPath" 2> /dev/null)
  echo "  $n : code $r ; sortie ${P:-aucune}"
  [ -n "$P" ] && echo "    sha256 de la sortie $(sha256sum < "$P" | cut -c1-64)"
  grep -iE 'trying|error|curl: \(|cannot download|certificate|hash mismatch' "$O/$n.log" | head -6 | cut -c1-200 | sed 's/^/    /'
  echo "    requêtes reçues par le serveur : $(tail -n +$((a + 1)) "$O/serveur.jsonl" | jq -s -r 'if length == 0 then "aucune" else group_by([.port, .methode, .auth, .statut]) | map("\(.[0].port) \(.[0].methode) auth \(.[0].auth) statut \(.[0].statut) ×\(length)") | join(" ; ") end')"
  echo "    dérivation $(basename "$d") : droits $(stat -c %A "$d") ; identifiants dans le .drv : $(compte "$d") ; SSL_CERT_FILE $(nix derivation show "$d" 2> /dev/null | jq -r '[.. | objects | .SSL_CERT_FILE? // empty] | unique | join(",")') ; outputHashAlgo $(nix derivation show "$d" 2> /dev/null | jq -r '.derivations[].structuredAttrs.outputHashAlgo')"
  printf '%s' "$P" > "$O/$n.sortie"; printf '%s' "$d" > "$O/$n.drv"
}
h "contrôle : la dérivation de GA1 est-elle inchangée par la correction de generic-auth.nix ?"
echo "  journal 1 $(basename "$(cat "$O/ga1.drv")") ; maintenant $(basename "$(nix eval --impure --raw --expr "(builtins.head (import $E { verrou = \"$JB\"; mode = \"curl\"; prefixe = \"ga1\"; }).fichiers).drvPath" 2> /dev/null)")"
h "GA3b bis : netrcPhase, certificat du serveur posé par derivationArgs.env.SSL_CERT_FILE (choix du témoin)"
construire ga3b2 ga3b2 "$JB" netrc "ca = \"$T/cert.pem\";"
h "GA7 bis : URL injoignable, somme de hello sous la forme du verrou (sha256:<hex>)"
construire ga7b ga7b "$JN" aucune "somme = \"sha256:$HX\";"
grep -n 'tarballs' "$O/ga7b.log" | head -3 | cut -c1-200 | sed 's/^/    /'

h "GA9 complété : sbomnix sur GA3b bis et GA7 bis"
for v in ga3b2 ga7b; do
  P=$(cat "$O/$v.sortie"); [ -n "$P" ] || { echo "  $v : pas de sortie"; continue; }
  d=$(cat "$O/$v.drv"); c=$T/sbomnix.home; mkdir -p "$c"
  for m in run build; do
    opt=(); cible=$P; [ $m = build ] && { opt=(--buildtime); cible=$d; }
    (cd "$c" && env -i HOME="$c" XDG_CACHE_HOME="$c/.cache" PATH="$(dirname "$(readlink -f "$(command -v nix)")"):/usr/bin:/bin" NIX_REMOTE=daemon LC_ALL=C.UTF-8 \
      "$SX" "${opt[@]}" --cdx "$O/$v-$m.cdx.json" --spdx "$O/$v-$m.spdx.json" --csv "$O/$v-$m.csv" "$cible" > "$O/$v-$m.log" 2>&1)
    echo "  $v $m : code $? ; $(stats "$O/$v-$m.cdx.json" 2> /dev/null)"
    echo "    identifiants : cdx $(compte "$O/$v-$m.cdx.json") ; spdx $(compte "$O/$v-$m.spdx.json") ; csv $(compte "$O/$v-$m.csv")"
    echo "    nix:fetch_url vers 127.0.0.1, example.com ou tarballs : $(jq -r '[.. | objects | select(.name? == "nix:fetch_url") | .value | select(test("127[.]0[.]0[.]1|example[.]com|tarballs"))] | unique | join(" ")' "$O/$v-$m.cdx.json" 2> /dev/null)"
  done
done
h "fin : requêtes reçues depuis la relance $(( $(wc -l < "$O/serveur.jsonl") - a0 ))"
}

principal 2>&1 | masquer
