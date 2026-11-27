#!/usr/bin/env bash
# Nix sur la même grille que « Hermeto + contrôles », à sec (27/11/2026). Lecture seule : principale et branche Nix (git show,
# git grep), source nixpkgs 0dc498bf du store local (fichiers seulement, aucune évaluation). Rien n'est construit ni téléchargé.
set -uo pipefail
F=$(cd "$(dirname "$0")" && pwd)
D=$(cd "$F/../../.." && pwd)
M=claude/focused-fermi-ul5y20
N=claude/nix-flake-s3-cache-b7dd5c
S=/nix/store/s9ai2k29jw25mk3xnbvl0j233ybc9rrm-source
cd "$D" || exit 1
echo "## début : $(date -u +%FT%TZ) ; principale $(git rev-parse --short "$M") ; branche Nix $(git rev-parse --short "$N")"
r=0; nix-store --verify-path "$S" < /dev/null 2>&1 || r=$?
echo "## 0. nixpkgs : $S, verify-path code $r"

if [ "${1:-}" = complements ]; then  # version 3, après relecture du conseiller
  echo "## 3b. principale : nixpkgs épinglé par poc/benchmarks/nix/flake.lock (celui que lit prefetch.sh, l. 55)"
  git show "$M:poc/benchmarks/nix/flake.lock" | jq -c '.nodes.nixpkgs.locked | {rev, narHash, lastModified, ref}' | sed 's/^/     /'
  echo "     dernier commit de ce flake.lock sur la principale : $(git log -1 --format='%h %cs' "$M" -- poc/benchmarks/nix/flake.lock)"
  echo "## 4b. nixpkgs : GOTOOLCHAIN dans buildGoModule (module.nix)"
  grep -n -E 'GOTOOLCHAIN' "$S/pkgs/build-support/go/module.nix" | cut -c1-170 | sed 's/^/     /'
  echo "     lignes : $(grep -c -E 'GOTOOLCHAIN' "$S/pkgs/build-support/go/module.nix")"
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

if [ "${1:-}" = details ]; then  # version 2
  echo "## 1b. principale : « nix build » dans prefetch.sh (03)"
  git show "$M:poc/bricks/03-deps-closure/prefetch.sh" | grep -n -B2 -A2 'nix build' | cut -c1-180 | sed 's/^/     /'
  echo "## 2b. branche Nix : total, et lignes qui visent une pièce de la plateforme"
  t=0; n=0
  for f in $(git ls-tree --full-tree -r --name-only "$N" poc/benchmarks/nix | grep -v '/resultats/' | grep -E '\.(nix|sh|py)$'); do
    t=$((t + $(git show "$N:$f" | wc -l))); n=$((n + 1))
  done
  echo "     $n fichiers, $t lignes"
  for f in $(git ls-tree --full-tree -r --name-only "$N" poc/benchmarks/nix | grep -v '/resultats/' | grep -E '\.(nix|sh|py)$'); do
    git show "$N:$f" | grep -n -i -E 'oras |zot|porte|tekton|05-rpm|06-deb|prefetch-deb|preparer-deb|preparer-rpm' | cut -c1-160 | sed "s|^|     ${f#poc/benchmarks/nix/}:|"
  done
  echo "  -- en-tête de b20-publier.sh"
  git show "$N:poc/benchmarks/nix/b20-publier.sh" | grep -E '^#' | head -10 | cut -c1-200 | sed 's/^/     /'
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

echo "## 1. principale : pièces de prefetch par Nix (tâches, politiques, porte ; hors résultats, README, bancs)"
for m in 'nix build' 'nix-store' 'nix copy' 'flake\.nix' 'buildGoModule|importNpmLock'; do
  n=$(git grep -l -E "$m" "$M" -- ':/poc/bricks' 2> /dev/null | grep -v -E '/resultats/|README\.md' | wc -l)
  echo "     $m : $n fichier(s)"
  git grep -l -E "$m" "$M" -- ':/poc/bricks' 2> /dev/null | grep -v -E '/resultats/|README\.md' | sed "s|^$M:|        |" | head -4
done

echo "## 2. branche Nix : code existant (poc/benchmarks/nix, hors résultats)"
git ls-tree --full-tree -r --name-only "$N" poc/benchmarks/nix | grep -v '/resultats/' | grep -E '\.(nix|sh|py)$' | while read -r f; do
  printf '     %5d %s\n' "$(git show "$N:$f" | wc -l)" "$f"
done
echo "  lignes de ces fichiers qui visent une pièce de la plateforme (05, 06, Zot, oras, porte, Tekton) :"
git ls-tree --full-tree -r --name-only "$N" poc/benchmarks/nix | grep -v '/resultats/' | grep -E '\.(nix|sh|py)$' | while read -r f; do
  c=$(git show "$N:$f" | grep -c -i -E 'oras |zot|porte|tekton|05-rpm|06-deb|prefetch-deb|preparer-deb|preparer-rpm')
  [ "$c" -gt 0 ] && echo "     $f : $c"
done

echo "## 3. nixpkgs : bundix, lecteur de verrou Maven"
echo "     bundix : $(ls -d "$S/pkgs/by-name/bu/bundix" 2>&1 | sed "s|$S/||")"
echo "     fichiers de pkgs/by-name/ma/maven et pkgs/build-support qui nomment maven-lockfile ou lockfile.json : $(grep -rl -E 'maven-lockfile|lockfile\.json' "$S/pkgs/by-name/ma/maven" "$S/pkgs/build-support" 2> /dev/null | wc -l)"

echo "## 4. branche Nix : surcouche Go de B18"
git show "$N:poc/benchmarks/nix/b18/flake.nix" | grep -n -E 'go_1_26|1\.26\.1[01]|overlay|final: prev|GO-2026|CVE-|sha256 =|hash =' | cut -c1-170 | head -14 | sed 's/^/     /'
echo "  nixos-26.05 épinglé : Go de nixpkgs = $(grep -n -E 'version = "1\.26\.[0-9]+"' "$S/pkgs/development/compilers/go/1.26.nix" 2> /dev/null | head -1 || echo 'fichier non trouvé')"

echo "## 5. récupérateurs à empreinte unique (outputHash dans la dérivation qui télécharge)"
for f in pkgs/build-support/go/module.nix pkgs/build-support/node/build-npm-package/default.nix pkgs/build-support/node/fetch-pnpm-deps/default.nix \
         pkgs/build-support/node/fetch-yarn-deps/default.nix pkgs/by-name/ya/yarn-berry/fetcher/fetch-yarn-berry-deps.nix \
         pkgs/build-support/rust/fetch-cargo-vendor.nix pkgs/by-name/ma/maven/build-maven-package.nix; do
  echo "     $f : $(grep -n -E 'outputHash = |npmDepsHash \?|hash = npmDepsHash' "$S/$f" | cut -c1-80 | tr '\n' ' ')"
done
echo "## fin : $(date -u +%FT%TZ)"
