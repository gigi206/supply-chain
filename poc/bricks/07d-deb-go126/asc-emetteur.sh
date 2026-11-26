#!/usr/bin/env bash
# Brique 07d, condition 2 (signature .asc de go1.26.11), premier temps : télécharge le SEUL fichier .asc de l'archive
# go1.26.11.linux-amd64.tar.gz (accord nommé requis) et lit l'émetteur dans ses paquets OpenPGP (gpg --list-packets), sans
# clé ni vérification. go.dev ne nomme pas la clé de signature (pages /dl/ lues le 26/11) : la clé sera cherchée au second
# temps, selon l'empreinte lue ici, sur un nouvel accord. L'archive elle-même est celle de la 07c, déjà vérifiée par sha256
# (~/.cache/supply-chain-poc/10/telechargements) ; elle n'est pas retéléchargée. Prédictions : resultats/asc-predictions.md.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
V=go1.26.11.linux-amd64.tar.gz
D=$HOME/.cache/supply-chain-poc/07d/asc
mkdir -p "$D"
export GNUPGHOME=$D/gnupg   # trousseau vide et à part : le trousseau de l'utilisateur n'est ni lu ni modifié
mkdir -p -m 700 "$GNUPGHOME"
{
echo "# émetteur de la signature de $V, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
c=$(curl -sS -L --proto =https --proto-redir =https --max-time 60 -o "$D/$V.asc" -w '%{http_code} %{url_effective}' "https://dl.google.com/go/$V.asc")
echo "téléchargement : HTTP $c ; $(stat -c %s "$D/$V.asc" 2>/dev/null || echo 0) octets ; sha256 $(sha256sum < "$D/$V.asc" | cut -c1-64)"
echo "armure : $(head -1 "$D/$V.asc")"
echo "## paquets OpenPGP (sans clé)"
gpg --batch --list-packets "$D/$V.asc" 2>&1 | grep -E 'signature packet|issuer|digest algo|created|keyid' | sed 's/^/  /'
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
