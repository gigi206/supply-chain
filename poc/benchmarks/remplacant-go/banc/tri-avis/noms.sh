#!/usr/bin/env bash
# Avis masqués par le nom Nix d'un paquet : chaque composant de l'image est redemandé à la base sous l'éditeur et le produit du CPE officiel.
# Usage : bash noms.sh <dossier de travail> (variables GRYPE_* posées par tri_avis.sh)
set -euo pipefail
T=$1; ici=$(cd "$(dirname "$0")" && pwd); export GRYPE_DB_CACHE_DIR=$T/db
jq -r '.artifacts[]|select(.type=="nix")|"\(.name) \(.version)"' "$T/sbom-image.json" | sort -u > "$T/noms-vus.txt"
rm -r -f -- "${T:?}/noms"; mkdir -p "$T/noms"; n=0
while read -r nom ver; do
  l=$(grep -E "^$nom " "$ici/noms-nix.txt") || { echo "KO   $nom absent de noms-nix.txt"; exit 1; }
  ver=${ver%-79}; [ "$nom" = bash ] && ver=5.3; [ "$nom" = readline ] && ver=8.3
  for c in ${l#* }; do [ "$c" = donnees ] && continue; v=$ver; case $c in *=*) v=${c#*=}; c=${c%=*} ;; esac; echo "$nom $c $v"; done; n=$((n + 1))
done < "$T/noms-vus.txt" > "$T/noms-demandes.txt"
echo "OK   $(wc -l < "$T/noms-vus.txt") composants Nix, tous dans la table ; $(wc -l < "$T/noms-demandes.txt") demandes"
q() { grype -q "cpe:2.3:a:$2:$3:*:*:*:*:*:*:*" -o json > "$T/noms/$1,${2/:/,},$3.json"; }; export -f q; export T
{ cat "$T/noms-demandes.txt"; echo "temoin git-scm:git 2.50.0"; } | xargs -P 6 -L1 bash -c 'q "$0" "$1" "$2"'
echo "témoin git 2.50.0 : $(jq '.matches|length' "$T"/noms/temoin,*.json) avis (plus de 0 attendu)"
python3 -I "$ici/noms_base.py" "$T" "$ici/noms-nix.txt"
python3 -I "$ici/noms.py" "$T"
