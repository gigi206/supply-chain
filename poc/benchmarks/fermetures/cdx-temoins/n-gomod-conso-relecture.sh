#!/usr/bin/env bash
# Bornes restantes, septième passe (01/12/2026) : relecture des journaux bruts de Nix de GC0, GC1 et GC2, gardés par
# n-gomod-conso.sh lancer dans ~/.cache/supply-chain-argo-l3/cdx-temoins/n-gomod-conso/sorties. Rien n'est construit.
# Pour chaque cas, sur les seules lignes préfixées par le nom de la dérivation du consommateur : leur nombre, celui des
# lignes « go: downloading », puis toutes les autres lignes, dans l'ordre (phases de stdenv, message de go).
source "$(dirname "$0")/commun.sh"
O=$W/n-gomod-conso/sorties
for n in gc0 gc1 gc2; do
  p=cdx-temoin-n-gomod-$n
  h "$n : $O/$n.log ($([ -f "$O/$n.log" ] && echo présent || echo ABSENT))"
  l=$(sed 's/\x1b\[[0-9;]*m//g' "$O/$n.log" | grep "^$p> " | sed "s/^$p> //")
  echo "  lignes préfixées : $(printf '%s\n' "$l" | grep -c '') ; « go: downloading » : $(printf '%s\n' "$l" | grep -c '^go: downloading ') ; module altéré parmi elles : $(printf '%s\n' "$l" | grep -c '^go: downloading cloud.google.com/go/auth/oauth2adapt ')"
  printf '%s\n' "$l" | grep -v '^go: downloading ' | sed 's/^/    | /'
done
