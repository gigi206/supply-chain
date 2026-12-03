#!/usr/bin/env bash
# J1 du remplaçant de Hermeto : relevé à sec des bibliothèques Go (P9 à P15), en lecture seule, par gh api.
# Rien n'est compilé, installé ni exécuté : les fichiers sources sont téléchargés comme texte dans un cache hors du dépôt,
# puis lus par motifs. Les motifs disent « lu », jamais « marche ».
# Usage : bash j1-biblio.sh   (cache : ~/.cache/supply-chain-argo-l3/remplacant-j1)
set -euo pipefail
C="$HOME/.cache/supply-chain-argo-l3/remplacant-j1"
mkdir -p "$C"

depots=("golang/mod v0.43.0" "CycloneDX/cyclonedx-go v0.12.0" "aquasecurity/trivy v0.77.0" "anchore/syft v1.57.2" "google/osv-scalibr v0.5.4")

arbre() { # $1 dépôt, $2 étiquette : liste des chemins (fichiers) à l'étiquette
  local f="$C/${1//\//_}@$2.arbre"
  if [ ! -s "$f" ]; then
    local c t
    c=$(gh api "repos/$1/commits/$2" --jq .sha)
    t=$(gh api "repos/$1/commits/$c" --jq .commit.tree.sha)
    gh api "repos/$1/git/trees/$t?recursive=1" --jq '"#tronqué \(.truncated) commit '"$c"'", (.tree[] | select(.type=="blob") | .path)' > "$f"
  fi
  cat "$f"
}

fichier() { # $1 dépôt, $2 étiquette, $3 chemin : contenu, mis en cache
  local f="$C/${1//\//_}@$2/$3"
  if [ ! -s "$f" ]; then
    mkdir -p "$(dirname "$f")"
    gh api "repos/$1/contents/$3?ref=$2" -H "Accept: application/vnd.github.raw" > "$f"
  fi
  cat "$f"
}

requires() { # $1 dépôt, $2 étiquette, $3 chemin du go.mod : directs et indirects
  fichier "$1" "$2" "$3" | awk '
    /^require \(/ {b=1; next} b && /^\)/ {b=0; next}
    /^require [^(]/ {if ($0 ~ /\/\/ indirect/) i++; else d++; next}
    b && NF {if ($0 ~ /\/\/ indirect/) i++; else d++}
    END {printf "require directs %d ; indirects %d\n", d, i}'
}

echo "# J1 bibliothèques : début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; script $(sha256sum < "$0" | cut -c1-16)"
for x in "${depots[@]}"; do
  read -r d e <<< "$x"
  echo "$d $e : $(arbre "$d" "$e" | head -1) ; fichiers $(arbre "$d" "$e" | tail -n +2 | wc -l)"
done

echo; echo "## P9 : paquets de golang.org/x/mod v0.43.0"
arbre golang/mod v0.43.0 | tail -n +2 | grep '\.go$' | grep -v _test.go | xargs -n1 dirname | sort -u | tr '\n' ' '; echo
echo "dossiers nommés mvs : $(arbre golang/mod v0.43.0 | tail -n +2 | grep -c '/mvs/\|^mvs/' || true)"
echo "lignes « package mvs » : $(arbre golang/mod v0.43.0 | tail -n +2 | grep '\.go$' | while read -r p; do fichier golang/mod v0.43.0 "$p" | grep -c '^package mvs' || true; done | awk '{s+=$1} END {print s+0}')"

echo; echo "## P10, P14 : go.mod des dépôts"
for x in "${depots[@]}"; do
  read -r d e <<< "$x"
  echo "$d $e go.mod : $(requires "$d" "$e" go.mod)"
done

echo; echo "## P15 : go.mod hors de la racine"
for x in "${depots[@]}"; do
  read -r d e <<< "$x"
  echo "$d $e : $(arbre "$d" "$e" | tail -n +2 | grep '/go\.mod$' | grep -v -E '(^|/)(testdata|test-fixtures|fixtures|test)/' | tr '\n' ' ')"
done

motifs() { # $1 dépôt, $2 étiquette, $3 dossier : fichiers .go hors essais, lignes qui parlent d'empreinte, d'arête ou de portée
  local p
  # journal 1 : les parse_testcase.go de Trivy sont des données d'essai, exclues à partir du journal 2
  # journal 4 : taille de chaque fichier lu (un fichier non récupéré se distingue d'un fichier sans motif) et motifs élargis
  # (DepGroup, Groups, ParentIDs ; Syft : relations et Requires) après la relecture du conseiller
  for p in $(arbre "$1" "$2" | tail -n +2 | grep "^$3/[^/]*\.go$" | grep -v -E '_test\.go$|testcase'); do
    echo "    [$p : $(fichier "$1" "$2" "$p" | wc -c) octets]"
    fichier "$1" "$2" "$p" | grep -n -E 'Integrity|Checksum|checksum|Digest|SHA|Sha256|Hash|DependsOn|Dependencies|Deps\b|DepGroup|Groups|ParentIDs|Dev\b|dev\b|Indirect|Relationship|relationship|Requires|Scope|scope' \
      | grep -v -E '^\s*[0-9]+:\s*//' | sed "s|^|    $p:|" | cut -c1-200 || true  # journal 2 : un fichier sans motif arrêtait le script
  done
}

echo; echo "## P11, P12 : lecteurs de Trivy v0.77.0"
for dir in pkg/dependency/parser/nodejs/npm pkg/dependency/parser/nodejs/pnpm pkg/dependency/parser/nodejs/yarn pkg/dependency/parser/rust/cargo pkg/dependency/parser/python/uv; do
  echo "== $dir"; motifs aquasecurity/trivy v0.77.0 "$dir"
done
echo "== type Package de Trivy (pkg/fanal/types)"
for p in $(arbre aquasecurity/trivy v0.77.0 | tail -n +2 | grep '^pkg/fanal/types/[^/]*\.go$' | grep -v _test.go); do
  fichier aquasecurity/trivy v0.77.0 "$p" | awk '/^type Package struct/,/^}/' | sed "s|^|    $p: |" | cut -c1-200
done

echo; echo "## P13 : extracteurs de osv-scalibr v0.5.4 (types de la section 3 du cadrage)"
arbre google/osv-scalibr v0.5.4 | tail -n +2 | grep -E '^extractor/filesystem/(language|os)/[^/]+/[^/]+/[^/]*\.go$' | grep -v _test.go | xargs -n1 dirname | sort -u | tr '\n' ' '; echo
for dir in extractor/filesystem/language/golang/gomod extractor/filesystem/language/javascript/packagelockjson extractor/filesystem/language/javascript/pnpmlock extractor/filesystem/language/javascript/yarnlock extractor/filesystem/language/rust/cargolock extractor/filesystem/language/python/requirements extractor/filesystem/language/python/uvlock extractor/filesystem/language/ruby/gemfilelock extractor/filesystem/language/java/pomxml extractor/filesystem/os/rpm; do
  if arbre google/osv-scalibr v0.5.4 | grep -q "^$dir/"; then echo "== $dir"; motifs google/osv-scalibr v0.5.4 "$dir"; else echo "== $dir : absent"; fi
done
echo "== type Package de scalibr (extractor/extractor.go)"
fichier google/osv-scalibr v0.5.4 extractor/extractor.go | awk '/^type Package struct/,/^}/' | grep -v '^\s*//' | sed 's|^|    |' | cut -c1-200

echo; echo "## Syft v1.57.2, sans prédiction (ajout du journal 4, sur relecture du conseiller)"
for dir in syft/pkg/cataloger/javascript syft/pkg/cataloger/rust syft/pkg/cataloger/python syft/pkg/cataloger/ruby syft/pkg/cataloger/golang syft/pkg/cataloger/java syft/pkg/cataloger/redhat; do
  echo "== $dir"; motifs anchore/syft v1.57.2 "$dir"
done

echo; echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
