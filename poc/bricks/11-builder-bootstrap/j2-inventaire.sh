#!/usr/bin/env bash
# Brique 11, après J2 : inventaire local des buildinfo des autres cibles, pour dimensionner la suite (Go demandé par chaque
# binaire officiel, commit, arbre modifié, mode vendor). Hôte seul, sans réseau, aucune VM :
#   - 13 autres images de Tekton : manifeste amd64 du tsv de la 08 (tekton-images.tsv), lu dans le cache OCI local du miroir
#     (…/08/telechargements/oci/<dépôt>), contrôlé par digest, couches contrôlées par digest ; binaire ko-app/* extrait ;
#   - zot et ec : binaires installés par mise, contrôlés d'abord contre les sha256 épinglées dans la 08 (stockage.sh, politique.sh).
# Rien n'est gardé hors des journaux. Usage (racine du dépôt) : mise exec -- poc/bricks/11-builder-bootstrap/j2-inventaire.sh
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/11/inventaire
O8=$HOME/.cache/supply-chain-poc/08/telechargements/oci
TSV=$repo/poc/bricks/08-trust-plane/resultats/tekton-images.tsv
GOLIRE=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64/bin/go
ZOT_SHA=33b9b5bfe05d6788c076de951a01920477dbd6395c330146e23cc2340073e52e   # 08/stockage.sh (mise.lock, zot-linux-amd64 v2.1.22)
EC_SHA=895c6f7e63cfefe6257a2e54c052c3d90803e8127adf5a7eb13f245262859abf    # 08/politique.sh (mise.lock, ec_linux_amd64 v0.10.42)
mkdir -p "$T"

resume() { # $1 = binaire ; une ligne : Go, version du module principal, vcs.modified, dep, dont avec somme h1 (0 = vendor)
  local b=$1
  "$GOLIRE" version -m "$b" > "$T/bi" 2>/dev/null || { echo "buildinfo illisible"; return; }
  printf '%s | mod %s | vcs.revision %s | vcs.modified %s | -trimpath %s | dep %s (h1 : %s)\n' \
    "$(awk 'NR == 1 {print $2}' "$T/bi")" "$(awk -F'\t' '$2 == "mod" {print $4; exit}' "$T/bi")" \
    "$(awk -F'\t' '$2 == "build" && $3 ~ /^vcs.revision=/ {print substr($3, 14, 12)}' "$T/bi")" \
    "$(awk -F'\t' '$2 == "build" && $3 ~ /^vcs.modified=/ {print substr($3, 14)}' "$T/bi")" \
    "$(awk -F'\t' '$2 == "build" && $3 ~ /^-trimpath=/ {print substr($3, 11)}' "$T/bi")" \
    "$(grep -cP '^\tdep\t' "$T/bi")" "$(grep -cP '^\tdep\t.*h1:' "$T/bi")"
}

{
  echo "# j2-inventaire.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ) (hôte seul, sans réseau)"
  echo "## images de Tekton (tsv de la 08 ; busybox exclu, image shell sans binaire Go de Tekton)"
  while IFS=$'\t' read -r src d a m; do
    [ "$src" = source ] && continue
    case "$src" in *busybox*) continue ;; esac
    dep=${m#*/}; dep=${dep%@*}; L=$O8/$dep
    nom=${src#ghcr.io/tektoncd/}
    if [ ! -f "$L/blobs/sha256/${a#sha256:}" ]; then echo "--   $nom : manifeste absent du cache local"; continue; fi
    [ "sha256:$(sha256sum < "$L/blobs/sha256/${a#sha256:}" | cut -c1-64)" = "$a" ] || { echo "KO   $nom : digest du manifeste"; continue; }
    f=""
    for l in $(jq -r '.layers[].digest' "$L/blobs/sha256/${a#sha256:}"); do
      [ -f "$L/blobs/sha256/${l#sha256:}" ] || { echo "--   $nom : couche ${l:7:12} absente"; continue 2; }
      [ "sha256:$(sha256sum < "$L/blobs/sha256/${l#sha256:}" | cut -c1-64)" = "$l" ] || { echo "KO   $nom : digest de couche"; continue 2; }
      m2=$(tar -tzf "$L/blobs/sha256/${l#sha256:}" 2>/dev/null | grep -E '^(\./|/)?ko-app/[^/]+$' | head -1)
      [ -n "$m2" ] && { tar -xzOf "$L/blobs/sha256/${l#sha256:}" "$m2" > "$T/b" 2>/dev/null; f=$m2; }
    done
    if [ -n "$f" ]; then echo "OK   $nom (${a:7:12}…, $f, $(sha256sum < "$T/b" | cut -c1-12)…) : $(resume "$T/b")"
    else echo "--   $nom (${a:7:12}…) : aucun binaire ko-app/*"; fi
  done < "$TSV"
  echo "## zot et ec (mise)"
  z=$(mise which zot 2>/dev/null); e=$(mise which ec 2>/dev/null)
  for x in "zot:$z:$ZOT_SHA" "ec:$e:$EC_SHA"; do
    IFS=: read -r n b s <<< "$x"
    [ -x "$b" ] || { echo "--   $n : binaire introuvable"; continue; }
    [ "$(sha256sum < "$b" | cut -c1-64)" = "$s" ] && echo "OK   $n : sha256 égale à l'épinglage de la 08 (${s:0:12}…) : $(resume "$b")" || echo "KO   $n : sha256 différente de l'épinglage de la 08"
  done
  find "$HOME/.cache/supply-chain-poc/11/inventaire" -delete
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" | tee "$R/j2-inventaire.log"
