#!/usr/bin/env bash
# Colonne Nix du tableau des candidats, à sec (« Nix, à sec », 27/11/2026). Lecture seule et hors réseau de la source nixpkgs
# épinglée par le flake.lock de B18 : aucune évaluation Nix, aucun téléchargement, aucune écriture hors du journal.
#   0. intégrité : nix-store --verify-path, narHash du store comparé à celui du flake.lock ;
#   1. par type : fichier du constructeur, sha256 du fichier, lignes clés (grep -n) pour les critères a à d du README ;
#   2. licences (nixpkgs, Nix) et générateurs de SBOM présents.
set -uo pipefail
S=/nix/store/s9ai2k29jw25mk3xnbvl0j233ybc9rrm-source
NAR_LOCK='sha256-s/0jq8usZtLVOolYBwmyUmd3JsfAu7w3FU+a0dgMqSY='
REV=0dc498bfe49baeb18b0f9891e800b53bb2603193
echo "## début : $(date -u +%FT%TZ)"
echo "## 0. intégrité de $S (révision $REV)"
r=0; nix-store --verify-path "$S" < /dev/null 2>&1 || r=$?
echo "  nix-store --verify-path : code $r"
n=$(nix --extra-experimental-features nix-command path-info --json "$S" < /dev/null 2> /dev/null | jq -r '(if type == "array" then .[0] else .[] end) | .narHash')
echo "  narHash du store : $n ; flake.lock : $NAR_LOCK ; $([ "$n" = "$NAR_LOCK" ] && echo égaux || echo DIFFÉRENTS)"
echo "  .version : $(cat "$S/.version")"
cd "$S" || exit 1

# Mode « extraits » (version 2) : passages entiers, aux lignes repérées par le journal 1, pour rendre les verdicts sur pièce.
ext() {  # ext <fichier> <début> <fin>
  echo "  -- $1, lignes $2 à $3 (sha256 $(sha256sum < "$1" | cut -c1-16))"
  sed -n "$2,$3p" "$1" | cut -c1-180 | awk -v d="$2" '{printf "     %d: %s\n", d + NR - 1, $0}'
}
if [ "${1:-}" = extraits ]; then
  echo "## E1. gomod : dérivation des modules et GOPROXY"
  ext pkgs/build-support/go/module.nix 100 206
  ext pkgs/build-support/go/module.nix 255 270
  echo "## E2. npm"
  ext pkgs/build-support/node/import-npm-lock/default.nix 24 75
  ext pkgs/build-support/node/prefetch-npm-deps/default.nix 50 88
  echo "## E3. pnpm"
  ext pkgs/build-support/node/fetch-pnpm-deps/default.nix 118 140
  ext pkgs/build-support/node/fetch-pnpm-deps/default.nix 195 240
  echo "## E4. yarn 1 et 2+"
  ext pkgs/build-support/node/fetch-yarn-deps/default.nix 128 160
  echo "  -- prefetch-yarn-deps (index.js et common.js) : lignes qui contrôlent une empreinte"
  grep -n -E 'integrity|ssri|sha1|sha512|hash|verify' pkgs/build-support/node/fetch-yarn-deps/index.js pkgs/build-support/node/fetch-yarn-deps/common.js | cut -c1-170 | head -20 | sed 's/^/     /'
  ext pkgs/by-name/ya/yarn-berry/fetcher/fetch-yarn-berry-deps.nix 40 66
  echo "## E5. cargo"
  ext pkgs/build-support/rust/import-cargo-lock.nix 115 135
  ext pkgs/build-support/rust/import-cargo-lock.nix 170 200
  ext pkgs/build-support/rust/fetch-cargo-vendor.nix 60 100
  echo "## E6. bundler"
  ext pkgs/development/ruby-modules/bundled-common/default.nix 30 60
  ext pkgs/development/ruby-modules/bundled-common/default.nix 125 140
  echo "## E7. maven"
  ext pkgs/by-name/ma/maven/build-maven-package.nix 50 126
  echo "## E8. licences, SBOM"
  ext COPYING 1 8
  ext pkgs/by-name/sb/sbomnix/package.nix 70 80
  echo "  fichiers .nix qui nomment bombon : $(grep -rl -i 'bombon' pkgs --include='*.nix' 2> /dev/null | head -5 | tr '\n' ' ')"
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

# Mode « complements » (version 3, après relecture du conseiller) : défaut de buildOffline (Maven), rôle de missingHashes
# (yarn 2+), exigence du gemset (bundler).
if [ "${1:-}" = complements ]; then
  echo "## C1. maven : buildOffline (insensible à la casse)"
  grep -n -i 'buildoffline' pkgs/by-name/ma/maven/build-maven-package.nix | cut -c1-180 | sed 's/^/     /'
  echo "## C2. yarn 2+ : missingHashes"
  grep -n -i 'missingHashes' pkgs/by-name/ya/yarn-berry/fetcher/fetch-yarn-berry-deps.nix pkgs/by-name/ya/yarn-berry/fetcher/default.nix | cut -c1-180 | sed 's/^/     /'
  f=$(grep -rl 'missingHashes' doc 2> /dev/null | head -1)
  echo "  documentation : ${f:-aucun fichier de doc/ ne nomme missingHashes}"
  [ -n "$f" ] && grep -n -i -B1 -A3 'missingHashes' "$f" | cut -c1-200 | head -30 | sed 's/^/     /'
  echo "## C3. bundler : bundlerFiles (functions.nix)"
  F=pkgs/development/ruby-modules/bundled-common/functions.nix
  a=$(grep -n 'bundlerFiles =' "$F" | head -1 | cut -d: -f1)
  echo "  -- $F ($(wc -l < "$F") lignes, sha256 $(sha256sum < "$F" | cut -c1-16)), bundlerFiles à la ligne ${a:-?}"
  [ -n "$a" ] && sed -n "${a},$((a + 40))p" "$F" | cut -c1-180 | awk -v d="$a" '{printf "     %d: %s\n", d + NR - 1, $0}'
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

voir() {  # voir <fichier> <motif> [max] : sha256 court, nombre de lignes, lignes qui portent le motif
  local f=$1 m=$2 k=${3:-30}
  [ -f "$f" ] || { echo "  -- $f : ABSENT"; return; }
  echo "  -- $f ($(wc -l < "$f") lignes, sha256 $(sha256sum < "$f" | cut -c1-16))"
  grep -n -E "$m" "$f" | cut -c1-200 | head -"$k" | sed 's/^/     /'
}

echo "## 1. gomod"
voir pkgs/build-support/go/module.nix 'vendorHash|proxyVendor|modBuildPhase|modInstallPhase|go mod (download|vendor)|outputHash|preBuild|postPatch|preConfigure|overrideModAttrs|GOPROXY|GOFLAGS|GOINSECURE|impureEnvVars|runHook' 60
echo "## 1. npm"
voir pkgs/build-support/node/import-npm-lock/default.nix 'fetchurl|fetchTarball|fetchGit|integrity|hash|resolved|fromJSON|package-lock|npmRoot|builtins\.path|lockfileVersion' 40
voir pkgs/build-support/node/prefetch-npm-deps/default.nix 'outputHash|npmDepsHash|hash|prefetch-npm-deps|package-lock|forceGitDeps|forceEmptyCache|fetcherVersion' 30
voir pkgs/build-support/node/build-npm-package/default.nix 'npmDeps|npmDepsHash|fetchNpmDeps|importNpmLock|npmFlags|--ignore-scripts|dontNpmInstall' 20
echo "## 1. pnpm"
voir pkgs/build-support/node/fetch-pnpm-deps/default.nix 'outputHash|hash|pnpm (install|fetch|config)|frozen-lockfile|ignore-scripts|npmrc|fetcherVersion|pnpmWorkspaces|registry|prePnpmInstall|lockfile|sqlite|store' 50
echo "## 1. yarn 1"
voir pkgs/build-support/node/fetch-yarn-deps/default.nix 'outputHash|hash|yarnLock|prefetch-yarn-deps|fixup|fetchYarnDeps|src' 30
echo "## 1. yarn 2+"
voir pkgs/by-name/ya/yarn-berry/fetcher/fetch-yarn-berry-deps.nix 'outputHash|hash|missingHashes|yarnLock|yarn-berry-fetcher|lockfile|src' 30
voir pkgs/by-name/ya/yarn-berry/fetcher/yarn-berry-fetcher.nix 'src|rev|hash|version|cargo' 12
echo "## 1. cargo"
voir pkgs/build-support/rust/import-cargo-lock.nix 'lockFile|lockFileContents|checksum|fetchurl|fetchgit|outputHashes|allowBuiltinFetchGit|registry|sha256' 40
voir pkgs/build-support/rust/fetch-cargo-vendor.nix 'outputHash|hash|fetch-cargo-vendor-util|Cargo\.lock|cargo |create-vendor|staging' 30
voir pkgs/build-support/rust/fetch-cargo-vendor-util.py 'checksum|subprocess|run\(|cargo|sha256|Cargo\.lock|def ' 40
echo "## 1. pip et uv (lecteurs de verrou de projet dans les aides Python et le build-support)"
grep -rl -E 'uv\.lock|pylock\.toml|requirements\.txt' pkgs/build-support pkgs/development/interpreters/python lib 2> /dev/null | head -10 | sed 's/^/  nomme un verrou Python : /'
echo "  fichiers « uv2nix », « poetry2nix », « pyproject-nix » sous pkgs : $(grep -rl -E 'uv2nix|poetry2nix|pyproject-nix' pkgs --include='*.nix' 2> /dev/null | wc -l)"
grep -rl -E 'uv2nix|poetry2nix|pyproject-nix' pkgs --include='*.nix' 2> /dev/null | head -6 | sed 's/^/     /'
voir pkgs/development/interpreters/python/fetchers.nix 'fetchPypi|hash|sha256|url' 10
echo "## 1. bundler"
voir pkgs/development/ruby-modules/bundler-env/default.nix 'gemset|gemdir|lockfile|gemfile|Gemfile\.lock|bundix|sha256|hash' 30
voir pkgs/development/ruby-modules/bundled-common/default.nix 'gemset|lockfile|Gemfile\.lock|bundix|fetchurl|sha256|source' 25
echo "## 1. maven"
voir pkgs/by-name/ma/maven/build-maven-package.nix 'mvnHash|outputHash|go-offline|mvnFetchExtraArgs|mvnDepsParameters|mvn |manualMvnArtifacts|-Dmaven|offline|settings' 40
echo "## 1. generic"
voir pkgs/build-support/fetchurl/default.nix 'outputHash|outputHashAlgo|hash ?|sha256 ?|sri' 15
echo "## 2. licences et SBOM"
echo "  COPYING de nixpkgs : $(head -1 COPYING)"
grep -n -E 'license' pkgs/tools/package-management/nix/common-meson.nix pkgs/tools/package-management/nix/default.nix 2> /dev/null | head -4 | cut -c1-160 | sed 's/^/  /'
voir pkgs/by-name/sb/sbomnix/package.nix 'version|license|description|homepage' 10
echo "  bombon : $([ -e pkgs/by-name/bo/bombon ] && echo présent || echo absent de pkgs/by-name)"
echo "## fin : $(date -u +%FT%TZ)"
