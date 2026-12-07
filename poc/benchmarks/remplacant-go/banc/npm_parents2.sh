#!/usr/bin/env bash
# Mesure NB-P2b (cadrage-npm-binaire.md) : sortie dans les sources, copie sous un dossier visible, workspaces « ** » du projet
# et .npmrc canari ; fichiers de réglages chargés relevés dans le journal de npm (config load:file), sans puis avec --prefix.
# Usage : bash npm_parents2.sh <dossier de travail neuf>
set -u
W=$1
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$HOME/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm/bin/npm-cli.js
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
S=$W/src; C=$S/sortie/closure-npm/copie; mkdir -p "$C"
printf '{"name": "projet", "private": true, "workspaces": ["**"]}\n' > "$S/package.json"
printf '@canari:registry=https://127.0.0.1:9/\n' > "$S/.npmrc"
cp "$F/npm-cache/src/package.json" "$F/npm-cache/src/package-lock.json" "$C/"
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
for m in sans prefixe; do
  pre=(); [ $m = prefixe ] && pre=(--prefix "$C")
  : > "$W/vu"; : > "$W/vg"; mkdir -p "$W/maison"
  (cd "$C" && env -i PATH=/usr/bin:/bin "HOME=$W/maison" "$NODE/node" "$CLI" config list "${pre[@]}" --userconfig "$W/vu" \
    --globalconfig "$W/vg" --cache "$W/cache-$m" --update-notifier=false > "$W/$m.cfg" 2>&1)
  echo "P2b $m : code $? ; $(grep -m1 -o 'npm error code [A-Z]*' "$W/$m.cfg") ; chargés : $(grep -h -E 'config load:file' "$W/cache-$m/_logs/"*.log | sed "s|$W|W|g; s/.*load:file://" | tr '\n' ' ')"
done
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
