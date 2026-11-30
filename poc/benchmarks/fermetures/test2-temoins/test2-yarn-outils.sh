#!/usr/bin/env bash
# Récupère (cache binaire seulement) l'outil yarn-berry-fetcher et le crochet de nixpkgs 9de57ddb ; puis la source
# de l'outil, pour lire la sous-commande missing-hashes.
set -uo pipefail
echo "## début : $(date -u +%FT%TZ)"
R=github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888
nix build --no-link --print-out-paths "$R#yarn-berry_4.yarn-berry-fetcher" "$R#yarn-berry_4.yarnBerryConfigHook" 2>&1 | tail -4
F=$(nix build --no-link --print-out-paths "$R#yarn-berry_4.yarn-berry-fetcher" 2> /dev/null)
echo "outil : $F"
"$F/bin/yarn-berry-fetcher" --help 2>&1 | head -20
SRC=$(nix build --no-link --print-out-paths "$R#yarn-berry_4.yarn-berry-fetcher.src" 2>&1 | tail -1)
echo "source : $SRC"
echo "$SRC" > /tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out/ybf-src.txt
echo "$F" > /tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out/ybf-bin.txt
find "$SRC" -name '*.rs' | xargs wc -l | tail -1
find "$SRC" -name '*.rs' | sed "s#^$SRC/##"
echo "## fin : $(date -u +%FT%TZ)"
