#!/usr/bin/env bash
# Brique 17, jalon J6 : vérification puis téléchargement de l'image de Tetragon, selon resultats/j6-predictions.md.
# Accord du propriétaire : « j6 mais on peut compact avant ? », 04/12/2026 (00:06:06Z).
#   1 recoupement  digest de quay.io/cilium/tetragon:v1.8.0 lu dans l'en-tête du registre (crane digest), égal à J5
#   2 signature    cosign verify de l'index PAR DIGEST, identité exacte de verify.md (lignes 23 à 26) au tag v1.8.0 ;
#                  un KO arrête tout tirage de couche
#   3 chaine       index relu par digest, sha256 recalculé, variante linux/amd64 citée ; cosign verify de la variante
#                  amd64 pour information (son résultat n'arrête rien)
#   4 tirage       crane pull --format oci de la variante amd64 par digest ; chaque blob recalculé, couches comparées à J5
#   5 archive      layout annoté par étiquette et par digest (io.containerd.image.name), comme rke2.sh et cilium.sh,
#                  tar reproductible ; sha256 et taille notés
#   Hôtes : quay.io (anonyme) et le stockage vers lequel il redirige, Sigstore (racine TUF, journal de transparence).
#   DOCKER_CONFIG vide pour crane comme pour cosign, cache TUF de cosign dans le dossier de J6 (TUF_ROOT). Ni ssh, ni
#   import, ni pod. Tout KO arrête la suite et rend un code non nul.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/17-hermeticity-trace/j6-releve.sh
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
D=$HOME/.cache/supply-chain-poc/17/j6
IMAGE=quay.io/cilium/tetragon
ETIQUETTE=v1.8.0
INDEX=sha256:5ed9088a1582131d71b06c98e0d549a37a71ae63ab13aabefc7a47553c822a9d     # J5, P9
AMD64=sha256:ecd2dc7dc31beccc54e40b7a3180f4a7c1f5feb27c901c26fb83af80bd38504f     # J5, P9
CONFIG=sha256:189763672677480d714c762aeb693e129d186597e7d84319c66615c1725ec297    # J5, P9
COUCHES=13
OCTETS=97657124
IDENTITE="https://github.com/cilium/tetragon/.github/workflows/build-images-releases.yml@refs/tags/$ETIQUETTE"
OIDC=https://token.actions.githubusercontent.com
L=$D/tetragon-oci
ARCHIVE=$D/tetragon-amd64.tar

mkdir -p "$R" "$D/vide" "$D/tuf" "$D/cosign"
echo '{}' > "$D/vide/config.json"
export DOCKER_CONFIG=$D/vide TUF_ROOT=$D/tuf
unset COSIGN_REPOSITORY COSIGN_EXPERIMENTAL SIGSTORE_ROOT_FILE SIGSTORE_REKOR_PUBLIC_KEY SIGSTORE_CT_LOG_PUBLIC_KEY_FILE

heure() { date -u +%Y-%m-%dT%H:%M:%SZ; }
ko() { echo "KO   $*"; return 1; }
egal() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || ko "$1 : $2 (attendu : $3)"; }
sigstore_local() { if [ -e "$HOME/.sigstore" ]; then echo "présent, modifié $(date -u -d "@$(stat -c %Y "$HOME/.sigstore")" +%Y-%m-%dT%H:%M:%SZ)"; else echo "absent"; fi; }

verifier() { # libellé référence fichier : cosign verify, code de retour, résumé sans certificat
  local rc=0
  cosign verify --certificate-identity "$IDENTITE" --certificate-oidc-issuer "$OIDC" "$2" > "$D/cosign/$3.json" 2> "$D/cosign/$3.err" || rc=$?
  echo "$1 : cosign verify, code $rc"
  if [ "$rc" = 0 ]; then
    jq -r '"  signatures vérifiées : \(length)",
           (.[] | "  type \(.critical.type) ; digest \(.critical.image."docker-manifest-digest") ; sujet \(.optional.Subject // "?") ; émetteur \(.optional.Issuer // "?") ; ref \(.optional.githubWorkflowRef // "?") ; sha \(.optional.githubWorkflowSha // "?")")' "$D/cosign/$3.json"
  else
    echo "  motif : $(grep -o -m1 'expected SAN value "[^"]*", got "[^"]*"' "$D/cosign/$3.err" || grep -v -i 'certificate\|BEGIN' "$D/cosign/$3.err" | tail -1)"
  fi
  return "$rc"
}

etape_recoupement() {
  local d
  echo "cosign : $(cosign version 2>&1 | awk '/^GitVersion/ {print $2}') ; crane : $(crane version 2>&1)"
  echo "~/.sigstore avant : $(sigstore_local)"
  d=$(crane digest "$IMAGE:$ETIQUETTE") || ko "crane digest $IMAGE:$ETIQUETTE illisible" || return
  egal "Q1 digest de l'en-tête du registre" "$d" "$INDEX"
}

etape_signature() {
  if verifier "Q2 index $IMAGE@$INDEX" "$IMAGE@$INDEX" index; then
    egal "Q2 digest signé" "$(jq -r '[.[].critical.image."docker-manifest-digest"] | unique | join(",")' "$D/cosign/index.json")" "$INDEX"
  else
    grep -q -i 'no signatures found\|no matching signatures' "$D/cosign/index.err" \
      && echo "  « aucune signature » : ne prouve pas l'absence de signature (branche fixée d'avance), arrêt sans conclusion"
    ko "Q2 : vérification de l'index refusée, aucun tirage de couche"
  fi
}

etape_chaine() {
  local d
  crane manifest "$IMAGE@$INDEX" > "$D/index.json" || ko "index illisible par digest" || return
  egal "Q4 sha256 recalculé de l'index" "sha256:$(sha256sum < "$D/index.json" | cut -c1-64)" "$INDEX" || return
  echo "  mediaType $(jq -r '.mediaType // "absent"' "$D/index.json") ; entrées : $(jq '.manifests | length' "$D/index.json")"
  jq -r '.manifests[] | "  entrée \(.platform.os // "?")/\(.platform.architecture // "?") \(.digest) \(.size) octets \(.annotations["vnd.docker.reference.type"] // "")"' "$D/index.json"
  d=$(jq -r '[.manifests[] | select(.platform.os == "linux" and .platform.architecture == "amd64")] | map(.digest) | join(",")' "$D/index.json")
  egal "Q4 variante linux/amd64 citée par l'index" "$d" "$AMD64" || return
  verifier "Q3 variante amd64 $IMAGE@$AMD64 (pour information)" "$IMAGE@$AMD64" amd64 || echo "  (pour information : n'arrête rien)"
  return 0
}

etape_tirage() {
  local b n=0 m
  if [ -e "$L" ]; then ko "$L existe déjà : à effacer avant un nouveau tirage"; return 1; fi
  crane pull --format oci "$IMAGE@$AMD64" "$L" || ko "crane pull" || return
  egal "manifeste du layout" "$(jq -r '.manifests | map(.digest) | join(",")' "$L/index.json")" "$AMD64" || return
  for b in "$L"/blobs/sha256/*; do
    n=$((n + 1))
    [ "$(sha256sum < "$b" | cut -c1-64)" = "${b##*/}" ] || ko "blob ${b##*/} : sha256 différent de son nom" || return
  done
  echo "OK   Q5 blobs : $n, chacun de sha256 égal à son nom"
  m=$L/blobs/sha256/${AMD64#sha256:}
  [ -s "$m" ] || ko "manifeste amd64 absent du layout" || return
  egal "Q5 couches" "$(jq '.layers | length' "$m")" "$COUCHES" || return
  egal "Q5 somme des couches (octets compressés)" "$(jq '[.layers[].size] | add' "$m")" "$OCTETS" || return
  egal "configuration" "$(jq -r '.config.digest' "$m")" "$CONFIG" || return
  for b in $(jq -r '.config.digest, .layers[].digest' "$m"); do
    [ -s "$L/blobs/sha256/${b#sha256:}" ] || ko "blob cité absent : $b" || return
  done
  echo "OK   chaque blob cité par le manifeste est présent ; octets du layout : $(du -sb "$L" | cut -f1)"
}

etape_archive() {
  jq --arg t "$IMAGE:$ETIQUETTE" --arg d "$IMAGE@$AMD64" --arg v "$ETIQUETTE" \
    '.manifests = [(.manifests[0] + {annotations: {"io.containerd.image.name": $t, "org.opencontainers.image.ref.name": $v}}),
                   (.manifests[0] + {annotations: {"io.containerd.image.name": $d}})]' "$L/index.json" > "$L/index.tmp" || ko "annotation" || return
  mv "$L/index.tmp" "$L/index.json"
  tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$L" -cf "$ARCHIVE" oci-layout index.json blobs || ko "tar" || return
  echo "noms : $(jq -r '[.manifests[].annotations["io.containerd.image.name"]] | join(" et ")' "$L/index.json")"
  echo "Q6 archive : $(stat -c %s "$ARCHIVE") octets ; sha256 $(sha256sum < "$ARCHIVE" | cut -c1-64)"
  echo "~/.sigstore après : $(sigstore_local)"
}

principal() {
  local e
  for e in recoupement signature chaine tirage archive; do
    echo "## $e, $(heure)"
    "etape_$e" 2>&1 || { echo "## ARRÊT à $e, $(heure)"; return 1; }
  done
  echo "## fin, $(heure)"
}

echo "# j6-releve.sh, $(heure)" > "$R/j6-releve.log"
principal 2>&1 | sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee -a "$R/j6-releve.log"
exit "${PIPESTATUS[0]}"
