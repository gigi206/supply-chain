#!/usr/bin/env bash
# Banc B7 : reproduit depuis git le correctif Debian d'unzip que nixpkgs attend
# (https://sources.debian.org/data/main/u/unzip/6.0-31/debian/patches/
# cve-2018-1000035-unzip-buffer-overflow.patch), disparu de son origine
# (HTTP 404 le jour du banc : sources.debian.org ne garde que les versions
# courantes). Source : le dépôt git de Debian (Vcs-Git de debian/control,
# https://salsa.debian.org/sanvila/unzip.git), tag debian/6.0-31. Nix n'accepte
# le chemin attendu que si l'empreinte plate égale celle de nixpkgs.
# Usage : poc/benchmarks/nix/b7-unzip.sh > poc/benchmarks/nix/resultats/b7-unzip.log 2>&1
set -euo pipefail
W="$HOME/.cache/supply-chain-poc/nix-b7"
S="local?root=$W/racine"
D="$W/unzip-git"
NOM=CVE-2018-1000035-unzip-buffer-overflow.patch
echo "début : $(date -u +%FT%TZ)"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b7/unzip-git"
git clone --quiet --depth 1 --branch debian/6.0-31 https://salsa.debian.org/sanvila/unzip.git "$D" 2> /dev/null
echo "commit : $(git -C "$D" rev-parse HEAD) (tag debian/6.0-31)"
F="$D/debian/patches/cve-2018-1000035-unzip-buffer-overflow.patch"
echo "sha256 obtenu  : $(sha256sum < "$F" | cut -d' ' -f1)"
echo "sha256 attendu : 4eabc3faeddd56ebc3d5053486b61f8758d840902725fd555d3472cffb094437 (sha256-TqvD+u3dVuvD1QU0hrYfh1jYQJAnJf1VXTRyz/sJRDc=)"
ATTENDU=/nix/store/gv2v8ffkxfqp395wqbhf5m6d9d4hkb64-$NOM
OBTENU=$(nix store add --store "$S" --mode flat --hash-algo sha256 --name "$NOM" "$F")
echo "chemin attendu : $ATTENDU"
echo "chemin obtenu  : $OBTENU"
[ "$OBTENU" = "$ATTENDU" ] && echo "correctif unzip : CONFORME" || echo "correctif unzip : NON CONFORME"
echo "fin : $(date -u +%FT%TZ)"
