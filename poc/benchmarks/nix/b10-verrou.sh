#!/usr/bin/env bash
# Banc B10, passage 2 (26/11/2026) : le verrou éprouvé par la clé RACINE de versitygw (prédictions V1 à V3 et S9
# dans resultats/b10-predictions.md, écrites avant). À lancer après b9-conformite-s3.sh, sur le même bucket (passage 2 : nix-essai-2 ; passage 3 : nix-essai-3).
# V1 raccourcir la rétention COMPLIANCE (GHSA-c7wx), V2 DELETE ?versionId=, V3 DELETE sans version,
# S9 effacement sous le serveur (rm dans les dossiers de données et de versions).
# Passage 3 : témoin positif V1+ (la racine ALLONGE la rétention, 200 attendu) avant V1, et <Message> des refus.
# Usage : poc/benchmarks/nix/b10-verrou.sh [bucket] [objet] > poc/benchmarks/nix/resultats/b10-verrou-<passage>.log 2>&1
set -uo pipefail
B="$HOME/.cache/supply-chain-poc/s3/versitygw-essai"
E=http://127.0.0.1:7070
R=us-east-1
BK=${1:-nix-essai-2}
N=${2:-bq4dvl85p02x6ksj1cjn54fa75lr6wyd.narinfo}   # passage 2 : hex0-seed ; passage 3 : kaem-unwrapped (0ql80hyg…)
cle() { sed -n "s/^AWS_$2=//p" "$B/secrets/$1.env"; }
req() { local k=$1 m=$2 p=$3; shift 3
  curl -s -S -X "$m" --aws-sigv4 "aws:amz:$R:s3" \
    -K <(printf 'user = "%s:%s"\n' "$(cle "$k" ACCESS_KEY_ID)" "$(cle "$k" SECRET_ACCESS_KEY)") \
    -w '\n%{http_code}\n' "$@" "$E/$BK/$p"; }
code() { tail -1; }
erreur() { grep -o -E '<(Code|Message)>[^<]*' | sed 's/<Code>//; s/<Message>/: /' | tr '\n' ' '; }
versions() { req racine GET "?versions&prefix=$N" | grep -o -E '<(Version|DeleteMarker)>|<(VersionId|IsLatest)>[^<]*' | sed 's/<VersionId>/ id=/; s/<IsLatest>/ dernière=/' | tr -d '\n' | sed 's/<Version>/\n  version/g; s/<DeleteMarker>/\n  marqueur/g'; echo; }
echo "début : $(date -u +%FT%TZ) ; bucket : $BK ; objet : $N"
echo "versions avant :"; versions
V=$(req racine GET "?versions&prefix=$N" | grep -o -E '<VersionId>[^<]*' | sed 's/<VersionId>//' | sort | head -1)   # identifiants ULID : la plus ancienne en premier
echo "version visée (la plus ancienne, envoyée par nix copy) : $V"
echo "rétention avant : $(req racine GET "$N?retention&versionId=$V" | grep -o -E '<(Mode|RetainUntilDate)>[^<]*' | tr '\n' ' ')"

# V1+ : témoin positif, allonger à J+1 plus 2 heures par la racine (sinon le refus de V1 ne dit rien du raccourcissement).
L=$(date -u -d '+1 day +2 hours' +%Y-%m-%dT%H:%M:%SZ)
X="<Retention xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\"><Mode>COMPLIANCE</Mode><RetainUntilDate>$L</RetainUntilDate></Retention>"
r=$(req racine PUT "$N?retention&versionId=$V" -H "Content-MD5: $(printf %s "$X" | openssl md5 -binary | base64)" --data-binary "$X")
echo "V1+ PUT ?retention allongée à $L (racine) : HTTP $(code <<< "$r") $(erreur <<< "$r")"
echo "V1+ rétention après : $(req racine GET "$N?retention&versionId=$V" | grep -o -E '<(Mode|RetainUntilDate)>[^<]*' | tr '\n' ' ')"

# V1 : raccourcir à +1 heure par la racine.
H=$(date -u -d '+1 hour' +%Y-%m-%dT%H:%M:%SZ)
X="<Retention xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\"><Mode>COMPLIANCE</Mode><RetainUntilDate>$H</RetainUntilDate></Retention>"
r=$(req racine PUT "$N?retention&versionId=$V" -H "Content-MD5: $(printf %s "$X" | openssl md5 -binary | base64)" --data-binary "$X")
echo "V1 PUT ?retention raccourcie à $H (racine) : HTTP $(code <<< "$r") $(erreur <<< "$r")"
echo "V1 rétention après : $(req racine GET "$N?retention&versionId=$V" | grep -o -E '<(Mode|RetainUntilDate)>[^<]*' | tr '\n' ' ')"
# Témoin : la même requête avec l'en-tête de contournement (sans effet attendu en COMPLIANCE).
r=$(req racine PUT "$N?retention&versionId=$V" -H 'x-amz-bypass-governance-retention: true' -H "Content-MD5: $(printf %s "$X" | openssl md5 -binary | base64)" --data-binary "$X")
echo "V1b même requête avec x-amz-bypass-governance-retention (racine) : HTTP $(code <<< "$r") $(erreur <<< "$r")"

# V2 : supprimer la version verrouillée par la racine (avec et sans en-tête de contournement).
r=$(req racine DELETE "$N?versionId=$V"); echo "V2 DELETE ?versionId (racine) : HTTP $(code <<< "$r") $(erreur <<< "$r")"
r=$(req racine DELETE "$N?versionId=$V" -H 'x-amz-bypass-governance-retention: true'); echo "V2b DELETE ?versionId avec contournement (racine) : HTTP $(code <<< "$r") $(erreur <<< "$r")"
echo "V2 version encore lisible : HTTP $(req racine GET "$N?versionId=$V" -o /dev/null | code)"

# V3 : DELETE sans version : marqueur attendu.
r=$(req racine DELETE "$N" -D -); echo "V3 DELETE sans version (racine) : HTTP $(code <<< "$r") ; $(grep -i -E '^x-amz-(delete-marker|version-id):' <<< "$r" | tr -d '\r' | tr '\n' ' ')"
echo "V3 GET courant (forge) : HTTP $(req forge GET "$N" -o /dev/null | code)"
echo "V3 GET ?versionId=$V (racine) : HTTP $(req racine GET "$N?versionId=$V" -o /dev/null | code)"
echo "versions après V3 :"; versions

# S9 : effacer sous le serveur toute trace de l'objet (données courantes et versions archivées).
# Données courantes : donnees/<bucket>/<objet> ; versions archivées : versions/<bucket>/<aa>/<bb>/<cc>/<sha256 du nom>/<id>.
# Ne garder, dans versions/, que les fichiers de cet objet : leur dossier porte le sha256 du nom de l'objet.
D=$(printf %s "$N" | sha256sum | cut -c1-64)
mapfile -t F < <(find "$B/donnees/$BK" -type f -name "$N"; find "$B/versions/$BK" -path "*/$D/*" -type f)
echo "S9 fichiers de l'objet sous le serveur : ${#F[@]}"; for f in "${F[@]}"; do echo "  ${f#"$B"/}"; done
rm -f -- "${F[@]}"; echo "S9 rm : code $?"
echo "S9 GET ?versionId=$V (racine) : HTTP $(req racine GET "$N?versionId=$V" -o /dev/null | code)"
echo "S9 GET courant (forge) : HTTP $(req forge GET "$N" -o /dev/null | code)"
echo "versions après S9 :"; versions
echo "fin : $(date -u +%FT%TZ)"
