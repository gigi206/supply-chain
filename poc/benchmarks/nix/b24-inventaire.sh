#!/usr/bin/env bash
# Jalon B24 (27/11/2026) : inventaire à sec de l'interface de traefik compilée par Nix. Rien n'est construit : lectures,
# évaluations, mesures --dry-run dans un store de banc neuf (seul substitut cache-openbao), sources téléchargées par
# nix flake prefetch. Banc ~/.cache/supply-chain-poc/nix-b24, effacé à la fin. Prédictions : resultats/b24-predictions.md.
# Usage (racine du dépôt) : poc/benchmarks/nix/b24-inventaire.sh > poc/benchmarks/nix/resultats/b24-inventaire.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
cd "$ICI" || exit 1
W=$HOME/.cache/supply-chain-poc/nix-b24
GIT=$HOME/.cache/supply-chain-poc/nix-b21/racine$(nix eval --raw ./b21#traefik.src.outPath)
CACHE=$HOME/.cache/supply-chain-poc/nix-cache/cache-openbao
PUB=$(cat cache/cle-publique-openbao.txt)
L=./b24#legacyPackages.x86_64-linux.pkgs
echo "début : $(date -u +%FT%TZ) ; b24-inventaire.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)… ; b24-fermeture.py $(sha256sum < b24-fermeture.py | cut -c1-16)… ; $(nix --version)"
[ -e "$W" ] && { echo "KO   $W existe déjà : rien n'est lancé"; exit 1; }
mkdir -p "$W"
export XDG_CACHE_HOME=$W/xdg

echo "## V1 : fermeture de vite build dans webui/yarn.lock"
python3 -I b24-fermeture.py "$GIT/webui" | sed 's/^/     /'

a_sec() { # $1 nom, $2 attribut : mesure à sec dans un store neuf
  local r=$W/racine-$1
  nix build --dry-run --store "local?root=$r" --option substituters "file://$CACHE" --option trusted-public-keys "$PUB" \
    --option sandbox true "$2" > "$W/$1.dry" 2>&1
  echo "     $1 : code $? ; $(grep -E 'will be (built|fetched)' "$W/$1.dry" | sed 's/:$//' | paste -sd';' -)"
}
motif_t14='rust|cargo|bootstrap-tools|busybox|linux-amd64'
fermeture() { # $1 nom, $2 attribut : noms de la fermeture des dérivations
  local d; d=$(nix eval --raw "$2.drvPath")
  nix-store -qR "$d" > "$W/$1.ferm"
  echo "     $1 : $(wc -l < "$W/$1.ferm") chemins ; motif T14 : $(sed 's|/nix/store/[a-z0-9]*-||' "$W/$1.ferm" | grep -c -i -E "$motif_t14" || true) ; hex0-seed : $(grep -c -- '-hex0-seed' "$W/$1.ferm" || true)"
}

echo "## V2 : Node $(nix eval --raw $L.nodejs_24.version)"
a_sec node "$L.nodejs_24"
grep -A60 'will be built' "$W/node.dry" | grep '\.drv' | sed 's|.*/nix/store/[a-z0-9]*-||' | paste -sd' ' - | sed 's/^/       à construire : /' | cut -c1-1500
fermeture node "$L.nodejs_24"
sed 's|/nix/store/[a-z0-9]*-||' "$W/node.ferm" | grep -i -E "$motif_t14" | sort -u | head -10 | sed 's/^/       motif : /'

echo "## V3 : rustc $(nix eval --raw $L.rustc.version)"
fermeture rustc "$L.rustc"
sed 's|/nix/store/[a-z0-9]*-||' "$W/rustc.ferm" | grep -i -E 'bootstrap|x86_64-unknown-linux-gnu|rust-.*-bin|binary' | sort -u | head -12 | sed 's/^/       graine ? /'
B=$(grep -E 'rustc-.*x86_64-unknown-linux-gnu.*\.drv$' "$W/rustc.ferm" | head -1)
[ -n "$B" ] && echo "       URL de la graine : $(nix derivation show "$B" 2>/dev/null | jq -r '.[].env.urls // .[].env.url // empty' | head -1)"
a_sec rustc "$L.rustc"

echo "## V7 : esbuild $(nix eval --raw $L.esbuild.version)"
a_sec esbuild "$L.esbuild"
grep -A20 'will be built' "$W/esbuild.dry" | grep '\.drv' | sed 's|.*/nix/store/[a-z0-9]*-||' | paste -sd' ' - | sed 's/^/       à construire : /'
fermeture esbuild "$L.esbuild"

echo "## Récupérateur de yarn-berry"
NP=$(nix eval --raw --impure --expr "(builtins.getFlake (toString ./b24)).inputs.nixpkgs.outPath")
echo "     yarn-berry-fetcher : $(grep -c 'rustPlatform.buildRustPackage' "$NP/pkgs/by-name/ya/yarn-berry/fetcher/yarn-berry-fetcher.nix") rustPlatform.buildRustPackage ; yarn-berry $(nix eval --raw $L.yarn-berry.version)"

src() { nix flake prefetch --json "$1" 2>/dev/null | jq -r .storePath; }
echo "## V4 : mrustc"
for ref in v0.12.0 a822472b9ee744e58d8b1a79bdd8080f7a7b008f; do
  P=$(src "github:thepowersgang/mrustc/$ref")
  echo "     mrustc $ref : $P"
  echo "       correctifs rustc-*-src.patch : $(cd "$P" && ls rustc-*-src.patch 2>/dev/null | paste -sd' ' -)"
  echo "       RUSTC_VERSION par défaut : $(grep -h -m1 -E '^RUSTC_VERSION_DEF|^RUSTC_VERSION \?=' "$P/minicargo.mk" "$P/Makefile" 2>/dev/null | paste -sd';' -)"
done

echo "## V5 : exigences de Rust"
for ref in github:rolldown/rolldown/v1.2.6 github:parcel-bundler/lightningcss/v1.33.0; do
  P=$(src "$ref")
  echo "     $ref : $P"
  [ -n "$P" ] || continue
  echo "       rust-version : $(grep -h -E '^\s*rust-version' "$P/Cargo.toml" | paste -sd';' -)"
  for t in rust-toolchain rust-toolchain.toml; do [ -f "$P/$t" ] && echo "       $t : $(tr '\n' ' ' < "$P/$t" | cut -c1-200)"; done
  echo "       nightly cité dans Cargo.toml ou la CI : $(grep -rl -E 'nightly' "$P/Cargo.toml" "$P/.github/workflows" 2>/dev/null | wc -l) fichiers"
done

echo "## Nettoyage"
chmod -R u+w "$W" 2>/dev/null; rm -rf -- "$W"
echo "     banc restant : $([ -e "$W" ] && echo OUI || echo non)"
echo "fin : $(date -u +%FT%TZ)"
