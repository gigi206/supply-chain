#!/usr/bin/env bash
# Banc B7 de Nix : tout reconstruire depuis hex0, compilateur Go compris
# (./b5#go), dans un store vierge séparé de celui de l'hôte, sans aucun
# substitut. Seules les sources (FOD, vérifiées par empreinte) sont
# téléchargées. Prédictions : resultats/b7-predictions.md.
# Usage : poc/benchmarks/nix/b7.sh > poc/benchmarks/nix/resultats/b7.log 2>&1
set -euo pipefail
cd "$(dirname "$0")"
W="$HOME/.cache/supply-chain-poc/nix-b7"
R="$W/racine"
S="local?root=$R"
# Bac à sable obligatoire (pas de repli sans bac à sable), constructions hors
# de /tmp (tmpfs, en RAM), poursuite après échec pour voir tous les maillons.
mkdir -p "$W/build"
SANS=(--store "$S" --option substituters "" --option sandbox true --option sandbox-fallback false
      --option build-dir "$W/build" --keep-going)
mkdir -p "$W"
echo "début : $(date -u +%FT%TZ)"
nix --version
df -h "$HOME" | tail -1

# L0 : prix dans le store vierge, avant construction.
nix build "${SANS[@]}" --dry-run ./b5#go 2>&1 | grep -E 'will be (built|fetched)' || true

# L1 : construction complète.
t0=$(date +%s)
if nix build "${SANS[@]}" --no-link --print-out-paths -L ./b5#go > "$W/go.out" 2> "$W/build.log"; then
  echo "L1 construction depuis hex0 : RÉUSSIE à $(date -u +%FT%TZ), $(( $(date +%s) - t0 )) s"
else
  echo "L1 construction depuis hex0 : ÉCHEC à $(date -u +%FT%TZ), $(( $(date +%s) - t0 )) s"
  grep -E "error:|failed with exit code|builder for" "$W/build.log" | head -20
  tail -40 "$W/build.log"
  exit 1
fi
GO=$(cat "$W/go.out")
echo "go : $GO"
echo "L1 chemins valides dans le store vierge : $(nix path-info --store "$S" --all | wc -l)"
echo "L4 taille du store vierge : $(du -sh "$R" | cut -f1)"

# L2 : même chemin de sortie qu'en B6 (même dérivation) ; on compare le contenu.
narhash() { nix path-info --json "$@" | python3 -I -c 'import json,sys;d=json.load(sys.stdin);d=d if isinstance(d,list) else [dict(path=k,**v) for k,v in d.items()];print(d[0]["narHash"])'; }
echo "L2 NarHash de go-1.26.10, store vierge (depuis hex0) : $(narhash --store "$S" "$GO")"
echo "L2 NarHash de go-1.26.10, store de l'hôte (B6)      : $(narhash "$GO")"

# L3 : gccgo-15.3.0 non enveloppé, store vierge face à cache.nixos.org (store de l'hôte).
GCCGO=$(nix eval --raw ./b5#legacyPackages.x86_64-linux.chaineGo.gccgo.cc.outPath)
echo "L3 gccgo : $GCCGO"
echo "L3 NarHash, store vierge : $(narhash --store "$S" "$GCCGO")"
echo "L3 NarHash, hôte (cache.nixos.org) : $(narhash "$GCCGO")"
echo "fin : $(date -u +%FT%TZ)"
