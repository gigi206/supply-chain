#!/usr/bin/env bash
# Banc B10, passage 2 (26/11/2026) : témoin du Deny explicite de versitygw (prédictions D0 et D1 dans
# resultats/b10-predictions.md, écrites avant). Politique posée par la racine, DELETE sans version par forge.
# Usage : poc/benchmarks/nix/b10-deny.sh > poc/benchmarks/nix/resultats/b10-deny-passage2.log 2>&1
set -uo pipefail
B="$HOME/.cache/supply-chain-poc/s3/versitygw-essai"
E=http://127.0.0.1:7070
R=us-east-1
BK=nix-essai-2
O=nix-cache-info
cle() { sed -n "s/^AWS_$2=//p" "$B/secrets/$1.env"; }
req() { local k=$1 m=$2 p=$3; shift 3
  curl -s -S -X "$m" --aws-sigv4 "aws:amz:$R:s3" \
    -K <(printf 'user = "%s:%s"\n' "$(cle "$k" ACCESS_KEY_ID)" "$(cle "$k" SECRET_ACCESS_KEY)") \
    -w '\n%{http_code}\n' "$@" "$E/$BK/$p"; }
code() { tail -1; }
FA=$(cle forge ACCESS_KEY_ID)
RES="\"Resource\":[\"arn:aws:s3:::$BK\",\"arn:aws:s3:::$BK/*\"]"
ALLOW="{\"Sid\":\"ForgeEcrit\",\"Effect\":\"Allow\",\"Principal\":{\"AWS\":[\"$FA\"]},\"Action\":[\"s3:PutObject\",\"s3:GetObject\",\"s3:ListBucket\"],$RES}"
ALLOWDEL="{\"Sid\":\"ForgeEcritEtSupprime\",\"Effect\":\"Allow\",\"Principal\":{\"AWS\":[\"$FA\"]},\"Action\":[\"s3:PutObject\",\"s3:GetObject\",\"s3:ListBucket\",\"s3:DeleteObject\"],$RES}"
DENY="{\"Sid\":\"ForgeSansSuppression\",\"Effect\":\"Deny\",\"Principal\":{\"AWS\":[\"$FA\"]},\"Action\":[\"s3:DeleteObject\",\"s3:DeleteObjectVersion\",\"s3:PutObjectRetention\",\"s3:BypassGovernanceRetention\"],$RES}"
pol() { echo "  PUT ?policy ($1) : HTTP $(req racine PUT '?policy' --data-binary "{\"Version\":\"2012-10-17\",\"Statement\":[$2]}" | code)"; }
echo "début : $(date -u +%FT%TZ) ; bucket : $BK ; objet : $O"
echo "D1 Allow de DeleteObject plus Deny"; pol "Allow+Deny" "$ALLOWDEL,$DENY"
r=$(req forge DELETE "$O" -D -); echo "D1 DELETE sans version (forge) : HTTP $(code <<< "$r") $(grep -o -E '<Code>[^<]*' <<< "$r" | sed 's/<Code>//')"
echo "D0 Allow de DeleteObject sans Deny"; pol "Allow" "$ALLOWDEL"
r=$(req forge DELETE "$O" -D -); echo "D0 DELETE sans version (forge) : HTTP $(code <<< "$r") ; $(grep -i -E '^x-amz-delete-marker:' <<< "$r" | tr -d '\r')"
echo "Politique de B10 reposée"; pol "B10" "$ALLOW,$DENY"
r=$(req forge DELETE "$O"); echo "contrôle DELETE sans version (forge, politique de B10) : HTTP $(code <<< "$r")"
echo "fin : $(date -u +%FT%TZ)"
