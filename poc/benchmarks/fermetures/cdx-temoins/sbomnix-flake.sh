#!/usr/bin/env bash
# sbomnix 1.10.0 sur une cible de flake (SM0 à SM3), 01/12/2026 : le scénario generic_e2e en flake (generic-flake.nix), sans meta
# puis avec une licence posée à la main, et une cible de nixpkgs (hello) en témoin positif. Dossiers de flake hors de git.
source "$(dirname "$0")/commun.sh"
T=$W/sbomnix-flake; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
SX=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/sbomnix
P=$(dirname "$SX")/../lib/python3.14/site-packages/sbomnix
NB=$(dirname "$(readlink -f "$(command -v nix)")")

h "SM0 : lectures (K) et préparation"
echo "  package_meta.nix : $(grep -n 'Python accepts only rows whose drvPath/outPath' "$P/package_meta.nix" | tr -s ' ')"
echo "  meta.py : $(grep -n 'store-path targets\|No package metadata matched' "$P"/*.py | tr -s ' ' | cut -c1-160 | tr '\n' '|')"
for v in sans avec; do
  F=$T/flake-$v; mkdir -p "$F"
  cp "$D/generic-flake.nix" "$F/flake.nix"; cp "$W/generic/generic_e2e.json" "$F/verrou.json"
  [ $v = avec ] && echo '{ "meta": true }' > "$F/parametres.json" || echo '{ "meta": false }' > "$F/parametres.json"
  r=$(nix build --no-link --print-out-paths "path:$F#tout" 2> "$O/construire-$v.log"); echo "  flake $v : code $? ; $r"
  dt=$(nix eval --raw "path:$F#tout.drvPath" 2> /dev/null)
  echo "    tout $dt ; dérivation du fichier (référence de tout) $(nix-store -q --references "$dt" 2> /dev/null | grep 'is-number' | tr '\n' ' ')"
done
echo "  flake avec, fichier exposé : drv $(nix eval --raw "path:$T/flake-avec#\"is-number-7.0.0.tgz\".drvPath" 2> /dev/null) ; licence lue par nix eval $(nix eval --json "path:$T/flake-avec#\"is-number-7.0.0.tgz\".meta.license.spdxId" 2> /dev/null)"
echo "  flake sans, licence lue par nix eval (sur tout) : $(nix eval --json "path:$T/flake-sans#tout.meta.license" 2>&1 | head -1 | cut -c1-120)"
H=github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888#hello
r=$(nix build --no-link --print-out-paths "$H" 2> "$O/construire-hello.log"); echo "  hello : code $? ; $r ; licence lue par nix eval : $(nix eval --json "$H.meta.license.spdxId" 2> /dev/null)"

sx() { # nom cible
  local c=$T/$1.home; mkdir -p "$c"
  (cd "$c" && env -i HOME="$c" XDG_CACHE_HOME="$c/.cache" PATH="$NB:/usr/bin:/bin" NIX_REMOTE=daemon LC_ALL=C.UTF-8 \
     "$SX" --cdx "$O/$1.cdx.json" --spdx "$O/$1.spdx.json" --csv "$O/$1.csv" "$2" > "$O/$1.log" 2>&1)
  echo "  $1 : code $? ; $(stats "$O/$1.cdx.json" 2> /dev/null)"
  grep -iE 'meta|licen|flake|store-path' "$O/$1.log" | sed -E 's/^[0-9: ,.-]+//' | sort | uniq -c | head -6 | cut -c1-200 | sed 's/^/    /'
  jq -r '[.metadata.component] + (.components // []) | .[] | "    \(.type) | \(.name)@\(.version // "") | \(.purl // "sans purl") | licences \([.licenses[]? | .license.id // .license.name // .expression] | join(",")) | cpe \(.cpe // "aucun")"' "$O/$1.cdx.json" 2> /dev/null | head -8
}
h "SM1 : cible de flake, sans meta"; sx sm1-sans "path:$T/flake-sans#tout"
h "SM2 : cible de flake, licence posée par le témoin (meta.license, fichier exposé)"; sx sm2-avec "path:$T/flake-avec#tout"
h "SM3 : témoin positif, hello de nixpkgs 9de57ddb"; sx sm3-hello "$H"
h "fin"
