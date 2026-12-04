#!/usr/bin/env bash
# Brique 16, J2, part A (locale, sans réseau) : InRelease de noble gardé par J1, vérifié par gpgv avec une copie
# du trousseau d'Ubuntu de l'hôte (A1), puis témoin négatif sur une copie altérée (A2). Prédictions : resultats/j2-predictions.md.
# Journal public : seuls VALIDSIG, NO_PUBKEY, ERRSIG et le mot BADSIG avec l'identifiant de clé sont gardés (ni GOODSIG ni uid).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
C=$HOME/.cache/supply-chain-poc/16
I=$C/j1/index
W=$C/j2/locale
L=$here/resultats/j2-locale.log
mkdir -p "$W/gnupg" && chmod 700 "$C/j2" "$W" "$W/gnupg"
masque() { sed -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }
statut() { # fichier : lignes de statut réduites, puis code de gpgv
  local rc=0
  gpgv --homedir "$W/gnupg" --status-fd 1 --keyring "$W/ubuntu.gpg" "$1" 2>/dev/null > "$W/statut" || rc=$?
  awk '$2 == "VALIDSIG" {print "  VALIDSIG", $3, $4, "clé principale", $NF}
       $2 == "NO_PUBKEY" || $2 == "ERRSIG" {print "  " $2, $3}
       $2 == "BADSIG" {print "  BADSIG", $3}' "$W/statut"
  echo "  code de gpgv : $rc"
}
{
  echo "# j2-locale.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  cp /usr/share/keyrings/ubuntu-archive-keyring.gpg "$W/ubuntu.gpg"
  echo "trousseau : ubuntu-keyring $(dpkg-query -W -f='${Version}' ubuntu-keyring), sha256 $(sha256sum < "$W/ubuntu.gpg" | cut -c1-64)"
  echo "empreintes du trousseau (champ fpr des clés principales) :"
  gpg --homedir "$W/gnupg" --batch --show-keys --with-colons "$W/ubuntu.gpg" 2>/dev/null \
    | awk -F: '$1 == "pub" {p=1; next} $1 == "fpr" && p {print "  " $10; p=0}'
  echo "## A1 : ubuntu2404-InRelease (sha256 $(sha256sum < "$I/ubuntu2404-InRelease" | cut -c1-64))"
  statut "$I/ubuntu2404-InRelease"
  echo "## A2 : copie altérée (ligne Date du message signé modifiée)"
  sed '0,/^Date: /s/^Date: Thu/Date: Fri/' "$I/ubuntu2404-InRelease" > "$W/altere-InRelease"
  echo "  lignes différentes : $(diff "$I/ubuntu2404-InRelease" "$W/altere-InRelease" | grep -c '^<' || true)"
  statut "$W/altere-InRelease"
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | masque > "$L"
cat "$L"
