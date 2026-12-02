#!/usr/bin/env bash
# Brique 14, jalon J1 : santé des outils candidats pour les instantanés de distributions, selon les critères du doc 04 (§1),
# sans rien installer ni télécharger d'autre que des réponses d'API. Accord du propriétaire : « Lancer J1 », 02/12/2026.
#   j1  Scorecard (API publique, tools/health/scorecard.sh) ; par dépôt (releve_depot, repris de la 05) : nom, archivage, licence,
#       description, dernière release et nombre de releases sur 12 mois, dernière étiquette et date de son commit, commits sur
#       90 jours, auteurs et domaines des adresses (hors robots), fusionneurs des 100 dernières PR, SECURITY.md, avis publiés ;
#       README de chaque dépôt : occurrences de « rpm » et « deb » (indice de couverture, pas une preuve).
#   Hôtes joints : api.github.com (gh, sans GITHUB_TOKEN) et api.securityscorecards.dev (curl).
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/14-snapshots-distro/sante.sh j1   (journal : resultats/sante-j1.log)
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/14/sante
DEPUIS=$(date -u -d '90 days ago' +%Y-%m-%dT00:00:00Z)
UN_AN=$(date -u -d '1 year ago' +%Y-%m-%d)
DEPOTS="pulp/pulpcore pulp/pulp_rpm pulp/pulp_deb aptly-dev/aptly rpm-software-management/createrepo_c rpm-software-management/dnf-plugins-core"
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@"; }
mkdir -p "$R" "$T"

releve_depot() { # $1 = dépôt GitHub, $2 = début des commits comptés, $3 = début des avis et releases comptés (AAAA-MM-JJ)
  local r=$1 v e s
  echo "## $r"
  gh api "repos/$r" --jq '"nom final \(.full_name), archivé \(.archived), licence \(.license.spdx_id), dernier push \(.pushed_at[0:10])"'
  gh api "repos/$r" --jq '"description : \(.description)"'
  v=$(gh api "repos/$r/releases/latest" --jq '"\(.tag_name) du \(.published_at[0:10])"' 2>/dev/null) || v=aucune
  echo "dernière release : $v"
  echo "releases publiées depuis $3 (100 dernières lues) : $(gh api "repos/$r/releases?per_page=100" --jq '[.[] | select(.draft | not) | select(.published_at > "'"$3"'")] | length')"
  e=$(gh api "repos/$r/tags?per_page=1" --jq '.[0].name // empty')
  if [ -n "$e" ]; then
    s=$(gh api "repos/$r/tags?per_page=1" --jq '.[0].commit.sha')
    echo "première étiquette listée : $e, commit du $(gh api "repos/$r/commits/$s" --jq '.commit.committer.date[0:10]')"
  else echo "aucune étiquette"; fi
  gh api "repos/$r/commits?since=$2&per_page=100" --paginate --jq '.[] | [(.author.login // "-"), (.commit.author.email | split("@")[1]), (.author.type // "-")] | @tsv' > "$T/commits.tsv"
  echo "commits depuis $2 : $(wc -l < "$T/commits.tsv") ; auteurs humains les plus actifs (compte, domaine de l'adresse) :"
  awk -F'\t' '$3 != "Bot" && $1 !~ /bot/ {print $1 "\t" $2}' "$T/commits.tsv" | sort | uniq -c | sort -rn | head -10 | sed 's/^/  /'
  echo "fusionneurs des 100 dernières PR : $(gh pr list --repo "$r" --state merged --limit 100 --json mergedBy --jq '[.[] | .mergedBy.login] | group_by(.) | map("\(.[0]) \(length)") | join(", ")')"
  echo "SECURITY.md : $(gh api "repos/$r/contents/SECURITY.md" --jq .name 2>/dev/null | grep -x SECURITY.md || echo absent)"
  echo "avis publiés : $(gh api "repos/$r/security-advisories?per_page=100" --jq 'length') ; depuis un an : $(gh api "repos/$r/security-advisories?per_page=100" --jq '[.[] | select(.published_at > "'"$3"'")] | length')"
  gh api "repos/$r/security-advisories?per_page=100" --jq '.[0:4][] | "  \(.ghsa_id) \(.published_at[0:10]) \(.severity) \(.summary)"'
  if gh api "repos/$r/readme" --jq .content 2>/dev/null | base64 -d > "$T/readme.txt" 2>/dev/null && [ -s "$T/readme.txt" ]; then
    echo "README : $(wc -l < "$T/readme.txt") lignes ; lignes citant rpm : $(grep -ci 'rpm' "$T/readme.txt") ; lignes citant deb : $(grep -ci 'deb' "$T/readme.txt")"
  else echo "KO   README non lu"; fi
  echo
}

etape_j1() {
  echo "Fenêtres : commits depuis $DEPUIS (90 jours), avis et releases depuis $UN_AN (un an)"
  echo
  : > "$T/projets.tsv"
  for r in $DEPOTS; do printf '%s\t%s\tstockage\tnon\n' "${r#*/}" "$r" >> "$T/projets.tsv"; done
  "$repo/tools/health/scorecard.sh" "$T/projets.tsv"
  echo
  for r in $DEPOTS; do releve_depot "$r" "$DEPUIS" "$UN_AN"; done
}

for e in "$@"; do
  echo "# sante.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/sante-$e.log"
  "etape_$e" 2>&1 | tee -a "$R/sante-$e.log"
done
