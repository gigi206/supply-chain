#!/usr/bin/env bash
# Brique 15, jalon J3 : lecture de la distribution réelle de Ceph, en lecture seule. Listes et manifestes seulement :
# aucune image, aucun paquet, aucune clé téléchargés.
# Accord du propriétaire : « Lance J3 (Recommandé) », 04/12/2026 (16:00:57Z). Prédictions S1 à S8 : resultats/j3-predictions.md.
#   quay    quay.io/ceph/ceph : étiquettes (oras repo tags) ; pour v20.2.5, v20.2, v21.2.0 et v21.2 : descripteur et manifeste
#           (plateformes), objet de signature cosign (cosign triangulate, puis descripteur), referrers OCI (oras discover)
#   depot   download.ceph.com (curl sans -L) : index racine (dossiers debian-* et rpm-*), noms de code sous dists/ des dossiers
#           debian-tentacle, debian-20.2.5 et debian-21.2.0, fichiers Release, Release.gpg et InRelease de trixie (lignes
#           d'index, tailles ; contenu jamais lu), dossiers el* de rpm-tentacle
#   code    api.github.com (gh sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes partent sous le compte
#           GitHub du propriétaire), aux étiquettes v20.2.5 et v21.2.0 : définitions de rgw_remove_object et de
#           RGWBucketAdminOp::remove_bucket (fichiers *bucket* sous src/rgw), lignes de rétention, d'Object Lock et de garde
#           dans leur corps ; mémoire dans doc/start/hardware-recommendations.rst ; à v20.2.5, relecture des lignes de R1, R6, R7
#   Identifiants de registre : aucun (fichiers de configuration vides) ; rien n'est installé ; réponses sous ~/.cache (hors git).
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/j3-releve.sh quay depot code
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/j3
IMG=quay.io/ceph/ceph
DL=https://download.ceph.com
D=ceph/ceph
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@" </dev/null; }   # stdin fermé : gh ne lit jamais les boucles while read
mkdir -p "$R" "$T/docker" "$T/fichiers"
printf '{}\n' > "$T/docker/config.json"
export DOCKER_CONFIG=$T/docker                          # cosign sans identifiants
oras() { command oras "$@" --registry-config "$T/docker/config.json" </dev/null; }

etape_quay() {
  local e d s
  oras repo tags "$IMG" > "$T/etiquettes.txt" 2> "$T/etiquettes.err"
  echo "étiquettes de $IMG : $(wc -l < "$T/etiquettes.txt") (code d'erreur : $(wc -c < "$T/etiquettes.err") octets sur stderr)"
  echo "étiquettes v20*, v21* et v22* sans suffixe de date (toutes) :"
  grep -E '^v2[012](\.[0-9]+){0,2}$' "$T/etiquettes.txt" | sort -V | sed 's/^/  /'
  echo "étiquettes datées de v20.2.5 et v21.2.0 : $(grep -cE '^v(20\.2\.5|21\.2\.0)-' "$T/etiquettes.txt")"
  grep -E '^v(20\.2\.5|21\.2\.0)-' "$T/etiquettes.txt" | sort | sed 's/^/  /'
  for e in v20.2.5 v20.2 v21.2.0 v21.2; do
    echo "## $IMG:$e"
    if ! grep -qx "$e" "$T/etiquettes.txt"; then echo "  étiquette absente"; continue; fi
    oras manifest fetch --descriptor "$IMG:$e" > "$T/desc-$e.json" 2>&1
    jq -r '"  descripteur : \(.mediaType), \(.digest), \(.size) octets"' "$T/desc-$e.json" 2>/dev/null || sed 's/^/  /' "$T/desc-$e.json"
    d=$(jq -r .digest "$T/desc-$e.json" 2>/dev/null)
    oras manifest fetch "$IMG@$d" > "$T/manifeste-$e.json" 2>&1
    echo "  plateformes : $(jq -r '[.manifests[]?.platform | "\(.os)/\(.architecture)"] | join(", ")' "$T/manifeste-$e.json" 2>/dev/null)"
    s=$(command cosign triangulate "$IMG@$d" 2>&1 </dev/null)
    echo "  objet de signature cosign attendu : ${s##*:}"
    if oras manifest fetch --descriptor "$s" > "$T/sig-$e.json" 2>&1; then echo "  objet de signature : PRÉSENT ($(jq -r .digest "$T/sig-$e.json"))"
    else echo "  objet de signature : absent ($(head -c 160 "$T/sig-$e.json" | tr '\n' ' '))"; fi
    oras discover --format json "$IMG@$d" > "$T/referrers-$e.json" 2>&1
    echo "  referrers OCI : $(jq -r '(.referrers // .manifests // []) | length' "$T/referrers-$e.json" 2>/dev/null || head -c 160 "$T/referrers-$e.json" | tr '\n' ' ')"
  done
}

index() { # $1 = chemin sous download.ceph.com ; page d'index dans $T/index.html, code HTTP imprimé
  local c
  c=$(curl -sS --max-time 30 -o "$T/index.html" -w '%{http_code}' "$DL/$1" 2>&1)
  echo "  $DL/$1 : HTTP $c, $(wc -c < "$T/index.html") octets"
  [ "$c" = 200 ]
}

entrees() { # noms des liens de $T/index.html, avec la date et la taille de la ligne d'index
  grep -oE 'href="[^"?/][^"]*"[^<]*</a>[^<]*' "$T/index.html" | sed -E 's#href="([^"]*)">[^<]*</a> *#\1\t#; s# +# #g'
}

etape_depot() {
  local d
  echo "index racine :"
  index "" && {
    entrees > "$T/racine.tsv"
    echo "  entrées : $(wc -l < "$T/racine.tsv") ; debian-* : $(grep -c '^debian-' "$T/racine.tsv") ; rpm-* : $(grep -c '^rpm-' "$T/racine.tsv")"
    echo "  debian-* et rpm-* datés de 2025 ou 2026 (toutes) :"
    grep -E '^(debian|rpm)-' "$T/racine.tsv" | grep -E -e '-(2025|2026) ' | sed 's/^/    /'
  }
  for d in debian-tentacle debian-20.2.5 debian-21.2.0; do
    echo "## $d/dists/"
    index "$d/dists/" && entrees | sed 's/^/    /'
    if grep -q 'href="trixie/"' "$T/index.html" 2>/dev/null; then
      echo "  $d/dists/trixie/ :"
      index "$d/dists/trixie/" && entrees | grep -E '^(Release|Release\.gpg|InRelease)\b' | sed 's/^/    /'
    fi
  done
  echo "## rpm-tentacle/"
  index "rpm-tentacle/" && entrees | sed 's/^/    /'
}

corps() { # $1 = fichier local, $2 = motif de définition ; ligne de définition, taille du corps, lignes de garde (toutes)
  local n f
  n=$(grep -n -E "$2" "$1" | grep -v ';[[:space:]]*$' | head -1 | cut -d: -f1)
  [ -n "$n" ] || return 1
  f=$(awk -v n="$n" 'NR > n && /^}/ {print NR; exit}' "$1")
  echo "    définition ligne $n, corps jusqu'à la ligne $f ($((f - n + 1)) lignes)"
  echo "    lignes de rétention, Object Lock ou garde (retention, object_lock, objectlock, bypass, compliance, governance, really_mean) : $(sed -n "${n},${f}p" "$1" | grep -ciE 'retention|object_lock|objectlock|bypass|compliance|governance|really_mean')"
  sed -n "${n},${f}p" "$1" | grep -n -iE 'retention|object_lock|objectlock|bypass|compliance|governance|really_mean' | awk -F: -v n="$n" '{l=$1+n-1; $1=""; print "      " l ":" $0}' | cut -c1-200
}

etape_code() {
  local tag c t s r p f k
  for tag in v20.2.5 v21.2.0; do
    echo "## étiquette $tag"
    c=$(gh api "repos/$D/commits/$tag" --jq .sha); t=$(gh api "repos/$D/commits/$tag" --jq .commit.tree.sha)
    echo "  commit ${c:0:12}"
    s=$(gh api "repos/$D/git/trees/$t" --jq '.tree[] | select(.path == "src") | .sha')
    r=$(gh api "repos/$D/git/trees/$s" --jq '.tree[] | select(.path == "rgw") | .sha')
    gh api "repos/$D/git/trees/$r?recursive=1" --jq '"tronqué=\(.truncated)", (.tree[] | select(.type == "blob") | "\(.sha)\tsrc/rgw/\(.path)")' > "$T/rgw-$tag.tsv"
    echo "  src/rgw : $(($(wc -l < "$T/rgw-$tag.tsv") - 1)) fichiers ; $(head -1 "$T/rgw-$tag.tsv")"
    sed -i 1d "$T/rgw-$tag.tsv"
    grep -E $'\tsrc/rgw/.*bucket[^/]*\\.cc$' "$T/rgw-$tag.tsv" > "$T/bucket-$tag.tsv"
    echo "  fichiers *bucket*.cc lus : $(wc -l < "$T/bucket-$tag.tsv")"
    k=0
    while IFS=$'\t' read -r b p; do
      f=$T/fichiers/$tag-$(printf '%s' "$p" | tr '/' '_')
      [ -s "$f" ] || gh api "repos/$D/git/blobs/$b" --jq .content | base64 -d > "$f" 2>/dev/null
      [ -s "$f" ] || { echo "    $p : illisible"; continue; }
      if grep -qE '^[A-Za-z].*[ *]rgw_remove_object\(' "$f"; then echo "  rgw_remove_object : $p"; corps "$f" '^[A-Za-z].*[ *]rgw_remove_object\('; k=$((k + 1)); fi
      if grep -qE 'RGWBucketAdminOp::remove_bucket\(' "$f" && grep -E 'RGWBucketAdminOp::remove_bucket\(' "$f" | grep -qv ';[[:space:]]*$'; then
        echo "  RGWBucketAdminOp::remove_bucket : $p"; corps "$f" '^[A-Za-z].*RGWBucketAdminOp::remove_bucket\('; k=$((k + 1)); fi
    done < "$T/bucket-$tag.tsv"
    echo "  définitions trouvées : $k"
    echo "  doc/start/hardware-recommendations.rst, lignes minimum, osd_memory_target, GB, GiB (toutes) :"
    gh api "repos/$D/contents/doc/start/hardware-recommendations.rst?ref=$tag" --jq .content | base64 -d > "$T/fichiers/$tag-hw.rst" 2>/dev/null
    echo "    $(wc -l < "$T/fichiers/$tag-hw.rst") lignes ; $(grep -ciE 'minimum|osd_memory_target|[0-9] ?GB|[0-9] ?GiB' "$T/fichiers/$tag-hw.rst") lignes du motif"
    grep -n -iE 'minimum|osd_memory_target|[0-9] ?GB|[0-9] ?GiB' "$T/fichiers/$tag-hw.rst" | cut -c1-200 | sed 's/^/      /'
  done
  echo "## relecture à v20.2.5 des lignes de R1, R6 et R7"
  gh api "repos/$D/contents/doc/cephadm/install.rst?ref=v20.2.5" --jq .content | base64 -d > "$T/fichiers/v20.2.5-install.rst" 2>/dev/null
  echo "  install.rst : single host $(grep -ciE 'single-host-defaults' "$T/fichiers/v20.2.5-install.rst") lignes ; prérequis :"
  grep -n -E '^- (Python 3|Systemd|Podman|Time synchronization|LVM2)' "$T/fichiers/v20.2.5-install.rst" | sed 's/^/    /'
  p=$(grep -E $'\tsrc/rgw/radosgw-admin/radosgw-admin\\.cc$|\tsrc/rgw/rgw_admin\\.cc$' "$T/rgw-v20.2.5.tsv" | head -1)
  echo "  source de radosgw-admin à v20.2.5 : ${p#*$'\t'}"
  if [ -n "$p" ]; then
    gh api "repos/$D/git/blobs/${p%%$'\t'*}" --jq .content | base64 -d > "$T/fichiers/v20.2.5-admin.cc" 2>/dev/null
    echo "    $(wc -l < "$T/fichiers/v20.2.5-admin.cc") lignes ; rétention ou Object Lock : $(grep -ciE 'retention|object_lock|objectlock|bypass_governance|compliance' "$T/fichiers/v20.2.5-admin.cc") lignes"
  fi
}

for e in "$@"; do
  echo "# j3-releve.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j3-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | tee -a "$R/j3-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j3-$e.log"
done
