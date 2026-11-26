#!/usr/bin/env bash
# Banc B11 (26/11/2026) : témoin T7c (prédiction dans resultats/b11-predictions.md) : nix store verify relit-il le contenu des NAR ?
# Copie du mini-cache signé par b11-banc.sh (NAR propres, sans lien vers le cache de B8) ; un octet du NAR de kaem-unwrapped
# inversé (xor 0xff : un premier essai écrivait 00 sur un octet qui valait déjà 00), recompressé, puis vérification.
# Usage : poc/benchmarks/nix/b11-temoin-t7c.sh > poc/benchmarks/nix/resultats/b11-temoin-t7c.log 2>&1
set -uo pipefail
W=$HOME/.cache/supply-chain-poc/nix-b11
U=nar/1v74hj8llnrynfaj2wwkk0w18pcwar43mq5i67fq8cwas4v7afy5.nar.zst   # NAR de kaem-unwrapped dans le mini-cache
echo "début : $(date -u +%FT%TZ) ; nproc : $(nproc)"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b11/mini-alt" "$HOME/.cache/supply-chain-poc/nix-b11/xdg-c"
cp -r "$W/mini" "$W/mini-alt"; mkdir -p "$W/xdg-c"
echo "liens physiques du NAR copié : $(stat -c %h "$W/mini-alt/$U")"
zstd -dq -c "$W/mini/$U" > "$W/kaem-alt.nar"
python3 -I -c '
import sys
p=sys.argv[1]; b=bytearray(open(p,"rb").read()); i=60000
print("octet %d : %02x -> %02x" % (i, b[i], b[i] ^ 0xff)); b[i] ^= 0xff; open(p, "wb").write(b)' "$W/kaem-alt.nar"
zstd -q -f -o "$W/mini-alt/$U" "$W/kaem-alt.nar"; rm -f "$W/kaem-alt.nar"
cmp -s "$W/mini/$U" "$W/mini-alt/$U" && echo "NAR compressé : identique (témoin invalide)" || echo "NAR compressé : différent"
P=$(cat "$W/cle-publique-bao.txt")
XDG_CACHE_HOME=$W/xdg-c nix store verify --store "file://$W/mini-alt" --all --trusted-public-keys "$P" > "$W/t7c.out" 2>&1; c=$?
echo "T7c nix store verify --all (NAR altéré) : code $c"; grep -v '^checking' "$W/t7c.out" | cut -c1-240
XDG_CACHE_HOME=$W/xdg-c nix store verify --store "file://$W/mini" --all --trusted-public-keys "$P" > /dev/null 2>&1; echo "témoin : mini-cache d'origine, même commande : code $?"
echo "fin : $(date -u +%FT%TZ)"
