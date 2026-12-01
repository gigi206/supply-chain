#!/usr/bin/env bash
# Erratum des restes de generic, de npm et de sbomnix (relecture du conseiller), 01/12/2026. Prédictions, commitées avant le
# lancement :
#   E1 (lectures) : faits jusqu'ici lus hors journal, relus ici.
#   E2 : la sortie de RC2 est une archive dont les entrées commencent par hello-2.10/ (la somme était donnée de mémoire).
#   E3 : cyclonedx-npm 7.0.1, hors réseau, sur la copie fetchNpmDeps au verrou caché redaté (NC2) : les références distribution
#        portent des empreintes, autour de 70 (incertain).
#   E4 : témoin de GA4 : NIX_CURL_FLAGS est bien dans l'environnement du client au moment de nix build (longueur > 0), et le
#        serveur reçoit encore 4 requêtes sans authentification.
#   E5 : sbomnix sur un fetchurl qui reçoit pname et version (is-number, 7.0.0), licence posée à la main, exposé sous is-number :
#        PURL pkg:nix/is-number@7.0.0 et licence MIT (incertain).
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
SX=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/sbomnix
NB=$(dirname "$(readlink -f "$(command -v nix)")")
HM=$HOME/.cache/supply-chain-argo-l3/hermeto/src
AR=/nix/store/64xc55msgy0hkw8i7dkwrhd356vnm6q9-nodejs-slim-24.22.3-npm/lib/node_modules/npm/node_modules/@npmcli/arborist/lib
T=$W/restes-erratum; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
GA=$W/generic-auth; JB=$GA/generic_e2e_basic_auth.json
U=$(jq -r '.artifacts[0].auth.basic.username' "$JB"); PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB")
esc() { printf '%s' "$1" | sed 's/[^^]/[&]/g; s/\^/\\^/g'; }
masquer() { sed -e "s#$(esc "$PW")#<masqué>#g; s#$(esc "$U")#<nom>#g"; }

principal() {
h "E1 : lectures jusqu'ici hors journal"
echo "  openssl du poste : $(/home/linuxbrew/.linuxbrew/bin/openssl version)"
echo "  test_generic.py :"; grep -n 'expected_output="Could not download"\|HERMETO_TEST_LOCAL_NEXUS") != "1"' "$HM/tests/integration/generic/test_generic.py" | sed 's/^/    /'
echo "  fetchurl, default.nix :"; sed -n '164p;187p;335,337p;387p' "$S/pkgs/build-support/fetchurl/default.nix" | sed 's/^/    /'
echo "  arborist, shrinkwrap.js l. 193-203 :"; sed -n '193,203p' "$AR/shrinkwrap.js" | cut -c1-140 | sed 's/^/    /'
echo "  Hermeto, models.py (validateurs des champs) :"; sed -n '93,96p;110,113p' "$HM/hermeto/core/package_managers/generic/models.py" | sed 's/^/    /'
echo "  Hermeto, main.py (ordre : lecture du verrou, puis téléchargement) :"; grep -n 'lockfile = _load_lockfile\|asyncio.run(' "$HM/hermeto/core/package_managers/generic/main.py" | sed 's/^/    /'
echo "  generic-auth.nix : identifiants pris tels quels dans le verrou (lignes) :"; grep -n 'a.basic.username\|a.bearer.value' "$D/generic-auth.nix" | sed 's/^/    /'

h "E2 : identité de la sortie de RC2"
R=$(nix build --impure --no-link --print-out-paths --expr "(builtins.head (import $D/generic-auth.nix { verrou = \"$W/generic-auth/generic_file_not_reachable.json\"; mode = \"aucune\"; prefixe = \"rc2\"; somme = \"sha256:31e066137a962676e89f69d1b65382de95a7ef7d914b8cb956f41ea72e0f516b\"; }).fichiers)" 2> "$O/e2.log")
echo "  sortie ${R:-aucune} ; sha256 $(sha256sum < "$R" | cut -c1-64)"
echo "  entrées : $(tar tzf "$R" 2> /dev/null | wc -l) ; premières : $(tar tzf "$R" 2> /dev/null | head -3 | tr '\n' ' ')"

h "E3 : cyclonedx-npm hors réseau sur la copie fetchNpmDeps au verrou caché redaté"
C=$W/npm-cause/npm-fetch-hors-redate
X=$(nix build --impure --no-link --print-out-paths --expr "(import $D/npm.nix { src = \"$W/npm/src\"; }).outils" 2> /dev/null)
CLI=$W/npm/outil/node_modules/@cyclonedx/cyclonedx-npm/bin/cyclonedx-npm-cli.js
echo "  verrou caché $(stat -c %Y "$C/node_modules/.package-lock.json") ; outil $(jq -r .version "$W/npm/outil/node_modules/@cyclonedx/cyclonedx-npm/package.json")"
(cd "$C" && env -i HOME="$T/e3.home" npm_config_cache="$T/e3.home/cache" PATH="$X/bin:/usr/bin:/bin" LC_ALL=C unshare -rn \
   node "$CLI" --output-format JSON --output-file "$O/e3.cdx.json" > "$O/e3.log" 2>&1)
echo "  code $? ; $(stats "$O/e3.cdx.json" 2> /dev/null)"
for f in "$O/e3.cdx.json" "$W/npm-fetch/sorties/hors.cdx.json" "$W/npm/sorties/enligne.cdx.json"; do
  jq -r --arg f "${f#$W/}" '[.components[], (.components[] | .components[]?)] | "  \($f) : composants \(length) | avec référence distribution \([.[] | select([.externalReferences[]? | select(.type == "distribution")] | length > 0)] | length) | distribution avec empreinte \([.[] | select(([.externalReferences[]? | select(.type == "distribution") | (.hashes // []) | length] | add // 0) > 0)] | length)"' "$f"
done

h "E4 : témoin de GA4, présence de NIX_CURL_FLAGS dans l'environnement du client"
python3 -I "$D/serveur-auth.py" 18443 "$JB" "$(nix build --impure --no-link --print-out-paths --expr "(builtins.getFlake \"$NP\").legacyPackages.x86_64-linux.fetchurl { url = \"https://files.pythonhosted.org/packages/py2.py3/s/six/six-1.17.0-py2.py3-none-any.whl\"; hash = \"$(jq -r '.artifacts[0].checksum' "$JB")\"; name = \"ga-source-six-1.17.0-py2.py3-none-any.whl\"; }" 2> /dev/null)" "$GA/cert.pem" "$GA/cle.pem" "$O/serveur.jsonl" > "$O/serveur.out" 2>&1 & P1=$!
trap 'kill $P1 2> /dev/null' EXIT
timeout 20 bash -c 'until ss -ltn | grep -q ":18443 "; do sleep 0.2; done'
e4() {
  echo "  NIX_CURL_FLAGS dans l'environnement de nix build : $(printenv NIX_CURL_FLAGS | wc -c) caractères ; exportée : $(env | grep -c '^NIX_CURL_FLAGS=')"
  nix build -L --impure --no-link --expr "(builtins.head (import $D/generic-auth.nix { verrou = \"$JB\"; mode = \"aucune\"; prefixe = \"ga4c\"; }).fichiers)" > "$O/e4.log" 2>&1
  echo "  nix build : code $?"
}
NIX_CURL_FLAGS="-u $U:$PW" e4
echo "  requêtes reçues : $(jq -s -r 'group_by([.methode, .auth, .statut]) | map("\(.[0].methode) auth \(.[0].auth) statut \(.[0].statut) ×\(length)") | join(" ; ")' "$O/serveur.jsonl")"
kill $P1 2> /dev/null; wait $P1 2> /dev/null

h "E5 : fetchurl avec pname et version, licence posée à la main, attribut is-number"
F=$T/flake-pv; mkdir -p "$F"
cp "$D/generic-flake.nix" "$F/flake.nix"; cp "$W/generic/generic_e2e.json" "$F/verrou.json"; echo '{ "meta": true, "nomPaquet": true, "pnameVersion": true }' > "$F/parametres.json"
r=$(nix build --no-link --print-out-paths "path:$F#tout" 2> "$O/e5-construire.log"); echo "  flake : code $? ; $r"
echo "  is-number : name $(nix eval --raw "path:$F#is-number.name" 2> /dev/null) ; pname $(nix eval --raw "path:$F#is-number.pname" 2> /dev/null) ; version $(nix eval --raw "path:$F#is-number.version" 2> /dev/null) ; sortie $(nix eval --raw "path:$F#is-number.outPath" 2> /dev/null)"
c=$T/e5.home; mkdir -p "$c"
(cd "$c" && env -i HOME="$c" XDG_CACHE_HOME="$c/.cache" PATH="$NB:/usr/bin:/bin" NIX_REMOTE=daemon LC_ALL=C.UTF-8 \
   "$SX" --cdx "$O/e5.cdx.json" "path:$F#tout" > "$O/e5.log" 2>&1)
echo "  sbomnix : code $? ; $(stats "$O/e5.cdx.json" 2> /dev/null)"
jq -r '(.components // [])[] | "    \(.type) | \(.name)@\(.version // "") | \(.purl // "sans purl") | licences \([.licenses[]? | .license.id // .license.name // .expression] | join(","))"' "$O/e5.cdx.json" 2> /dev/null
h "fin"
}

principal 2>&1 | masquer
