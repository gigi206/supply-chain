#!/usr/bin/env bash
# Bornes restantes, deuxième passe (01/12/2026) : relecture après les verdicts, sans prédiction, en lecture seule, sans réseau.
#   R1 : chemins laissés dans le store par la passe (gomod, npm, proxy altéré) : état, dériveur, taille NAR, enregistrement ;
#   R2 : empreinte NAR des sorties de T0 et T1B, face au « got: » de T0 ;
#   R3 : place du système de fichiers du store.
# Les chemins sont recalculés : chemins fixes (nix-store --print-fixed-path) et sorties relevées dans les journaux. Rien n'est effacé.
source "$(dirname "$0")/commun.sh"
JG=$F/resultats/cdx-temoin-n-gosum4-1.log; JN=$F/resultats/cdx-temoin-n-npm-fetch3-1.log
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "$2" 2> /dev/null; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
X=$(grep -o 'got: » de Nix sha256-[^ ]*' "$JG" | head -1 | awk '{print $5}')
NH=$(grep -o '« got: » sha256-[^ ]*' "$JN" | tail -1 | awk '{print $4}')
h "R1 : chemins de la passe ; X = $X ; NV0 = $NH"
L=("$(fixe "$X" cdx-temoin-n-gosum-t0-go-modules)" "$(fixe "$FAUX" cdx-temoin-n-gosum-t0-go-modules)"
   "$(fixe "$X" cdx-temoin-n-gosum-t1b-go-modules)" "$(fixe "$FAUX" cdx-temoin-n-gosum-gri-go-modules)"
   "$(fixe "$FAUX" cdx-temoin-n-gosum-gp-go-modules)"
   "$(fixe "$NH" cdx-temoin-npm-fetch-0-npm-deps)" "$(fixe "$FAUX" cdx-temoin-npm-fetch-0-npm-deps)"
   "$(grep -o '^  dérivation : /nix/store/[^ ]*construction[^ ]*\.drv' "$JN" | awk '{print $3}' | xargs -r nix-store -q --outputs)")
P=$(ls -d /nix/store/*-proxy-altere)
for p in "${L[@]}" $P; do
  if nix path-info "$p" > /dev/null 2>&1; then
    j=$(nix path-info --json --json-format 1 "$p" 2> /dev/null | jq -r 'to_entries[0].value | "\(.narSize) \(.registrationTime) \(.deriver // "-")"')
    set -- $j
    echo "  $(echo "$p" | court) : valide ; NAR $(( $1 / 1048576 )) Mo ; enregistré $(date -u -d "@$2" +%T) ; dériveur $(echo "$3" | court)"
  else
    echo "  $(echo "$p" | court) : $([ -e "$p" ] && echo "présent, invalide, $(du -sm "$p" 2> /dev/null | cut -f1) Mo (du)" || echo "absent, invalide")"
  fi
done
h "R2 : empreinte NAR des sorties de T0 et T1B"
for p in "$(fixe "$X" cdx-temoin-n-gosum-t0-go-modules)" "$(fixe "$X" cdx-temoin-n-gosum-t1b-go-modules)"; do
  echo "  $(echo "$p" | court) : narHash $(nix path-info --json --json-format 1 "$p" 2> /dev/null | jq -r 'to_entries[0].value.narHash') ; ca $(nix path-info --json --json-format 1 "$p" 2> /dev/null | jq -r 'to_entries[0].value.ca')"
done
echo "  X (« got: » de T0) en nix32 : $(nix hash convert --to nix32 "$X" 2> /dev/null)"
h "R3 : place"
echo "  $(df -BM --output=used,avail /nix/store | tail -1)"
h "fin"
