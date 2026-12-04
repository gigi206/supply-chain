#!/usr/bin/env bash
# Brique 15, jalon K3 : images amd64 de Rook et de Ceph copiées dans le vrai Zot, par digest. Accord du propriétaire : « Lance K3 »,
# 04/12/2026 (20:02:39Z), sur la question « Je lance K3, la copie des images amd64 de Rook et Ceph dans le vrai Zot ? ».
# Prédictions X1 à X6 : resultats/k3-predictions.md. Modèle : miroir() et auth_zot() de 08-trust-plane/commun.sh (non chargé).
#   place_avant  df de /var/lib/zot sur sc-stockage, par ssh en lecture, sans sudo
#   copie        docker.io/rook/ceph@bf09f463… avec ses referrers (-r) et quay.io/ceph/ceph@b2f0255d…, par un cache OCI local
#                (~/.cache/supply-chain-poc/15/k3/oci), puis dans Zot sous amont/rook/ceph et amont/ceph/ceph, compte poc-ecriture
#   relecture    digests dans Zot (lecture anonyme), referrers de la copie de Rook, blobs du cache, cosign verify de la copie
#                (racine de confiance prise dans le cache de la vérification, --trusted-root : Sigstore n'est pas joint ;
#                hôtes nommés par cosign en mode verbeux relevés par nom seulement)
#   place_apres  df de /var/lib/zot sur sc-stockage
# Le mot de passe de poc-ecriture n'est lu que par ce script, pour écrire le fichier d'accès (0600) ; jamais imprimé.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/k3-images.sh place_avant copie relecture place_apres
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/k3
O=$HOME/.cache/supply-chain-poc/08
P=$O/pki
REG=192.168.161.13:5000
ROOK_SRC=docker.io/rook/ceph@sha256:bf09f463b8cdeaed8db300c277f9adce7220e573e1ad64cd61cbd1801e26d9bc
CEPH_SRC=quay.io/ceph/ceph@sha256:b2f0255d0e2626473e72f2ded7e67dfaf546272f1c6fa699e1aaffce288b6e57
IDENTITE=https://github.com/rook/rook/.github/workflows/push-build.yaml@refs/tags/v1.21.3
OIDC=https://token.actions.githubusercontent.com
RACINE=$HOME/.cache/supply-chain-poc/15/kv/tuf/tuf-repo-cdn.sigstore.dev/targets/trusted_root.json
SSH_OPTS=(-i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
sur_stockage() { ssh "${SSH_OPTS[@]}" poc@192.168.161.13 "$@" </dev/null; }
mkdir -p "$R" "$T/oci" "$T/vide" "$T/auth" "$T/tuf" "$T/cosign"
printf '{}\n' > "$T/vide/config.json"
ko=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; ko=1; fi; }

auth_zot() { (umask 077 && printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$REG" \
  "$(printf '%s:%s' poc-ecriture "$(cat "$O/secrets/zot-poc-ecriture.password")" | base64 -w0)" > "$T/auth/zot.json"); }

copier() { # source@digest dépôt-zot [-r]
  local src=$1 dst=$2 d=${1##*@} cache=$T/oci/$2 debut; shift 2
  mkdir -p "$cache"; debut=$(date +%s)
  if oras manifest fetch --oci-layout --descriptor "$cache@$d" >/dev/null 2>&1; then echo "  cache déjà rempli : $dst@$d"
  else oras cp --no-tty "$@" "$src" --from-registry-config "$T/vide/config.json" --to-oci-layout "$cache@$d" </dev/null > "$T/cp.out" 2>&1 \
         || { echo "KO   téléchargement $src : $(tail -1 "$T/cp.out" | cut -c1-200)"; ko=1; return 1; }; fi
  echo "  amont vers cache : $(( $(date +%s) - debut )) s ; blobs du cache : $(find "$cache/blobs" -type f | wc -l), $(du -sb "$cache/blobs" | cut -f1) octets"
  debut=$(date +%s)
  oras cp --no-tty "$@" --from-oci-layout "$cache@$d" "$REG/$dst@$d" --to-ca-file "$P/ca-poc.crt" --to-registry-config "$T/auth/zot.json" </dev/null > "$T/cp.out" 2>&1 \
    || { echo "KO   écriture dans Zot $dst : $(tail -1 "$T/cp.out" | cut -c1-200)"; ko=1; return 1; }
  echo "OK   écrit dans Zot : $REG/$dst@$d ($(( $(date +%s) - debut )) s)"
}

etape_place_avant() { sur_stockage 'df -B1 --output=target,size,used,avail /var/lib/zot | sed "s/^/  /"'; }
etape_place_apres() { etape_place_avant; }

etape_copie() {
  echo "oras : $(oras version 2>&1 | awk '/^Version/ {print $2}') ; compte d'écriture : poc-ecriture ; fichier de mot de passe : $(test -s "$O/secrets/zot-poc-ecriture.password" && echo présent || echo absent)"
  auth_zot
  echo "## Rook, manifeste amd64 et referrers"
  copier "$ROOK_SRC" amont/rook/ceph -r
  echo "## Ceph, manifeste amd64"
  copier "$CEPH_SRC" amont/ceph/ceph
}

etape_relecture() {
  local d
  echo "## X1 et X2 : digests dans Zot (lecture anonyme)"
  for d in "amont/rook/ceph@${ROOK_SRC##*@}" "amont/ceph/ceph@${CEPH_SRC##*@}"; do
    oras manifest fetch --descriptor --ca-file "$P/ca-poc.crt" --registry-config "$T/vide/config.json" "$REG/$d" </dev/null > "$T/desc.json" 2>&1
    egal "$d, digest relu" "$(jq -r .digest "$T/desc.json" 2>/dev/null || head -c 120 "$T/desc.json")" "${d##*@}"
    echo "     type : $(jq -r .mediaType "$T/desc.json" 2>/dev/null)"
  done
  echo "## X3 : referrers de la copie de Rook"
  oras discover --format json --ca-file "$P/ca-poc.crt" --registry-config "$T/vide/config.json" "$REG/amont/rook/ceph@${ROOK_SRC##*@}" </dev/null > "$T/ref.json" 2>&1
  jq -r '(.referrers // .manifests // [])[] | "  \(.digest)\t\(.artifactType // "-")"' "$T/ref.json" 2>/dev/null || head -c 200 "$T/ref.json"
  egal "referrers dans Zot" "$(jq '(.referrers // .manifests // []) | length' "$T/ref.json" 2>/dev/null)" 2
  echo "## X6 : plateformes copiées"
  egal "manifeste de Rook dans le cache : couches" "$(oras manifest fetch --oci-layout "$T/oci/amont/rook/ceph@${ROOK_SRC##*@}" | jq '.layers | length')" 8
  egal "manifeste de Ceph dans le cache : couches" "$(oras manifest fetch --oci-layout "$T/oci/amont/ceph/ceph@${CEPH_SRC##*@}" | jq '.layers | length')" 3
  echo "  index présent dans les caches : $(grep -l -E 'manifest.list|image.index' -r "$T/oci" --include='*' 2>/dev/null | grep -c blobs)"
  echo "## X4 : cosign verify de la copie dans Zot (racine de confiance du cache, Sigstore non joint)"
  cp "$RACINE" "$T/tuf/trusted_root.json"
  local rc=0
  DOCKER_CONFIG=$T/vide TUF_ROOT=$T/tuf cosign verify --verbose --trusted-root "$T/tuf/trusted_root.json" --registry-cacert "$P/ca-poc.crt" \
    --certificate-identity "$IDENTITE" --certificate-oidc-issuer "$OIDC" "$REG/amont/rook/ceph@${ROOK_SRC##*@}" \
    > "$T/cosign/copie.json" 2> "$T/cosign/copie.err" </dev/null || rc=$?
  echo "  cosign verify, code $rc ; signatures vérifiées : $(jq 'length' "$T/cosign/copie.json" 2>/dev/null || echo 0)"
  [ "$rc" = 0 ] && egal "digest signé" "$(jq -r '[.[].critical.image."docker-manifest-digest"] | unique | join(",")' "$T/cosign/copie.json")" "${ROOK_SRC##*@}" \
    || echo "  motif : $(grep -o -m1 -E 'expected [^,]*|no matching [^,]*|no signatures found[^,]*|x509[^,]*' "$T/cosign/copie.err" || echo non classé)"
  [ "$rc" = 0 ] || ko=1
  echo "  hôtes nommés par cosign en mode verbeux (noms seulement) :"
  grep -oE 'https?://[A-Za-z0-9.:-]+' "$T/cosign/copie.err" | sort | uniq -c | sed 's/^/    /'
}

for e in "$@"; do
  echo "# k3-images.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/k3-$e.log"
  ko=0
  "etape_$e" > "$T/sortie.txt" 2>&1
  sed "s#$HOME#~#g" "$T/sortie.txt" | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee -a "$R/k3-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), contrôles en échec : $ko" | tee -a "$R/k3-$e.log"
done
