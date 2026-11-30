#!/usr/bin/env bash
# Lecture des SBOM gardés du témoin npm (sans relance) : écarts par composant entre le node_modules de Nix et npm ci.
source "$(dirname "$0")/commun.sh"
O=$W/npm/sorties
par_composant() { # SBOM -> une ligne par composant : purl | licences | url de distribution | empreinte de la référence
  jq -r '.components[] | "\(.purl) | \([.licenses[]? | .license.id // .license.name // .expression] | join(",")) | \([.externalReferences[]? | select(.type=="distribution") | .url] | join(",")) | \([.externalReferences[]? | .hashes[]? | .content[0:16]] | join(","))"' "$1" | sort
}
par_composant "$O/hors-ignorer.cdx.json" > "$O/hors-ignorer.composants.txt"
par_composant "$O/enligne-ignorer.cdx.json" > "$O/enligne-ignorer.composants.txt"
h "composants identiques (purl, licences, url, empreinte) : $(comm -12 "$O/hors-ignorer.composants.txt" "$O/enligne-ignorer.composants.txt" | wc -l) sur $(wc -l < "$O/enligne-ignorer.composants.txt")"
h "même purl, champs différents : purl, puis Nix et npm ci"
join -t'|' -j1 <(sed 's/ | /|/g' "$O/hors-ignorer.composants.txt" | sort -t'|' -k1,1) <(sed 's/ | /|/g' "$O/enligne-ignorer.composants.txt" | sort -t'|' -k1,1) \
  | awk -F'|' '$2!=$5 || $3!=$6 || $4!=$7' | head -12 | cut -c1-330 | sed 's/^/  /'
echo "  nombre : $(join -t'|' -j1 <(sed 's/ | /|/g' "$O/hors-ignorer.composants.txt" | sort -t'|' -k1,1) <(sed 's/ | /|/g' "$O/enligne-ignorer.composants.txt" | sort -t'|' -k1,1) | awk -F'|' '$2!=$5 || $3!=$6 || $4!=$7' | wc -l)"
h "urls de distribution, côté Nix : préfixes"
cut -d'|' -f3 "$O/hors-ignorer.composants.txt" | sed -E 's|^ *||; s|(/nix/store/)[a-z0-9]{32}-.*|\1…|; s|(https://[^/]+/).*|\1…|' | sort | uniq -c | sed 's/^/  /'
h "urls de distribution, côté npm ci : préfixes"
cut -d'|' -f3 "$O/enligne-ignorer.composants.txt" | sed -E 's|^ *||; s|(https://[^/]+/).*|\1…|' | sort | uniq -c | sed 's/^/  /'
h "licences : composants sans licence"
grep -E '^\S+ \|  \|' "$O/enligne-ignorer.composants.txt" | cut -d'|' -f1 | sed 's/^/  npm ci : /'
grep -E '^\S+ \|  \|' "$O/hors-ignorer.composants.txt" | cut -d'|' -f1 | sed 's/^/  Nix : /'
h "ms : composants nommés ms dans chaque SBOM"
jq -r '.components[] | select(.name=="ms") | "\(.purl) \(."bom-ref")"' "$O/enligne.cdx.json" | sed 's/^/  npm ci : /'
jq -r '.. | objects | select(.name? == "ms") | "\(.purl) \(."bom-ref")"' "$O/enligne.cdx.json" | sed 's/^/  npm ci, imbriqués compris : /'
h "témoin négatif, erreurs ignorées : composants $(jq '.components | length' "$O/negatif-ignorer.cdx.json")"
h "(journal 6) écarts avec Hermeto, composants imbriqués compris"
for f in hors-ignorer enligne verrou-hors; do echo " $f :"; ecarts "$I/npm/scenarios/npm_smoketest_lockfile3/out/bom.json" "$O/$f.cdx.json"; done
echo "  composants imbriqués : $(jq '[.components[] | .components[]?] | length' "$O/enligne.cdx.json")"
h "(journal 6) cargo, mêmes écarts recomptés avec la fonction modifiée"
ecarts "$I/cargo/scenarios/cargo_e2e/out/bom.json" "$W"/cargo/sorties/hors-all.cdx/*.cdx.json
h "(journal 6) integrity : présente dans le .package-lock.json du node_modules de Nix ?"
M=$W/npm/hors-ignorer/node_modules
echo "  entrées : $(jq '.packages | length' "$M/.package-lock.json") ; avec integrity : $(jq '[.packages[] | select(.integrity)] | length' "$M/.package-lock.json") ; resolved vers le store : $(jq '[.packages[] | select(.resolved // "" | startswith("/nix/store") or startswith("file:/nix/store"))] | length' "$M/.package-lock.json")"
M=$W/npm/enligne-ignorer/node_modules
echo "  npm ci, pour comparer : entrées $(jq '.packages | length' "$M/.package-lock.json") ; avec integrity : $(jq '[.packages[] | select(.integrity)] | length' "$M/.package-lock.json")"
