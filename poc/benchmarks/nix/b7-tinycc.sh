#!/usr/bin/env bash
# Banc B7 : reproduit depuis git l'archive tinycc que nixpkgs attend
# (https://repo.or.cz/tinycc.git/snapshot/cb41cbfe….tar.gz). Le jour du banc,
# repo.or.cz renvoie une page de défi anti-robot au lieu de l'archive ; le clone
# git passe. Constat : git archive (préfixe tinycc-cb41cbf/) puis gzip -n -6
# redonne l'archive exacte. On l'ajoute au store vierge ; Nix n'accepte le chemin
# attendu que si l'empreinte plate égale celle de nixpkgs.
# Usage : poc/benchmarks/nix/b7-tinycc.sh > poc/benchmarks/nix/resultats/b7-tinycc.log 2>&1
set -euo pipefail
W="$HOME/.cache/supply-chain-poc/nix-b7"
S="local?root=$W/racine"
D="$W/tinycc-git"
C=cb41cbfe717e4c00d7bb70035cda5ee5f0ff9341
NOM="$C.tar.gz"
echo "début : $(date -u +%FT%TZ)"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b7/tinycc-git"
mkdir -p "$D"
git clone --quiet https://repo.or.cz/tinycc.git "$D/git"
echo "objet $C : $(git -C "$D/git" cat-file -t $C)"
git -C "$D/git" archive --format=tar --prefix=tinycc-cb41cbf/ $C | gzip -n -6 > "$D/$NOM"
echo "gzip : $(gzip --version | head -1)"
echo "sha256 obtenu  : $(sha256sum < "$D/$NOM" | cut -d' ' -f1)"
echo "sha256 attendu : 311baaab74ca71f21a86d51676101c621a838863e40234bc51332c0c4fbf8c65 (sha256-MRuqq3TKcfIahtUWdhAcYhqDiGPkAjS8UTMsDE+/jGU=)"
ATTENDU=/nix/store/j8vqssml916z4hvq1dk36w19grfrks7y-$NOM
OBTENU=$(nix store add --store "$S" --mode flat --hash-algo sha256 --name "$NOM" "$D/$NOM")
echo "chemin attendu : $ATTENDU"
echo "chemin obtenu  : $OBTENU"
[ "$OBTENU" = "$ATTENDU" ] && echo "tinycc : CONFORME (chemin identique, donc empreinte identique)" || echo "tinycc : NON CONFORME"
echo "fin : $(date -u +%FT%TZ)"
