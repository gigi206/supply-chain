#!/usr/bin/env bash
# Brique 11, jalon J1 : relevé à distance, en lecture seule. Accord du propriétaire : « Lance J1 », 03/12/2026 (13:23:34Z).
#   ko        santé de ko-build/ko : Scorecard (tools/health/scorecard.sh sur un fichier d'une ligne), dépôt, releases,
#             pièces de signature de la dernière release ; auteurs et fusionneurs COMPTÉS, jamais nommés
#   stagex    codeberg.org/stagex/stagex et stagex/signatures : étiquettes, derniers commits, paquets Go ; comptes seulement
#   stagexgo  complément (même hôte, même objet) : version de Go de StageX à la dernière étiquette, digests, signatures
#   stagexsig complément : signatures de l'image core-go aux quatre dernières étiquettes, par l'API git/trees (le listage par
#             contents dépasse le délai) ; CB_MAX = délai de curl vers codeberg.org en secondes (30 par défaut)
#   recettes  aux tags en service : directives go et toolchain des go.mod, .ko.yaml de Tekton, Dockerfile et Makefile de Zot,
#             go.mod de conforma/cli
#   Hôtes joints : api.securityscorecards.dev (curl), api.github.com (gh, sans GITHUB_TOKEN), codeberg.org (curl). Rien n'est
#   installé ni exécuté depuis l'extérieur ; les réponses brutes restent sous ~/.cache (hors git).
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/11-builder-bootstrap/j1-releve.sh ko stagex recettes
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/11/j1
DEPUIS=$(date -u -d '90 days ago' +%Y-%m-%dT00:00:00Z)
UN_AN=$(date -u -d '1 year ago' +%Y-%m-%d)
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@"; }
CB=https://codeberg.org/api/v1
cb() { curl -fsS --proto '=https' --max-time "${CB_MAX:-30}" -H 'Accept: application/json' "$CB/$1"; }
mkdir -p "$R" "$T"

etape_ko() {
  local r=ko-build/ko v
  printf 'ko\t%s\tconstruction\tnon\n' "$r" > "$T/ko.tsv"
  "$repo/tools/health/scorecard.sh" "$T/ko.tsv"
  echo
  gh api "repos/$r" --jq '"nom final \(.full_name), archivé \(.archived), licence \(.license.spdx_id), dernier push \(.pushed_at[0:10])"'
  v=$(gh api "repos/$r/releases/latest" --jq '.tag_name') || v=
  echo "dernière release : ${v:-aucune} du $(gh api "repos/$r/releases/latest" --jq '.published_at[0:10]' 2>/dev/null)"
  echo "releases publiées depuis $UN_AN : $(gh api "repos/$r/releases?per_page=100" --jq '[.[] | select(.draft | not) | select(.published_at > "'"$UN_AN"'")] | length')"
  if [ -n "$v" ]; then
    gh api "repos/$r/releases/tags/$v" --jq '.assets[].name' > "$T/ko-assets.txt"
    echo "pièces de la release $v : $(wc -l < "$T/ko-assets.txt") ; sommes : $(grep -ciE 'checksum|sha256' "$T/ko-assets.txt") ; .sig : $(grep -c '\.sig$' "$T/ko-assets.txt") ; .pem : $(grep -c '\.pem$' "$T/ko-assets.txt") ; intoto : $(grep -ci 'intoto' "$T/ko-assets.txt") ; bundle : $(grep -ci 'bundle' "$T/ko-assets.txt") ; sbom : $(grep -ci 'sbom\|spdx\|cyclonedx' "$T/ko-assets.txt")"
    grep -iE 'checksum|sha256|\.sig$|\.pem$|intoto|bundle' "$T/ko-assets.txt" | sed 's/^/  /'
  fi
  gh api "repos/$r/commits?since=$DEPUIS&per_page=100" --paginate --jq '.[] | [(.author.login // "-"), (.author.type // "-")] | @tsv' > "$T/ko-commits.tsv"
  echo "commits depuis $DEPUIS : $(wc -l < "$T/ko-commits.tsv") ; comptes humains distincts : $(awk -F'\t' '$2 != "Bot" && $1 !~ /bot/ {print $1}' "$T/ko-commits.tsv" | sort -u | wc -l)"
  awk -F'\t' '$2 != "Bot" && $1 !~ /bot/ {print $1}' "$T/ko-commits.tsv" | sort | uniq -c | sort -rn \
    | awk '{n[NR]=$1; t+=$1} END {if (t) printf "part du compte humain le plus actif : %d sur %d (%.0f %%)\n", n[1], t, 100*n[1]/t}'
  gh pr list --repo "$r" --state merged --limit 100 --json mergedBy --jq '.[] | .mergedBy.login' > "$T/ko-fusion.txt"
  echo "100 dernières PR fusionnées : comptes de fusion distincts $(sort -u "$T/ko-fusion.txt" | wc -l) ; part du premier $(sort "$T/ko-fusion.txt" | uniq -c | sort -rn | awk 'NR == 1 {print $1}') sur $(wc -l < "$T/ko-fusion.txt")"
  echo "SECURITY.md : $(gh api "repos/$r/contents/SECURITY.md" --jq .name 2>/dev/null | grep -x SECURITY.md || echo absent)"
  echo "avis publiés : $(gh api "repos/$r/security-advisories?per_page=100" --jq 'length') ; depuis un an : $(gh api "repos/$r/security-advisories?per_page=100" --jq '[.[] | select(.published_at > "'"$UN_AN"'")] | length')"
}

etape_stagex() {
  local d
  for d in stagex signatures; do
    echo "## codeberg.org/stagex/$d"
    if cb "repos/stagex/$d" > "$T/$d-depot.json"; then
      jq -r '"archivé \(.archived), dernière mise à jour \(.updated_at[0:10]), branche \(.default_branch)"' "$T/$d-depot.json"
    else echo "KO   dépôt illisible"; continue; fi
    if cb "repos/stagex/$d/commits?limit=50&stat=false&verification=false&files=false" > "$T/$d-commits.json"; then
      echo "dernier commit : $(jq -r '.[0].commit.committer.date[0:10]' "$T/$d-commits.json") ; commits datés depuis $UN_AN parmi les 50 derniers : $(jq --arg u "$UN_AN" '[.[] | select(.commit.committer.date[0:10] >= $u)] | length' "$T/$d-commits.json")"
    else echo "KO   commits illisibles"; fi
    cb "repos/stagex/$d/contents" > "$T/$d-racine.json" && echo "racine : $(jq length "$T/$d-racine.json") entrées (noms gardés hors git)" || echo "KO   racine illisible"
  done
  echo "## étiquettes de stagex/stagex (50 dernières listées)"
  if cb "repos/stagex/stagex/tags?limit=50" > "$T/stagex-tags.json"; then
    # passage 1 : filtre sur « sx » faux, les étiquettes s'écrivent AAAA.MM.N (sx2026.09.0 du doc 04 = étiquette 2026.09.0)
    jq -r '.[].name' "$T/stagex-tags.json" | grep -E '^(sx)?[0-9]{4}\.[0-9]{2}\.[0-9]+$' | sort -V | tail -5 | sed 's/^/  /'
    echo "étiquettes postérieures à 2026.09.0 : $(jq -r '.[].name' "$T/stagex-tags.json" | grep -E '^(sx)?[0-9]{4}\.[0-9]{2}\.[0-9]+$' | sed 's/^sx//' | sort -V | awk '$0 == "2026.09.0" {f=1; next} f' | wc -l)"
  else echo "KO   étiquettes illisibles"; fi
  echo "## paquets Go de stagex/stagex"
  if cb "repos/stagex/stagex/contents/packages" > "$T/stagex-packages.json"; then
    jq -r '.[] | select(.type == "dir") | .name' "$T/stagex-packages.json" > "$T/stagex-familles.txt"
    echo "familles sous packages/ : $(tr '\n' ' ' < "$T/stagex-familles.txt")"
    while read -r f; do
      cb "repos/stagex/stagex/contents/packages/$f" | jq -r --arg f "$f" '.[] | select(.type == "dir") | "\($f)/\(.name)"'
    done < "$T/stagex-familles.txt" > "$T/stagex-paquets.txt"
    echo "paquets listés : $(wc -l < "$T/stagex-paquets.txt") ; paquets dont le nom commence par go : $(grep -cE '/go' "$T/stagex-paquets.txt")"
    grep -E '/go' "$T/stagex-paquets.txt" | sed 's/^/  /'
  else echo "KO   packages/ illisible (disposition du dépôt différente)"; fi
}

etape_stagexgo() { # complément : version de Go de StageX et signataires de son image à la dernière étiquette
  local t f n
  t=$(jq -r '.[].name' "$T/stagex-tags.json" | grep -E '^[0-9]{4}\.[0-9]{2}\.[0-9]+$' | sort -V | tail -1)
  echo "dernière étiquette : $t"
  for f in core/go pallet/go; do
    if cb "repos/stagex/stagex/contents/packages/$f?ref=$t" > "$T/sx-${f//\//-}.json"; then
      echo "## packages/$f à $t : fichiers $(jq -r '[.[].name] | join(" ")' "$T/sx-${f//\//-}.json")"
      if cb "repos/stagex/stagex/raw/packages/$f/package.toml?ref=$t" > "$T/sx-${f//\//-}.toml" 2>/dev/null; then
        grep -E '^\s*(name|version)\s*=' "$T/sx-${f//\//-}.toml" | head -4 | sed 's/^/  /'
        grep -ciE 'bootstrap|go-bootstrap|gcc' "$T/sx-${f//\//-}.toml" | sed 's/^/  lignes citant bootstrap ou gcc : /'
      else echo "  package.toml illisible"; fi
    else echo "KO   packages/$f illisible à $t"; fi
  done
  if cb "repos/stagex/stagex/contents/digests?ref=$t" > "$T/sx-digests.json"; then
    echo "## digests/ à $t : $(jq length "$T/sx-digests.json") entrées ; entrées citant go : $(jq -r '.[].name' "$T/sx-digests.json" | grep -ciE '(^|[-/])go($|[.-])')"
    jq -r '.[].name' "$T/sx-digests.json" | grep -iE '(^|[-/])go($|[.-])' | sed 's/^/  /'
  else echo "KO   digests/ illisible"; fi
  if cb "repos/stagex/signatures/contents/stagex" > "$T/sx-sigs.json"; then
    echo "## signatures/stagex : $(jq length "$T/sx-sigs.json") entrées ; entrées citant go : $(jq -r '.[].name' "$T/sx-sigs.json" | grep -ciE '(^|[-/])go($|[@.-])')"
    jq -r '.[].name' "$T/sx-sigs.json" | grep -iE '(^|[-/])go($|[@.-])' | head -10 | while read -r n; do
      echo "  $n : $(cb "repos/stagex/signatures/contents/stagex/$n" | jq -r 'length') entrées"
    done
  else echo "KO   signatures/stagex illisible"; fi
}

etape_stagexsig() { # complément : le listage de signatures/stagex par l'API contents échoue (délai, 504) ; passage par l'API git/trees
  local t d r s g n
  t=$(jq -r '.[].name' "$T/stagex-tags.json" | grep -E '^[0-9]{4}\.[0-9]{2}\.[0-9]+$' | sort -V | tail -1)
  cb "repos/stagex/stagex/raw/digests/core.txt?ref=$t" > "$T/sx-core-digests.txt" || { echo "KO   digests/core.txt illisible"; return; }
  echo "digests/core.txt à $t : $(wc -l < "$T/sx-core-digests.txt") lignes ; lignes du paquet go :"
  awk '$2 == "core-go"' "$T/sx-core-digests.txt" | sed 's/^/  /'   # format lu au passage 1 : « <sha256> core-<nom> »
  d=$(awk '$2 == "core-go" {print $1}' "$T/sx-core-digests.txt" | head -1)
  r=$(cb "repos/stagex/signatures/git/trees/main" | jq -r '.tree[] | select(.path == "stagex") | .sha') || { echo "KO   arbre racine illisible"; return; }
  s=1; : > "$T/sx-sigs-noms.txt"
  while :; do
    cb "repos/stagex/signatures/git/trees/$r?per_page=1000&page=$s" > "$T/sx-sigs-page.json" || { echo "KO   page $s de l'arbre stagex illisible"; break; }
    jq -r '(.tree // [])[] | "\(.path)\t\(.sha)"' "$T/sx-sigs-page.json" >> "$T/sx-sigs-noms.txt"
    [ "$(jq -r '.truncated' "$T/sx-sigs-page.json")" = true ] || break
    s=$((s + 1)); [ "$s" -gt 20 ] && break
  done
  echo "signatures/stagex : $(wc -l < "$T/sx-sigs-noms.txt") entrées lues ; entrées du paquet go (core-go) : $(cut -f1 "$T/sx-sigs-noms.txt" | grep -c '^core-go@')"
  cut -f1 "$T/sx-sigs-noms.txt" | grep -E '(^|-)go([@=._-]|$)' | grep -v gobject | head -5 | sed 's/^/  exemple : /'
  # passage 2 : le digest de go à la dernière étiquette n'a pas d'entrée ; on lit les quatre dernières étiquettes
  for t in $(jq -r '.[].name' "$T/stagex-tags.json" | grep -E '^[0-9]{4}\.[0-9]{2}\.[0-9]+$' | sort -V | tail -4); do
    d=$(cb "repos/stagex/stagex/raw/digests/core.txt?ref=$t" | awk '$2 == "core-go" {print $1}' | head -1)
    [ -n "$d" ] || { echo "$t : digest de core-go introuvable"; continue; }
    g=$(awk -F'\t' -v d="$d" '$1 ~ /^core-go@/ && index($1, d) {print $2}' "$T/sx-sigs-noms.txt" | head -1)
    if [ -n "$g" ]; then
      n=$(cb "repos/stagex/signatures/git/trees/$g" | jq -r '[(.tree // [])[] | select(.type == "blob")] | length')
      echo "$t : core-go ${d:0:12}… : $n fichiers de signature (signataires non nommés ici)"
    else echo "$t : core-go ${d:0:12}… : aucune entrée dans signatures/stagex"; fi
  done
}

lire() { # $1 = dépôt, $2 = étiquette, $3 = chemin ; écrit le fichier sous $T, code 1 s'il manque
  gh api "repos/$1/contents/$3?ref=$2" --jq .content 2>/dev/null | base64 -d > "$T/f" 2>/dev/null && [ -s "$T/f" ]
}

etape_recettes() {
  local l r t
  for l in tektoncd/pipeline@v1.15.5 tektoncd/chains@v0.29.9 tektoncd/triggers@v0.37.2 project-zot/zot@v2.1.22 conforma/cli@v0.10.42; do
    r=${l%@*}; t=${l#*@}
    echo "## $r $t (commit de l'étiquette : $(gh api "repos/$r/commits/$t" --jq '.sha[0:12]' 2>/dev/null || echo illisible))"
    if lire "$r" "$t" go.mod; then
      echo "go.mod : $(grep -E '^(go|toolchain) ' "$T/f" | tr '\n' ';') ; require directs et indirects : $(grep -cE '^\s+[a-z0-9.-]+\.[a-z]+/' "$T/f")"
    else echo "go.mod : absent"; fi
    if lire "$r" "$t" .ko.yaml; then
      echo ".ko.yaml :"; grep -E 'defaultBaseImage|baseImageOverrides|^\s+[a-z0-9./-]+:\s+\S+(@sha256|:)' "$T/f" | sed 's/^/  /'
    else echo ".ko.yaml : absent"; fi
    for f in Dockerfile build/Dockerfile Containerfile; do
      if lire "$r" "$t" "$f"; then echo "$f : étapes FROM :"; grep -iE '^\s*FROM ' "$T/f" | sed 's/^/  /'; fi
    done
    if [ "$r" = project-zot/zot ] && lire "$r" "$t" Makefile; then
      echo "Makefile : lignes citant go build : $(grep -c 'go build' "$T/f") ; variables de version de Go :"
      grep -E '^GO[A-Z_]*\s*[:?]?=|GOLANG' "$T/f" | head -8 | sed 's/^/  /'
    fi
  done
}

for e in "$@"; do
  echo "# j1-releve.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j1-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | tee -a "$R/j1-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j1-$e.log"
done
