#!/usr/bin/env bash
# Brique 07d, condition 2, second temps : cherche la clé d'empreinte FPR (lue dans le .asc au premier temps) à deux sources
# publiques, puis vérifie la signature de l'archive go1.26.11 de la 07c avec chaque clé trouvée (gpgv, trousseau à part).
# Téléchargements (accord nommé requis) : deux fichiers de clé publique, aucun binaire.
#   1. keys.openpgp.org, par empreinte (https://keys.openpgp.org/vks/v1/by-fingerprint/FPR) : serveur qui ne publie une
#      identité que vérifiée par courriel ;
#   2. la clé de signature des paquets Linux de Google (https://dl.google.com/linux/linux_signing_key.pub), documentée par
#      Google pour ses dépôts Linux ; hypothèse à tester : le .asc de Go serait signé par une clé de ce trousseau.
# Prédictions : resultats/asc-cle-predictions.md. Un passage.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
FPR=0E225917414670F4442C250DFD533C07C264648F
V=go1.26.11.linux-amd64.tar.gz
A=$HOME/.cache/supply-chain-poc/10/telechargements/$V
ASC=$HOME/.cache/supply-chain-poc/07d/asc/$V.asc
D=$HOME/.cache/supply-chain-poc/07d/asc-cle
mkdir -p "$D"
export GNUPGHOME=$D/gnupg
mkdir -p -m 700 "$GNUPGHOME"
{
echo "# clé $FPR et vérification de $V, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
echo "archive : sha256 $(sha256sum < "$A" | cut -c1-64) ; .asc : sha256 $(sha256sum < "$ASC" | cut -c1-64)"
for s in "openpgp|https://keys.openpgp.org/vks/v1/by-fingerprint/$FPR" "google|https://dl.google.com/linux/linux_signing_key.pub"; do
  n=${s%%|*}; u=${s#*|}
  echo "## source $n"
  c=$(curl -sS -L --proto =https --proto-redir =https --max-time 60 -o "$D/$n.asc" -w '%{http_code}' "$u" 2>/dev/null || echo "erreur curl")
  echo "téléchargement : HTTP $c ; $(stat -c %s "$D/$n.asc" 2>/dev/null || echo 0) octets ; sha256 $(sha256sum < "$D/$n.asc" | cut -c1-64)"
  [ "$c" = 200 ] || continue
  rm -f "$D/$n.gpg"
  gpg --batch --quiet --no-default-keyring --keyring "$D/$n.gpg" --import "$D/$n.asc" 2>&1 | sed 's/^/  /'
  echo "empreintes (clés et sous-clés) et identités :"
  gpg --batch --no-default-keyring --keyring "$D/$n.gpg" --with-colons --fingerprint --with-subkey-fingerprint 2>/dev/null \
    | awk -F: '$1 == "pub" || $1 == "sub" {t = $1; a = $4; c = $6; e = $7} $1 == "fpr" {print "  " t " " $10 " (algo " a ", créée " strftime("%Y-%m-%d", c, 1) ", expire " (e ? strftime("%Y-%m-%d", e, 1) : "-") ")"} $1 == "uid" {print "  uid " $10}'
  echo "empreinte du .asc présente : $(gpg --batch --no-default-keyring --keyring "$D/$n.gpg" --with-colons --fingerprint --with-subkey-fingerprint 2>/dev/null | awk -F: -v f="$FPR" '$1 == "fpr" && $10 == f' | wc -l)"
  r=0; gpgv --keyring "$D/$n.gpg" --status-fd 1 "$ASC" "$A" > "$D/$n.statut" 2>&1 || r=$?
  echo "gpgv : code $r ; $(grep -E 'GOODSIG|VALIDSIG|BADSIG|ERRSIG|NO_PUBKEY|EXPKEYSIG|REVKEYSIG' "$D/$n.statut" | awk '{print $2, $3}' | paste -sd' ')"
done
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
