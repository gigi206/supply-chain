#!/usr/bin/env bash
# Contrat S3 d'une cible WORM (resultats/b9-contrat-s3.md), contrôles S1 à S8 :
# verrou et versionnement du bucket, envoi par nix copy avec une clé d'écriture
# sans DeleteObject, rétention par défaut appliquée sans en-tête, suppressions et
# raccourcissement refusés, ancienne version relue, substitution et vérification.
# S9 (effacement sous le serveur) est propre à chaque cible auto-hébergée : hors script.
#
# Historique : écrit à sec en B9 ; premier passage contre versitygw en B10 (26/11/2026,
# resultats/b10-conformite-versitygw-passage1.log), qui a montré cinq défauts du script, corrigés ici :
# S1 et S2 lus par la clé d'écriture (403) ; NAR recompressés en xz par Nix (URI sans compression=) et
# donc absents de S4 ; S7 réécrit à partir du narinfo du mini-cache local, ancienne version lue sans le
# droit GetObjectVersion et comparée au mauvais fichier ; S8 servi par le cache disque des narinfo de Nix.
# Passage 2 : les deux chemins d'origine portent CA: (auto-vérifiants), S8 ne testait pas les signatures. D'où le
# troisième chemin, adressé par ses entrées (kaem-unwrapped), cible de S7, et le témoin négatif S8n (clé d'Hydra seule).
#
# Entrées (variables d'environnement) :
#   S3_ENDPOINT   ex. https://s3.example.net     S3_REGION   ex. us-east-1
#   S3_BUCKET     bucket créé PAR L'ADMINISTRATEUR de la cible, avec Object Lock
#   S3_STYLE      path ou virtual (addressing-style de Nix)
#   S3_CLES       fichier 0600 « AWS_ACCESS_KEY_ID=… / AWS_SECRET_ACCESS_KEY=… » de la clé d'écriture,
#                 sous ~/.cache/supply-chain-poc/s3/<cible>/secrets/ (lu par tools/secrets-depot.sh)
#   S3_CLES_ADMIN facultatif, même format : clé de l'administrateur de la cible, pour LIRE la
#                 configuration (S1, S2) et l'ancienne version (S7). Sans elle, ces lectures se font
#                 avec la clé d'écriture (403 attendu si elle n'a pas ces droits). Aucune écriture.
# Données : mini-cache de trois chemins publics, rien du projet : hex0-seed et linux-6.18.7.tar.xz (CA:, le second
# au-dessus du seuil multipart), kaem-unwrapped-1.9.1 (stage0-posix, adressé par ses entrées, sans CA: : seul
# chemin dont la substitution dépend de la signature).
# Usage : poc/benchmarks/nix/b9-conformite-s3.sh > poc/benchmarks/nix/resultats/<banc>-conformite-<cible>.log 2>&1
set -uo pipefail
cd "$(dirname "$0")" || exit 1
: "${S3_ENDPOINT:?}" "${S3_REGION:?}" "${S3_BUCKET:?}" "${S3_STYLE:?}" "${S3_CLES:?}"
S3_CLES_ADMIN=${S3_CLES_ADMIN:-$S3_CLES}
for f in "$S3_CLES" "$S3_CLES_ADMIN"; do [ "$(stat -c %a "$f")" = 600 ] || { echo "$f doit être en 0600"; exit 1; }; done
# Exporte la clé d'écriture pour nix (chaîne AWS) ; jamais affichée.
set -a
# shellcheck disable=SC1090
. "$S3_CLES"
set +a
cle() { sed -n "s/^AWS_$2=//p" "$1"; }
B7="local?root=$HOME/.cache/supply-chain-poc/nix-b7/racine"
W="$HOME/.cache/supply-chain-poc/s3-conformite"
[ -d "$W/racine" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/s3-conformite/racine"
[ -d "$W/racine-n" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/s3-conformite/racine-n"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/s3-conformite"; mkdir -p "$W/xdg" "$W/xdg-n"
# Clé éphémère du passage (27/11/2026, B14) : la clé fichier poc-nix-cache-1 a été détruite sur décision du propriétaire
# (« La retirer »). Le contrat n'a besoin que d'une clé de confiance distincte de celle d'Hydra ; elle est effacée à la fin.
SEC=$W/essai.sec
(umask 077 && nix key generate-secret --key-name poc-nix-essai-s3 > "$SEC")
PUB=$(nix key convert-secret-to-public < "$SEC")
echo "clé éphémère du passage : $PUB"
HOTE=${S3_ENDPOINT#*://}
SCHEME=${S3_ENDPOINT%%://*}
if [ "$S3_STYLE" = virtual ]; then BASE="$SCHEME://$S3_BUCKET.$HOTE"; else BASE="$S3_ENDPOINT/$S3_BUCKET"; fi
# compression=zstd : comme le cache de B8 (sans ce réglage, Nix recompresse en xz à l'envoi).
URI="s3://$S3_BUCKET?endpoint=$HOTE&scheme=$SCHEME&region=$S3_REGION&addressing-style=$S3_STYLE&compression=zstd"
req() { # req <fichier de clés> <méthode> <chemin?requête> [options curl…] : requête signée SigV4, code HTTP en dernière ligne
  local k=$1 m=$2 p=$3; shift 3
  # Le secret passe par une configuration curl lue sur un descripteur, jamais par les arguments (visibles dans ps).
  curl -s -S -X "$m" --aws-sigv4 "aws:amz:$S3_REGION:s3" -K <(printf 'user = "%s:%s"\n' "$(cle "$k" ACCESS_KEY_ID)" "$(cle "$k" SECRET_ACCESS_KEY)") \
    -w '\n%{http_code}\n' "$@" "$BASE/$p"
}
s3() { req "$S3_CLES" "$@"; }         # clé d'écriture
s3a() { req "$S3_CLES_ADMIN" "$@"; }  # clé d'administration (lectures seulement)
code() { tail -1; }
[ "$S3_CLES_ADMIN" = "$S3_CLES" ] && QUI="clé d'écriture" || QUI="clé d'administration"
echo "début : $(date -u +%FT%TZ) ; cible : $HOTE ; bucket : $S3_BUCKET ; style : $S3_STYLE ; lectures S1, S2, S7 : $QUI"

# S1, S2
s3a GET '?object-lock' > "$W/s1.xml"; echo "S1 GET ?object-lock : HTTP $(code < "$W/s1.xml") ; $(grep -o -E '<(ObjectLockEnabled|Mode|Days|Years)>[^<]*' "$W/s1.xml" | tr '\n' ' ')"
s3a GET '?versioning' > "$W/s2.xml"; echo "S2 GET ?versioning : HTTP $(code < "$W/s2.xml") ; $(grep -o -E '<Status>[^<]*' "$W/s2.xml")"

# S3 : mini-cache signé de deux chemins publics, envoyé par nix copy.
P1=$(nix path-info --store "$B7" --all | grep -E -- '-hex0-seed$' | tail -1)
P2=$(nix path-info --store "$B7" --all | grep -E -- '-linux-6\.18\.7\.tar\.xz$' | tail -1)
P3=$(nix path-info --store "$B7" --all | grep -E -- '-kaem-unwrapped-1\.9\.1$' | tail -1)
HYDRA=cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=
nix copy --from "$B7" --to "file://$W/mini?compression=zstd&secret-key=$SEC" --no-recursive "$P1" "$P2" "$P3"
t0=$(date +%s)
if nix copy --from "file://$W/mini" --to "$URI" "$P1" "$P2" "$P3" 2> "$W/s3.err"; then echo "S3 nix copy (clé d'écriture) : RÉUSSI en $(( $(date +%s) - t0 )) s"
else echo "S3 nix copy : ÉCHEC : $(grep -m1 -i error "$W/s3.err" | cut -c1-200)"; fi

# S4 : verrou appliqué par défaut, sans en-tête à l'envoi ; toutes les clés listées dans le bucket.
s3 GET '?list-type=2' -o "$W/liste.xml" > "$W/liste.code"; echo "S4 ListObjectsV2 : HTTP $(code < "$W/liste.code")"
for f in $(grep -o -E '<Key>[^<]*' "$W/liste.xml" | sed 's/<Key>//'); do
  s3 HEAD "$f" -I > "$W/s4.h"
  echo "S4 $f : HTTP $(code < "$W/s4.h") ; $(grep -i -E '^(content-length|x-amz-(object-lock-mode|object-lock-retain-until-date|version-id)):' "$W/s4.h" | tr -d '\r' | tr '\n' ' ')"
done

# S5 : suppressions refusées pour la clé d'écriture.
N=$(basename "$P3" | cut -d- -f1).narinfo   # kaem-unwrapped : sans CA:, la signature compte
echo "S5 à S7 sur $N ($(basename "$P3")) ; $(grep -c "^CA:" "$W/mini/$N") ligne CA:"
V=$(s3 HEAD "$N" -I | tr -d '\r' | sed -n 's/^x-amz-version-id: //Ip')
echo "S5 DELETE avec versionId : HTTP $(s3 DELETE "$N?versionId=$V" | code) (attendu 403)"
echo "S5 DELETE sans version : HTTP $(s3 DELETE "$N" | code) (attendu 403 ; 204 = marqueur posé, échec de l'IAM)"

# S6 : raccourcir l'échéance (scénario GHSA-c7wx-9pfv-whxh), par la clé d'écriture.
DEMAIN=$(date -u -d '+1 hour' +%Y-%m-%dT%H:%M:%SZ)
XML="<Retention xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\"><Mode>COMPLIANCE</Mode><RetainUntilDate>$DEMAIN</RetainUntilDate></Retention>"
MD5=$(printf %s "$XML" | openssl md5 -binary | base64)
echo "S6 PUT ?retention raccourcie : HTTP $(s3 PUT "$N?retention&versionId=$V" -H "Content-MD5: $MD5" --data-binary "$XML" | code) (attendu 403 ou 400)"

# S7 : réécrire le narinfo DU S3 (une ligne ajoutée), puis relire l'ancienne version.
s3 GET "$N" -o "$W/avant.narinfo" > "$W/avant.code"; echo "S7 GET narinfo courant : HTTP $(code < "$W/avant.code")"
cp "$W/avant.narinfo" "$W/n7.narinfo"; printf 'Essai: reecriture\n' >> "$W/n7.narinfo"
MD5=$(openssl md5 -binary < "$W/n7.narinfo" | base64)
echo "S7 PUT réécriture : HTTP $(s3 PUT "$N" -H "Content-MD5: $MD5" -H 'Content-Type: text/x-nix-narinfo' --data-binary @"$W/n7.narinfo" | code)"
s3a GET "$N?versionId=$V" -o "$W/ancienne" > "$W/ancienne.code"; echo "S7 GET ?versionId ($QUI) : HTTP $(code < "$W/ancienne.code")"
cmp -s "$W/ancienne" "$W/avant.narinfo" && echo "S7 ancienne version relue : IDENTIQUE" || echo "S7 ancienne version : DIFFÉRENTE ou absente"
s3 GET "$N" -o "$W/apres.narinfo" > /dev/null; cmp -s "$W/apres.narinfo" "$W/n7.narinfo" && echo "S7 version courante : la réécriture" || echo "S7 version courante : PAS la réécriture"

# S8 : substitution dans un store vierge, notre clé seule, puis vérification sur le S3.
# XDG_CACHE_HOME vide : Nix ne doit pas servir les narinfo depuis son cache disque (passage 1 de B10).
R="$W/racine"
if XDG_CACHE_HOME="$W/xdg" nix copy --from "$URI" --to "local?root=$R" --option trusted-public-keys "$PUB" --option require-sigs true "$P1" "$P2" "$P3" 2> "$W/s8.err"; then
  echo "S8 substitution depuis le S3 : RÉUSSIE"; else echo "S8 substitution : ÉCHEC : $(grep -m1 -i error "$W/s8.err" | cut -c1-200)"; fi
XDG_CACHE_HOME="$W/xdg" nix store verify --store "$URI" --trusted-public-keys "$PUB" "$P1" "$P2" "$P3" 2> "$W/s8v.err" && echo "S8 nix store verify : OK" || echo "S8 nix store verify : ÉCHEC : $(head -c 300 "$W/s8v.err")"
# S8n : témoin négatif, store vierge et cache disque distincts, clé d'Hydra seule.
for p in "$P3" "$P1"; do
  if XDG_CACHE_HOME="$W/xdg-n" nix copy --from "$URI" --to "local?root=$W/racine-n" --option trusted-public-keys "$HYDRA" --option require-sigs true "$p" 2> "$W/s8n.err"; then
    echo "S8n $(basename "$p"), clé d'Hydra seule : ACCEPTÉE"; else echo "S8n $(basename "$p"), clé d'Hydra seule : REFUSÉE : $(grep -m1 -i -E "error|signature" "$W/s8n.err" | cut -c1-200)"; fi
done
[ -d "$W/racine-n" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/s3-conformite/racine-n"
[ -d "$R" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/s3-conformite/racine"
shred -u -- "$SEC" && echo "clé éphémère détruite"
echo "fin : $(date -u +%FT%TZ)"
