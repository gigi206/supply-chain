#!/usr/bin/env bash
# Jalon B25 (27/11/2026) : R6 (liaisons), R9 (comparaison à webui/static de l'archive de release, par étages), R10
# (traefik complet : /dashboard/ sans api.dashboard=false), en lecture seule sur le store de banc nix-b25. traefik est
# lancé tel quel sur 127.0.0.1 (pas d'image en B25), arrêté à la fin. Prédictions : resultats/b25-predictions.md.
# Usage (racine du dépôt) : poc/benchmarks/nix/b25-comparaison.sh > resultats/b25-comparaison.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
cd "$ICI" || exit 1
R=$HOME/.cache/supply-chain-poc/nix-b25/racine
T=$HOME/.cache/supply-chain-poc/nix-b25-comparaison
p() { echo "$R$(nix eval --raw "./b25#$1.outPath")"; }
echo "début : $(date -u +%FT%TZ) ; b25-comparaison.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)…"
[ -e "$T" ] && { echo "KO   $T existe déjà"; exit 1; }
mkdir -p "$T/store" "$T/archive" "$T/zip"

echo "## R6 : liaisons"
for a in liaisonRolldown liaisonLightningcss; do
  f=$(find "$(p $a)/lib" -name '*.node')
  echo "     $a : $(basename "$f") ; $(stat -c %s "$f") octets ; sha256 $(sha256sum < "$f" | cut -c1-16)… ; $(file -b "$f" | cut -d, -f1-3)"
  echo "       FLAGS_1 : $(readelf -d "$f" | grep -E 'FLAGS_1' | sed 's/.*Flags: //' | tr -s ' ') ; NEEDED : $(readelf -d "$f" | sed -n 's/.*Shared library: \[\(.*\)\]/\1/p' | paste -sd' ' -)"
done
L=$(nix eval --raw ./b25#cacheYarn.outPath)
Z=$(ls "$R$L" | grep '^rolldown-npm-1.2.6-' | head -1)
unzip -q "$R$L/$Z" -d "$T/zip"
B=$(grep -rl 'NAPI_RS_NATIVE_LIBRARY_PATH' "$T/zip" | head -3 | sed "s|$T/zip/||" | paste -sd' ' -)
echo "     chargeur installé de rolldown (archive $Z) : $B"

echo "## R9 : comparaison à l'archive de release"
J=$(nix store prefetch-file --store "local?root=$T/store" --json --hash-type sha256 https://github.com/traefik/traefik/releases/download/v3.7.16/traefik-v3.7.16.src.tar.gz)
A=$T/store$(jq -r .storePath <<<"$J")
echo "     archive : sha256 $(sha256sum < "$A" | cut -c1-16)…"
tar -xzf "$A" -C "$T/archive" --no-same-owner --no-same-permissions ./webui/static ./webui/public
REF=$T/archive/webui/static; NOUS=$(p webui)
echo "     fichiers : archive $(find "$REF" -type f | wc -l) ; nous $(find "$NOUS" -type f | wc -l)"
n_pub=0; n_pub_ko=0
while IFS= read -r f; do
  [ -f "$T/archive/webui/public/$f" ] || continue
  if cmp -s "$REF/$f" "$NOUS/$f"; then n_pub=$((n_pub+1)); else n_pub_ko=$((n_pub_ko+1)); echo "       copie différente : $f"; fi
done < <(cd "$REF" && find . -type f | sed 's|^\./||' | sort)
echo "     (a) copies de webui/public : $n_pub identiques, $n_pub_ko différentes"
echo "     (b) fichiers sous assets/ : archive $(cd "$REF/assets" && ls | paste -sd' ' -) ; nous $(cd "$NOUS/assets" && ls | paste -sd' ' -)"
for f in index.html $(cd "$REF" && ls assets/*); do
  if [ -f "$NOUS/$f" ]; then echo "     (c) $f : $(cmp -s "$REF/$f" "$NOUS/$f" && echo IDENTIQUE || echo "DIFFÉRENT ($(stat -c %s "$REF/$f") / $(stat -c %s "$NOUS/$f") octets)")"
  else echo "     (c) $f : absent chez nous"; fi
done
echo "     seulement chez nous : $(comm -13 <(cd "$REF" && find . -type f | sort) <(cd "$NOUS" && find . -type f | sort) | paste -sd' ' -)"
echo "     seulement dans l'archive : $(comm -23 <(cd "$REF" && find . -type f | sort) <(cd "$NOUS" && find . -type f | sort) | paste -sd' ' -)"
if ! cmp -s "$REF/index.html" "$NOUS/index.html"; then diff "$REF/index.html" "$NOUS/index.html" | head -10 | sed 's/^/       /' | cut -c1-200; fi

echo "## R10 : traefik complet"
TR=$(p traefikComplet)/bin/traefik
echo "     binaire : $(stat -c %s "$TR") octets ; $(file -b "$TR" | cut -d, -f1-2,5) ; $("$TR" version | tr -s ' ' | paste -sd';' -)"
echo "     index.html embarqué identique au nôtre : $(grep -c -F "$(head -c 200 "$NOUS/index.html")" "$TR" || true)"
"$TR" --global.checkNewVersion=false --global.sendAnonymousUsage=false --log.level=INFO --entryPoints.web.address=127.0.0.1:18100 \
  --entryPoints.traefik.address=127.0.0.1:18102 --api.insecure=true > "$T/traefik.log" 2>&1 &
PID=$!
for _ in $(seq 40); do [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18102/api/version)" = 200 ] && break; sleep 0.25; done
echo "     /api/version : HTTP $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18102/api/version) ; /dashboard/ : HTTP $(curl -s -o "$T/d.html" -w '%{http_code}' http://127.0.0.1:18102/dashboard/) ($(stat -c %s "$T/d.html") octets)"
echo "     /dashboard/ contient le titre de l'interface : $(grep -c -i '<title>' "$T/d.html" || true) ; script assets/index- : $(grep -o 'assets/index-[A-Za-z0-9_-]*\.js' "$T/d.html" | head -1)"
J2=$(grep -o 'assets/index-[A-Za-z0-9_-]*\.js' "$T/d.html" | head -1)
[ -n "$J2" ] && echo "     /dashboard/$J2 : HTTP $(curl -s -o "$T/j.js" -w '%{http_code}' "http://127.0.0.1:18102/dashboard/$J2") ; égal au nôtre : $(cmp -s "$T/j.js" "$NOUS/$J2" && echo OUI || echo NON)"
kill "$PID"; wait "$PID" 2>/dev/null
sed 's/\x1b\[[0-9;]*m//g' "$T/traefik.log" > "$T/t.log"
echo "     journal : $(grep -c ' ERR ' "$T/t.log" || true) ERR, $(grep -c ' WRN ' "$T/t.log" || true) WRN"
grep ' ERR ' "$T/t.log" | cut -c1-200 | head -3 | sed 's/^/       /'
echo "     processus restant : $(pgrep -f "$TR" | wc -l)"
chmod -R u+w "$T" 2>/dev/null; rm -rf -- "$T"
echo "fin : $(date -u +%FT%TZ)"
