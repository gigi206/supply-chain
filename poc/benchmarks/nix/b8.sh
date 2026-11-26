#!/usr/bin/env bash
# NOTE du 27/11/2026 (B14) : la clé secrète poc-nix-cache-1 (cle-cache.sec) a été détruite sur décision du propriétaire
# (« La retirer ») ; ce banc ne se relance plus tel quel. La clé publique reste dans cache/cle-publique.txt.
# Banc B8 de Nix : cache binaire signé (file://, zstd) rempli depuis le store
# vierge de B7, puis substitution dans un second store vierge qui ne fait
# confiance qu'à notre clé. Prédictions : resultats/b8-predictions.md.
# La clé secrète n'est jamais affichée : elle est passée par chemin.
# Usage : poc/benchmarks/nix/b8.sh > poc/benchmarks/nix/resultats/b8.log 2>&1
set -euo pipefail
cd "$(dirname "$0")"
B7="local?root=$HOME/.cache/supply-chain-poc/nix-b7/racine"
C="$HOME/.cache/supply-chain-poc/nix-cache"
CACHE="file://$C/cache"
SEC="$C/secrets/cle-cache.sec"
PUB=$(cat cache/cle-publique.txt)
HYDRA="cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
R2="$C/b8-racine2"
echo "début : $(date -u +%FT%TZ)"
nix --version
echo "clé publique approuvée : $PUB"
df -h "$HOME" | tail -1

# ---------------------------------------------------------------- N1
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-cache/cache"
t0=$(date +%s)
nix copy --from "$B7" --to "$CACHE?compression=zstd&secret-key=$SEC" --all 2> "$C/copie.log"
echo "N1 copie : $(( $(date +%s) - t0 )) s"
echo "N1 narinfo : $(find "$C/cache" -maxdepth 1 -name '*.narinfo' | wc -l) ; chemins du store de B7 : $(nix path-info --store "$B7" --all | wc -l)"
echo "N1 narinfo signés poc-nix-cache-1 : $(grep -l '^Sig: poc-nix-cache-1:' "$C"/cache/*.narinfo | wc -l)"
echo "N1 taille du cache : $(du -sh "$C/cache" | cut -f1)"

# ---------------------------------------------------------------- N2
nix path-info --store "$B7" --all > "$C/chemins.txt"
if xargs nix store verify --store "$CACHE" --trusted-public-keys "$PUB" < "$C/chemins.txt" 2> "$C/verify.log"; then
  echo "N2 vérification du cache (contenu et signatures) : OK, 0 erreur"
else
  echo "N2 vérification du cache : ÉCHEC ; $(grep -c -i error "$C/verify.log") lignes d'erreur"
  grep -i error "$C/verify.log" | head -5
fi

# ---------------------------------------------------------------- N5 (témoin, avant N3 pour garder R2 vierge)
if [ -d "$R2" ]; then chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-cache/b8-racine2"; fi
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-cache/b8-racine2"
# Premier passage (21:21:43Z) : le --dry-run ne vérifie pas les signatures (il annonçait 9 chemins
# à télécharger même avec la seule clé d'Hydra). Le témoin est donc une vraie construction, sans
# construction locale permise (--max-jobs 0), dans un store à part (R3).
R3="$C/b8-racine3"
if [ -d "$R3" ]; then chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-cache/b8-racine3"; fi
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-cache/b8-racine3"
nix build --store "local?root=$R3" --option substituters "$CACHE" --option trusted-public-keys "$HYDRA" \
  --dry-run ./b5#go 2>&1 | grep -E 'will be (built|fetched)' | sed 's/^/N5 --dry-run, seule clé cache.nixos.org (sans vérification de signature) : /' || true
if nix build --store "local?root=$R3" --option substituters "$CACHE" --option trusted-public-keys "$HYDRA" \
  --max-jobs 0 --no-link ./b5#go 2> "$C/b8-temoin.log"; then
  echo "N5 témoin : ACCEPTÉ (anomalie)"
else
  echo "N5 témoin : REFUSÉ ; substituts ignorés faute de signature approuvée : $(grep -c 'not signed by any of the keys' "$C/b8-temoin.log")"
fi

# ---------------------------------------------------------------- N3, N4
nix build --store "local?root=$R2" --option substituters "$CACHE" --option trusted-public-keys "$PUB" \
  --dry-run ./b5#go 2>&1 | grep -E 'will be (built|fetched)' | sed 's/^/N3 (seule clé : poc-nix-cache-1) : /' || echo "N3 : rien à construire ni à télécharger"
t0=$(date +%s)
GO=$(nix build --store "local?root=$R2" --option substituters "$CACHE" --option trusted-public-keys "$PUB" \
  --no-link --print-out-paths ./b5#go 2> "$C/b8-build.log")
echo "N4 obtenu en $(( $(date +%s) - t0 )) s : $GO"
echo "N4 constructions locales : $(grep -c "^building '" "$C/b8-build.log" || true) ; copies depuis le cache : $(grep -c "^copying path" "$C/b8-build.log" || true)"
nix path-info --store "local?root=$R2" --sigs "$GO" | sed 's/^/N4 signature : /'
nix path-info --store "local?root=$R2" --json --json-format 1 "$GO" 2>/dev/null \
  | python3 -I -c 'import json,sys;d=json.load(sys.stdin);v=list(d.values())[0] if isinstance(d,dict) else d[0];print("N4 NarHash :",v["narHash"])'
echo "N4 chemins dans le second store : $(nix path-info --store "local?root=$R2" --all | wc -l), dont hors .drv : $(nix path-info --store "local?root=$R2" --all | grep -v -c '\.drv$') (sources des dérivations ajoutées à l'évaluation, et les 9 copies)"
echo "fin : $(date -u +%FT%TZ)"
