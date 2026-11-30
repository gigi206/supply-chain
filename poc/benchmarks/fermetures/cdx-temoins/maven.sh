#!/usr/bin/env bash
# Témoin Maven (MV1 à MV7) : buildMavenPackage avec un but de cyclonedx-maven-plugin, construction sans réseau dans Nix,
# passages en ligne hors de Nix, et passages hors réseau avec ou sans le dépôt de Nix.
# (journal 1 : makeAggregateBom refuse « -o » ; journal 2 : variantes makeBom, et Maven sans « -o » mais sans réseau.)
source "$(dirname "$0")/commun.sh"
T=$W/maven; O=$T/sorties
mkdir -p "$O"
h "début du témoin Maven"
assembler maven maven_e2e "$T/src"
E=$D/maven.nix
nb() { nix build -L --impure --no-link --print-out-paths --expr "(import $E { src = \"$T/src\"; mvnHash = \"$1\"; $4 }).$2" 2> "$O/$3.log"; }

nix_variante() { # nom arguments : passe fakeHash, dépôt, construction sans réseau dans Nix
  h "Nix, $1 ($2) : passe 1, empreinte inconnue"
  nb "$FAUX" depot "$1-passe1" "$2" > /dev/null; local mh; mh=$(empreinte_obtenue "$O/$1-passe1.log"); echo "  empreinte obtenue au premier téléchargement : $mh"
  echo "  dans la dérivation qui télécharge : compilations $(grep -c -E 'Compiling [0-9]+ source file' "$O/$1-passe1.log") ; jar du projet $(grep -c -E 'Building jar: .*demo-0.0.1-SNAPSHOT.jar' "$O/$1-passe1.log") ; repackage $(grep -c -E 'spring-boot[-a-z]*:[0-9.]+:repackage' "$O/$1-passe1.log") ; but CycloneDX $(grep -c -E 'cyclonedx[-a-z]*:2\.9\.3:make' "$O/$1-passe1.log") ; $(grep -E 'BUILD (SUCCESS|FAILURE)' "$O/$1-passe1.log" | tail -1 | sed 's/.*\] //')"
  R=$(nb "$mh" depot "$1-depot" "$2"); echo "  dépôt : $R ; $(du -sh "$R" | cut -f1) ; $(find "$R" -name '*.jar' | wc -l) jar, $(find "$R" -name '*.pom' | wc -l) pom"
  local p; p=$(nb "$mh" projet "$1-construction" "$2"); echo "  construction : code $? ; sortie : ${p:-aucune}"
  grep -E 'cyclonedx[-a-z]*:2\.9\.3|BUILD (SUCCESS|FAILURE)|requires online|ERROR\] Failed' "$O/$1-construction.log" | head -4 | cut -c1-220 | sed 's/^/    /'
  mkdir -p "$O/$1"; [ -n "$p" ] && [ -s "$p/bom.json" ] && cp "$p/bom.json" "$O/$1/bom.json"
  echo "$mh" > "$O/$1.mvnHash"
}
nix_variante nix-agg-o 'but = "makeAggregateBom"; horsLigne = true;'
nix_variante nix-agg 'but = "makeAggregateBom"; horsLigne = false;'
nix_variante nix-bom-o 'but = "makeBom"; horsLigne = true;'
R=$(nb "$(cat "$O/nix-agg.mvnHash")" depot depot-agg 'but = "makeAggregateBom";')
X=$(nb "$FAUX" outils outils ""); echo "  outils : $("$X/bin/mvn" --version 2>&1 | head -1) ; java $(ls "$X/lib/openjdk/bin/java" > /dev/null 2>&1 && "$X/lib/openjdk/bin/java" -version 2>&1 | head -1)"

lancer() { # nom réseau(oui|non) dépôt(vide|nix) but option-o(oui|non)
  local c=$T/$1; chmod -R u+w "$c" "$c.home" 2> /dev/null; rm -rf "$c" "$c.home"; cp -r "$T/src" "$c"; mkdir -p "$c.home/m2"
  [ "$3" = nix ] && { cp -r "$R/.m2/." "$c.home/m2/"; chmod -R u+w "$c.home/m2"; }
  local pre=() off=(); [ "$2" = non ] && pre=(unshare -rn); [ "$5" = oui ] && off=(-o)
  (cd "$c" && env -i HOME="$c.home" PATH="$X/bin:/usr/bin:/bin" LC_ALL=C.UTF-8 "${pre[@]}" \
     mvn -B "${off[@]}" -s settings.xml -Dmaven.repo.local="$c.home/m2" -DskipTests package "org.cyclonedx:cyclonedx-maven-plugin:2.9.3:$4" > "$O/$1.log" 2>&1)
  echo "  $1 : code $? ; $(grep -E 'BUILD (SUCCESS|FAILURE)' "$O/$1.log" | tail -1 | sed 's/.*\] //') ; SBOM : $([ -s "$c/target/bom.json" ] && echo oui || echo non)"
  grep -E '^\[ERROR\]' "$O/$1.log" | head -2 | cut -c1-220 | sed 's/^/    /'
  mkdir -p "$O/$1"; [ -s "$c/target/bom.json" ] && cp "$c/target/bom.json" "$O/$1/bom.json"
  return 0
}
h "MV4 : en ligne hors de Nix, dépôt local vide"; lancer enligne-agg oui vide makeAggregateBom non; lancer enligne-bom oui vide makeBom non
h "MV7 : témoin négatif, hors réseau, dépôt vide, sans -o"; lancer negatif non vide makeAggregateBom non
h "hors réseau hors de Nix, copie du dépôt de Nix"
lancer hors-agg-o non nix makeAggregateBom oui; lancer hors-agg non nix makeAggregateBom non; lancer hors-bom-o non nix makeBom oui

h "MV4 : comparaisons (chemin du bac à sable de Nix, /build/source, et copies de travail remplacés)"
cmp() { [ -s "$O/$1/bom.json" ] && [ -s "$O/$2/bom.json" ] && echo "  $1 contre $2 : $(comparer "$O/$1/bom.json" "$O/$2/bom.json" "$3" "$4")" || echo "  $1 contre $2 : un SBOM manque"; }
cmp nix-agg enligne-agg /build/source "$T/enligne-agg"
cmp nix-bom-o enligne-bom /build/source "$T/enligne-bom"
cmp hors-agg enligne-agg "$T/hors-agg" "$T/enligne-agg"
cmp hors-bom-o enligne-bom "$T/hors-bom-o" "$T/enligne-bom"
cmp enligne-agg enligne-bom "$T/enligne-agg" "$T/enligne-bom"
[ -s "$O/nix-agg/bom.json" ] && diff <(normaliser "$O/nix-agg/bom.json" | sed "s|/build/source|COPIE|g") <(normaliser "$O/enligne-agg/bom.json" | sed "s|$T/enligne-agg|COPIE|g") | head -16 | cut -c1-200 | sed 's/^/    /'
h "MV5 : contenu"
for f in nix-agg-o nix-agg nix-bom-o enligne-agg enligne-bom hors-agg-o hors-agg hors-bom-o; do [ -s "$O/$f/bom.json" ] && echo "  $f : $(stats "$O/$f/bom.json") ; specVersion $(jq -r .specVersion "$O/$f/bom.json")"; done
echo "  empreintes, algorithmes : $(jq -r '[.components[] | .hashes[]?.alg] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$O/enligne-agg/bom.json")"
echo "  licences, formes : $(jq -r '[.components[] | .licenses[]? | keys[0]] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$O/enligne-agg/bom.json")"
echo "  portées : $(jq -r '[.components[] | .scope // "-"] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$O/enligne-agg/bom.json")"
h "MV6 : contre le SBOM attendu de Hermeto"
ecarts "$I/maven/scenarios/maven_e2e/out/bom.json" "$O/enligne-agg/bom.json"
echo "  chez Hermeto, PURL de plugins (maven-*-plugin ou *-maven-plugin) : $(jq -r '.components[].purl' "$I/maven/scenarios/maven_e2e/out/bom.json" | grep -c -E 'maven-[a-z-]+-plugin@|-maven-plugin@') ; avec type=pom : $(jq -r '.components[].purl' "$I/maven/scenarios/maven_e2e/out/bom.json" | grep -c 'type=pom')"
h "fin du témoin Maven ; sha256 des SBOM gardés"
(cd "$O" && sha256sum ./*/bom.json) | sed 's/^/  /'
