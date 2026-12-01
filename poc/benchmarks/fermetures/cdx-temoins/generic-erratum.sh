#!/usr/bin/env bash
# Erratum du témoin generic et des relectures npm et pnpm (relecture du conseiller) : faits jusqu'ici lus hors journal, ou
# affirmés sans lecture. Lecture seule ; ~/test2 est lu sur place, sans écriture.
source "$(dirname "$0")/commun.sh"
h "Nix lit-il le YAML ? (affirmé en K au cadrage, sans lecture)"
echo "  nix $(nix --version | awk '{print $3}') ; builtins ? fromYAML : $(nix eval --expr 'builtins ? fromYAML' 2>&1) ; builtins ? fromTOML : $(nix eval --expr 'builtins ? fromTOML' 2>&1)"
echo "  fonctions de builtins dont le nom contient yaml ou json : $(nix eval --json --expr 'builtins.filter (n: builtins.match ".*([Yy][Aa][Mm][Ll]|[Jj][Ss][Oo][Nn]).*" n != null) (builtins.attrNames builtins)' 2>&1)"
h "Nom du paquet jsr hono : SBOM attendu de Hermeto, puis pnpm sbom (1.7 du témoin, 1.6 du journal Grype 2)"
jq -c '.components[] | select(.purl | test("hono")) | {name, group, version, purl}' "$I/pnpm/scenarios/pnpm_e2e_v11/out/bom.json" | sed 's/^/  Hermeto : /'
for f in "$W/pnpm/sorties/hors-store.cdx.json" "$W/grype/sorties/pnpm-16.cdx.json"; do
  jq -c '.components[] | select((.purl // "") | test("hono")) | {name, group, version, purl}' "$f" | sed "s|^|  ${f#$W/} : |"; done
h "SBOM sbomnix de ~/test2 : outil qui l'a écrit"
R=$HOME/test2/sbom-pipeline/out/nix-buildtime.cdx.json
echo "  sha256 $(sha256sum < "$R" | cut -c1-16) ; specVersion $(jq -r .specVersion "$R") ; outils $(jq -c .metadata.tools "$R")"
echo "  appel de sbomnix dans run.sh : $(grep -n -A3 '"\$SBOMNIX" \\' "$HOME/test2/sbom-pipeline/run.sh" | tr -s ' ' | tr '\n' ' ')"
h "NBN : tout le journal d'installation gardé, lignes qui parlent d'integrity, de corruption ou d'avertissement"
L=$W/npm-fetch/sorties/nbn-modules.log
echo "  lignes $(wc -l < "$L") ; npm warn $(grep -c 'npm warn' "$L") ; EINTEGRITY $(grep -c EINTEGRITY "$L") ; integrity $(grep -ci integrity "$L") ; corrupt $(grep -ci corrupt "$L") ; ENOTCACHED $(grep -c ENOTCACHED "$L")"
grep -iE 'npm warn|integrity|corrupt|sha512' "$L" | head -8 | cut -c1-220 | sed 's/^/    /'
h "NR3 : ce que comptaient « nœuds » (objets du JSON de npm ls ayant une clé version) et nœuds de dépendance"
for n in npm-enligne npm-hors-ignorer npm-fetch-hors; do
  J=$W/npm-relecture/$n.home/ls.json
  echo "  $n : objets avec version $(jq '[.. | objects | select(has("version"))] | length' "$J") | entrées de dependencies $(jq '[.. | objects | .dependencies? // empty | keys[]] | length' "$J") | avec integrity $(jq '[.. | objects | select(.integrity)] | length' "$J")"
done
