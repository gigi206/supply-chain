#!/usr/bin/env bash
# Banc B7 : produit soi-même les sources de stage0-posix 1.9.1 depuis git
# (procédure de pkgs/os-specific/linux/minimal-bootstrap/stage0-posix/
# make-bootstrap-sources.nix) et les ajoute au store vierge. Nix n'accepte le
# chemin attendu que si l'empreinte NAR égale celle de nixpkgs
# (sha256-UNoyb2teqH26VM7YoOcazyqZ0AlDae045aWc31ZHFdw=).
# Usage : poc/benchmarks/nix/b7-stage0.sh > poc/benchmarks/nix/resultats/b7-stage0.log 2>&1
set -euo pipefail
cd "$(dirname "$0")"
W="$HOME/.cache/supply-chain-poc/nix-b7"
S="local?root=$W/racine"
G="$W/stage0-git"
echo "début : $(date -u +%FT%TZ)"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b7/stage0-git"
git clone --quiet --recurse-submodules --branch Release_1.9.1 https://github.com/oriansj/stage0-posix "$G"
echo "commit : $(git -C "$G" rev-parse HEAD)"
git -C "$G" submodule status --recursive | sed 's/^/sous-module : /'
# Comme fetchgit : sans métadonnées git. Puis le postFetch de nixpkgs.
find "$G" -name .git -prune -exec rm -rf {} +
rm -rf "$G"/bootstrap-seeds/*
rm -rf "$G/M2-Mesoplanet/M2libc" "$G/M2-Planet/M2libc" "$G/mescc-tools/M2libc" "$G/mescc-tools-extra/M2libc"
echo "empreinte NAR calculée : $(nix hash path --type sha256 "$G")"
echo "empreinte NAR attendue : sha256-UNoyb2teqH26VM7YoOcazyqZ0AlDae045aWc31ZHFdw="
ATTENDU=$(nix derivation show --store "$S" /nix/store/2kbbzfsz1hzd21yj0h989s3z40cgrp58-stage0-posix-1.9.1-source.drv 2>/dev/null \
  | python3 -I -c 'import json,sys;d=json.load(sys.stdin);d=d.get("derivations",d);v=list(d.values())[0];print(v["env"]["out"])')
echo "chemin attendu : $ATTENDU"
OBTENU=$(nix store add --store "$S" --mode nar --hash-algo sha256 --name stage0-posix-1.9.1-source "$G")
echo "chemin obtenu  : $OBTENU"
[ "$OBTENU" = "$ATTENDU" ] && echo "stage0-posix : CONFORME (chemin identique, donc empreinte NAR identique)" || echo "stage0-posix : NON CONFORME"
echo "fin : $(date -u +%FT%TZ)"
