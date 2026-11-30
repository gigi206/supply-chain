#!/usr/bin/env bash
# Téléchargement accordé (« Oui, lancer le plugin ») : @cyclonedx/yarn-plugin-cyclonedx 3.4.0, dans un dossier neuf ;
# contrôle sha512 contre l'integrity du registre ; extraction ; lecture du point d'entrée (rien n'est exécuté ici).
set -uo pipefail
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
D=$B/plugin-dl
O=$B/sorties
echo "## début : $(date -u +%FT%TZ)"
rm -rf "$D"; mkdir -p "$D"
META=$(curl -s https://registry.npmjs.org/@cyclonedx%2fyarn-plugin-cyclonedx/3.4.0)
INTEG=$(printf '%s' "$META" | jq -r .dist.integrity)
URL=$(printf '%s' "$META" | jq -r .dist.tarball)
curl -s -o "$D/plugin.tgz" "$URL"
echo "code curl : $? ; taille : $(stat -c %s "$D/plugin.tgz")"
CALC="sha512-$(openssl dgst -sha512 -binary "$D/plugin.tgz" | base64 -w0)"
echo "integrity registre : $INTEG"
echo "integrity calculée : $CALC"
[ "$INTEG" = "$CALC" ] && echo "EMPREINTE ÉGALE" || { echo "EMPREINTE DIFFÉRENTE : arrêt"; exit 1; }
printf '%s\n' "$INTEG" > "$O/plugin-integrity.txt"
mkdir -p "$D/x"; tar -xzf "$D/plugin.tgz" -C "$D/x"
find "$D/x" -type f -printf '%s\t%p\n' | sed "s#$D/x/##"
echo "## bin"
cat "$D/x/package/bin/cyclonedx-yarn-cli.js"
echo "## fin : $(date -u +%FT%TZ)"
