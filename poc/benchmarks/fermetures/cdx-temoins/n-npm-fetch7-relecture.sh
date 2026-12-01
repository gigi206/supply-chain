#!/usr/bin/env bash
# Bornes restantes, sixième passe (01/12/2026) : relecture, sans rien construire, sans réseau, des journaux bruts de NC0 et
# NC1 gardés par n-npm-fetch7.sh (~/.cache/supply-chain-argo-l3/cdx-temoins/n-npm-fetch7/sorties). Le journal
# n-npm-fetch7-1 ne compte aucune ligne préfixée pour ces deux essais : le script cherchait le préfixe « <name>> », name
# portant la version (« -0 »), alors que Nix préfixe les lignes par le nom sans version (pname). Cette relecture applique
# les comptes prévus au cadrage, inchangés, avec le préfixe « <pname>> », et relève la somme de chaque journal brut.
# Usage : n-npm-fetch7-relecture.sh lancer
# (complété après le journal n-npm-fetch7-relecture-1, pour les verdicts : forme des intégrités du verrou de la copie du
#  scénario, intégrité de debug au verrou, comparée à celle que nomme npm dans NC1 et au chemin du fichier altéré du cache)
source "$(dirname "$0")/commun.sh"
O=$W/n-npm-fetch7/sorties
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
h "relecture des journaux bruts de NC0 et NC1"
for c in nc0 nc1; do
  n=$(jq -r '.env.pname' "$O/$c.json"); v=$(jq -r '.env.name' "$O/$c.json")
  pre() { sed 's/\x1b\[[0-9;]*m//g' "$O/$c.log" | grep "^$n> " | sed "s/^$n> //"; }
  echo "  $c : journal brut $c.log, sha256 $(sha256sum < "$O/$c.log" | cut -c1-16)…, $(wc -l < "$O/$c.log") lignes ; name $v ; pname $n"
  echo "    lignes préfixées « $v> » : $(sed 's/\x1b\[[0-9;]*m//g' "$O/$c.log" | grep -c "^$v> ") ; « $n> » : $(pre | wc -l) ; lignes « building » : $(grep -c "building '/nix/store/" "$O/$c.log")"
  for m in 'Validating consistency' 'npmDepsHash is out of date' 'Fixing lockfile' 'Making cache writable' 'Installing dependencies' 'seems to be corrupted' 'npm error' 'npm failed to install dependencies'; do
    printf '    « %s » : %s\n' "$m" "$(pre | grep -c "$m")"
  done
  echo "    lignes qui nomment debug : $(pre | grep -c 'debug')"
  pre | grep -E 'seems to be corrupted|npm error|npm warn|EINTEGRITY|ENOTCACHED|ENOENT|EACCES' | awk '!vu[$0]++' | head -16 | court | cut -c1-300 | sed 's/^/    | /'
  echo "    lignes de Nix hors préfixe (error, Cannot build) :"
  sed 's/\x1b\[[0-9;]*m//g' "$O/$c.log" | grep -E '^error' | awk '!vu[$0]++' | head -3 | court | cut -c1-240 | sed 's/^/    ! /'
done
h "verrou de la copie du scénario"
L=$W/n-npm-fetch7/src/package-lock.json
echo "  verrou identique à celui de n-npm-fetch3 : $(cmp -s "$L" "$W/n-npm-fetch3/src/package-lock.json" && echo oui || echo NON) ; entrées hors racine : $(jq -r '[.packages | to_entries[] | select(.key != "")] | length' "$L")"
echo "  intégrités par nombre d'empreintes : $(jq -r '[.packages | to_entries[] | select(.key != "") | (.value.integrity // "" | split(" ") | map(select(. != "")) | map(split("-")[0]) | join("+"))] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$L")"
I=$(jq -r '.packages["node_modules/debug"].integrity' "$L")
echo "  debug : resolved $(jq -r '.packages["node_modules/debug"].resolved' "$L") ; intégrité $I"
N=$(sed 's/\x1b\[[0-9;]*m//g' "$O/nc1.log" | grep '^cdx-temoin-n-npm-nc1> npm warn tarball cached data for debug@' | grep -o '(sha512-[^)]*)' | head -1 | tr -d '()')
echo "  intégrité nommée par npm dans NC1 : $N ; égale à celle du verrou : $([ -n "$N" ] && [ "$N" = "$I" ] && echo oui || echo NON)"
echo "  la même en hexadécimal (16 premiers caractères) : $(echo "${I#sha512-}" | base64 -d | od -An -tx1 | tr -d ' \n' | cut -c1-16)"
h "fin"
