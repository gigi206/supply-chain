#!/usr/bin/env bash
# Relevé à sec (30/11/2026) : CycloneDX et Nix pour les types sans témoin (npm, pnpm, yarn 1, cargo, pip, x-uv, bundler,
# x-maven, generic). Lecture seule : rien n'est installé, construit ni copié du cache binaire.
#   1. nixpkgs 9de57ddb (flake de ~/test2), déjà dans le store : récupérateurs depuis le verrou, générateurs empaquetés ;
#   2. sources amont des générateurs, lues par gh à l'étiquette dite (métadonnées et fichiers publics), gardées avec leur
#      sha256 dans ~/.cache/supply-chain-argo-l3/cdx-types/amont ; seuls des extraits numérotés sont écrits ici ;
#   3. modèle de SBOM de la copie de Hermeto 0.64.0 (archive contrôlée par corpus.py) ;
#   4. ~/test2 : fichiers modifiés depuis le début de la lecture du 30/11 (19:57:00 UTC), compte et noms seulement.
set -uo pipefail
export LC_ALL=C
NP=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
NPREV=9de57ddbd4f8f6001f08020a2db0187e2e499888
C=$HOME/.cache/supply-chain-argo-l3/cdx-types/amont
H=$HOME/.cache/supply-chain-argo-l3/hermeto/src
mkdir -p "$C"

lire() { # dépôt étiquette chemin : copie locale du fichier amont, lue une fois
  local f="$C/${1//\//_}@$2/$3"
  if [ ! -s "$f" ]; then
    mkdir -p "$(dirname "$f")"
    timeout 60 gh api -H 'Accept: application/vnd.github.raw' "repos/$1/contents/$3?ref=$2" < /dev/null > "$f" 2> /dev/null \
      || { echo "    ÉCHEC de lecture : $1@$2:$3"; rm -f "$f"; return 1; }
  fi
  echo "    -- $1@$2:$3 ($(wc -l < "$f") lignes, sha256 $(sha256sum "$f" | cut -c1-16))"
}
ext() { # dépôt étiquette chemin motif [max] : lignes numérotées qui portent le motif
  # (journal 2 : les lignes de l'en-tête de licence Apache sont écartées ; au journal 1, elles masquaient d'autres lignes)
  lire "$1" "$2" "$3" || return 0
  grep -n -i -E "$4" "$C/${1//\//_}@$2/$3" \
    | grep -v -E 'Licensed under the Apache|you may not use this file|You may obtain a copy|apache\.org/licenses|distributed under the License|See the License for|limitations under the License|SPDX-License-Identifier|shield_license|license_file\]|^[0-9]+:\[License\]' \
    | head -n "${5:-12}" | cut -c1-230 | sed 's/^/       /'
}
plage() { # dépôt étiquette chemin début fin : lignes numérotées d'une plage (journal 2)
  lire "$1" "$2" "$3" || return 0
  sed -n "$4,$5{=;p}" "$C/${1//\//_}@$2/$3" | paste -d: - - | cut -c1-230 | sed 's/^/       /'
}
nxplage() { # chemin-nixpkgs début fin (journal 2)
  echo "    -- nixpkgs:$1, l. $2 à $3"
  sed -n "$2,$3{=;p}" "$NP/$1" | paste -d: - - | cut -c1-230 | sed 's/^/       /'
}
nx() { # chemin-nixpkgs motif [max]
  echo "    -- nixpkgs:$1"
  [ -e "$NP/$1" ] || { echo "       ABSENT"; return 0; }
  grep -n -E "$2" "$NP/$1" | head -n "${3:-12}" | cut -c1-230 | sed 's/^/       /'
}

echo "## début : $(date -u +%FT%TZ)"
echo "## 0. nixpkgs du flake du propriétaire"
echo "  flake.lock : $(jq -r '.nodes.nixpkgs.locked | "\(.rev) \(.narHash)"' "$HOME/test2/nix-build/flake.lock")"
echo "  attendu : $NPREV ; source : $NP"
echo "  .version : $(cat "$NP/.version" 2> /dev/null)"

echo "## 1. générateurs empaquetés dans nixpkgs (pkgs/by-name)"
echo "  noms contenant cyclonedx, cdx ou sbom :"
ls -d "$NP"/pkgs/by-name/*/* | sed "s|$NP/||" | grep -i -E 'cyclonedx|cdx|sbom' | sed 's/^/    /'
for p in ca/cargo-cyclonedx cd/cdxgen cy/cyclonedx-cli cy/cyclonedx-gomod cy/cyclonedx-python sb/sbomnix; do
  nx "pkgs/by-name/$p/package.nix" '^\s*(version|tag|rev) = |owner = |repo = ' 5
done
echo "  générateurs npm, yarn et ruby de CycloneDX dans nixpkgs (tout fichier .nix, .json, Gemfile) :"
grep -rl -i -E 'cyclonedx-npm|cyclonedx-node|yarn-plugin-cyclonedx|cyclonedx-ruby|cyclonedx-maven' "$NP/pkgs" \
  --include='*.nix' --include='*.json' --include='Gemfile*' 2> /dev/null | sed "s|$NP/||;s/^/    /" | head
echo "    (fin de liste)"

echo "## 2. récupérateurs depuis le verrou, nixpkgs $NPREV"
echo "  # npm"
ls "$NP/pkgs/build-support/node/import-npm-lock" | sed 's/^/    fichier : /'
nx pkgs/build-support/node/import-npm-lock/default.nix 'integrity|fetchurl|fetchTarball|fetchGit|builtins\.fetch|hash' 20
nx pkgs/build-support/node/prefetch-npm-deps/default.nix 'outputHash|npmDepsHash|hash ?|fetchNpmDeps' 8
echo "  # pnpm"
nx pkgs/build-support/node/fetch-pnpm-deps/default.nix 'pnpm install|frozen|ignore-scripts|outputHash|fetcherVersion|registry|hash' 20
echo "  # yarn 1"
ls "$NP/pkgs/build-support/node/fetch-yarn-deps" | sed 's/^/    fichier : /'
nx pkgs/build-support/node/fetch-yarn-deps/default.nix 'outputHash|yarnHash|hash ?|fetchYarnDeps =' 12
nx pkgs/build-support/node/fetch-yarn-deps/index.js 'integrity|warn|sha1|sha512|hash' 15
echo "  # cargo"
nx pkgs/build-support/rust/import-cargo-lock.nix 'checksum|sha256|fetchurl|throw|outputHashes' 20
nx pkgs/build-support/rust/fetch-cargo-vendor.nix 'outputHash|hash' 8
echo "  # pip et x-uv : lecteurs de verrous Python"
grep -rn --include='*.nix' -E 'uv\.lock|poetry\.lock|pylock\.toml|requirements\.txt' "$NP/pkgs/build-support" \
  "$NP/pkgs/development/interpreters/python" "$NP/pkgs/top-level" 2> /dev/null | sed "s|$NP/||" | cut -c1-200 | head -10 | sed 's/^/    /'
echo "    (fin de la recherche uv.lock, poetry.lock, pylock.toml, requirements.txt)"
grep -n -E 'uv2nix|poetry2nix|pyproject-nix|pip2nix|mach-nix|dream2nix' "$NP/pkgs/top-level/aliases.nix" \
  "$NP/pkgs/top-level/all-packages.nix" "$NP/pkgs/top-level/python-aliases.nix" 2> /dev/null | sed "s|$NP/||" | cut -c1-220 | head -10 | sed 's/^/    /'
echo "    (fin de la recherche uv2nix, poetry2nix, pyproject-nix, pip2nix, mach-nix, dream2nix)"
echo "  # bundler"
nx pkgs/development/ruby-modules/bundled-common/default.nix 'gemset|Gemfile\.lock|lockfile|gemdir' 20
nx pkgs/development/ruby-modules/bundler-env/default.nix 'gemset|Gemfile\.lock|lockfile|gemdir' 12
echo "  # x-maven"
nx pkgs/by-name/ma/maven/build-maven-package.nix 'buildOffline|mvnHash|outputHash|mvn |go-offline|mvnGoal|mvnOffline' 30
echo "  # generic"
nx pkgs/build-support/fetchurl/default.nix 'outputHash =|outputHashAlgo =|^\s*hash \?|^\s*sha256 \?' 8

echo "## 3. générateurs amont, à l'étiquette lue"
echo "  # npm : @cyclonedx/cyclonedx-npm v7.0.1 (dernière publiée)"
ext CycloneDX/cyclonedx-node-npm v7.0.1 README.md 'package-lock-only|node_modules|npm ls|requires|pnpm|yarn|licen|hash|integrity' 30
ext CycloneDX/cyclonedx-node-npm v7.0.1 src/npmRunner.ts "'ls'|--long|--all|--json|package-lock-only|spawn|execFile|npm_execpath|npm-cli" 20
ext CycloneDX/cyclonedx-node-npm v7.0.1 src/builders.ts 'licen|integrity|hash|dependencies|packageLockOnly|package-lock-only|node_modules' 40
ext CycloneDX/cyclonedx-node-npm v7.0.1 src/cli.ts "new Option\(|\.option\(|'--" 40
echo "  # pnpm, yarn 1 et autres : cdxgen v13.7.0 (version de nixpkgs)"
ext CycloneDX/cdxgen v13.7.0 docs/PROJECT_TYPES.md 'pnpm|yarn|npm|cargo|rust|pip|poetry|\buv\b|ruby|gem|maven|java' 40
ext CycloneDX/cdxgen v13.7.0 docs/ENV.md 'FETCH_LICENSE|LICENSE|INSTALL|NETWORK|OFFLINE|SAFE|RESOLVE' 30
ext CycloneDX/cdxgen v13.7.0 docs/CLI.md 'install|lifecycle|offline|safe|required-only|evidence' 25
echo "  # yarn : plugin CycloneDX v3.4.0 (celui du témoin)"
ext CycloneDX/cyclonedx-node-yarn v3.4.0 package.json '"engines"|"yarn"|@yarnpkg/(core|cli)|"node"' 15
ext CycloneDX/cyclonedx-node-yarn v3.4.0 README.md 'yarn (berry|classic|v?[1-4])|yarn@|requires|support|compatib|licen' 20
echo "  # cargo : cargo-cyclonedx 0.5.10 (version de nixpkgs, dernière publiée)"
ext CycloneDX/cyclonedx-rust-cargo cargo-cyclonedx-0.5.10 cargo-cyclonedx/README.md 'offline|cargo metadata|licen|hash|checksum|requires|network|--' 30
ext CycloneDX/cyclonedx-rust-cargo cargo-cyclonedx-0.5.10 cargo-cyclonedx/src/generator.rs 'MetadataCommand|other_options|offline|checksum|licen|Hash|fn create_dependencies|dependencies' 40
ext CycloneDX/cyclonedx-rust-cargo cargo-cyclonedx-0.5.10 cargo-cyclonedx/src/cli.rs 'offline|locked|frozen|manifest|features|target' 20
echo "  # pip : cyclonedx-py 7.6.0 (version de nixpkgs ; 9.0.1 publiée le 30/11)"
ext CycloneDX/cyclonedx-python v7.6.0 docs/usage.rst 'cyclonedx-py (environment|requirements|poetry|pipenv)|hash|licen|depend|\buv\b|network|PyPI|index' 40
ext CycloneDX/cyclonedx-python v7.6.0 cyclonedx_py/_internal/requirements.py 'hash|licen|depend|index|url' 20
ext CycloneDX/cyclonedx-python v7.6.0 cyclonedx_py/_internal/environment.py 'licen|requires|depend|hash|subprocess|python_exe|pip' 30
echo "  # x-uv : modes de cyclonedx-py à 7.6.0 et 9.0.1, puis uv 0.13.9 (version de nixpkgs)"
ext CycloneDX/cyclonedx-python v7.6.0 README.md '\buv\b|uv\.lock|poetry|pipenv|requirements|environment' 15
ext CycloneDX/cyclonedx-python v9.0.1 README.md '\buv\b|uv\.lock|poetry|pipenv|requirements|environment' 15
echo "    fichiers d'uv 0.13.9 dont le chemin contient cyclonedx :"
timeout 90 gh api "repos/astral-sh/uv/git/trees/0.13.9?recursive=1" < /dev/null 2> /dev/null \
  | jq -r '.tree[] | select(.type=="blob") | .path' | grep -i cyclonedx | head -10 | sed 's/^/       /'
ext astral-sh/uv 0.13.9 docs/reference/cli.md 'cyclonedx' 12
echo "  # bundler : cyclonedx-ruby v1.1.0 (dernière publiée ; étiquette v1.2.0 sans publication)"
ext CycloneDX/cyclonedx-ruby-gem v1.1.0 README.md 'rubygems|network|internet|licen|hash|Gemfile\.lock|offline|depend' 25
ext CycloneDX/cyclonedx-ruby-gem v1.1.0 lib/bom_builder.rb 'Gems\.|rubygems|http|licen|hash|sha|depend|Gemfile\.lock|Bundler' 40
ext CycloneDX/cyclonedx-ruby-gem v1.1.0 lib/bom_helpers.rb 'Gems\.|rubygems|http|licen|hash|sha|depend' 25
echo "  # x-maven : cyclonedx-maven-plugin 2.9.3 (dernière publiée)"
ext CycloneDX/cyclonedx-maven-plugin cyclonedx-maven-plugin-2.9.3 README.md 'includeLicenseText|hash|offline|dependencies|makeBom|makeAggregateBom|includeTestScope|skipNotDeployed|license' 30
ext CycloneDX/cyclonedx-maven-plugin cyclonedx-maven-plugin-2.9.3 src/main/java/org/cyclonedx/maven/BaseCycloneDxMojo.java 'hash|Dependency\b|dependencies|licen|offline' 25
ext CycloneDX/cyclonedx-maven-plugin cyclonedx-maven-plugin-2.9.3 src/main/java/org/cyclonedx/maven/DefaultModelConverter.java 'licen|hash|calculateHashes|getLicenses' 20
echo "  # sbomnix 1.10.0 (celui des essais) : forme des PURL"
for f in src/sbomnix/components.py src/sbomnix/cdx.py src/sbomnix/derivation.py src/sbomnix/builder.py; do
  ext tiiuae/sbomnix v1.10.0 "$f" 'purl|pkg:' 12
done

echo "## 4. modèle de SBOM de Hermeto 0.64.0 (copie contrôlée)"
echo "  version : $(grep -m1 -E '^version|^__version__' "$H/pyproject.toml" "$H/hermeto/__init__.py" 2> /dev/null)"
grep -n -E '^class |licen|depend|purl|properties|hashes|^\s+[a-z_]+: ' "$H/hermeto/core/models/sbom.py" | cut -c1-200 | head -70 | sed 's/^/    /'
echo "  occurrences de « licen » et « dependencies » dans tout hermeto/ (fichiers .py) :"
grep -rn -i -E 'licen[sc]e|\bdependencies\b|dependsOn' "$H/hermeto" --include='*.py' | grep -i -E 'sbom|cyclone|spdx|component' | cut -c1-200 | head -20 | sed "s|$H/||;s/^/    /"
echo "    (fin)"

echo "## 5. ~/test2 non modifié depuis 2026-11-30T19:57:00Z"
# Journal 1 : compte sans exclusion, 437 entrées, toutes sous .bazel-cache. Bazel y date ses fichiers dans le futur (2036) ;
# le relevé test2 (section 10) écarte ce dossier. Journal 2 : même exclusion, plus les dates de naissance du dossier écarté.
echo "  entrées modifiées hors .bazel-cache : $(find "$HOME/test2" -xdev -newermt '2026-11-30 19:57:00 UTC' -not -path '*/.bazel-cache/*' -print 2> /dev/null | wc -l)"
echo "  sous .bazel-cache : $(find "$HOME/test2/.bazel-cache" -xdev -newermt '2026-11-30 19:57:00 UTC' -print 2> /dev/null | wc -l) entrées à date récente ou future ; parmi elles, mtime après 2027 : $(find "$HOME/test2/.bazel-cache" -xdev -newermt '2027-01-01' -print 2> /dev/null | wc -l)"
echo "  .bazel-cache, naissances : plus ancienne $(find "$HOME/test2/.bazel-cache" -xdev -printf '%B@\n' 2> /dev/null | sort -n | head -1 | cut -d. -f1 | xargs -I{} date -u -d @{} +%FT%TZ), plus récente $(find "$HOME/test2/.bazel-cache" -xdev -printf '%B@\n' 2> /dev/null | sort -n | tail -1 | cut -d. -f1 | xargs -I{} date -u -d @{} +%FT%TZ)"

echo "## 6. compléments (journal 2) : plages lues autour des lignes du journal 1"
echo "  # dépôt de cdxgen : nom complet servi par l'API pour CycloneDX/cdxgen"
echo "    $(timeout 30 gh api repos/CycloneDX/cdxgen < /dev/null 2> /dev/null | jq -r '"full_name \(.full_name) ; owner \(.owner.login)"')"
echo "  # npm, cyclonedx-npm v7.0.1 : empreintes, licences, mode verrou seul, appel de npm"
plage CycloneDX/cyclonedx-node-npm v7.0.1 src/builders.ts 126 142
plage CycloneDX/cyclonedx-node-npm v7.0.1 src/builders.ts 240 262
plage CycloneDX/cyclonedx-node-npm v7.0.1 src/builders.ts 396 445
plage CycloneDX/cyclonedx-node-npm v7.0.1 src/npmRunner.ts 120 160
echo "  # cdxgen v13.7.0 : installation des dépendances et licences"
ext CycloneDX/cdxgen v13.7.0 docs/CLI.md 'install-deps|--no-install|INSTALL_DEPS|required-only|lifecycle' 15
ext CycloneDX/cdxgen v13.7.0 docs/ENV.md 'INSTALL_DEPS|NPM_INSTALL|PNPM|YARN|NODE_NO|CDXGEN_SECURE|SECURE_MODE' 15
ext CycloneDX/cdxgen v13.7.0 docs/PROJECT_TYPES.md '^\| *(Node|Python|Rust|Ruby|Java \(Default)|\[1\]|\[2\]|\[4\]|\[5\]|\[6\]|\[7\]|\[8\]|\[9\]|\[10\]' 25
echo "  # cargo-cyclonedx 0.5.10 : appel de cargo metadata, empreintes"
for f in cargo-cyclonedx/src/main.rs cargo-cyclonedx/src/lib.rs; do
  ext CycloneDX/cyclonedx-rust-cargo cargo-cyclonedx-0.5.10 "$f" 'MetadataCommand|other_options|offline|locked|frozen|cargo_metadata::|exec\(' 15
done
plage CycloneDX/cyclonedx-rust-cargo cargo-cyclonedx-0.5.10 cargo-cyclonedx/src/generator.rs 138 152
ext CycloneDX/cyclonedx-rust-cargo cargo-cyclonedx-0.5.10 cargo-cyclonedx/src/generator.rs 'fn get_hashes|fn package_hashes|Sha256|HashAlgorithm' 10
echo "  # cyclonedx-py 7.6.0 : empreintes de requirements, interpréteur lancé par environment, dépendances"
ext CycloneDX/cyclonedx-python v7.6.0 cyclonedx_py/_internal/requirements.py 'hashes|hash_|licen|dependenc' 15
ext CycloneDX/cyclonedx-python v7.6.0 cyclonedx_py/_internal/environment.py 'run\(|requires|dependenc|hashes' 20
echo "  # x-uv, uv 0.13.9 : export CycloneDX"
ext astral-sh/uv 0.13.9 crates/uv-lock/src/lock/export/cyclonedx_json.rs 'licen|hash|dependenc|preview|fn from_lock|spec_version|SpecVersion' 30
ext astral-sh/uv 0.13.9 crates/uv-cli/src/lib.rs 'cyclonedx|CycloneDX' 10
ext astral-sh/uv 0.13.9 crates/uv/src/commands/project/export.rs 'cyclonedx|CycloneDX|preview|PreviewFeature' 15
echo "  # bundler, cyclonedx-ruby v1.1.0 : origine des licences et empreintes, format écrit"
plage CycloneDX/cyclonedx-ruby-gem v1.1.0 lib/bom_builder.rb 100 145
plage CycloneDX/cyclonedx-ruby-gem v1.1.0 lib/bom_helpers.rb 40 53
ext CycloneDX/cyclonedx-ruby-gem v1.1.0 lib/bom_builder.rb 'json|xml|spec|format' 12
echo "  # x-maven, cyclonedx-maven-plugin 2.9.3 : arêtes"
ext CycloneDX/cyclonedx-maven-plugin cyclonedx-maven-plugin-2.9.3 src/main/java/org/cyclonedx/maven/DefaultProjectDependenciesConverter.java 'dependsOn|addDependency|DependencyNode|resolve|getFile' 15
echo "  # sbomnix 1.10.0 : PURL heuristique ou PURL des métadonnées"
plage tiiuae/sbomnix v1.10.0 src/sbomnix/derivation.py 320 335
plage tiiuae/sbomnix v1.10.0 src/sbomnix/derivation.py 370 440
ext tiiuae/sbomnix v1.10.0 src/sbomnix/derivation.py 'def nix_purl|pkg:nix|pkg:' 8
echo "    nixpkgs : « identifiers » dans fetchurl, import-npm-lock, import-cargo-lock, check-meta, lib/meta :"
grep -n -E 'identifiers|purl' "$NP/pkgs/build-support/fetchurl/default.nix" "$NP/pkgs/build-support/node/import-npm-lock/default.nix" \
  "$NP/pkgs/build-support/rust/import-cargo-lock.nix" "$NP/pkgs/stdenv/generic/check-meta.nix" "$NP/lib/meta.nix" 2> /dev/null \
  | sed "s|$NP/||" | cut -c1-200 | head -20 | sed 's/^/       /'
echo "       (fin)"
echo "  # nixpkgs : import-npm-lock sans integrity, fetch-yarn-deps avec integrity, bundlerEnv et gemset.nix"
nxplage pkgs/build-support/node/import-npm-lock/default.nix 40 80
nxplage pkgs/build-support/node/fetch-yarn-deps/index.js 118 142
nx pkgs/development/ruby-modules/bundled-common/functions.nix 'gemset\.nix|gemset =|lockfile =|Gemfile' 12
nxplage pkgs/development/ruby-modules/bundled-common/default.nix 40 60
echo "  # Hermeto 0.64.0 : champs du modèle de SBOM, relations SPDX"
echo "    « licen » ou « depend » dans models/sbom.py : $(grep -c -i -E 'licen|depend' "$H/hermeto/core/models/sbom.py") ligne(s)"
grep -n -i -E 'licen|depend' "$H/hermeto/core/models/sbom.py" | cut -c1-200 | sed 's/^/       /'
grep -n -E 'relationship|Relationship' "$H/hermeto/core/models/sbom.py" | cut -c1-200 | head -12 | sed 's/^/       /'
grep -n -E 'model_config|extra=' "$H/hermeto/core/models/sbom.py" | cut -c1-200 | head -8 | sed 's/^/       /'

echo "## 7. compléments (journal 3)"
echo "  # ~/test2/.bazel-cache : naissance par stat (au journal 2, find %B a rendu -1, d'où 1969)"
stat -c '    %n : naissance %w ; mtime %y' "$HOME/test2/.bazel-cache" "$HOME/test2/.bazel-cache/install"
echo "    naissances des 437 entrées, plus ancienne et plus récente (stat %W) :"
find "$HOME/test2/.bazel-cache" -xdev -newermt '2026-11-30 19:57:00 UTC' -print0 2> /dev/null | xargs -0 stat -c '%W' | sort -n | sed -n '1p;$p' \
  | while read -r s; do echo "       $(date -u -d "@$s" +%FT%TZ)"; done
echo "  # npm, cyclonedx-npm v7.0.1 : sort de integrity, composant en mode verrou seul"
plage CycloneDX/cyclonedx-node-npm v7.0.1 src/builders.ts 340 356
plage CycloneDX/cyclonedx-node-npm v7.0.1 src/builders.ts 445 500
for f in src/factories.ts src/_helpers.ts; do
  ext CycloneDX/cyclonedx-node-npm v7.0.1 "$f" 'integrity|hashes|HashAlgorithm|licen' 12
done
echo "  # cargo-cyclonedx 0.5.10 : options de cargo metadata"
plage CycloneDX/cyclonedx-rust-cargo cargo-cyclonedx-0.5.10 cargo-cyclonedx/src/main.rs 160 191
echo "  # cyclonedx-py 7.6.0 : interpréteur lancé par environment"
plage CycloneDX/cyclonedx-python v7.6.0 cyclonedx_py/_internal/environment.py 300 320
echo "  # uv 0.13.9 : préversion, licences, verrou de l'export"
ext astral-sh/uv 0.13.9 crates/uv-lock/src/lock/export/cyclonedx_json.rs 'Preview|preview|warn_user|license' 12
plage astral-sh/uv 0.13.9 crates/uv-cli/src/lib.rs 4480 4500
ext astral-sh/uv 0.13.9 crates/uv-cli/src/lib.rs 'ExportFormat|CycloneDX1_5|cyclonedx1\.5' 10
echo "  # sbomnix 1.10.0 : corps de nix_purl"
plage tiiuae/sbomnix v1.10.0 src/sbomnix/derivation.py 439 452
echo "  # nixpkgs : purlParts posés hors de check-meta (compte de fichiers .nix)"
echo "    $(grep -rl --include='*.nix' 'purlParts' "$NP/pkgs" 2> /dev/null | wc -l) fichiers ; dans build-support : $(grep -rl --include='*.nix' 'purlParts' "$NP/pkgs/build-support" 2> /dev/null | sed "s|$NP/||" | tr '\n' ' ')"

echo "## 8. compléments (journal 4)"
echo "  # npm, cyclonedx-npm v7.0.1 : où va integrity"
plage CycloneDX/cyclonedx-node-npm v7.0.1 src/builders.ts 506 528
echo "  # dépôts de l'organisation CycloneDX dont le nom évoque un écosystème lu ici (noms seulement)"
timeout 60 gh api 'orgs/CycloneDX/repos?per_page=100' --paginate < /dev/null 2> /dev/null | jq -r '.[] | select(.archived|not) | .name' \
  | grep -i -E 'node|npm|pnpm|yarn|bun|js|ruby|gem|python|py|maven|gradle|rust|cargo|php|dotnet|go' | sort | tr '\n' ' ' | fold -w 200 | sed 's/^/    /'
echo
echo "    (dépôts archivés exclus ; nombre de dépôts non archivés : $(timeout 60 gh api 'orgs/CycloneDX/repos?per_page=100' --paginate < /dev/null 2> /dev/null | jq -r '.[] | select(.archived|not) | .name' | wc -l))"
echo "  # uv dans nixpkgs"
nx pkgs/by-name/uv/uv/package.nix '^\s*version = |owner = |repo = ' 4
echo "  # uv 0.13.9 : structure qui porte les empreintes"
plage astral-sh/uv 0.13.9 crates/uv-lock/src/lock/export/cyclonedx_json.rs 84 132
echo "  # sbomnix 1.10.0 : métadonnées activées par défaut ?"
for f in src/sbomnix/main.py src/sbomnix/cli_utils.py src/sbomnix/builder.py; do
  ext tiiuae/sbomnix v1.10.0 "$f" 'include_meta|--meta|no-meta|meta=' 10
done

echo "## 9. compléments (journal 5, erratum sur relecture du conseiller)"
echo "  # dernière publication et étiquettes récentes de chaque dépôt lu (métadonnées publiques)"
for r in CycloneDX/cyclonedx-node-npm cdxgen/cdxgen CycloneDX/cyclonedx-node-yarn CycloneDX/cyclonedx-rust-cargo CycloneDX/cyclonedx-python \
         CycloneDX/cyclonedx-ruby-gem CycloneDX/cyclonedx-maven-plugin CycloneDX/cyclonedx-node-module tiiuae/sbomnix astral-sh/uv; do
  echo "    $r : dernière publiée $(timeout 30 gh api "repos/$r/releases/latest" < /dev/null 2> /dev/null | jq -r '"\(.tag_name) (\(.published_at))"')"
  echo "      étiquettes : $(timeout 30 gh api "repos/$r/tags?per_page=6" < /dev/null 2> /dev/null | jq -r '[.[].name] | join(" ")')"
done
echo "    publications de cyclonedx-rust-cargo nommées cargo-cyclonedx : $(timeout 30 gh api 'repos/CycloneDX/cyclonedx-rust-cargo/releases?per_page=20' < /dev/null 2> /dev/null | jq -r '[.[].tag_name | select(startswith("cargo-cyclonedx"))][0:3] | join(" ")')"
echo "    cyclonedx-ruby-gem, publication de v1.2.0 : $(timeout 30 gh api repos/CycloneDX/cyclonedx-ruby-gem/releases/tags/v1.2.0 < /dev/null 2> /dev/null | jq -r '.tag_name // "aucune"' 2> /dev/null || echo aucune)"
echo "    date du commit de l'étiquette v1.2.0 : $(timeout 30 gh api repos/CycloneDX/cyclonedx-ruby-gem/commits/v1.2.0 < /dev/null 2> /dev/null | jq -r '.commit.committer.date')"
echo "  # cyclonedx-ruby-gem v1.2.0 : mêmes questions qu'à v1.1.0"
timeout 60 gh api "repos/CycloneDX/cyclonedx-ruby-gem/git/trees/v1.2.0?recursive=1" < /dev/null 2> /dev/null \
  | jq -r '.tree[] | select(.type=="blob") | .path' | grep -E '^(README\.md|lib/.*\.rb|exe/.*|bin/.*)$' | sed 's/^/    fichier : /'
ext CycloneDX/cyclonedx-ruby-gem v1.2.0 README.md 'rubygems|network|offline|licen|hash|depend|format|spec|json|xml' 20
for f in $(timeout 60 gh api "repos/CycloneDX/cyclonedx-ruby-gem/git/trees/v1.2.0?recursive=1" < /dev/null 2> /dev/null \
           | jq -r '.tree[] | select(.type=="blob") | .path' | grep -E '^lib/.*\.rb$'); do
  ext CycloneDX/cyclonedx-ruby-gem v1.2.0 "$f" 'rubygems\.org|RestClient|Net::HTTP|https?://|get_gem|next if|dependsOn|dependencies|xmlns|spec_?version|licen|"sha"|hash' 15
done
echo "  # cyclonedx-node-module : ce que dit son README"
ext CycloneDX/cyclonedx-node-module main README.md 'deprecat|archiv|replac|successor|pnpm|yarn|npm|lock' 15
echo "  # comparaison des journaux 3 et 4, sections 0 à 7, lignes d'heure exclues"
F=$(cd "$(dirname "$0")" && pwd)/resultats
if diff <(sed -n '/^## 0\./,/^## fin/p' "$F/cdx-types-releve-3.log" | grep -v -E '^## (début|fin)') \
        <(sed -n '/^## 0\./,/^## 8\./p' "$F/cdx-types-releve-4.log" | grep -v -E '^## (début|fin|8\.)') > /dev/null; then
  echo "    identiques"
else
  echo "    différentes :"; diff <(sed -n '/^## 0\./,/^## fin/p' "$F/cdx-types-releve-3.log" | grep -v -E '^## (début|fin)') \
        <(sed -n '/^## 0\./,/^## 8\./p' "$F/cdx-types-releve-4.log" | grep -v -E '^## (début|fin|8\.)') | head -10 | sed 's/^/      /'
fi
echo "## 10. compléments (journal 6) : âge des étiquettes de cyclonedx-ruby-gem, README de cyclonedx-node-module"
for t in v1.0.1 v1.1.0 v1.2.0 pre_modernize2025; do
  echo "    cyclonedx-ruby-gem $t : commit $(timeout 30 gh api "repos/CycloneDX/cyclonedx-ruby-gem/commits/$t" < /dev/null 2> /dev/null | jq -r '.commit.committer.date') ; publication $(timeout 30 gh api "repos/CycloneDX/cyclonedx-ruby-gem/releases/tags/$t" < /dev/null 2> /dev/null | jq -r '.published_at // "aucune"')"
done
echo "    branche par défaut : $(timeout 30 gh api repos/CycloneDX/cyclonedx-ruby-gem < /dev/null 2> /dev/null | jq -r '.default_branch') ; dernier commit : $(timeout 30 gh api repos/CycloneDX/cyclonedx-ruby-gem/commits?per_page=1 < /dev/null 2> /dev/null | jq -r '.[0].commit.committer.date')"
B=$(timeout 30 gh api repos/CycloneDX/cyclonedx-node-module < /dev/null 2> /dev/null | jq -r '.default_branch')
echo "    cyclonedx-node-module : branche par défaut $B ; description : $(timeout 30 gh api repos/CycloneDX/cyclonedx-node-module < /dev/null 2> /dev/null | jq -r '.description')"
ext CycloneDX/cyclonedx-node-module "$B" README.md 'deprecat|archiv|replac|successor|pnpm|yarn|npm ls|lock|node_modules' 15

echo "## 11. compléments (journal 7) : table des outils de cyclonedx-node-module, pnpm sbom, branche master de cyclonedx-ruby-gem"
plage CycloneDX/cyclonedx-node-module master README.md 10 36
echo "  # pnpm : dernière publication, fichiers dont le chemin contient sbom"
PT=$(timeout 30 gh api repos/pnpm/pnpm/releases/latest < /dev/null 2> /dev/null | jq -r '.tag_name')
echo "    pnpm/pnpm : dernière publiée $PT ($(timeout 30 gh api repos/pnpm/pnpm/releases/latest < /dev/null 2> /dev/null | jq -r '.published_at'))"
timeout 90 gh api "repos/pnpm/pnpm/git/trees/$PT?recursive=1" < /dev/null 2> /dev/null | jq -r '.tree[] | select(.type=="blob") | .path' \
  | grep -i 'sbom' | grep -v -E '/(test|__fixtures__|fixtures)/' | head -25 | sed 's/^/       /'
for f in $(timeout 90 gh api "repos/pnpm/pnpm/git/trees/$PT?recursive=1" < /dev/null 2> /dev/null | jq -r '.tree[] | select(.type=="blob") | .path' \
           | grep -i 'sbom' | grep -v -E '/(test|__fixtures__|fixtures)/' | grep -E '(README\.md|/src/[^/]*\.ts)$' | head -8); do
  ext pnpm/pnpm "$PT" "$f" 'cyclonedx|spdx|licen|dependsOn|dependencies|hash|integrity|lockfile|offline|node_modules|registry|fetch|sbom-format|--' 20
done
echo "    pnpm dans nixpkgs :"
grep -rn -E 'version = "[0-9]+\.[0-9]+\.[0-9]+"' "$NP/pkgs/development/tools/pnpm/default.nix" 2> /dev/null | sed "s|$NP/||" | head -6 | sed 's/^/       /'
echo "  # cyclonedx-ruby-gem, branche master (commits jusqu'au 2026-07-23, non publiée)"
MR=$(timeout 30 gh api repos/CycloneDX/cyclonedx-ruby-gem/commits/master < /dev/null 2> /dev/null | jq -r '.sha')
echo "    master = $MR"
for f in $(timeout 60 gh api "repos/CycloneDX/cyclonedx-ruby-gem/git/trees/$MR?recursive=1" < /dev/null 2> /dev/null \
           | jq -r '.tree[] | select(.type=="blob") | .path' | grep -E '^(README\.md|lib/.*\.rb)$'); do
  ext CycloneDX/cyclonedx-ruby-gem "$MR" "$f" 'rubygems\.org|RestClient|Net::HTTP|https?://rubygems|get_gem|next if|dependsOn|dependencies|xmlns|spec_?version|offline|--' 12
done
echo "## fin : $(date -u +%FT%TZ)"
