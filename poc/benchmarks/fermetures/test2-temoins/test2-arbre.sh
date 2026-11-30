#!/usr/bin/env bash
# Lecture seule dans /home/gigi/test2 : arbre direct/indirect et licences des SBOM app (Go) et yarn.
set -uo pipefail
T=/home/gigi/test2
O=$T/sbom-pipeline/out
echo "## date : $(date -u +%FT%TZ)"
for f in app.cdx.json yarn.cdx.json bin.cdx.json; do
  echo "### $f"
  jq -c '
    (.metadata.component["bom-ref"]) as $root
    | (.dependencies // []) as $d
    | ($d | map({key: .ref, value: (.dependsOn // [])}) | from_entries) as $g
    | ([.components[] | .["bom-ref"]]) as $all
    | {
        racine: ($root | .[0:90]),
        directes_de_la_racine: (($g[$root] // []) | length),
        noeuds_sans_entree_dans_dependencies: ([$all[] | select($g[.] == null)] | length),
        atteignables_depuis_racine: (
          [ $root ] as $start
          | {seen: {}, todo: $start}
          | until(.todo | length == 0;
              (.todo[0]) as $n
              | if .seen[$n] then .todo |= .[1:]
                else .seen[$n] = true | .todo = (.todo[1:] + ($g[$n] // []))
                end)
          | .seen | length),
        composants: ($all | length)
      }' "$O/$f"
done
echo "## go.mod : require directs et indirects (module principal)"
awk '/^require \(/{b=1;next} b&&/^\)/{b=0} b{print} /^require [^(]/{sub(/^require /,"");print}' "$T/traefik/go.mod" > /tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out/req.txt
R=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out/req.txt
echo "require : $(grep -c . "$R") ; dont // indirect : $(grep -c '// indirect' "$R") ; directs : $(grep -v -c '// indirect' "$R")"
echo "## app : propriétés et marques de portée sur les composants"
jq -c '[.components[] | (.properties // [])[] | .name] | group_by(.) | map({(.[0]): length}) | add' "$O/app.cdx.json"
jq -c '[.components[] | .scope // "absent"] | group_by(.) | map({(.[0]): length}) | add' "$O/app.cdx.json"
echo "## app : forme des licences (acknowledgement, id ou expression ou nom)"
jq -c '[.components[] | (.licenses // [])[] | {ack: (.license.acknowledgement // .acknowledgement // "absent"), forme: (if .license.id then "id" elif .license.name then "name" elif .expression then "expression" else "autre" end)}] | group_by(.) | map({k: (.[0]|tostring), n: length})' "$O/app.cdx.json"
echo "app : composants sans licence :"
jq -r '.components[] | select((.licenses // []) | length == 0) | "\(.name)@\(.version)"' "$O/app.cdx.json"
echo "## yarn : forme des licences et portée"
jq -c '[.components[] | (.licenses // [])[] | {ack: (.license.acknowledgement // .acknowledgement // "absent"), forme: (if .license.id then "id" elif .license.name then "name" elif .expression then "expression" else "autre" end)}] | group_by(.) | map({k: (.[0]|tostring), n: length})' "$O/yarn.cdx.json"
jq -c '[.components[] | .scope // "absent"] | group_by(.) | map({(.[0]): length}) | add' "$O/yarn.cdx.json"
jq -c '[.components[] | (.properties // [])[] | .name] | group_by(.) | map({(.[0]): length}) | add' "$O/yarn.cdx.json"
echo "## package.json de l'interface : dépendances déclarées"
jq -c '{dependencies: (.dependencies // {} | length), devDependencies: (.devDependencies // {} | length), optionalDependencies: (.optionalDependencies // {} | length), peerDependencies: (.peerDependencies // {} | length)}' "$T/traefik/webui/package.json"
echo "## yarn.lock : entrées"
grep -c -E '^"[^ ].*":$' "$T/traefik/webui/yarn.lock"
