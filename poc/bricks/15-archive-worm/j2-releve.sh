#!/usr/bin/env bash
# Brique 15, jalon J2 : lecture à distance de ceph/ceph à l'étiquette v21.2.0, en lecture seule.
# Accord du propriétaire : « Lance J2 (Recommandé) », 04/12/2026 (15:51:22Z). Prédictions R1 à R8 : resultats/j2-predictions.md.
#   deploiement  pages de doc/cephadm et doc/install : un seul hôte, prérequis, conteneurs, paquets, hôtes cités, signatures
#   opslog       toutes les pages de doc/radosgw : journal des opérations
#   admin        manuel de radosgw-admin (toutes les lignes du motif) ; source de radosgw-admin sous src/rgw, trouvé par chemin :
#                chemins object rm et bucket rm, lignes de rétention et d'Object Lock (« lock » seul exclu)
#   versions     doc/releases/releases.yml et doc/dev/release-process.rst : numérotation X.0.z, X.1.z, X.2.z
#   Un seul hôte joint : api.github.com (gh sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes partent sous
#   le compte GitHub du propriétaire). Les hôtes cités par les pages sont relevés, jamais joints. Chaque fichier est lu par
#   l'empreinte de son blob et gardé sous son propre nom dans ~/.cache (hors git) ; rien n'est installé ni exécuté.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/j2-releve.sh arbre deploiement opslog admin versions
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/j2
D=ceph/ceph
TAG=v21.2.0
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@" </dev/null; }   # stdin fermé : gh ne lit jamais les boucles while read
mkdir -p "$R" "$T/fichiers"

lire() { # $1 = chemin ; blob lu par son empreinte (arbre.tsv), gardé dans $T/fichiers ; imprime le nom local, code 1 s'il manque
  local s f
  s=$(awk -F'\t' -v p="$1" '$2 == p {print $1}' "$T/arbre.tsv")
  f=$T/fichiers/$(printf '%s' "$1" | tr '/' '_')
  [ -n "$s" ] || { echo "  $1 : absent de l'arbre" >&2; return 1; }
  [ -s "$f" ] || gh api "repos/$D/git/blobs/$s" --jq .content | base64 -d > "$f" 2>/dev/null
  [ -s "$f" ] || { echo "  $1 : illisible" >&2; return 1; }
  printf '%s' "$f"
}

lignes() { # $1 = chemin, $2 = motif, $3 = coupe (0 = toutes) ; total toujours imprimé
  local f c
  f=$(lire "$1") || return 0
  c=$(grep -ciE "$2" "$f")
  echo "  $1 ($(wc -l < "$f") lignes) : $c lignes du motif$( [ "$3" -gt 0 ] && [ "$c" -gt "$3" ] && echo ", $3 montrées")"
  if [ "$3" -gt 0 ]; then grep -n -iE "$2" "$f" | head -"$3"; else grep -n -iE "$2" "$f"; fi | cut -c1-220 | sed 's/^/    /'
}

sous_arbre() { # $1 = empreinte d'arbre, $2 = préfixe ; ajoute « empreinte TAB chemin » des blobs à arbre.tsv
  gh api "repos/$D/git/trees/$1?recursive=1" --jq '"tronqué=\(.truncated)", (.tree[] | select(.type == "blob") | "\(.sha)\t'"$2"'\(.path)")' > "$T/st.txt"
  echo "  $2 : $(($(wc -l < "$T/st.txt") - 1)) fichiers ; $(head -1 "$T/st.txt")"
  sed 1d "$T/st.txt" >> "$T/arbre.tsv"
}

etape_arbre() {
  local c t s r
  c=$(gh api "repos/$D/commits/$TAG" --jq .sha)
  t=$(gh api "repos/$D/commits/$TAG" --jq .commit.tree.sha)
  echo "étiquette $TAG : commit ${c:0:12}, arbre ${t:0:12}"
  : > "$T/arbre.tsv"
  s=$(gh api "repos/$D/git/trees/$t" --jq '.tree[] | select(.path == "doc") | .sha')
  sous_arbre "$s" doc/
  s=$(gh api "repos/$D/git/trees/$t" --jq '.tree[] | select(.path == "src") | .sha')
  r=$(gh api "repos/$D/git/trees/$s" --jq '.tree[] | select(.path == "rgw") | .sha')
  sous_arbre "$r" src/rgw/
  echo "chemins relevés : $(wc -l < "$T/arbre.tsv")"
}

etape_deploiement() {
  local p
  echo "pages (par chemin) :"
  cut -f2 "$T/arbre.tsv" | grep -E '^doc/cephadm/install\.rst$|^doc/install/(index|containers|get-packages|get-tarballs|mirrors)\.rst$' > "$T/pages-deploiement.txt"
  sed 's/^/  /' "$T/pages-deploiement.txt"
  echo "R1, un seul hôte (single host, single-host-defaults, one host, single node) :"
  while read -r p; do lignes "$p" 'single.?host|single-host-defaults|one host|single.?node' 0; done < "$T/pages-deploiement.txt"
  echo "R7, prérequis (podman, docker, python3, systemd, lvm, chrony, ntp) dans doc/cephadm/install.rst :"
  lignes doc/cephadm/install.rst 'podman|docker|python ?3|systemd|lvm|chrony|\bntp' 0
  echo "R2, registre et images (quay.io, docker.io, registry, image) :"
  while read -r p; do lignes "$p" 'quay\.io|docker\.io|registry|container image' 15; done < "$T/pages-deploiement.txt"
  echo "R3, clés et signatures des paquets (.asc, release key, gpg, keys) :"
  while read -r p; do lignes "$p" '\.asc|release.?key|gpg|/keys/' 15; done < "$T/pages-deploiement.txt"
  echo "R4, signatures d'images (cosign, sigstore, signature, signed) :"
  while read -r p; do lignes "$p" 'cosign|sigstore|signature|signed' 15; done < "$T/pages-deploiement.txt"
  echo "hôtes cités par ces pages (relevés, jamais joints) :"
  while read -r p; do f=$(lire "$p") && grep -oE 'https?://[A-Za-z0-9.-]+' "$f"; done < "$T/pages-deploiement.txt" \
    | sed -E 's#^https?://##' | sort | uniq -c | sort -rn | sed 's/^/  /'
}

etape_opslog() {
  local p n=0 k=0 f c
  echo "R5, pages de doc/radosgw (ops log, rgw_enable_ops_log, rgw_ops_log) :"
  cut -f2 "$T/arbre.tsv" | grep -E '^doc/radosgw/.*\.(rst|md)$' > "$T/pages-radosgw.txt"
  while read -r p; do
    n=$((n + 1))
    f=$(lire "$p") || continue
    c=$(grep -ciE 'ops.?log|rgw_enable_ops_log|rgw_ops_log' "$f")
    [ "$c" -gt 0 ] || continue
    k=$((k + 1))
    lignes "$p" 'ops.?log|rgw_enable_ops_log|rgw_ops_log' 12
  done < "$T/pages-radosgw.txt"
  echo "  pages lues : $n ; pages qui citent le motif : $k"
}

etape_admin() {
  local p
  echo "manuel, toutes les lignes (rm, purge, bypass, object lock, retention, governance) :"
  lignes doc/man/8/radosgw-admin.rst '\brm\b|purge|bypass|object.?lock|retention|governance' 0
  echo "source de radosgw-admin sous src/rgw (chemins qui citent radosgw_admin, radosgw-admin ou rgw_admin) :"
  cut -f2 "$T/arbre.tsv" | grep -E '^src/rgw/.*(radosgw[-_]admin|rgw_admin)[^/]*\.(cc|h)$|^src/rgw/radosgw-admin/.*\.(cc|h)$' > "$T/source-admin.txt"
  sed 's/^/  /' "$T/source-admin.txt"
  echo "R6, chemins object rm et bucket rm (OPT::OBJECT_RM, OPT::BUCKET_RM et leurs fonctions) :"
  while read -r p; do lignes "$p" 'OPT::OBJECT_RM|OPT::BUCKET_RM|rgw_remove_object|remove_bucket|purge_objects' 0; done < "$T/source-admin.txt"
  echo "R6, rétention et Object Lock (retention, object_lock, ObjectLock, bypass_governance, COMPLIANCE) :"
  while read -r p; do lignes "$p" 'retention|object_lock|objectlock|bypass_governance|compliance' 0; done < "$T/source-admin.txt"
}

etape_versions() {
  echo "R8, numérotation des versions :"
  lignes doc/dev/release-process.rst '\b[xX]\.[012]\b|development|release candidate|\bstable\b|\brc\b' 0
  lignes doc/releases/releases.yml 'develop|stable|rc|x\.[012]' 30
  echo "  dernières entrées de releases.yml (20 lignes de tête) :"
  f=$(lire doc/releases/releases.yml) && head -20 "$f" | cut -c1-160 | sed 's/^/    /'
}

for e in "$@"; do
  echo "# j2-releve.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j2-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | tee -a "$R/j2-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j2-$e.log"
done
