#!/usr/bin/env bash
# Compléments demandés par le conseiller : --rebuild de la FOD Go proxyVendor ; trace des 3 patch: dans le journal yarn.
set -uo pipefail
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$B/sorties
E=$B/proxyvendor.nix
VH=$(cat "$O/pv-vendorHash.txt")
echo "## début : $(date -u +%FT%TZ)"
nix build --impure --no-link --rebuild --expr "(import $E { vendorHash = \"$VH\"; }).goModules" > "$O/c1-gomod-rebuild.log" 2>&1
echo "code --rebuild goModules : $?"; tail -3 "$O/c1-gomod-rebuild.log" | cut -c1-200
echo "## journal de l'interface : typescript, resolve, patch"
sed 's/\x1b\[[0-9;]*m//g; s/\x1b\]8;;[^\x1b]*\x1b\\//g' "$O/y6-webui-build.log" | grep -n -i -E 'typescript|resolve@|patch|YN0013|fetch' | head -12
sed 's/\x1b\[[0-9;]*m//g; s/\x1b\]8;;[^\x1b]*\x1b\\//g' "$O/y6-webui-build.log" | sed -n '16,30p' | cut -c1-200
echo "## fin : $(date -u +%FT%TZ)"
