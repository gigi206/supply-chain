#!/usr/bin/env bash
# Brique 15, relevé Rook : lecture à distance de rook/rook à sa dernière release, en lecture seule.
# Accord du propriétaire : « Relevé Rook (Recommandé) », 04/12/2026 (16:33:09Z). Prédictions V1 à V7 : resultats/jr-predictions.md.
#   sante      dépôt, releases, comptes de commits et de fusion (comptés, jamais nommés), SECURITY.md, avis
#   arbre      arbre à la dernière release ; toutes les pages de Documentation/ et les fichiers de deploy/examples/ lus par
#              l'empreinte de leur blob, gardés un par un sous ~/.cache (hors git)
#   prerequis  pages des prérequis : disques (brut, partition, bloc, PVC, LVM), noyau, modules
#   privileges pods privilégiés, hostNetwork, hostPath, Pod Security, dans la documentation et les exemples
#   exemples   exemples d'un seul nœud (cluster-test) et d'object store : nombre de mons et d'OSD, disques, image de Ceph
#   objectlock Object Lock, rétention, versionnement dans la documentation de l'object store et ses exemples
#   versions   versions de Ceph citées (squid, tentacle, umbrella, v19 à v21)
#   signatures cosign, sigstore, signature, SLSA, provenance, SBOM dans la documentation
#   Un seul hôte joint par gh (api.github.com, sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes partent
#   sous le compte GitHub du propriétaire). Pas de Scorecard : l'accord ne nomme qu'api.github.com.
#   Rien n'est installé ni exécuté ; rien n'est lu dans le cluster.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/jr-releve.sh sante arbre prerequis privileges exemples objectlock versions signatures
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/jr
D=rook/rook
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@" </dev/null; }   # stdin fermé : gh ne lit jamais les boucles while read
mkdir -p "$R" "$T/fichiers"
DEPUIS=$(date -u -d '90 days ago' +%Y-%m-%dT00:00:00Z)
UN_AN=$(date -u -d '1 year ago' +%Y-%m-%d)

local_de() { printf '%s/fichiers/%s' "$T" "$(printf '%s' "$1" | tr '/' '_')"; }

etape_sante() {
  gh api "repos/$D" --jq '"nom final \(.full_name), archivé \(.archived), licence \(.license.spdx_id), dernier push \(.pushed_at[0:10])"'
  gh api "repos/$D/releases?per_page=100" > "$T/releases.json"
  echo "releases publiées depuis $UN_AN : $(jq '[.[] | select(.draft | not) | select(.published_at > "'"$UN_AN"'")] | length' "$T/releases.json")"
  echo "cinq dernières releases (étiquette, date, préversion) :"
  jq -r '[.[] | select(.draft | not)] | sort_by(.published_at) | reverse | .[0:5][] | "  \(.tag_name)\t\(.published_at[0:10])\t\(.prerelease)"' "$T/releases.json"
  gh api "repos/$D/releases/latest" --jq '.tag_name' > "$T/etiquette.txt"
  echo "dernière release : $(cat "$T/etiquette.txt") ; pièces : $(gh api "repos/$D/releases/latest" --jq '[.assets[].name] | join(", ")')"
  gh api "repos/$D/commits?since=$DEPUIS&per_page=100" --paginate --jq '.[] | [(.author.login // "-"), (.author.type // "-")] | @tsv' > "$T/commits.tsv"
  echo "commits depuis $DEPUIS : $(wc -l < "$T/commits.tsv") ; comptes humains distincts : $(awk -F'\t' '$2 != "Bot" && $1 !~ /bot/ {print $1}' "$T/commits.tsv" | sort -u | wc -l) ; sans compte lié : $(awk -F'\t' '$1 == "-"' "$T/commits.tsv" | wc -l)"
  awk -F'\t' '$2 != "Bot" && $1 !~ /bot/ {print $1}' "$T/commits.tsv" | sort | uniq -c | sort -rn \
    | awk '{n[NR]=$1; t+=$1} END {if (t) printf "part du compte humain le plus actif : %d sur %d (%.0f %%)\n", n[1], t, 100*n[1]/t}'
  gh pr list --repo "$D" --state merged --limit 100 --json mergedBy --jq '.[] | .mergedBy.login' > "$T/fusion.txt"
  echo "100 dernières PR fusionnées : comptes de fusion distincts $(sort -u "$T/fusion.txt" | wc -l) ; part du premier $(sort "$T/fusion.txt" | uniq -c | sort -rn | awk 'NR == 1 {print $1}') sur $(wc -l < "$T/fusion.txt")"
  for f in SECURITY.md .github/SECURITY.md; do
    echo "$f : $(gh api "repos/$D/contents/$f" --jq .name 2>/dev/null | grep -x SECURITY.md || echo absent)"
  done
  echo "avis publiés : $(gh api "repos/$D/security-advisories?per_page=100" --jq 'length') ; depuis un an : $(gh api "repos/$D/security-advisories?per_page=100" --jq '[.[] | select(.published_at > "'"$UN_AN"'")] | length')"
}

etape_arbre() {
  local tag c p b f n=0 k=0
  tag=$(cat "$T/etiquette.txt")
  c=$(gh api "repos/$D/commits/$tag" --jq .sha)
  gh api "repos/$D/git/trees/$c?recursive=1" --jq '"tronqué=\(.truncated)", (.tree[] | select(.type == "blob") | "\(.sha)\t\(.path)")' > "$T/arbre.tsv"
  echo "étiquette $tag (commit ${c:0:12}) : $(($(wc -l < "$T/arbre.tsv") - 1)) fichiers ; $(head -1 "$T/arbre.tsv")"
  sed -i 1d "$T/arbre.tsv"
  grep -E $'\t(Documentation/.*\\.md|deploy/examples/[^/]*\\.yaml)$' "$T/arbre.tsv" > "$T/a-lire.tsv"
  echo "à lire : $(wc -l < "$T/a-lire.tsv") (pages de Documentation/ et fichiers YAML de deploy/examples/)"
  while IFS=$'\t' read -r b p; do
    n=$((n + 1)); f=$(local_de "$p")
    [ -s "$f" ] || gh api "repos/$D/git/blobs/$b" --jq .content | base64 -d > "$f" 2>/dev/null
    [ -s "$f" ] && k=$((k + 1)) || echo "  $p : illisible"
  done < "$T/a-lire.tsv"
  echo "lus : $k sur $n"
}

chercher() { # $1 = motif de chemins (ERE), $2 = motif de lignes, $3 = lignes montrées par fichier (0 = toutes) ; totaux toujours
  local p f c n=0 k=0
  while IFS=$'\t' read -r _ p; do
    printf '%s' "$p" | grep -qE "$1" || continue
    n=$((n + 1)); f=$(local_de "$p")
    [ -s "$f" ] || continue
    c=$(grep -ciE "$2" "$f"); [ "$c" -gt 0 ] || continue
    k=$((k + 1))
    echo "  $p : $c lignes$( [ "$3" -gt 0 ] && [ "$c" -gt "$3" ] && echo ", $3 montrées")"
    if [ "$3" -gt 0 ]; then grep -n -iE "$2" "$f" | head -"$3"; else grep -n -iE "$2" "$f"; fi | cut -c1-200 | sed 's/^/    /'
  done < "$T/a-lire.tsv"
  echo "  fichiers du motif de chemins : $n ; qui citent le motif de lignes : $k"
}

etape_prerequis() {
  echo "V3, prérequis (raw, partition, block, pvc, lvm, kernel, module, device) :"
  chercher '^Documentation/Getting-Started/Prerequisites/' '\braw\b|partition|block mode|\bpvc\b|\blvm\b|kernel|module|devices?\b' 0
}

etape_privileges() {
  echo "V4, privilèges dans la documentation (privileged, hostNetwork, hostPath, pod security) :"
  chercher '^Documentation/' 'privileged|hostnetwork|hostpath|pod.?security|podsecurity' 6
  echo "V4, privilèges dans les exemples :"
  chercher '^deploy/examples/(common|operator|cluster|cluster-test|crds)\.yaml$' 'privileged|hostnetwork|hostpath|pod-security|enforce' 0
}

etape_exemples() {
  echo "V2, exemples d'un seul nœud et d'object store (chemins) :"
  cut -f2 "$T/a-lire.tsv" | grep -E '^deploy/examples/(cluster-test|object)[^/]*\.yaml$' | sed 's/^/  /'
  echo "cluster-test : mons, OSD, disques, image, un seul nœud :"
  chercher '^deploy/examples/cluster-test\.yaml$' 'count:|allowMultiplePerNode|useAllDevices|useAllNodes|deviceFilter|devices:|image:|dataDirHostPath|single node|size:' 0
  echo "object-test : pools, taille, passerelle :"
  chercher '^deploy/examples/object-test\.yaml$' 'size:|replicated|erasure|instances:|port:|requireSafeReplicaSize' 0
}

etape_objectlock() {
  echo "V5, Object Lock, rétention, versionnement (documentation de l'object store et exemples d'object) :"
  chercher '^Documentation/.*([Oo]bject|bucket|Bucket|S3|s3)' 'object.?lock|retention|versioning|compliance|governance' 0
  chercher '^deploy/examples/object[^/]*\.yaml$' 'object.?lock|retention|versioning' 0
}

etape_versions() {
  echo "V6, versions de Ceph citées (squid, tentacle, umbrella, v19 à v21) :"
  chercher '^(Documentation/Getting-Started/|Documentation/Upgrade/|deploy/examples/cluster(-test)?\.yaml$)' 'squid|tentacle|umbrella|ceph/ceph:v(19|20|21)|v1[89]\.2|v2[01]\.2' 0
}

etape_signatures() {
  echo "V7, signatures et provenance dans la documentation :"
  chercher '^Documentation/' 'cosign|sigstore|signature|signed image|slsa|provenance|sbom' 6
}

for e in "$@"; do
  echo "# jr-releve.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/jr-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | tee -a "$R/jr-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/jr-$e.log"
done
