#!/usr/bin/env bash
# Tri des avis de l'image de prefetch de closure (cadrage-tri-avis.md). Sur l'hôte : ni cluster, ni Zot, ni signature.
#   base    télécharge la base Grype du jour dans un dossier neuf, contrôle son sha256, l'importe (seule étape avec réseau)
#   scan    scanne l'archive OCI publiée (digest contrôlé) avec l'ancienne base puis avec celle du jour
#   tableau une ligne par avis, sans coupe
#   dossier même double scan sur le contenu déplié de l'archive
#   noms    redemande chaque paquet Nix sous son vrai nom (Grype se tait sur un nom inconnu), classe les avis en plus
#   sondes  rejoue les essais de banc/tri-avis/, archive piégée passée par closure comprise
# Usage : banc/tri_avis.sh base | scan | dossier | tableau | classes | noms | sondes
set -euo pipefail
export LC_ALL=C
R=$HOME/.cache/supply-chain-argo-l3/remplacant-go
T=$R/tri-avis
A=$R/image-prefetch/outils-a.tar
D=sha256:92150d0717177a7e9f2eec6c017b588842b579777d49c94b65f0442fd4d7df40
ANCIENNE=$HOME/.cache/supply-chain-argo-l3/cdx-temoins/grype/db
ici=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$T/tmp" "$T/db"
export TMPDIR=$T/tmp GRYPE_DB_AUTO_UPDATE=false GRYPE_DB_VALIDATE_AGE=false GRYPE_CHECK_FOR_APP_UPDATE=false
date -u +"## $1, début %FT%TZ"
case $1 in
base)
  U=https://grype.anchore.io/databases/v6
  curl -fsS -o "$T/latest.json" "$U/latest.json"; jq -c . "$T/latest.json"
  p=$(jq -r .path "$T/latest.json")
  [ -f "$T/base.tar.zst" ] || curl -fsS -o "$T/base.tar.zst" "$U/$p"
  [ "sha256:$(sha256sum < "$T/base.tar.zst" | cut -c1-64)" = "$(jq -r .checksum "$T/latest.json")" ] || { echo "KO   sha256 de la base"; exit 1; }
  echo "OK   sha256 de la base égal à latest.json"
  GRYPE_DB_CACHE_DIR=$T/db grype db import "$T/base.tar.zst"
  GRYPE_DB_CACHE_DIR=$T/db grype db status ;;
scan)
  [ "$(tar -xOf "$A" index.json | jq -r '.manifests[0].digest')" = "$D" ]
  [ "sha256:$(tar -xOf "$A" "blobs/sha256/${D#sha256:}" | sha256sum | cut -c1-64)" = "$D" ] && echo "OK   archive : manifeste $D"
  GRYPE_DB_CACHE_DIR=$ANCIENNE grype -q "oci-archive:$A" -o json > "$T/ancienne.json" &
  GRYPE_DB_CACHE_DIR=$T/db grype -q "oci-archive:$A" -o json > "$T/jour.json" &
  wait -n; wait -n; ls -la "$T"/*.json ;;
dossier) # ajoutée après TA-2 démentie : la vue « dossier » voit les go.mod des sources de Go, l'archive voit les paquets npm
  rm -r -f -- "${T:?}/racine"; mkdir -p "$T/racine" "$T/oci"; tar -xf "$A" -C "$T/oci"
  jq -r '.layers[].digest' "$T/oci/blobs/sha256/${D#sha256:}" | while read -r l; do tar -xf "$T/oci/blobs/sha256/${l#sha256:}" -C "$T/racine" --no-same-owner --exclude='dev/*'; done
  echo "effacements de couche : $(find "$T/racine" -name '.wh.*' | wc -l)"
  GRYPE_DB_CACHE_DIR=$ANCIENNE grype -q "dir:$T/racine" -o json > "$T/ancienne-dossier.json" &
  GRYPE_DB_CACHE_DIR=$T/db grype -q "dir:$T/racine" -o json > "$T/jour-dossier.json" &
  wait -n; wait -n ;;
tableau) python3 -I "$ici/tri_avis.py" "$T" ;;
classes) python3 -I "$ici/tri_avis_classes.py" "$T" ;;
noms)
  for j in image directory all; do SYFT_CHECK_FOR_APP_UPDATE=false syft -q "dir:$T/racine" --override-default-catalogers $j -o "syft-json=$T/sbom-$j.json" & done; wait
  GRYPE_DB_CACHE_DIR=$T/db grype -q "sbom:$T/sbom-all.json" -o json > "$T/jour-sbom-all.json"
  # Grype peut écrire une ligne d'avertissement avant son JSON
  a() { for j in "$@"; do sed -n '/^{/,$p' "$j" | jq -r '.matches[]|"\(.artifact.name) \(.artifact.version) \(.vulnerability.id)"'; done | sort -u; }
  echo "tous les catalogueurs de Syft : $(comm -13 <(a "$T/jour.json" "$T/jour-dossier.json") <(a "$T/jour-sbom-all.json") | wc -l) avis hors de la réunion des deux vues"
  bash "$ici/tri-avis/noms.sh" "$T" ;;
sondes) bash "$ici/tri-avis/sondes.sh" "$T" "$R/en-vigueur/closure-a1f65bbb" ;;
*) echo "usage : $0 base | scan | dossier | tableau | classes | noms | sondes" >&2; exit 64 ;;
esac
date -u +"## $1, fin %FT%TZ"
