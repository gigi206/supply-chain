#!/usr/bin/env bash
# Brique 17, jalon J2 : relevé à distance, en lecture seule. Accord du propriétaire : « Lance J2 (Recommandé) », 03/12/2026 (20:50:44Z).
#   tetragon  cilium/tetragon à l'étiquette v1.8.0 (épinglée) : dans toutes les pages de docs/, lignes qui citent BTF, une
#             version du noyau, les kprobes, une option CONFIG_ du noyau, ou process_exec ; comptes par motif et par page,
#             noms des options CONFIG_ citées, extraits coupés à 200 caractères
#   Hôte joint : api.github.com (gh, sans GITHUB_TOKEN dans l'environnement : gh sert les identifiants enregistrés du
#   propriétaire). Rien n'est installé ni exécuté depuis l'extérieur ; les réponses brutes restent sous ~/.cache (hors git),
#   puis sont effacées.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/17-hermeticity-trace/j2-releve.sh tetragon
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/17/j2
ETIQUETTE=v1.8.0
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@"; }
mkdir -p "$R" "$T"

lire() { # $1 = dépôt, $2 = étiquette, $3 = chemin ; écrit le fichier dans $T/f, code 1 s'il manque
  gh api "repos/$1/contents/$3?ref=$2" --jq .content 2>/dev/null | base64 -d > "$T/f" 2>/dev/null && [ -s "$T/f" ]
}

motif() { # $1 = libellé, $2 = motif (grep -E, sans casse) : compte, pages, 12 premières lignes
  local n
  n=$(grep -ciE -- "$2" "$T/lignes.txt")
  echo "## $1 : $n lignes, dans $(grep -iE -- "$2" "$T/lignes.txt" | cut -f1 | sort -u | wc -l) pages"
  grep -iE -- "$2" "$T/lignes.txt" | cut -f1 | sort | uniq -c | sort -rn | head -10 | sed 's/^/  pages : /'
  grep -iE -- "$2" "$T/lignes.txt" | head -12 | awk -F'\t' '{printf "  %s:%s : %s\n", $1, $2, substr($3, 1, 200)}'
}

etape_tetragon() {
  local r=cilium/tetragon s p
  s=$(gh api "repos/$r/commits/$ETIQUETTE" --jq .sha) || { echo "KO   étiquette $ETIQUETTE illisible"; return; }
  gh api "repos/$r/git/trees/$s?recursive=1" --jq '(.truncated | tostring), (.tree[] | select(.type == "blob") | .path)' > "$T/arbre.txt"
  echo "arbre à $ETIQUETTE (commit ${s:0:12}) : $(($(wc -l < "$T/arbre.txt") - 1)) fichiers ; tronqué : $(head -1 "$T/arbre.txt")"
  sed -i 1d "$T/arbre.txt"
  grep -E '^docs/.*\.(md|mdx)$' "$T/arbre.txt" > "$T/docs.txt"
  echo "pages de documentation (docs/) : $(wc -l < "$T/docs.txt")"
  : > "$T/lignes.txt"
  while read -r p; do
    lire "$r" "$ETIQUETTE" "$p" || { echo "KO   $p illisible"; continue; }
    grep -n -iE 'btf|kernel|kprobe|CONFIG_[A-Z0-9_]+|process_exec' "$T/f" | tr -d '\r' \
      | awk -v p="$p" '{i = index($0, ":"); printf "%s\t%s\t%s\n", p, substr($0, 1, i - 1), substr($0, i + 1)}' >> "$T/lignes.txt"
  done < "$T/docs.txt"
  echo "lignes retenues (BTF, kernel, kprobe, CONFIG_, process_exec) : $(wc -l < "$T/lignes.txt")"
  motif "BTF" 'btf'
  motif "version du noyau" '(kernel|linux)[^0-9]{0,30}[0-9]+\.[0-9]+|[0-9]+\.[0-9]+[^0-9]{0,15}(kernel|or later|or newer|and later|and newer)'
  motif "kprobes" 'kprobe'
  motif "process_exec" 'process_exec'
  echo "## options CONFIG_ citées (nom, nombre de lignes)"
  grep -oE 'CONFIG_[A-Z0-9_]+' "$T/lignes.txt" | sort | uniq -c | sort -rn | head -40 | sed 's/^/  /'
}

for e in "$@"; do
  echo "# j2-releve.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j2-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | tee -a "$R/j2-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j2-$e.log"
done
