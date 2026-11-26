#!/usr/bin/env bash
# Brique 07d, étape 3 de la carte : archive Go amont go1.26.11.linux-amd64.tar.gz (vérifiée par sha256 publié par go.dev, 07c,
# et par signature .asc, 07d) publiée par l'hôte dans Zot sous entrees/, comme l'artefact de packaging de S4c (s4c.sh) :
#   local    hôte seul, hors Zot : archive et signature revérifiées ; artefact poussé deux fois dans deux layouts OCI locaux
#            (même digest = digest prédit) ; digest de la couche égal au sha256 de l'archive (fichier poussé tel quel par oras)
#   publier  ÉCRITURE dans Zot (compte poc-ecriture), accord nommé : deux poussées, digest égal au digest local ; artefact tiré par
#            digest dans un répertoire vide, archive égale à l'originale. Rien n'est supprimé dans Zot (pas de droit) : définitif.
# Prédictions : resultats/entree-go-predictions.md.
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash poc/bricks/07d-deb-go126/entree-go.sh <étape>   (journal : resultats/entree-go-<étape>.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # REG, REG_HOTE, P, W, auth_zot
R=$h/resultats
T=$HOME/.cache/supply-chain-poc/07d/entree-go
mkdir -p "$T"
(umask 077 && mkdir -p "$T/auth")
trap 'find ~/.cache/supply-chain-poc/07d/entree-go/auth -mindepth 1 -delete 2>/dev/null' EXIT   # copie d'authentification, même en cas d'échec (motif de s4c.sh)
V=go1.26.11.linux-amd64.tar.gz
SRC=$HOME/.cache/supply-chain-poc/10/telechargements
GO_SHA=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec
ASC=$HOME/.cache/supply-chain-poc/07d/asc/$V.asc
CLE=$HOME/.cache/supply-chain-poc/07d/asc-cle/google.gpg
DEPOT=entrees/builders/go
TAG=go1.26.11
TYPE=application/vnd.supply-chain.go-archive.v1
CREE=1970-01-01T00:00:00Z
attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
pousser() { # cible [options…] : digest du manifeste
  local cible=$1; shift
  (cd "$SRC" && oras push "$@" --no-tty --format go-template='{{.digest}}' --artifact-type "$TYPE" \
    --annotation "org.opencontainers.image.created=$CREE" "$cible" "$V:$TYPE.tar+gzip")
}

etape_local() {
  attendu "archive (sha256 publié par go.dev, 07c)" "$(sha256sum < "$SRC/$V" | cut -c1-64)" "$GO_SHA"
  attendu "signature .asc (gpgv, clé Linux de Google, sous-clé 0E225917…C264648F)" \
    "$(gpgv --keyring "$CLE" --status-fd 1 "$ASC" "$SRC/$V" 2>/dev/null | awk '$2 == "VALIDSIG" {print $3}')" 0E225917414670F4442C250DFD533C07C264648F
  for x in l1 l2; do [ ! -e "$T/$x" ] || find ~/.cache/supply-chain-poc/07d/entree-go/$x -delete; done
  d1=$(pousser "$T/l1:$TAG" --oci-layout); d2=$(pousser "$T/l2:$TAG" --oci-layout)
  attendu "deux layouts locaux, même digest" "$d1" "$d2"
  m=$T/l1/blobs/sha256/${d1#sha256:}
  attendu "une seule couche" "$(jq '.layers | length' "$m")" 1
  attendu "digest de la couche = sha256 de l'archive" "$(jq -r '.layers[0].digest' "$m")" "sha256:$GO_SHA"
  attendu "type de la couche" "$(jq -r '.layers[0].mediaType' "$m")" "$TYPE.tar+gzip"
  echo "titre de la couche : $(jq -r '.layers[0].annotations["org.opencontainers.image.title"]' "$m") ; type d'artefact : $(jq -r '.artifactType' "$m")"
  echo "$d1" > "$T/digest-local"
  echo "digest prédit : $d1"
}

etape_publier() {
  [ -s "$T/digest-local" ] || { echo "KO   étape local à lancer d'abord" >&2; exit 1; }
  local a d1 d2
  a=$(cat "$T/digest-local")
  mkdir -p "$T/auth/docker" && auth_zot "$T/auth/docker/config.json"
  d1=$(pousser "$REG_HOTE/$DEPOT:$TAG" --ca-file "$P/ca-poc.crt" --registry-config "$T/auth/docker/config.json")
  d2=$(pousser "$REG_HOTE/$DEPOT:$TAG" --ca-file "$P/ca-poc.crt" --registry-config "$T/auth/docker/config.json")
  attendu "deux poussées dans Zot, même digest" "$d1" "$d2"
  attendu "digest Zot égal au digest local" "$d1" "$a"
  [ ! -e "$T/tire" ] || find ~/.cache/supply-chain-poc/07d/entree-go/tire -delete
  mkdir "$T/tire"
  (cd "$T/tire" && oras pull --ca-file "$P/ca-poc.crt" --registry-config "$T/auth/docker/config.json" --no-tty "$REG_HOTE/$DEPOT@$d1" > /dev/null)
  attendu "archive tirée par digest égale à l'originale" "$(sha256sum < "$T/tire/$V" | cut -c1-64)" "$GO_SHA"
  find ~/.cache/supply-chain-poc/07d/entree-go/tire -delete
  echo "GO_ARCHIVE=$REG/$DEPOT@$d1"
}

for e in "$@"; do
  case $e in
    local|publier) { echo "# entree-go.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD)"; "etape_$e"; } 2>&1 \
      | sed -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | tee "$R/entree-go-$e.log"
      rc=${PIPESTATUS[0]}; sed -i "s#$HOME#~#g" "$R/entree-go-$e.log"; [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
