#!/usr/bin/env bash
# Cases N, yarn 4 (01/12/2026) : relecture des journaux de construction de n-yarn-2 (gardés dans le cache), en lecture seule.
# Écrite après la relecture du conseiller : le journal n-yarn-2 ne montre qu'une vue filtrée ; ici, les lignes « Success: » et
# « Fail: » de l'outil, par variante, avec l'adresse de chaque téléchargement, et ses lignes d'erreur.
source "$(dirname "$0")/commun.sh"
O=$W/n-yarn/sorties
for v in ya1 ya2 ya3 ya4 yr; do
  h "$v : $(wc -l < "$O/$v.log") lignes"
  sed 's/\x1b\[[0-9;]*m//g' "$O/$v.log" | grep -E '^offline> ' | grep -E 'Success:|Fail:|Error|wrong|got' | cut -c1-200 | sed 's/^/  | /'
done
h "fin"
