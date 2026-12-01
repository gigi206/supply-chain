#!/usr/bin/env bash
# Cases N, npm (01/12/2026) : relecture des sorties de NS1 et NS2 (journal cdx-temoin-n-npm-1), en lecture seule.
# Écrite après coup, sans prédiction : NS1 a rendu 112 integrity avec un code 1, et NS2 0 empreinte ; la cause n'est pas
# dans le journal. Relève : les « problems » de npm ls, ses lignes d'erreur, la commande npm ls de cyclonedx-npm et ses
# erreurs, et les références distribution du SBOM de NS2.
source "$(dirname "$0")/commun.sh"
NS1=/nix/store/q7w9asdz89yyf0zps94nz1y1xq1zh61m-cdx-temoin-npm-construction-0
NS2=/nix/store/b3s2axk9hps34hqgrh8lhv7y0agqim6a-cdx-temoin-npm-construction-0
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
# (ajouté après le journal cdx-temoin-n-npm-relecture-2 : N2 de la deuxième passe, verrou caché rejeté, pour comparaison)
N2=/nix/store/9dd2yvhw1bq0wcvr7x835v1scp1nc5wm-cdx-temoin-npm-construction-0
for p in "$NS1" "$NS2" "$N2"; do
  c=$p/constat
  h "$(basename "$p")"
  echo "  npm ls, problems : $(jq -r '(.problems // []) | length' "$c/npm-ls.json")"
  jq -r '(.problems // [])[]' "$c/npm-ls.json" | court | cut -c1-220 | sed 's/^/    | /'
  echo "  npm ls, lignes « npm error » : $(grep -c '^npm error' "$c/npm-ls.err")"
  grep '^npm error' "$c/npm-ls.err" | court | head -6 | cut -c1-220 | sed 's/^/    | /'
  echo "  npm ls, entrées invalides ou manquantes : invalid $(jq '[.. | objects | select(.invalid)] | length' "$c/npm-ls.json") ; missing $(jq '[.. | objects | select(.missing)] | length' "$c/npm-ls.json") ; extraneous $(jq '[.. | objects | select(.extraneous)] | length' "$c/npm-ls.json")"
  jq -r '.. | objects | select(.invalid or .missing) | "\(.name // "?")@\(.version // "?") invalid=\(.invalid // false) missing=\(.missing // false)"' "$c/npm-ls.json" 2> /dev/null | court | head -6 | cut -c1-220 | sed 's/^/    | /'
  echo "  cyclonedx-npm, lignes du journal : $(wc -l < "$c/cdx.log")"
  grep -i -E 'npm-ls|command|args|error|warn|ignor' "$c/cdx.log" | court | sort | uniq -c | sort -rn | head -10 | cut -c1-220 | sed 's/^/    | /'
  # (ajouté après le journal cdx-temoin-n-npm-relecture-1 : forme des champs resolved que rend npm ls, par préfixe)
  echo "  npm ls, resolved par préfixe :"
  # (regroupement corrigé après le journal cdx-temoin-n-npm-relecture-2 : les chemins du store y sont relatifs, file:../../nix/store/…)
  # (corrigé après le journal cdx-temoin-n-npm-relecture-3 : la seconde substitution réécrivait la sortie de la première ;
  #  une ligne réécrite ne repasse plus dans les suivantes, grâce à « t »)
  jq -r '.. | objects | select(.resolved) | .resolved' "$c/npm-ls.json" | sed -E 's#^file:(\.\./)*/?nix/store/.*#vers le store (file:…/nix/store/…)#; t; s#^file:.*#file: hors du store#; t; s#^(https?://[^/]*/).*#\1…#; t; s#^(git\+[a-z]*://[^/]*/).*#\1…#' | sort | uniq -c | sed 's/^/    /'
  if [ -s "$c/cdx.json" ]; then
    jq -r '[.components[], (.components[] | .components[]?)] | "  SBOM : composants \(length) | référence distribution \([.[] | select([.externalReferences[]? | select(.type == "distribution")] | length > 0)] | length) | distribution avec empreinte \([.[] | select([.externalReferences[]? | select(.type == "distribution") | select((.hashes // []) | length > 0)] | length > 0)] | length)"' "$c/cdx.json"
  fi
done
h "fin"
