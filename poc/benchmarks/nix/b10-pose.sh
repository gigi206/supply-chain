#!/usr/bin/env bash
# Banc B10 (26/11/2026) : pose, par l'ADMINISTRATEUR de la cible (clé racine), de l'essai versitygw local :
# utilisateur forge (rôle user), bucket nix-essai avec Object Lock, versionnement, règle COMPLIANCE d'un jour,
# politique de bucket (Allow Put/Get/List à forge, Deny des suppressions et du raccourcissement).
# Les secrets ne passent jamais en argument : configuration curl et corps lus sur des descripteurs.
# Usage : poc/benchmarks/nix/b10-pose.sh [bucket] > poc/benchmarks/nix/resultats/b10-pose-<passage>.log 2>&1
set -uo pipefail
B="$HOME/.cache/supply-chain-poc/s3/versitygw-essai"
E=http://127.0.0.1:7070
R=us-east-1
BK=${1:-nix-essai}   # nom du bucket en paramètre (passage 2 : nix-essai-2)
for c in racine forge; do [ "$(stat -c %a "$B/secrets/$c.env")" = 600 ] || { echo "$c.env doit être en 0600"; exit 1; }; done
cle() { sed -n "s/^AWS_$2=//p" "$B/secrets/$1.env"; }
RA=$(cle racine ACCESS_KEY_ID); FA=$(cle forge ACCESS_KEY_ID)
req() { # req <clé> <méthode> <chemin?requête> [options curl…] : requête signée SigV4, code HTTP en dernière ligne
  local k=$1 m=$2 p=$3; shift 3
  curl -s -S -X "$m" --aws-sigv4 "aws:amz:$R:s3" \
    -K <(printf 'user = "%s:%s"\n' "$(cle "$k" ACCESS_KEY_ID)" "$(cle "$k" SECRET_ACCESS_KEY)") \
    -w '\n%{http_code}\n' "$@" "$E/$p"
}
md5() { openssl md5 -binary | base64; }
echo "début : $(date -u +%FT%TZ) ; versitygw $("$(command -v versitygw || echo /home/gigi/.local/share/mise/installs/aqua-versity-versitygw/1.11.0/versitygw_v1.11.0_Linux_x86_64/versitygw)" --version | sed -n 's/^Version *: //p')"

# 1. Utilisateur forge (API d'administration : PATCH /create-user, corps XML d'auth.Account).
echo "1 create-user $FA : $(req racine PATCH create-user --data-binary @<(printf '<Account><Access>%s</Access><Secret>%s</Secret><Role>user</Role></Account>' "$FA" "$(cle forge SECRET_ACCESS_KEY)") | tr '\n' ' ')"
echo "1 list-users : $(req racine PATCH list-users | grep -o -E '<(Access|Role)>[^<]*' | tr '\n' ' ')"

# 2. Bucket avec Object Lock (CreateBucket standard, par la racine).
echo "2 PUT bucket (object lock) : $(req racine PUT "$BK" -H 'x-amz-bucket-object-lock-enabled: true' | tr '\n' ' ')"

# 3. Versionnement.
X='<VersioningConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><Status>Enabled</Status></VersioningConfiguration>'
echo "3 PUT ?versioning : $(req racine PUT "$BK?versioning" -H "Content-MD5: $(printf %s "$X" | md5)" --data-binary "$X" | tr '\n' ' ')"

# 4. Règle par défaut COMPLIANCE d'un jour.
X='<ObjectLockConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><ObjectLockEnabled>Enabled</ObjectLockEnabled><Rule><DefaultRetention><Mode>COMPLIANCE</Mode><Days>1</Days></DefaultRetention></Rule></ObjectLockConfiguration>'
echo "4 PUT ?object-lock : $(req racine PUT "$BK?object-lock" -H "Content-MD5: $(printf %s "$X" | md5)" --data-binary "$X" | tr '\n' ' ')"

# 5. Politique de bucket.
P=$(cat <<FIN
{"Version":"2012-10-17","Statement":[
 {"Sid":"ForgeEcrit","Effect":"Allow","Principal":{"AWS":["$FA"]},"Action":["s3:PutObject","s3:GetObject","s3:ListBucket"],"Resource":["arn:aws:s3:::$BK","arn:aws:s3:::$BK/*"]},
 {"Sid":"ForgeSansSuppression","Effect":"Deny","Principal":{"AWS":["$FA"]},"Action":["s3:DeleteObject","s3:DeleteObjectVersion","s3:PutObjectRetention","s3:BypassGovernanceRetention"],"Resource":["arn:aws:s3:::$BK","arn:aws:s3:::$BK/*"]}]}
FIN
)
echo "5 PUT ?policy : $(req racine PUT "$BK?policy" --data-binary "$P" | tr '\n' ' ')"
echo "5 GET ?policy : $(req racine GET "$BK?policy" | tr -d '\n' | cut -c1-600)"
echo "relecture ?object-lock : $(req racine GET "$BK?object-lock" | tr -d '\n')"
echo "relecture ?versioning : $(req racine GET "$BK?versioning" | tr -d '\n')"
echo "fin : $(date -u +%FT%TZ)"
