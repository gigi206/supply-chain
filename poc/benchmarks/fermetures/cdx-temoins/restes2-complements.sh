#!/usr/bin/env bash
# Restes, deuxième passe, compléments (C0 à C3), 01/12/2026, après les journaux restes2-npm-1, restes2-maven-1 et la lecture
# restes2-lecture-2. Prédictions, commitées avant le lancement :
#   C0 (contrôles) : sans ignorer, les dérivations de N1 et de N2 ne changent pas ; sans attrNom, les attributs exposés pour les
#      paramètres de X2 restent ["ant","ant-launcher","default","tout"].
#   C1 (N2 bis) : importNpmLock, vraie construction, cyclonedx-npm avec --ignore-npm-errors : code 0 ; 0 empreinte de
#      référence.
#   C2 (X2 bis) : meta, asl20, nom de fichier gardé, exposé sous l'attribut ant.jar, son nom dans le store : sbomnix reprend
#      Apache-2.0 ; version vide ; PURL pkg:nix/ant.jar. Le refus de X2 tiendrait alors au nom d'attribut que sbomnix cherche
#      (le pname qu'il tire du nom dans le store, ici ant.jar), et non au filtre des noms d'archive (L4 : ant.jar n'est pas
#      écarté).
#   C3 : lecture, sans prédiction : traitement des erreurs d'acceptation par socketserver, et erreurs notées par le serveur
#      pendant B2.
source "$(dirname "$0")/commun.sh"
SX=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/sbomnix
NB=$(dirname "$(readlink -f "$(command -v nix)")")
T=$W/restes2-complements; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
E=$D/npm-construction.nix; OUTIL=$W/npm/outil; SF=$W/npm-fetch/src; SI=$W/npm/src
# sommes relevées au journal cdx-temoin-restes2-npm-1 (N0)
NH=sha256-wPzw+IXw/kAsDnwX5/6TdfqwO1fSGfuh/0XSLMhxEtc=
GH=sha256-bZ16c80xOiCjWjc3Pbkullu/Aohq15jtQDzMwQmTsS8=
N1=/nix/store/s25s64yv4qhagfs5xil38cdrfncbjk09-cdx-temoin-npm-fetch-construction-0
N2=/nix/store/9dd2yvhw1bq0wcvr7x835v1scp1nc5wm-cdx-temoin-npm-construction-0
AF="voie = \"fetch\"; src = \"$SF\"; npmDepsHash = \"$NH\"; outil = \"$OUTIL\";"
AI="voie = \"import\"; src = \"$SI\"; isNumberLocal = true; isPositiveHash = \"$GH\"; outil = \"$OUTIL\";"

h "C0 : contrôles des deux ajouts"
for v in "N1|$AF|$N1" "N2|$AI|$N2"; do
  IFS='|' read -r n a s <<< "$v"
  d=$(nix eval --impure --raw --expr "(import $E { $a }).drvPath" 2> "$O/c0-$n.log")
  echo "  $n : dérivation $([ -n "$d" ] && [ "$d" = "$(nix-store -q --deriver "$s")" ] && echo "inchangée ($(basename "$d"))" || echo "CHANGÉE ($d ; journal $(nix-store -q --deriver "$s"))")"
done
F0=$T/flake-c0; mkdir -p "$F0"; cp "$D/generic-flake.nix" "$F0/flake.nix"; assembler generic generic_e2e_maven "$T/scenario" > /dev/null
yq -o=json . "$T/scenario/artifacts.lock.yaml" > "$T/maven.json"; cp "$T/maven.json" "$F0/verrou.json"
echo '{ "meta": true, "licence": "asl20" }' > "$F0/parametres.json"
echo "  attributs exposés, paramètres de X2 : $(nix eval --json "path:$F0#packages.x86_64-linux" --apply builtins.attrNames 2> /dev/null)"

h "C1 (N2 bis) : importNpmLock, vraie construction, cyclonedx-npm avec --ignore-npm-errors"
M=$(nix build -L --impure --no-link --print-out-paths --expr "import $E { $AI ignorer = true; }" 2> "$O/c1.log")
echo "  code $? ; ${M:-aucune sortie}"
if [ -n "$M" ]; then
  c=$M/constat
  echo "  $(cat "$c/variable.txt") ; npm ls : code $(cat "$c/npm-ls.code") | avec integrity $(jq '[.. | objects | select(.integrity)] | length' "$c/npm-ls.json")"
  echo "  cyclonedx-npm : code $(cat "$c/cdx.code") ; $(stats "$c/cdx.json" 2> /dev/null)"
  jq -r '[.components[], (.components[] | .components[]?)] | "  composants \(length) | avec référence distribution \([.[] | select([.externalReferences[]? | select(.type == "distribution")] | length > 0)] | length) | distribution avec empreinte \([.[] | select(([.externalReferences[]? | select(.type == "distribution") | (.hashes // []) | length] | add // 0) > 0)] | length)"' "$c/cdx.json" 2> /dev/null
  echo "  références distribution, premières URL : $(jq -r '[.components[] | .externalReferences[]? | select(.type == "distribution") | .url] | .[0:3] | join(" ")' "$c/cdx.json" 2> /dev/null | sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g')"
  grep -c 'npm-ls exited with errors' "$c/cdx.log" | sed 's/^/  messages « npm-ls exited with errors » : /'
else tail -5 "$O/c1.log" | cut -c1-200 | sed 's/^/    /'; fi

h "C2 (X2 bis) : meta, asl20, nom de fichier gardé, exposé sous son nom dans le store"
F=$T/flake-c2; mkdir -p "$F"; cp "$D/generic-flake.nix" "$F/flake.nix"; cp "$T/maven.json" "$F/verrou.json"
echo '{ "meta": true, "licence": "asl20", "attrNom": true }' > "$F/parametres.json"
r=$(nix build --no-link --print-out-paths "path:$F#tout" 2> "$O/c2-construire.log"); echo "  flake : code $? ; $r"
echo "  attributs : $(nix eval --json "path:$F#packages.x86_64-linux" --apply builtins.attrNames 2> /dev/null) ; licence lue par nix eval sous \"ant.jar\" : $(nix eval --raw "path:$F#packages.x86_64-linux.\"ant.jar\".meta.license.spdxId" 2> /dev/null)"
cc=$T/c2.home; mkdir -p "$cc"
(cd "$cc" && env -i HOME="$cc" XDG_CACHE_HOME="$cc/.cache" PATH="$NB:/usr/bin:/bin" NIX_REMOTE=daemon LC_ALL=C.UTF-8 \
   "$SX" --cdx "$O/c2.cdx.json" "path:$F#tout" > "$O/c2.log" 2>&1)
echo "  sbomnix : code $? ; $(stats "$O/c2.cdx.json" 2> /dev/null)"
jq -r '(.components // [])[] | select(.name | test("ant")) | "    \(.name)@\(.version // "") | \(.purl // "sans purl") | licences \([.licenses[]? | .license.id // .license.name // .expression] | join(","))"' "$O/c2.cdx.json" 2> /dev/null

h "C3 : lecture, erreurs d'acceptation dans socketserver, et sortie du serveur pendant B2"
python3 -I -c 'import inspect, socketserver; print(inspect.getsource(socketserver.BaseServer._handle_request_noblock))' | grep -v '^\s*$' | grep -v '"""\|^        [A-Z]' | sed 's/^/  /'
echo "  restes2-nix, serveur-18443.out, lignes d'erreur distinctes :"
grep -E '^[A-Za-z_.]*(Error|Exception)' "$W/restes2-nix/sorties/serveur-18443.out" | cut -c1-160 | sort | uniq -c | sed 's/^/   /'
h "fin"
