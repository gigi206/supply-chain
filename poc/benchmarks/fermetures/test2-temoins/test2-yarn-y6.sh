#!/usr/bin/env bash
# Y6, Y7 : interface web par yarnBerryConfigHook + yarn build ; comparaison à 5y4fk35m ; journal de construction.
# Y8 : binaire proxyVendor avec cette interface, face à 8a6a8bf6.
set -uo pipefail
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$B/sorties
E=$B/yarn-nix.nix
VH=$(cat "$O/pv-vendorHash.txt")
YH=$(cat "$O/y2-yarnHash.txt")
REF=/nix/store/5y4fk35m1z2m6xbin5wdx5v7f3yb8mqv-traefik-webui-3.0.0
export LC_ALL=C
echo "## début : $(date -u +%FT%TZ)"
W=$(nix build --impure --no-link --print-out-paths --expr "(import $E { yarnHash = \"$YH\"; vendorHash = \"$VH\"; }).webui" 2> "$O/y6-webui.err")
echo "code webui : $? ; sortie : $W"
tail -3 "$O/y6-webui.err"
echo "$W" > "$O/y6-webui.txt"
D=$(nix path-info --json --impure --expr "(import $E { yarnHash = \"$YH\"; vendorHash = \"$VH\"; }).webui" 2> /dev/null | jq -r '.[]?.deriver // (to_entries[0].value.deriver)' 2> /dev/null)
nix log "$W" > "$O/y6-webui-build.log" 2>&1
echo "journal : $(wc -l < "$O/y6-webui-build.log") lignes"
echo "## Y7 : version de yarn, installations, scripts"
grep -n -E '^[0-9]+\.[0-9]+\.[0-9]+$|Executing yarnBerryConfigHook|finished yarnBerryConfigHook|Validating|YN0000: · Yarn|YN0007|YN0005|scripts|must be built|Done' "$O/y6-webui-build.log" | head -30
echo "## Y6 : sortie face à la référence"
echo "fichiers : Nix $(find "$W" -type f | wc -l) ; référence $(find "$REF" -type f | wc -l)"
diff -rq "$W" "$REF" && echo "diff -r : vide (identique)"
echo "## Y8 : binaire proxyVendor avec cette interface"
P=$(nix build --impure --no-link --print-out-paths --expr "(import $E { yarnHash = \"$YH\"; vendorHash = \"$VH\"; }).traefik" 2> "$O/y8-binaire.err")
echo "code binaire : $? ; sortie : $P"
tail -2 "$O/y8-binaire.err"
sha256sum "$P/bin/traefik"
echo "référence proxyVendor (interface 5y4fk35m) : 8a6a8bf6a1ef6ee8ce3121fcbc2d80d3d1e9dd32de651ba46b639282baf84021"
echo "## fin : $(date -u +%FT%TZ)"
