#!/usr/bin/env bash
# Jalon B20 (27/11/2026), témoin préalable à la publication des sources (« Oui, sources comprises ») : une source à adresse de
# contenu (CA:) du cache, dont le NAR est remplacé et le narinfo réécrit pour lui correspondre, est-elle refusée par un store
# vierge ? Les narinfo CA: sont acceptés sans signature (B10, passage 3) : seul le contrôle de l'adresse de contenu protège.
# Copie de banc ~/.cache/supply-chain-poc/nix-b20-temoin-ca (le cache réel n'est jamais écrit). Trois cas :
#   V0 témoin   : narinfo intact, ligne Sig retirée          → accepté attendu (le test peut réussir)
#   V1 NAR      : un octet du contenu changé, NarHash, FileHash et FileSize réécrits, CA: gardé → refus attendu
#   V2 NAR + CA : comme V1, et CA: réécrit sur la nouvelle empreinte                              → refus attendu
# Usage (racine du dépôt) : poc/benchmarks/nix/b20-temoin-ca.sh > poc/benchmarks/nix/resultats/b20-temoin-ca.log 2>&1
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
C=$HOME/.cache/supply-chain-poc/nix-cache/cache-openbao
W=$HOME/.cache/supply-chain-poc/nix-b20-temoin-ca
PUB=$(cat cache/cle-publique-openbao.txt)
NI=001gp43bjqzx60cg345n2slzg7131za8.narinfo   # nix-nss-open-files.patch, CA fixed:r:sha256, 1 656 octets de NAR
echo "début : $(date -u +%FT%TZ) ; b20-temoin-ca.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)…"
[ -d "$W" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-b20-temoin-ca"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b20-temoin-ca"; mkdir -p "$W"
P=$(sed -n 's/^StorePath: //p' "$C/$NI"); echo "source : $P ; $(grep -E '^(CA|NarHash|NarSize):' "$C/$NI" | paste -sd' ' -)"
URL=$(sed -n 's/^URL: //p' "$C/$NI")
zstd -dc "$C/$URL" > "$W/orig.nar"
[ "$(nix hash file --type sha256 --base32 "$W/orig.nar")" = "$(sed -n 's/^NarHash: sha256://p' "$C/$NI")" ] && echo "NAR d'origine : NarHash égal au narinfo" || echo "KO NAR d'origine différent"
python3 -I - "$W/orig.nar" "$W/alt.nar" <<'EOF'
import sys
b = bytearray(open(sys.argv[1], "rb").read())
i = b.index(b"contents") + 8 + 8   # mot « contents » remplis à 8 octets, puis longueur sur 8 octets
n = int.from_bytes(b[i - 8:i], "little"); k = i + n // 2
b[k] ^= 0x01
open(sys.argv[2], "wb").write(b)
print("octet %d du contenu (longueur %d) changé : NAR de même taille" % (n // 2, n))
EOF
cas() { # cas <nom> <nar ou vide> <réécrire CA : oui|non>
  local d=$W/$1 nar url fh fs nh
  mkdir -p "$d/nar"; cp "$C/nix-cache-info" "$d/"
  grep -v '^Sig: ' "$C/$NI" > "$d/$NI"
  if [ -n "$2" ]; then
    zstd -q -19 -c "$2" > "$d/x.nar.zst"; fh=$(nix hash file --type sha256 --base32 "$d/x.nar.zst"); fs=$(stat -c %s "$d/x.nar.zst")
    mv "$d/x.nar.zst" "$d/nar/$fh.nar.zst"; nh=$(nix hash file --type sha256 --base32 "$2")
    sed -i -e "s|^URL: .*|URL: nar/$fh.nar.zst|" -e "s|^FileHash: .*|FileHash: sha256:$fh|" -e "s|^FileSize: .*|FileSize: $fs|" -e "s|^NarHash: .*|NarHash: sha256:$nh|" "$d/$NI"
    [ "$3" = oui ] && sed -i "s|^CA: .*|CA: fixed:r:sha256:$nh|" "$d/$NI"
  else cp "$C/$URL" "$d/$URL"; fi
  mkdir -p "$d/xdg" "$d/xdg-b"
  if XDG_CACHE_HOME=$d/xdg nix copy --from "file://$d" --to "local?root=$d/racine" --option trusted-public-keys "$PUB" --option require-sigs true "$P" 2> "$d/err"; then
    echo "$1, nix copy : ACCEPTÉ ; NarHash dans le store $(nix path-info --store "local?root=$d/racine" --json --json-format 1 "$P" | jq -r '.[].narHash')"
  else echo "$1, nix copy : REFUSÉ : $(grep -m1 -E 'error' "$d/err" | cut -c1-220)"; fi
  # Voie d'un consommateur : nix build du chemin, ce cache comme seul substitut (store vierge distinct).
  if XDG_CACHE_HOME=$d/xdg-b nix build --store "local?root=$d/racine-b" --option substituters "file://$d" --option trusted-public-keys "$PUB" \
       --option require-sigs true --no-link "$P" 2> "$d/err-b"; then
    echo "$1, nix build (substitut) : ACCEPTÉ ; NarHash $(nix path-info --store "local?root=$d/racine-b" --json --json-format 1 "$P" | jq -r '.[].narHash')"
  else echo "$1, nix build (substitut) : REFUSÉ : $(grep -m2 -E 'error|warning' "$d/err-b" | tr '\n' ' ' | cut -c1-260)"; fi
  echo "     narinfo : $(grep -E '^(CA|NarHash):' "$d/$NI" | paste -sd' ' -) ; Sig $(grep -c '^Sig:' "$d/$NI")"
}
cas V0-temoin "" non
cas V1-nar "$W/alt.nar" non
cas V2-nar-ca "$W/alt.nar" oui
chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-b20-temoin-ca"; rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b20-temoin-ca"
echo "fin : $(date -u +%FT%TZ) ; copie de banc effacée"
