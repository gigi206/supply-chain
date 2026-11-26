#!/usr/bin/env bash
# Brique 07d, étape 1 de la carte : scan Grype hors ligne, sur l'hôte, des deux deb du banc (témoin f66bbeb2, Go amont
# c665ebea), extraits par dpkg-deb -x (data.tar, comme le scan de la plateforme : relevé S6a de la 06). Base vulndb/grype du
# jour lue dans le vrai Zot (lecture anonyme, couche vérifiée), comme banc-hote.sh de la 07c. Rien n'est écrit dans Zot ni dans
# le cluster ; la base est effacée à la fin. Prédictions : resultats/scan-hote-predictions.md. Un passage.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
B=$HOME/.cache/supply-chain-poc/07d/banc-pod
W=$HOME/.cache/supply-chain-poc/07d/scan-hote
test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
mkdir -p "$W"
CA=$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt
DB=192.168.161.13:5000/vulndb/grype:2026-11-26
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
hors() { unshare -rn env GRYPE_DB_CACHE_DIR="$W/dbcache" GRYPE_DB_AUTO_UPDATE=false GRYPE_DB_VALIDATE_AGE=false \
  GRYPE_CHECK_FOR_APP_UPDATE=false mise exec -- grype "$@"; }
{
echo "# scan hors ligne des deb du banc, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
for v in temoin go-1; do echo "$v : deb $(sha256sum < "$(ls "$B/$v"/deb/*.deb)" | cut -c1-64), arbre extrait $(find "$B/$v/x" -type f | wc -l) fichiers"; done
echo "## base $DB"
d=$(SSL_CERT_FILE=$CA mise exec -- crane manifest "$DB" | jq -r '.layers[] | select(.mediaType == "application/vnd.anchore.grype.db.v6+zstd") | .digest')
SSL_CERT_FILE=$CA mise exec -- crane blob "${DB%:*}@$d" > "$W/db.tar.zst"
attendu "sha256 de la couche de la base" "sha256:$(sha256sum < "$W/db.tar.zst" | cut -c1-64)" "$d"
hors db import "$W/db.tar.zst" > /dev/null 2>&1; hors db status 2>&1 | grep -E '^(Built|Status)' | sed 's/^/  /'
echo "grype : $(mise exec -- grype version 2>/dev/null | awk '/^Version:/ {print $2}')"
for v in temoin go-1; do
  hors -q -o json "dir:$B/$v/x" 2>/dev/null > "$W/grype-$v.json"
  echo "## $v"
  jq -r '"entrées : \([.matches[].vulnerability.id] | length) ; identifiants distincts : \([.matches[].vulnerability.id] | unique | length)"' "$W/grype-$v.json"
  jq -r '[.matches[] | "\(.artifact.name)@\(.artifact.version)"] | group_by(.) | map("  \(.[0]) : \(length)") | .[]' "$W/grype-$v.json"
  echo "  GO-2026-6859 : $(jq '[.matches[] | select(.vulnerability.id == "GO-2026-6859")] | length' "$W/grype-$v.json")"
done
attendu "témoin : entrées stdlib@1.24.4" "$(jq '[.matches[] | select(.artifact.name == "stdlib" and (.artifact.version | test("1\\.24\\.4")))] | length > 0' "$W/grype-temoin.json")" true
attendu "témoin : GO-2026-6859 présente" "$(jq '[.matches[] | select(.vulnerability.id == "GO-2026-6859")] | length > 0' "$W/grype-temoin.json")" true
attendu "go-1 : 0 entrée stdlib" "$(jq '[.matches[] | select(.artifact.name == "stdlib")] | length' "$W/grype-go-1.json")" 0
attendu "go-1 : GO-2026-6859 absente" "$(jq '[.matches[] | select(.vulnerability.id == "GO-2026-6859")] | length' "$W/grype-go-1.json")" 0
attendu "go-1 : entrées sur chi seulement" "$(jq -r '[.matches[].artifact.name] | unique | join(",")' "$W/grype-go-1.json")" github.com/go-chi/chi/v5
find ~/.cache/supply-chain-poc/07d/scan-hote/db.tar.zst ~/.cache/supply-chain-poc/07d/scan-hote/dbcache -delete
echo "## bilan : $N cas, $KO écart(s)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
