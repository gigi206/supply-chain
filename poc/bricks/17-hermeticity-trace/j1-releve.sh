#!/usr/bin/env bash
# Brique 17, jalon J1 : relevé à distance, en lecture seule. Accord du propriétaire : « Lance J1 (Recommandé) », 03/12/2026 (20:15:54Z).
#   tetragon  santé de cilium/tetragon (fonction sante() reprise de la 13b) ; à la dernière étiquette : pages de documentation
#             qui citent Kata, gVisor ou les VM, et celles qui citent in-toto, attestation ou runtime-trace
#   intoto    dépôt in-toto/attestation (branche par défaut) : prédicats listés, page runtime-trace (type, version, champs,
#             producteur nommé)
#   kata      kata-containers/kata-containers à l'étiquette 4.3.1 : fragments de configuration du noyau invité qui citent BPF
#             ou BTF, et version du noyau invité (versions.yaml)
#   Auteurs et fusionneurs COMPTÉS, jamais nommés. Hôtes joints : api.securityscorecards.dev (curl, par tools/health/scorecard.sh)
#   et api.github.com (gh, sans GITHUB_TOKEN dans l'environnement : gh sert les identifiants enregistrés du propriétaire).
#   Rien n'est installé ni exécuté depuis l'extérieur ; les réponses brutes restent sous ~/.cache (hors git), puis sont effacées.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/17-hermeticity-trace/j1-releve.sh tetragon intoto kata
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/17/j1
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
  printf '%s\t%s\tisolation\tnon\n' "$n" "$r" > "$T/$n.tsv"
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

etape_tetragon() {
  local r=cilium/tetragon t
  sante tetragon "$r"
  t=$(gh api "repos/$r/releases/latest" --jq '.tag_name' 2>/dev/null) || return
  echo "## lectures à l'étiquette $t"
  arbre "$r" "$t" || { echo "KO   arbre illisible"; return; }
  echo "pages de documentation (docs/) : $(grep -cE '^docs/.*\.(md|mdx)$' "$T/arbre.txt")"
  echo "pages dont le chemin cite kata, gvisor, vm, runtime ou virtual :"
  grep -E '^docs/.*\.(md|mdx)$' "$T/arbre.txt" | grep -iE 'kata|gvisor|/vm|runtime|virtual' | head -15 | sed 's/^/  /'
  grep -E '^docs/.*\.(md|mdx)$' "$T/arbre.txt" > "$T/docs.txt"
  echo "lignes qui citent Kata, gVisor ou une machine virtuelle, dans toutes les pages de docs/ :"
  : > "$T/kata-lignes.txt"; : > "$T/intoto-lignes.txt"
  while read -r p; do
    lire "$r" "$t" "$p" || continue
    grep -iE 'kata|gvisor|virtual machine|sandboxed runtime|runtimeclass' "$T/f" | cut -c1-200 | sed "s#^#  $p : #" >> "$T/kata-lignes.txt"
    grep -iE 'in-toto|runtime-trace|attestation' "$T/f" | cut -c1-200 | sed "s#^#  $p : #" >> "$T/intoto-lignes.txt"
  done < "$T/docs.txt"
  echo "  total : $(wc -l < "$T/kata-lignes.txt") lignes"; head -15 "$T/kata-lignes.txt"
  echo "lignes qui citent in-toto, runtime-trace ou attestation : $(wc -l < "$T/intoto-lignes.txt" 2>/dev/null || echo 0)"
  head -10 "$T/intoto-lignes.txt" 2>/dev/null
}

etape_intoto() {
  local r=in-toto/attestation b p
  b=$(gh api "repos/$r" --jq .default_branch) || { echo "KO   dépôt illisible"; return; }
  gh api "repos/$r" --jq '"dépôt \(.full_name), archivé \(.archived), branche \(.default_branch), dernier push \(.pushed_at[0:10])"'
  arbre "$r" "$b" || { echo "KO   arbre illisible"; return; }
  echo "prédicats (spec/predicates/) :"
  grep -E '^spec/predicates/' "$T/arbre.txt" | sed 's/^/  /'
  p=$(grep -E '^spec/predicates/runtime-trace\.md$' "$T/arbre.txt" | head -1)
  [ -n "$p" ] || { echo "runtime-trace.md : absent de spec/predicates/"; grep -i 'runtime' "$T/arbre.txt" | sed 's/^/  chemin citant runtime : /'; return; }
  lire "$r" "$b" "$p" || { echo "KO   $p illisible"; return; }
  echo "## $p : $(wc -l < "$T/f") lignes"
  echo "type et version :"; grep -iE 'predicateType|^Type URI|Version:|"https://in-toto.io/attestation/runtime-trace' "$T/f" | head -6 | cut -c1-200 | sed 's/^/  /'
  echo "titres :"; grep -E '^#{1,3} ' "$T/f" | head -20 | sed 's/^/  /'
  echo "champs marqués requis (REQUIRED) : $(grep -c 'REQUIRED' "$T/f")"
  grep -E 'REQUIRED' "$T/f" | head -12 | cut -c1-200 | sed 's/^/  /'
  echo "lignes qui citent Tetragon, Falco, eBPF, un producteur ou un outil :"
  grep -n -iE 'tetragon|falco|ebpf|producer|generated by|tool' "$T/f" | head -12 | cut -c1-200 | sed 's/^/  /'
}

etape_kata() {
  local r=kata-containers/kata-containers t=4.3.1 d s
  gh api "repos/$r/commits/$t" --jq '"étiquette \(.sha[0:12]) du \(.commit.committer.date[0:10])"' || { echo "KO   étiquette $t illisible"; return; }
  if lire "$r" "$t" versions.yaml; then
    echo "versions.yaml : bloc kernel (lignes citant kernel ou version, 20 premières après « kernel: ») :"
    awk '/^  kernel:/{f=1} f{print; n++} n>=12{exit}' "$T/f" | cut -c1-160 | sed 's/^/  /'
  else echo "versions.yaml : illisible"; fi
  d=tools/packaging/kernel/configs/fragments
  gh api "repos/$r/contents/$d?ref=$t" --jq '.[] | "\(.type)\t\(.name)"' > "$T/kata-frag.tsv" || { echo "KO   $d illisible"; return; }
  echo "$d : $(wc -l < "$T/kata-frag.tsv") entrées ; dossiers : $(awk -F'\t' '$1=="dir"{printf "%s ", $2}' "$T/kata-frag.tsv")"
  for s in common x86_64; do
    gh api "repos/$r/contents/$d/$s?ref=$t" --jq '.[] | select(.type=="file") | .name' > "$T/kata-$s.txt" 2>/dev/null || { echo "$s : illisible"; continue; }
    echo "## $d/$s : $(wc -l < "$T/kata-$s.txt") fichiers ; lignes qui citent BPF ou BTF :"
    while read -r f; do
      lire "$r" "$t" "$d/$s/$f" || continue
      grep -E 'BPF|BTF' "$T/f" | sed "s#^#  $s/$f : #"
    done < "$T/kata-$s.txt"
  done
  echo "fichiers de fragments dont le nom cite bpf ou btf : $(cat "$T"/kata-*.txt | grep -ciE 'bpf|btf')"
}

for e in "$@"; do
  echo "# j1-releve.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j1-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | tee -a "$R/j1-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j1-$e.log"
done
