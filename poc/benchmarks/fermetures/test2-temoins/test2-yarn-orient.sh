#!/usr/bin/env bash
# Orientation, lecture seule : nixpkgs du flake de test2 (9de57ddb) pour yarn 4 ; caches yarn présents dans test2.
set -uo pipefail
T=/home/gigi/test2
echo "## date : $(date -u +%FT%TZ)"
R=github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888
NP=$(nix flake metadata "$R" --json 2> /dev/null | jq -r .path)
echo "nixpkgs : $NP"
echo "$NP" > /tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out/nixpkgs-path.txt
echo "## fichiers yarn-berry dans nixpkgs"
find "$NP/pkgs" -path '*yarn-berry*' -type f | sed "s#^$NP/##" | head -30
echo "## versions"
nix eval --raw "$R#yarn-berry_4.version" 2>&1; echo
nix eval --raw "$R#yarn-berry_4.yarn-berry-fetcher.version" 2>&1; echo
echo "## projet : yarn.lock et packageManager"
head -12 "$T/traefik/webui/yarn.lock"
grep -c 'checksum:' "$T/traefik/webui/yarn.lock"
grep -c -E '^  resolution:' "$T/traefik/webui/yarn.lock"
grep -E '^  (languageName|linkType): ' "$T/traefik/webui/yarn.lock" | sort | uniq -c
echo "## caches yarn de test2"
ls "$T/hermeto-yarn-output/deps" ; find "$T/hermeto-yarn-output/deps" -maxdepth 3 | head -8
find "$T/hermeto-yarn-output/deps" -name '*.zip' | wc -l
ls "$T/nix-inputs/yarn-cache" | head -3; ls "$T/nix-inputs/yarn-cache" | wc -l
ls -la "$T/hermeto-yarn-output/corepack" | head; find "$T/hermeto-yarn-output/corepack" -maxdepth 4 | head -10
sha512sum "$T/nix-inputs/yarn.js" | cut -c1-40
