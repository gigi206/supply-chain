#!/usr/bin/env bash
# Brique 17, jalon J3 : relevé à distance, en lecture seule. Accord du propriétaire : « Lance J3 (Recommandé) », 03/12/2026 (21:14:07Z).
#   avis      avis de sécurité publiés de cilium/tetragon : identifiant, CVE, gravité, date, résumé (coupé à 200 caractères),
#             paquets, versions touchées et corrigées ; ni crédits, ni description (noms de tiers)
#   docs      cilium/tetragon à l'étiquette v1.8.0 (épinglée) : lignes des pages de docs/ qui citent cosign, Sigstore, une
#             signature, une vérification, une provenance, un SBOM, SLSA ou une attestation ; comptes par motif et par page
#   Hôte joint : api.github.com (gh, sans GITHUB_TOKEN dans l'environnement : gh sert les identifiants enregistrés du
#   propriétaire). Rien n'est téléchargé (ni image, ni chart) ni vérifié. Adresses électroniques masquées à l'écriture.
#   Les réponses brutes restent sous ~/.cache (hors git), puis sont effacées.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/17-hermeticity-trace/j3-releve.sh avis docs
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/17/j3
DEPOT=cilium/tetragon
ETIQUETTE=v1.8.0
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@"; }
mkdir -p "$R" "$T"

lire() { # $1 = chemin ; écrit le fichier dans $T/f, code 1 s'il manque
  gh api "repos/$DEPOT/contents/$1?ref=$ETIQUETTE" --jq .content 2>/dev/null | base64 -d > "$T/f" 2>/dev/null && [ -s "$T/f" ]
}

motif() { # $1 = libellé, $2 = motif (grep -E, sans casse) : compte, pages, 15 premières lignes
  echo "## $1 : $(grep -ciE -- "$2" "$T/lignes.txt") lignes, dans $(grep -iE -- "$2" "$T/lignes.txt" | cut -f1 | sort -u | wc -l) pages"
  grep -iE -- "$2" "$T/lignes.txt" | cut -f1 | sort | uniq -c | sort -rn | head -10 | sed 's/^/  pages : /'
  grep -iE -- "$2" "$T/lignes.txt" | head -15 | awk -F'\t' '{printf "  %s:%s : %s\n", $1, $2, substr($3, 1, 200)}'
}

etape_avis() {
  gh api "repos/$DEPOT/security-advisories?per_page=100" > "$T/avis.json" || { echo "KO   avis illisibles"; return; }
  echo "avis publiés : $(jq 'length' "$T/avis.json")"
  jq -r '.[] | "- \(.ghsa_id) ; CVE \(.cve_id // "aucune") ; gravité \(.severity // "n/d") ; publié \(.published_at[0:10]) ; état \(.state)\n  résumé : \((.summary // "")[0:200])\n" + ([.vulnerabilities[]? | "  paquet \(.package.ecosystem // "-")/\(.package.name // "-") ; touchées « \(.vulnerable_version_range // "-") » ; corrigées « \(.patched_versions // "-") »"] | join("\n"))' "$T/avis.json"
}

etape_docs() {
  local s p
  s=$(gh api "repos/$DEPOT/commits/$ETIQUETTE" --jq .sha) || { echo "KO   étiquette $ETIQUETTE illisible"; return; }
  gh api "repos/$DEPOT/git/trees/$s?recursive=1" --jq '(.truncated | tostring), (.tree[] | select(.type == "blob") | .path)' > "$T/arbre.txt"
  echo "arbre à $ETIQUETTE (commit ${s:0:12}) : $(($(wc -l < "$T/arbre.txt") - 1)) fichiers ; tronqué : $(head -1 "$T/arbre.txt")"
  sed -i 1d "$T/arbre.txt"
  grep -E '^docs/.*\.(md|mdx)$' "$T/arbre.txt" > "$T/docs.txt"
  echo "pages de documentation (docs/) : $(wc -l < "$T/docs.txt")"
  : > "$T/lignes.txt"
  while read -r p; do
    lire "$p" || { echo "KO   $p illisible"; continue; }
    grep -n -iE 'cosign|sigstore|signature|signed|verif|provenance|sbom|slsa|attestation' "$T/f" | tr -d '\r' \
      | awk -v p="$p" '{i = index($0, ":"); printf "%s\t%s\t%s\n", p, substr($0, 1, i - 1), substr($0, i + 1)}' >> "$T/lignes.txt"
  done < "$T/docs.txt"
  echo "lignes retenues : $(wc -l < "$T/lignes.txt")"
  motif "cosign ou Sigstore" 'cosign|sigstore'
  motif "signature ou signé" 'signature|signed'
  motif "SBOM, provenance, SLSA ou attestation" 'sbom|provenance|slsa|attestation'
  motif "Helm et signature ou vérification" 'helm.*(sign|verif)|(sign|verif).*helm'
}

for e in "$@"; do
  echo "# j3-releve.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j3-$e.log"
  "etape_$e" 2>&1 | sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee -a "$R/j3-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j3-$e.log"
done
