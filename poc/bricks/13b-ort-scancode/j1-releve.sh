#!/usr/bin/env bash
# Brique 13b, jalon J1 : relevé à distance, en lecture seule. Accord du propriétaire : « Lance J1 (Recommandé) », 03/12/2026 (18:15:16Z).
#   ort       santé d'oss-review-toolkit/ort (Scorecard, dépôt, releases, pièces de la dernière release, SECURITY.md, avis) ;
#             à la dernière étiquette : lignes citant Java ou la JVM (Dockerfile, fichiers Gradle) ; lignes citant ClearlyDefined
#             ou les fournisseurs de curations dans les fichiers de configuration de référence et la documentation
#   ortref    complément (même hôte, même objet) : lignes ClearlyDefined de reference.yml en entier, analyzer.md
#   scancode  santé d'aboutcode-org/scancode-toolkit (mêmes lectures) ; dernière release stable et dernière préversion, avec
#             leurs dates et leurs pièces ; version de Python demandée (setup.cfg) à la dernière étiquette stable
#   Auteurs et fusionneurs COMPTÉS, jamais nommés. Hôtes joints : api.securityscorecards.dev (curl, par tools/health/scorecard.sh)
#   et api.github.com (gh, sans GITHUB_TOKEN). Rien n'est installé ni exécuté depuis l'extérieur ; les réponses brutes restent
#   sous ~/.cache (hors git).
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/13b-ort-scancode/j1-releve.sh ort scancode
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/13b/j1
DEPUIS=$(date -u -d '90 days ago' +%Y-%m-%dT00:00:00Z)
UN_AN=$(date -u -d '1 year ago' +%Y-%m-%d)
SIX_MOIS=$(date -u -d '6 months ago' +%Y-%m-%d)
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@"; }
mkdir -p "$R" "$T"

lire() { # $1 = dépôt, $2 = étiquette, $3 = chemin ; écrit le fichier dans $T/f, code 1 s'il manque
  gh api "repos/$1/contents/$3?ref=$2" --jq .content 2>/dev/null | base64 -d > "$T/f" 2>/dev/null && [ -s "$T/f" ]
}

sante() { # $1 = nom court, $2 = dépôt ; lectures communes aux deux outils
  local n=$1 r=$2 v f
  printf '%s\t%s\tlicences\tnon\n' "$n" "$r" > "$T/$n.tsv"
  "$repo/tools/health/scorecard.sh" "$T/$n.tsv"
  echo
  gh api "repos/$r" --jq '"nom final \(.full_name), archivé \(.archived), licence \(.license.spdx_id), dernier push \(.pushed_at[0:10])"'
  gh api "repos/$r/releases?per_page=100" > "$T/$n-releases.json"
  echo "releases publiées (hors brouillons) depuis $UN_AN : $(jq '[.[] | select(.draft | not) | select(.published_at > "'"$UN_AN"'")] | length' "$T/$n-releases.json") ; dont préversions : $(jq '[.[] | select(.draft | not) | select(.prerelease) | select(.published_at > "'"$UN_AN"'")] | length' "$T/$n-releases.json")"
  echo "releases stables depuis $SIX_MOIS : $(jq '[.[] | select(.draft | not) | select(.prerelease | not) | select(.published_at > "'"$SIX_MOIS"'")] | length' "$T/$n-releases.json")"
  echo "cinq dernières releases (étiquette, date, préversion) :"
  jq -r '[.[] | select(.draft | not)] | sort_by(.published_at) | reverse | .[0:5][] | "  \(.tag_name)\t\(.published_at[0:10])\t\(.prerelease)"' "$T/$n-releases.json"
  v=$(gh api "repos/$r/releases/latest" --jq '.tag_name' 2>/dev/null) || v=
  echo "dernière release stable (releases/latest) : ${v:-aucune} du $(gh api "repos/$r/releases/latest" --jq '.published_at[0:10]' 2>/dev/null)"
  if [ -n "$v" ]; then
    gh api "repos/$r/releases/tags/$v" --jq '.assets[].name' > "$T/$n-assets.txt"
    echo "pièces de la release $v : $(wc -l < "$T/$n-assets.txt") ; sommes : $(grep -ciE 'checksum|sha256|sha512' "$T/$n-assets.txt") ; .sig : $(grep -c '\.sig$' "$T/$n-assets.txt") ; .asc : $(grep -c '\.asc$' "$T/$n-assets.txt") ; .pem : $(grep -c '\.pem$' "$T/$n-assets.txt") ; intoto : $(grep -ci 'intoto' "$T/$n-assets.txt") ; bundle : $(grep -ci 'bundle' "$T/$n-assets.txt") ; sbom : $(grep -ci 'sbom\|spdx\|cyclonedx' "$T/$n-assets.txt")"
    sed 's/^/  /' "$T/$n-assets.txt" | head -40
  fi
  gh api "repos/$r/commits?since=$DEPUIS&per_page=100" --paginate --jq '.[] | [(.author.login // "-"), (.author.type // "-")] | @tsv' > "$T/$n-commits.tsv"
  echo "commits depuis $DEPUIS : $(wc -l < "$T/$n-commits.tsv") ; comptes humains distincts : $(awk -F'\t' '$2 != "Bot" && $1 !~ /bot/ {print $1}' "$T/$n-commits.tsv" | sort -u | wc -l)"
  awk -F'\t' '$2 != "Bot" && $1 !~ /bot/ {print $1}' "$T/$n-commits.tsv" | sort | uniq -c | sort -rn \
    | awk '{n[NR]=$1; t+=$1} END {if (t) printf "part du compte humain le plus actif : %d sur %d (%.0f %%)\n", n[1], t, 100*n[1]/t}'
  gh pr list --repo "$r" --state merged --limit 100 --json mergedBy --jq '.[] | .mergedBy.login' > "$T/$n-fusion.txt"
  echo "100 dernières PR fusionnées : comptes de fusion distincts $(sort -u "$T/$n-fusion.txt" | wc -l) ; part du premier $(sort "$T/$n-fusion.txt" | uniq -c | sort -rn | awk 'NR == 1 {print $1}') sur $(wc -l < "$T/$n-fusion.txt")"
  for f in SECURITY.md .github/SECURITY.md docs/SECURITY.md; do
    echo "$f : $(gh api "repos/$r/contents/$f" --jq .name 2>/dev/null | grep -x SECURITY.md || echo absent)"
  done
  echo "avis publiés : $(gh api "repos/$r/security-advisories?per_page=100" --jq 'length') ; depuis un an : $(gh api "repos/$r/security-advisories?per_page=100" --jq '[.[] | select(.published_at > "'"$UN_AN"'")] | length')"
}

arbre() { # $1 = dépôt, $2 = étiquette ; chemins des fichiers dans $T/arbre.txt
  local s
  s=$(gh api "repos/$1/commits/$2" --jq .sha) || return 1
  gh api "repos/$1/git/trees/$s?recursive=1" --jq '(.truncated | tostring), (.tree[] | select(.type == "blob") | .path)' > "$T/arbre.txt"
  echo "arbre à $2 (commit ${s:0:12}) : $(($(wc -l < "$T/arbre.txt") - 1)) fichiers ; tronqué : $(head -1 "$T/arbre.txt")"
  sed -i 1d "$T/arbre.txt"
}

extraits() { # $1 = dépôt, $2 = étiquette, $3 = motif de chemins, $4 = motif de lignes ; lignes coupées à 200 caractères
  local p
  grep -E "$3" "$T/arbre.txt" | head -15 | while read -r p; do
    if lire "$1" "$2" "$p"; then
      echo "  $p : $(grep -ciE "$4" "$T/f") lignes"
      grep -iE "$4" "$T/f" | head -6 | cut -c1-200 | sed 's/^/    /'
    fi
  done
}

etape_ort() {
  local r=oss-review-toolkit/ort t
  sante ort "$r"
  t=$(gh api "repos/$r/releases/latest" --jq '.tag_name' 2>/dev/null) || return
  echo "## lectures à l'étiquette $t"
  arbre "$r" "$t" || { echo "KO   arbre illisible"; return; }
  echo "Java ou JVM (Dockerfile, fichiers Gradle et versions) :"
  extraits "$r" "$t" '^(Dockerfile|gradle\.properties|gradle/libs\.versions\.toml|build\.gradle\.kts|buildSrc/build\.gradle\.kts|\.java-version|\.tool-versions)$' 'java|jdk|jvm|temurin|toolchain'
  echo "fichiers de configuration de référence (chemins) :"
  grep -E '(^|/)reference\.(yml|yaml|conf)$' "$T/arbre.txt" | sed 's/^/  /'
  echo "ClearlyDefined et fournisseurs de curations dans la configuration de référence :"
  extraits "$r" "$t" '(^|/)reference\.(yml|yaml)$' 'clearlydefined|packageCurationProviders|curation'
  echo "documentation : pages dont le chemin cite curation, analyzer, scanner, offline ou proxy :"
  grep -E '^website/docs/.*\.(md|mdx)$' "$T/arbre.txt" | grep -iE 'curation|analyzer|scanner|offline|proxy' | head -15 | sed 's/^/  /'
  echo "réseau dans ces pages (ClearlyDefined, réseau, offline, proxy, download) :"
  extraits "$r" "$t" '^website/docs/.*(curation|analyzer|scanner|offline|proxy).*\.(md|mdx)$' 'clearlydefined|network|offline|proxy|download'
}

etape_ortref() { # complément (même hôte, même objet) : extraits() ne montrait que 6 des 17 lignes de reference.yml
  local r=oss-review-toolkit/ort t
  t=$(gh api "repos/$r/releases/latest" --jq '.tag_name' 2>/dev/null) || return
  echo "## reference.yml à l'étiquette $t : lignes citant ClearlyDefined, avec 4 lignes avant et 2 après"
  lire "$r" "$t" model/src/main/resources/reference.yml || { echo "KO   reference.yml illisible"; return; }
  echo "lignes : $(wc -l < "$T/f") ; lignes citant ClearlyDefined : $(grep -ci clearlydefined "$T/f")"
  grep -n -i -B4 -A2 clearlydefined "$T/f" | cut -c1-200
  echo "## analyzer.md à l'étiquette $t : lignes citant les gestionnaires de paquets, la résolution ou le réseau"
  lire "$r" "$t" website/docs/tools/analyzer.md || { echo "KO   analyzer.md illisible"; return; }
  grep -n -i -E 'package manager|resolv|network|internet|offline|lockfile|lock file' "$T/f" | head -12 | cut -c1-200
}

etape_scancode() {
  local r=aboutcode-org/scancode-toolkit t
  sante scancode "$r"
  t=$(gh api "repos/$r/releases/latest" --jq '.tag_name' 2>/dev/null) || return
  echo "## lectures à l'étiquette stable $t"
  arbre "$r" "$t" || { echo "KO   arbre illisible"; return; }
  echo "version de Python demandée :"
  extraits "$r" "$t" '^(setup\.cfg|pyproject\.toml)$' 'python_requires|requires-python|Programming Language :: Python :: 3\.'
  echo "réseau dans la documentation de l'installation (chemins, puis lignes) :"
  grep -E '^docs/.*install.*\.(rst|md)$' "$T/arbre.txt" | head -10 | sed 's/^/  /'
  extraits "$r" "$t" '^docs/.*install.*\.(rst|md)$' 'offline|network|internet|download|wheel'
}

for e in "$@"; do
  echo "# j1-releve.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j1-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | tee -a "$R/j1-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j1-$e.log"
done
