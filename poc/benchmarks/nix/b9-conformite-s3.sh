#!/usr/bin/env bash
# BROUILLON, JAMAIS EXÉCUTÉ CONTRE UN SERVEUR (26/11/2026).
# Contrat S3 d'une cible WORM (resultats/b9-contrat-s3.md), contrôles S1 à S8 :
# verrou et versionnement du bucket, envoi par nix copy avec une clé d'écriture
# sans DeleteObject, rétention par défaut appliquée sans en-tête, suppressions et
# raccourcissement refusés, ancienne version relue, substitution et vérification.
# S9 (effacement sous le serveur) est propre à chaque cible auto-hébergée : hors script.
#
# Entrées (variables d'environnement) :
#   S3_ENDPOINT   ex. https://s3.example.net     S3_REGION   ex. us-east-1
#   S3_BUCKET     bucket créé PAR L'ADMINISTRATEUR de la cible, avec Object Lock
#   S3_STYLE      path ou virtual (addressing-style de Nix)
#   S3_CLES       fichier 0600 « AWS_ACCESS_KEY_ID=… / AWS_SECRET_ACCESS_KEY=… » de la clé d'écriture,
#                 sous ~/.cache/supply-chain-poc/s3/<cible>/ (dossier à ajouter à tools/secrets-depot.sh)
# Données : mini-cache de deux chemins publics (hex0-seed, linux-6.18.7.tar.xz), rien du projet.
# Usage : poc/benchmarks/nix/b9-conformite-s3.sh > poc/benchmarks/nix/resultats/b9-conformite-<cible>.log 2>&1
set -uo pipefail
cd "$(dirname "$0")" || exit 1
: "${S3_ENDPOINT:?}" "${S3_REGION:?}" "${S3_BUCKET:?}" "${S3_STYLE:?}" "${S3_CLES:?}"
[ "$(stat -c %a "$S3_CLES")" = 600 ] || { echo "S3_CLES doit être en 0600"; exit 1; }
# Exporte la clé pour nix (chaîne AWS) et curl ; jamais affichée.
set -a
# shellcheck disable=SC1090
. "$S3_CLES"
set +a
B7="local?root=$HOME/.cache/supply-chain-poc/nix-b7/racine"
SEC="$HOME/.cache/supply-chain-poc/nix-cache/secrets/cle-cache.sec"
PUB=$(cat cache/cle-publique.txt)
W="$HOME/.cache/supply-chain-poc/s3-conformite"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/s3-conformite"; mkdir -p "$W"
HOTE=${S3_ENDPOINT#*://}
SCHEME=${S3_ENDPOINT%%://*}
if [ "$S3_STYLE" = virtual ]; then BASE="$SCHEME://$S3_BUCKET.$HOTE"; else BASE="$S3_ENDPOINT/$S3_BUCKET"; fi
URI="s3://$S3_BUCKET?endpoint=$HOTE&scheme=$SCHEME&region=$S3_REGION&addressing-style=$S3_STYLE"
s3() { # s3 <méthode> <chemin?requête> [options curl…] : requête signée SigV4, code HTTP en dernière ligne
  local m=$1 p=$2; shift 2
  # Le secret passe par une configuration curl lue sur un descripteur, jamais par les arguments (visibles dans ps).
  curl -s -S -X "$m" --aws-sigv4 "aws:amz:$S3_REGION:s3" -K <(printf 'user = "%s:%s"\n' "$AWS_ACCESS_KEY_ID" "$AWS_SECRET_ACCESS_KEY") \
    -w '\n%{http_code}\n' "$@" "$BASE/$p"
}
code() { tail -1; }
echo "début : $(date -u +%FT%TZ) ; cible : $HOTE ; bucket : $S3_BUCKET ; style : $S3_STYLE"

# S1, S2
s3 GET '?object-lock' > "$W/s1.xml"; echo "S1 GET ?object-lock : HTTP $(code < "$W/s1.xml") ; $(grep -o -E '<(ObjectLockEnabled|Mode|Days|Years)>[^<]*' "$W/s1.xml" | tr '\n' ' ')"
s3 GET '?versioning' > "$W/s2.xml"; echo "S2 GET ?versioning : HTTP $(code < "$W/s2.xml") ; $(grep -o -E '<Status>[^<]*' "$W/s2.xml")"

# S3 : mini-cache signé de deux chemins publics, envoyé par nix copy.
P1=$(nix path-info --store "$B7" --all | grep -E -- '-hex0-seed$' | tail -1)
P2=$(nix path-info --store "$B7" --all | grep -E -- '-linux-6\.18\.7\.tar\.xz$' | tail -1)
nix copy --from "$B7" --to "file://$W/mini?compression=zstd&secret-key=$SEC" --no-recursive "$P1" "$P2"
if nix copy --from "file://$W/mini" --to "$URI" "$P1" "$P2" 2> "$W/s3.err"; then echo "S3 nix copy (clé d'écriture) : RÉUSSI"
else echo "S3 nix copy : ÉCHEC : $(grep -m1 -i error "$W/s3.err" | cut -c1-200)"; fi

# S4 : verrou appliqué par défaut, sans en-tête à l'envoi.
for f in $(cd "$W/mini" && ls *.narinfo nar/*); do
  s3 HEAD "$f" -I > "$W/s4.h"
  echo "S4 $f : HTTP $(code < "$W/s4.h") ; $(grep -i -E '^x-amz-(object-lock-mode|object-lock-retain-until-date|version-id):' "$W/s4.h" | tr -d '\r' | tr '\n' ' ')"
done

# S5 : suppressions refusées pour la clé d'écriture.
N=$(cd "$W/mini" && ls *.narinfo | head -1)
V=$(s3 HEAD "$N" -I | tr -d '\r' | sed -n 's/^x-amz-version-id: //Ip')
echo "S5 DELETE avec versionId : HTTP $(s3 DELETE "$N?versionId=$V" | code) (attendu 403)"
echo "S5 DELETE sans version : HTTP $(s3 DELETE "$N" | code) (attendu 403 ; 204 = marqueur posé, échec de l'IAM)"

# S6 : raccourcir l'échéance (scénario GHSA-c7wx-9pfv-whxh).
DEMAIN=$(date -u -d '+1 hour' +%Y-%m-%dT%H:%M:%SZ)
XML="<Retention xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\"><Mode>COMPLIANCE</Mode><RetainUntilDate>$DEMAIN</RetainUntilDate></Retention>"
MD5=$(printf %s "$XML" | openssl md5 -binary | base64)
echo "S6 PUT ?retention raccourcie : HTTP $(s3 PUT "$N?retention&versionId=$V" -H "Content-MD5: $MD5" --data-binary "$XML" | code) (attendu 403 ou 400)"

# S7 : réécrire le narinfo, puis relire l'ancienne version.
cp "$W/mini/$N" "$W/n7.narinfo"; printf 'Essai: reecriture\n' >> "$W/n7.narinfo"
MD5=$(openssl md5 -binary < "$W/n7.narinfo" | base64)
echo "S7 PUT réécriture : HTTP $(s3 PUT "$N" -H "Content-MD5: $MD5" -H 'Content-Type: text/x-nix-narinfo' --data-binary @"$W/n7.narinfo" | code)"
s3 GET "$N?versionId=$V" > "$W/ancienne"; sed -i '$d' "$W/ancienne"
cmp -s "$W/ancienne" "$W/mini/$N" && echo "S7 ancienne version relue : IDENTIQUE" || echo "S7 ancienne version : DIFFÉRENTE ou absente"
# Le narinfo courant porte maintenant une ligne de plus : S8 dira si Nix l'accepte (la signature ne couvre pas les champs ajoutés).

# S8 : substitution dans un store vierge, notre clé seule, puis vérification sur le S3.
R="$W/racine"
if nix copy --from "$URI" --to "local?root=$R" --option trusted-public-keys "$PUB" --option require-sigs true "$P1" "$P2" 2> "$W/s8.err"; then
  echo "S8 substitution depuis le S3 : RÉUSSIE"; else echo "S8 substitution : ÉCHEC : $(grep -m1 -i error "$W/s8.err" | cut -c1-200)"; fi
nix store verify --store "$URI" --trusted-public-keys "$PUB" "$P1" "$P2" 2> "$W/s8v.err" && echo "S8 nix store verify : OK" || echo "S8 nix store verify : ÉCHEC"
[ -d "$R" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/s3-conformite/racine"
echo "fin : $(date -u +%FT%TZ)"
