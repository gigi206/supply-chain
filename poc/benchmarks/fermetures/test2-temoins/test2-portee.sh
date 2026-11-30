#!/usr/bin/env bash
# Lecture seule dans /home/gigi/test2 ; sorties dans le scratchpad.
# 1. Portée : modules versionnés de Hermeto (type=module) contre modules du SBOM app.
# 2. Les 366 empreintes « SHA-256 » du SBOM app sont-elles toutes le h1 de go.sum ?
# 3. cyclonedx-gomod bin sur le binaire construit par Nix, si l'outil est déjà dans le store (rien de construit ni de téléchargé).
set -uo pipefail
T=/home/gigi/test2
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out
mkdir -p "$S"
echo "## date : $(date -u +%FT%TZ)"
echo "## 1. portée"
jq -r '.components[] | select(.purl | test("type=module")) | .purl | sub("^pkg:golang/"; "") | sub("\\?.*$"; "") | ascii_downcase' "$T/hermeto-output/bom.json" | sort -u > "$S/hermeto-modules.txt"
jq -r '.components[] | select(.purl | test("type=module")) | .purl | sub("^pkg:golang/"; "") | sub("\\?.*$"; "") | ascii_downcase' "$T/sbom-pipeline/out/app.cdx.json" | sort -u > "$S/app-modules.txt"
echo "hermeto, modules versionnés (type=module) : $(wc -l < "$S/hermeto-modules.txt")"
echo "app, modules (type=module) : $(wc -l < "$S/app-modules.txt")"
echo "communs : $(comm -12 "$S/hermeto-modules.txt" "$S/app-modules.txt" | wc -l)"
echo "hermeto seul : $(comm -23 "$S/hermeto-modules.txt" "$S/app-modules.txt" | wc -l)"
echo "app seul : $(comm -13 "$S/hermeto-modules.txt" "$S/app-modules.txt" | wc -l)"
echo "exemples hermeto seul :"; comm -23 "$S/hermeto-modules.txt" "$S/app-modules.txt" | head -8
echo "exemples app seul :"; comm -13 "$S/hermeto-modules.txt" "$S/app-modules.txt" | head -8
echo "## 2. empreintes du SBOM app contre h1 de go.sum"
jq -r '.components[] | select(.hashes != null) | [.name, .version, (.hashes[] | select(.alg == "SHA-256") | .content)] | @tsv' "$T/sbom-pipeline/out/app.cdx.json" > "$S/app-hashes.tsv"
total=0; egal=0; absent=0; diff=0
while IFS=$'\t' read -r n v h; do
  total=$((total + 1))
  l=$(grep -F "$n $v h1:" "$T/traefik/go.sum" | head -1)
  if [ -z "$l" ]; then absent=$((absent + 1)); continue; fi
  hx=$(printf '%s' "${l##*h1:}" | base64 -d | od -An -tx1 | tr -d ' \n')
  if [ "$hx" = "$h" ]; then egal=$((egal + 1)); else diff=$((diff + 1)); fi
done < "$S/app-hashes.tsv"
echo "composants avec SHA-256 : $total ; égaux au h1 de go.sum : $egal ; différents : $diff ; absents de go.sum : $absent"
echo "## 3. cyclonedx-gomod déjà dans le store ?"
ls -d /nix/store/*-cyclonedx-gomod-*/bin/cyclonedx-gomod 2> /dev/null
