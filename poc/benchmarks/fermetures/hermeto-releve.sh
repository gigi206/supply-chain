#!/usr/bin/env bash
# Hermeto 0.64.0 aux critères a à d du tableau (« Hermeto, mêmes critères », 27/11/2026). Lecture seule de la copie du poste
# (archive contrôlée par corpus.py) : rien de Hermeto n'est exécuté, rien n'est téléchargé.
# Go : seul le mode par défaut est relevé.
#   défaut      : lignes clés par backend (outil lancé, options, contrôle d'empreinte, configuration du projet) ;
#   extraits a b c : passage entier d'un fichier, de la ligne b à c (hors fichiers gomod) ;
#   complements, complements2 : lectures ajoutées.
set -uo pipefail
F=$(cd "$(dirname "$0")" && pwd)
R=$HOME/.cache/supply-chain-argo-l3/hermeto
P=$R/src/hermeto/core/package_managers
echo "## début : $(date -u +%FT%TZ)"
echo "## 0. archive : $(sha256sum < "$R/src.tgz" | cut -c1-64) (attendue : $(sed -n 's/^ARCHIVE = "\([0-9a-f]*\)".*/\1/p' "$F/corpus.py"))"
cd "$P" || exit 1

if [ "${1:-}" = complements ]; then  # version 3
  echo "## C1. backends qui lancent un outil (run_cmd, run_yarn_cmd, subprocess), par fichier"
  grep -rl -E 'run_cmd|run_yarn_cmd|subprocess' . | sort | sed 's/^/     /'
  echo "## C2. npm : où l'integrity est contrôlée"
  grep -n -E 'must_match_any_checksum|integrity' javascript/npm/*.py javascript/js_utils.py | cut -c1-190 | sed 's/^/     /'
  echo "## C3. pip : lecture de setup.py (SetupPY)"
  grep -n -E 'class SetupPY|ast\.|exec\(|eval\(|run_cmd|subprocess|import ast' python/pip/project_files.py | cut -c1-190 | head -20 | sed 's/^/     /'
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

if [ "${1:-}" = complements2 ]; then  # version 4, après relecture du conseiller
  echo "## D1. gomod : variables passées à go, avec leurs fonctions (mode par défaut)"
  for r in 555,575 739,806; do
    echo "  -- gomod/main.py, lignes ${r%,*} à ${r#*,} (sha256 $(sha256sum < gomod/main.py | cut -c1-16))"
    sed -n "${r}p" gomod/main.py | awk -v d="${r%,*}" '{printf "     %d: %s\n", d + NR - 1, $0}' | grep -v -i 'vendor' | cut -c1-180
  done
  echo "## D2. npm : clonage des dépendances git (js_utils.py)"
  sed -n '129,175p' javascript/js_utils.py | awk '{printf "     %d: %s\n", 128 + NR, $0}' | cut -c1-180
  echo "## D3. pip : appel du backend cargo (rust.py)"
  grep -n -E 'fetch_cargo_source|def ' python/pip/rust.py | cut -c1-180 | sed 's/^/     /'
  grep -n -E 'def fetch_cargo_source|_fetch_dependencies\(' cargo/main.py | cut -c1-180 | sed 's/^/     cargo\/main.py:/'
  echo "## D4. principale : en-tête de la tâche prefetch-gomod v2 de la 06 (contrôle du verrou npm)"
  M=claude/focused-fermi-ul5y20
  git -C "$F" show "$M:poc/bricks/06-deb-sbuild/fermetures/prefetch-gomod.yaml" | sed -n '7,13p' | cut -c1-200 | sed 's/^/     /'
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

if [ "${1:-}" = extraits ]; then
  shift
  while [ $# -ge 3 ]; do
    case $1 in gomod/*) echo "  -- $1 : hors relevé"; shift 3; continue ;; esac
    echo "  -- $1, lignes $2 à $3 (sha256 $(sha256sum < "$1" | cut -c1-16))"
    sed -n "$2,$3p" "$1" | cut -c1-180 | awk -v d="$2" '{printf "     %d: %s\n", d + NR - 1, $0}'
    shift 3
  done
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

voir() {  # voir <motif> <max> <fichier…>
  local m=$1 k=$2; shift 2
  for f in "$@"; do
    echo "  -- $f ($(wc -l < "$f") lignes, sha256 $(sha256sum < "$f" | cut -c1-16))"
    case $f in
      gomod/*) grep -n -E "$m" "$f" | grep -v -i 'vendor' ;;
      *) grep -n -E "$m" "$f" ;;
    esac | cut -c1-190 | head -"$k" | sed 's/^/     /'
  done
}

echo "## 1. commun : contrôle d'empreinte (general.py)"
voir 'def [a-z_]+|must_match_any_checksum|ChecksumInfo|verify_checksum|hashlib' 30 general.py
echo "## 2. gomod (mode par défaut)"
voir 'run_cmd|GOFLAGS|GOTOOLCHAIN|GONOSUMDB|GONOSUMCHECK|GOSUMDB|GOPROXY|GOINSECURE|GOPRIVATE|GOWORK|mod download|"download"|"list"|-mod=|toolchain' 40 gomod/go.py gomod/main.py
echo "## 3. npm"
voir 'integrity|checksum|must_match|download|resolved|lockfileVersion|registry' 30 javascript/npm/resolver.py javascript/npm/main.py
echo "## 4. pnpm"
voir 'integrity|checksum|must_match|download|resolution|tarball|npmrc' 30 javascript/pnpm/resolver.py javascript/pnpm/main.py
echo "## 5. yarn 1"
voir 'run_yarn_cmd|run_cmd|ignore-scripts|frozen-lockfile|--offline|YARN_|integrity|checksum|must_match|yarnrc|env\[|environment' 40 javascript/yarn_classic/main.py javascript/yarn_classic/resolver.py
echo "## 6. yarn 2+"
voir 'run_yarn_cmd|run_cmd|enableScripts|ENABLE_SCRIPTS|plugins|PLUGINS|checksum|CHECKSUM|install|--mode|focus|yarnrc|YARN_[A-Z_]+' 50 javascript/yarn/main.py javascript/yarn/utils.py
echo "## 7. cargo"
voir 'run_cmd|vendor|--locked|--frozen|config\.toml|checksum|CARGO_' 30 cargo/main.py
echo "## 8. pip"
voir 'require.hashes|hashes|must_match|checksum|sdist|setup\.py|build' 40 python/pip/main.py
voir 'hash' 15 python/pip/requirements.py
echo "## 9. uv"
voir 'hash|checksum|must_match|sdist|wheel|run_cmd' 30 python/uv/main.py
echo "## 10. bundler"
voir 'run_cmd|ruby|Bundler|LockfileParser|Gemfile|BUNDLE_|checksum|_verify_checksums|warning|log\.warn' 40 bundler/parser.py bundler/main.py
echo "## 11. maven"
voir 'checksum|sha|lockfile|pom|must_match|download|algorithm' 30 maven/main.py maven/models.py
echo "## 12. generic"
voir 'checksum|must_match|download' 20 generic/main.py
echo "## fin : $(date -u +%FT%TZ)"
