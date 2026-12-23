#!/usr/bin/env bash
set -uo pipefail
S=$1; src=$2; nom=$3
. ~/.cache/supply-chain-argo-l3/remplacant-go/image-prefetch/chemins.env
R=$(ls -d /nix/store/*-nodejs-slim-22.24.0-npm)/lib/node_modules/npm
D=$HOME/.cache/supply-chain-argo-l3/remplacant-go/tri-avis/npm/$nom
rm -r -f -- "${D:?}"; mkdir -p "$D/tmp/home" "$D/c"; cp "$src"/package*.json "$D/c/"; : > "$D/tmp/userconfig"; : > "$D/tmp/globalconfig"
cd "$D/c" || exit 1
timeout 90 env -i PATH="$no/bin" HOME="$D/tmp/home" SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt CHARGES="$D/charges.txt" NODE_OPTIONS="--require $S/charges.cjs" \
  "$no/bin/node" "$R/bin/npm-cli.js" ci --ignore-scripts --no-audit --no-fund --include=dev --include=optional --include=peer --prefix "$D/c" --userconfig "$D/tmp/userconfig" \
  --globalconfig "$D/tmp/globalconfig" --cache "$D/tmp/cache" --registry https://registry.npmjs.org/ --update-notifier=false; echo "code $?"
echo "$nom : fichiers de node_modules de npm chargés : $(wc -l < "$D/charges.txt")"
for m in @sigstore/core brace-expansion cross-spawn glob http-cache-semantics ip-address minimatch pacote picomatch postcss-selector-parser promzard semver sigstore tar; do printf '  %-26s %s\n' "$m" "$(grep -c "^$m/" "$D/charges.txt")"; done
echo "-- qui requiert (paquets de npm)"
for m in cross-spawn promzard ip-address postcss-selector-parser glob http-cache-semantics brace-expansion minimatch picomatch sigstore @sigstore/core; do
  printf '  %-24s <- %s\n' "$m" "$(grep -rlE "(require\(|from )['\"]$m['\"/]" "$R/node_modules" "$R/lib" --include='*.js' --include='*.cjs' --include='*.mjs' 2>/dev/null | sed "s#^$R/##; s#^node_modules/##" | grep -v "^$m/" | cut -d/ -f1-3 | sort -u | tr '\n' ' ')"; done
