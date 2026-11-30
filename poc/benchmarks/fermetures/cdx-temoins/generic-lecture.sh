#!/usr/bin/env bash
# Témoin generic, relecture (journal 2) : au journal 1, la lecture des dérivations (GN1) a échoué, car Nix 2.34 range
# nix derivation show sous .derivations, avec la somme dans structuredAttrs. On relit aussi la nature des 62 lignes d'écart
# en --buildtime (GN8) et ce que sbomnix dit des métadonnées. Lecture seule des dérivations et des sorties gardées.
source "$(dirname "$0")/commun.sh"
T=$W/generic; O=$T/sorties; E=$D/generic.nix
for s in generic_e2e generic_e2e_maven; do
  h "GN1, $s : la somme du verrou dans chaque dérivation"
  J=$T/$s.json
  for d in $(nix eval --impure --raw --expr "builtins.concatStringsSep \" \" (map (f: f.drvPath) (import $E { verrou = \"$J\"; }).fichiers)" 2> /dev/null); do
    nix derivation show "$d" 2> /dev/null | jq -r '.derivations[] | "  \(.name) : hash \(.structuredAttrs.hash) | outputHashAlgo \(.structuredAttrs.outputHashAlgo) | outputHash \(.structuredAttrs.outputHashAlgo):\(.structuredAttrs.outputHash) | sortie \(.outputs.out.hash) (\(.outputs.out.method)) | urls \(.structuredAttrs.urls | join(" "))"'
    r=$(nix derivation show "$d" 2> /dev/null | jq -r '.derivations[].outputs.out.hash')
    echo "    sortie en base16 : $(nix hash convert --hash-algo sha256 --to base16 "$r" 2> /dev/null) ; dans le verrou : $(jq -r --arg n "$(basename "$d" .drv | cut -d- -f2-)" '.artifacts[] | select((.filename // .download_url) | endswith($n)) | .checksum' "$J")"
  done
  h "GN8, $s : lignes d'écart entre --buildtime hors réseau et en ligne"
  diff <(normaliser "$O/$s-build-hors.cdx.json") <(normaliser "$O/$s-build-en.cdx.json") > "$O/$s-build.diff"
  echo "  lignes < ou > : $(grep -c '^[<>]' "$O/$s-build.diff") ; dont avec \"cpe\" : $(grep '^[<>]' "$O/$s-build.diff" | grep -c '"cpe"') ; composants avec cpe, hors réseau $(jq '[.components[] | select(.cpe)] | length' "$O/$s-build-hors.cdx.json"), en ligne $(jq '[.components[] | select(.cpe)] | length' "$O/$s-build-en.cdx.json")"
  h "sbomnix, $s : ce que dit le journal sur les métadonnées et les licences"
  for m in build-en run-en; do grep -iE 'meta|licen|flake|nixpkgs' "$O/$s-$m.log" | sort | uniq -c | head -4 | cut -c1-200 | sed "s/^/  $m : /"; done
done
