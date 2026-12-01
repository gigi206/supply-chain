#!/usr/bin/env bash
# Restes, deuxième passe : entrées maven de generic sous une cible de flake (X0 à X3), 01/12/2026. Scénario generic_e2e_maven du
# corpus (ant et ant-launcher 1.10.14, Maven Central), gabarit generic-flake.nix étendu aux entrées maven ; sbomnix 1.10.0 sur
# path:<flake>#tout, comme E5. Prédictions, commitées avant le lancement :
#   X0 (contrôle du gabarit) : pour les paramètres de SM1, de SM2 bis et de E5 sur generic_e2e, le drvPath de tout et la liste
#      des attributs exposés sont les mêmes avec le gabarit de 622e1fda et avec le gabarit étendu.
#   X1 : sans meta : composants ant.jar et ant-launcher.jar, sans version ni licence ; PURL pkg:nix/ant.jar.
#   X2 : meta, licence asl20 posée à la main, nom de fichier gardé (ant.jar), exposé sous ant : la licence Apache-2.0 est
#      reprise, car le filtre des noms d'archive de sbomnix ne liste pas .jar ; version vide (incertain).
#   X3 : meta, asl20, pname et version tirés des attributs maven : pkg:nix/ant@1.10.14 et pkg:nix/ant-launcher@1.10.14, avec
#      Apache-2.0.
#   Dans les trois : le groupe Maven (org.apache.ant) n'apparaît dans aucune PURL.
source "$(dirname "$0")/commun.sh"
SX=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/sbomnix
NB=$(dirname "$(readlink -f "$(command -v nix)")")
T=$W/restes2-maven; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
assembler generic generic_e2e_maven "$T/scenario" > /dev/null
yq -o=json . "$T/scenario/artifacts.lock.yaml" > "$T/maven.json"
git -C "$F" show 622e1fda:poc/benchmarks/fermetures/cdx-temoins/generic-flake.nix > "$T/ancien-gabarit.nix"

flake() { # dossier gabarit verrou paramètres(JSON)
  mkdir -p "$1"; cp "$2" "$1/flake.nix"; cp "$3" "$1/verrou.json"; echo "$4" > "$1/parametres.json"
}

h "X0 : contrôle du gabarit étendu, scénario generic_e2e"
for p in '{ "meta": false }' '{ "meta": true, "nomPaquet": true }' '{ "meta": true, "nomPaquet": true, "pnameVersion": true }'; do
  flake "$T/x0-ancien" "$T/ancien-gabarit.nix" "$W/generic/generic_e2e.json" "$p"
  flake "$T/x0-nouveau" "$D/generic-flake.nix" "$W/generic/generic_e2e.json" "$p"
  a=$(nix eval --raw "path:$T/x0-ancien#tout.drvPath" 2> "$O/x0.log"); b=$(nix eval --raw "path:$T/x0-nouveau#tout.drvPath" 2>> "$O/x0.log")
  la=$(nix eval --json "path:$T/x0-ancien#packages.x86_64-linux" --apply builtins.attrNames 2>> "$O/x0.log"); lb=$(nix eval --json "path:$T/x0-nouveau#packages.x86_64-linux" --apply builtins.attrNames 2>> "$O/x0.log")
  echo "  $p : drvPath $([ -n "$a" ] && [ "$a" = "$b" ] && echo "identique ($(basename "$a"))" || echo "DIFFÉRENT ($a | $b)") ; attributs $([ "$la" = "$lb" ] && echo "identiques $la" || echo "DIFFÉRENTS $la | $lb")"
  rm -rf "$T/x0-ancien" "$T/x0-nouveau"
done

h "verrou maven du scénario"
jq -r '.artifacts[] | "  \(.filename) | \(.attributes.group_id):\(.attributes.artifact_id):\(.attributes.version) | \(.checksum)"' "$T/maven.json"

sb() { # nom paramètres(JSON)
  local n=$1 F=$T/flake-$1
  flake "$F" "$D/generic-flake.nix" "$T/maven.json" "$2"
  local r; r=$(nix build --no-link --print-out-paths "path:$F#tout" 2> "$O/$n-construire.log"); echo "  $n $2 : flake, code $? ; $r"
  echo "    attributs : $(nix eval --json "path:$F#packages.x86_64-linux" --apply builtins.attrNames 2> /dev/null)"
  local c=$T/$n.home; mkdir -p "$c"
  (cd "$c" && env -i HOME="$c" XDG_CACHE_HOME="$c/.cache" PATH="$NB:/usr/bin:/bin" NIX_REMOTE=daemon LC_ALL=C.UTF-8 \
     "$SX" --cdx "$O/$n.cdx.json" "path:$F#tout" > "$O/$n.log" 2>&1)
  echo "    sbomnix : code $? ; $(stats "$O/$n.cdx.json" 2> /dev/null)"
  jq -r '(.components // [])[] | select(.name | test("ant")) | "      \(.name)@\(.version // "") | \(.purl // "sans purl") | licences \([.licenses[]? | .license.id // .license.name // .expression] | join(","))"' "$O/$n.cdx.json" 2> /dev/null
  echo "    PURL qui nomment org.apache.ant : $(grep -c 'org.apache.ant\|org/apache/ant' "$O/$n.cdx.json")"
  printf '%s' "$r" > "$O/$n.sortie"
}
h "X1 : sans meta"; sb x1 '{ "meta": false }'
h "licence déclarée par l'archive ant (META-INF/LICENSE de la sortie de X1)"
J=$(find -L "$(cat "$O/x1.sortie")" -name 'ant.jar' | head -1)
echo "  $(readlink -f "$J") : $(python3 -I -c 'import sys, zipfile; z = zipfile.ZipFile(sys.argv[1]); print(" ".join(z.read("META-INF/LICENSE").decode().split()[:5]))' "$J" 2>&1)"
h "X2 : meta, asl20, nom de fichier gardé"; sb x2 '{ "meta": true, "licence": "asl20" }'
h "X3 : meta, asl20, pname et version des attributs maven"; sb x3 '{ "meta": true, "licence": "asl20", "pnameVersion": true }'
h "fin"
