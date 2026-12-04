#!/usr/bin/env bash
# Brique 15, jalon J1 : relevé à distance, en lecture seule. Accord du propriétaire : « Lance J1 (Recommandé) », 04/12/2026 (15:15:39Z).
#   ceph       santé de ceph/ceph (Scorecard, dépôt, releases GitHub, étiquettes de version et leurs dates, SECURITY.md, avis) ;
#              à l'étiquette de version la plus haute : pages de doc/radosgw qui citent Object Lock, compliance, governance,
#              rétention ou bypass (comptes et extraits)
#   seaweedfs  santé de seaweedfs/seaweedfs (mêmes lectures, releases et pièces) ; à la dernière release : fichiers de
#              weed/s3api dont le chemin cite lock, retention ou legal hold, et leurs lignes COMPLIANCE, GOVERNANCE ou bypass ;
#              présence d'un wiki (has_wiki) et pages de documentation du dépôt qui citent l'Object Lock
#   complement  (ajouté après le premier passage, même accord, mêmes hôtes, mêmes dépôts) : Ceph à l'étiquette vX.2.Z la plus
#              haute (Object Lock, manuel de radosgw-admin, recommandations matérielles, journal des opérations de RGW) ;
#              SeaweedFS (commandes d'effacement de weed shell, glog du code de rétention, mémoire dans le README)
#   Auteurs et fusionneurs COMPTÉS, jamais nommés. Hôtes joints : api.securityscorecards.dev (curl sans -L, par
#   tools/health/scorecard.sh) et api.github.com (gh sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes
#   partent sous le compte GitHub du propriétaire). Rien n'est installé ni exécuté depuis l'extérieur ; les réponses brutes
#   restent sous ~/.cache (hors git).
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/j1-releve.sh ceph seaweedfs
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/j1
DEPUIS=$(date -u -d '90 days ago' +%Y-%m-%dT00:00:00Z)
UN_AN=$(date -u -d '1 year ago' +%Y-%m-%d)
SIX_MOIS=$(date -u -d '6 months ago' +%Y-%m-%d)
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@" </dev/null; }   # stdin fermé : gh ne lit jamais les boucles while read
mkdir -p "$R" "$T"

lire() { # $1 = dépôt, $2 = étiquette, $3 = chemin ; écrit le fichier dans $T/f, code 1 s'il manque
  gh api "repos/$1/contents/$3?ref=$2" --jq .content 2>/dev/null | base64 -d > "$T/f" 2>/dev/null && [ -s "$T/f" ]
}

sante() { # $1 = nom court, $2 = dépôt ; lectures communes aux deux candidats
  local n=$1 r=$2 v f
  printf '%s\t%s\tstockage\tnon\n' "$n" "$r" > "$T/$n.tsv"
  "$repo/tools/health/scorecard.sh" "$T/$n.tsv"
  echo
  gh api "repos/$r" --jq '"nom final \(.full_name), archivé \(.archived), licence \(.license.spdx_id), dernier push \(.pushed_at[0:10]), wiki \(.has_wiki)"'
  gh api "repos/$r/releases?per_page=100" > "$T/$n-releases.json"
  echo "releases publiées (hors brouillons) depuis $UN_AN : $(jq '[.[] | select(.draft | not) | select(.published_at > "'"$UN_AN"'")] | length' "$T/$n-releases.json") ; dont préversions : $(jq '[.[] | select(.draft | not) | select(.prerelease) | select(.published_at > "'"$UN_AN"'")] | length' "$T/$n-releases.json")"
  echo "releases stables depuis $SIX_MOIS : $(jq '[.[] | select(.draft | not) | select(.prerelease | not) | select(.published_at > "'"$SIX_MOIS"'")] | length' "$T/$n-releases.json")"
  echo "cinq dernières releases (étiquette, date, préversion) :"
  jq -r '[.[] | select(.draft | not)] | sort_by(.published_at) | reverse | .[0:5][] | "  \(.tag_name)\t\(.published_at[0:10])\t\(.prerelease)"' "$T/$n-releases.json"
  v=$(gh api "repos/$r/releases/latest" --jq '.tag_name' 2>/dev/null) || v=
  echo "dernière release stable (releases/latest) : ${v:-aucune} du $(gh api "repos/$r/releases/latest" --jq '.published_at[0:10]' 2>/dev/null)"
  if [ -n "$v" ]; then
    gh api "repos/$r/releases/tags/$v" --jq '.assets[].name' > "$T/$n-assets.txt"
    echo "pièces de la release $v : $(wc -l < "$T/$n-assets.txt") ; sommes : $(grep -ciE 'checksum|sha256|sha512|\.md5$' "$T/$n-assets.txt") ; .sig : $(grep -c '\.sig$' "$T/$n-assets.txt") ; .asc : $(grep -c '\.asc$' "$T/$n-assets.txt") ; .pem : $(grep -c '\.pem$' "$T/$n-assets.txt") ; intoto : $(grep -ci 'intoto' "$T/$n-assets.txt") ; bundle : $(grep -ci 'bundle' "$T/$n-assets.txt") ; sbom : $(grep -ci 'sbom\|spdx\|cyclonedx' "$T/$n-assets.txt")"
    sed 's/^/  /' "$T/$n-assets.txt" | head -40
  fi
  gh api "repos/$r/commits?since=$DEPUIS&per_page=100" --paginate --jq '.[] | [(.author.login // "-"), (.author.type // "-")] | @tsv' > "$T/$n-commits.tsv"
  echo "commits depuis $DEPUIS : $(wc -l < "$T/$n-commits.tsv") ; comptes humains distincts : $(awk -F'\t' '$2 != "Bot" && $1 !~ /bot/ {print $1}' "$T/$n-commits.tsv" | sort -u | wc -l)"
  awk -F'\t' '$2 != "Bot" && $1 !~ /bot/ {print $1}' "$T/$n-commits.tsv" | sort | uniq -c | sort -rn \
    | awk '{n[NR]=$1; t+=$1} END {if (t) printf "part du compte humain le plus actif : %d sur %d (%.0f %%)\n", n[1], t, 100*n[1]/t}'
  gh pr list --repo "$r" --state merged --limit 100 --json mergedBy --jq '.[] | .mergedBy.login' > "$T/$n-fusion.txt"
  echo "100 dernières PR fusionnées : comptes de fusion distincts $(sort -u "$T/$n-fusion.txt" | wc -l) ; part du premier $(sort "$T/$n-fusion.txt" | uniq -c | sort -rn | awk 'NR == 1 {print $1}') sur $(wc -l < "$T/$n-fusion.txt")"
  for f in SECURITY.md .github/SECURITY.md docs/SECURITY.md doc/SECURITY.md; do
    echo "$f : $(gh api "repos/$r/contents/$f" --jq .name 2>/dev/null | grep -x SECURITY.md || echo absent)"
  done
  echo "avis publiés : $(gh api "repos/$r/security-advisories?per_page=100" --jq 'length') ; depuis un an : $(gh api "repos/$r/security-advisories?per_page=100" --jq '[.[] | select(.published_at > "'"$UN_AN"'")] | length')"
}

compter() { # $1 = dépôt, $2 = étiquette, $3 = motif de lignes, $4 = lignes montrées par fichier ; chemins sur l'entrée
  local p n=0 k=0
  while read -r p; do
    n=$((n + 1))
    lire "$1" "$2" "$p" || { echo "  $p : illisible"; continue; }
    c=$(grep -ciE "$3" "$T/f")
    [ "$c" -gt 0 ] || continue
    k=$((k + 1))
    echo "  $p : $c lignes"
    grep -n -iE "$3" "$T/f" | head -"$4" | cut -c1-200 | sed 's/^/    /'
  done
  echo "  fichiers lus : $n ; fichiers qui citent le motif : $k"
}

etape_ceph() {
  local r=ceph/ceph t s
  sante ceph "$r"
  gh api "repos/$r/git/matching-refs/tags/v" --paginate --jq '.[].ref' | sed 's#^refs/tags/##' \
    | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V > "$T/ceph-etiquettes.txt"
  echo "étiquettes de version vX.Y.Z : $(wc -l < "$T/ceph-etiquettes.txt") ; les dix plus hautes, avec la date de leur commit :"
  tail -10 "$T/ceph-etiquettes.txt" | while read -r t; do
    echo "  $t	$(gh api "repos/$r/commits/$t" --jq '.commit.committer.date[0:10]')"
  done
  t=$(tail -1 "$T/ceph-etiquettes.txt")
  s=$(gh api "repos/$r/commits/$t" --jq .sha)
  echo "## lectures à l'étiquette $t (commit ${s:0:12})"
  echo "pages de doc/radosgw et doc/radosgw/s3 (rst et md) : Object Lock, compliance, governance, rétention, bypass"
  { gh api "repos/$r/contents/doc/radosgw?ref=$t" --jq '.[] | select(.type == "file") | .path'
    gh api "repos/$r/contents/doc/radosgw/s3?ref=$t" --jq '.[] | select(.type == "file") | .path' 2>/dev/null; } \
    | grep -E '\.(rst|md)$' | compter "$r" "$t" 'object.?lock|compliance|governance|retention|bypass' 8
}

etape_seaweedfs() {
  local r=seaweedfs/seaweedfs t s
  sante seaweedfs "$r"
  t=$(gh api "repos/$r/releases/latest" --jq '.tag_name' 2>/dev/null) || { echo "KO   pas de release"; return; }
  s=$(gh api "repos/$r/commits/$t" --jq .sha)
  gh api "repos/$r/git/trees/$s?recursive=1" --jq '(.truncated | tostring), (.tree[] | select(.type == "blob") | .path)' > "$T/seaweedfs-arbre.txt"
  echo "## lectures à l'étiquette $t (commit ${s:0:12}) : $(($(wc -l < "$T/seaweedfs-arbre.txt") - 1)) fichiers ; arbre tronqué : $(head -1 "$T/seaweedfs-arbre.txt")"
  sed -i 1d "$T/seaweedfs-arbre.txt"
  echo "fichiers Go de weed/s3api dont le chemin cite lock, retention ou legal hold (hors tests) : $(grep -E '^weed/s3api/.*(lock|retention|legal).*\.go$' "$T/seaweedfs-arbre.txt" | grep -vc '_test\.go$')"
  grep -E '^weed/s3api/.*(lock|retention|legal).*\.go$' "$T/seaweedfs-arbre.txt" | grep -v '_test\.go$' | head -15 \
    | compter "$r" "$t" 'COMPLIANCE|GOVERNANCE|bypass' 4
  echo "documentation du dépôt (md, rst) dont le chemin cite lock, retention ou worm :"
  grep -iE '\.(md|rst)$' "$T/seaweedfs-arbre.txt" | grep -iE 'lock|retention|worm' | head -10 | sed 's/^/  /'
}

etape_complement() { # complément (mêmes hôtes, mêmes dépôts) : items 2 et 3 du J1 proposé, pages trouvées par chemin
  local r=ceph/ceph t d s
  t=$(grep -E '^v[0-9]+\.2\.[0-9]+$' "$T/ceph-etiquettes.txt" | sort -V | tail -1)
  echo "## Ceph, étiquette vX.2.Z la plus haute : $t (commit $(gh api "repos/$r/commits/$t" --jq '.sha[0:12]'))"
  echo "Q1 : objectops.rst à $t, lignes COMPLIANCE ou GOVERNANCE"
  echo doc/radosgw/s3/objectops.rst | compter "$r" "$t" 'COMPLIANCE|GOVERNANCE' 4
  s=$(gh api "repos/$r/git/trees/$(gh api "repos/$r/commits/$t" --jq .commit.tree.sha)" --jq '.tree[] | select(.path == "doc") | .sha')
  gh api "repos/$r/git/trees/$s?recursive=1" --jq '(.truncated | tostring), (.tree[] | select(.type == "blob") | "doc/" + .path)' > "$T/ceph-doc.txt"
  echo "arbre de doc/ à $t : $(($(wc -l < "$T/ceph-doc.txt") - 1)) fichiers ; tronqué : $(head -1 "$T/ceph-doc.txt")"
  sed -i 1d "$T/ceph-doc.txt"
  echo "Q2 : pages dont le chemin cite radosgw-admin ; lignes rm, purge, bypass, lock, retention, compliance"
  grep -E 'radosgw-admin.*\.rst$' "$T/ceph-doc.txt" | head -5 | compter "$r" "$t" '(object|bucket) rm|purge|bypass|lock|retention|compliance' 12
  echo "Q3 : pages dont le chemin cite hardware ; lignes memory, RAM, GB, GiB"
  grep -iE 'hardware.*\.rst$' "$T/ceph-doc.txt" | head -5 | compter "$r" "$t" 'memory|\bRAM\b|[0-9] ?GB|[0-9] ?GiB' 10
  echo "Q4 : pages de doc/radosgw dont le chemin cite log ; lignes ops log, http_status, status"
  grep -E '^doc/radosgw/.*log.*\.rst$' "$T/ceph-doc.txt" | head -8 | compter "$r" "$t" 'ops.?log|http_status|"status"' 6
  echo "## SeaweedFS (arbre de la dernière release, en cache)"
  echo "Q5 : commandes de weed/shell dont le chemin cite delete, rm, remove, bucket ou s3 (hors tests) : $(grep -E '^weed/shell/command_.*(delete|_rm|remove|bucket|s3).*\.go$' "$T/seaweedfs-arbre.txt" | grep -vc '_test\.go$')"
  t=$(gh api "repos/seaweedfs/seaweedfs/releases/latest" --jq '.tag_name')
  grep -E '^weed/shell/command_.*(delete|_rm|remove|bucket|s3).*\.go$' "$T/seaweedfs-arbre.txt" | grep -v '_test\.go$' | head -15 \
    | compter seaweedfs/seaweedfs "$t" 'lock|retention|compliance' 4
  echo "Q6 : s3api_object_retention.go et object_lock_utils.go, lignes glog"
  printf '%s\n' weed/s3api/s3api_object_retention.go weed/s3api/object_lock_utils.go | compter seaweedfs/seaweedfs "$t" 'glog\.' 8
  echo "Q7 : README.md, lignes memory, RAM, GB"
  echo README.md | compter seaweedfs/seaweedfs "$t" 'memory|\bRAM\b|[0-9] ?GB' 8
}

for e in "$@"; do
  echo "# j1-releve.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j1-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | tee -a "$R/j1-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j1-$e.log"
done
