#!/usr/bin/env bash
# Témoin 2, construction : FOD des modules avec proxyVendor (empreinte révélée puis fixée), puis binaire.
set -uo pipefail
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$B/sorties
mkdir -p "$O"
E=$B/proxyvendor.nix
FAUX=sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
echo "## début : $(date -u +%FT%TZ)"
echo "## passe 1 : empreinte factice"
nix build --impure --no-link --print-out-paths --expr "(import $E { vendorHash = \"$FAUX\"; }).goModules" > "$O/pv-passe1.log" 2>&1
echo "code passe 1 : $?"
grep -E 'specified:|got:' "$O/pv-passe1.log"
H=$(grep -E '^ *got:' "$O/pv-passe1.log" | awk '{print $2}' | tail -1)
echo "empreinte obtenue : $H"
[ -n "$H" ] || { tail -20 "$O/pv-passe1.log"; exit 1; }
echo "## passe 2 : empreinte fixée, modules"
echo "$H" > "$O/pv-vendorHash.txt"
M=$(nix build --impure --no-link --print-out-paths --expr "(import $E { vendorHash = \"$H\"; }).goModules" 2> "$O/pv-passe2.log")
echo "code passe 2 : $? ; sortie : $M"
tail -3 "$O/pv-passe2.log"
echo "$M" > "$O/pv-goModules.txt"
echo "taille : $(du -sh "$M" | cut -f1) ; premier niveau :"; ls "$M" | head -5
echo "fichiers .mod : $(find "$M" -name '*.mod' | wc -l) ; .zip : $(find "$M" -name '*.zip' | wc -l) ; .ziphash : $(find "$M" -name '*.ziphash' | wc -l)"
echo "## passe 3 : binaire"
echo "début binaire : $(date -u +%FT%TZ)"
P=$(nix build --impure --no-link --print-out-paths --expr "import $E { vendorHash = \"$H\"; }" 2> "$O/pv-passe3.log")
echo "code passe 3 : $? ; sortie : $P"
tail -3 "$O/pv-passe3.log"
echo "$P" > "$O/pv-binaire.txt"
ls -la "$P/bin/" 2> /dev/null
sha256sum "$P/bin/traefik" 2> /dev/null
echo "## fin : $(date -u +%FT%TZ)"
