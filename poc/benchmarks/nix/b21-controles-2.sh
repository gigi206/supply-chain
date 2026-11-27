#!/usr/bin/env bash
# Jalon B21 (27/11/2026), second passage de contrôle (prédictions T12 à T14 de resultats/b21-predictions.md), même store que
# b21-controles.sh, lecture seule, boucle locale. K4b : journal de traefik gardé ; /dashboard/ avec api.dashboard par défaut puis
# false. K5b : motif de K5 sur la fermeture des dérivations de traefik.
# Usage (racine du dépôt) : poc/benchmarks/nix/b21-controles-2.sh > poc/benchmarks/nix/resultats/b21-controles-2.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
W=$HOME/.cache/supply-chain-poc/nix-b21
R=$W/racine; S="local?root=$R"
export XDG_CACHE_HOME=$W/xdg
T=$HOME/.cache/supply-chain-poc/nix-b21-controles-2; rm -rf -- "$T"; mkdir -p "$T/site"
echo "début : $(date -u +%FT%TZ) ; b21-controles-2.sh $(sha256sum < "$0" | cut -c1-16)…"
cd "$ICI" || exit 1
P=$(nix eval --raw ./b21#traefik.outPath); D=$(nix eval --raw ./b21#traefik.drvPath)
B=$R$P/bin/traefik
printf 'temoin B21\n' > "$T/site/temoin.txt"
python3 -I -m http.server 18081 --bind 127.0.0.1 --directory "$T/site" > "$T/site.log" 2>&1 & SP=$!
cat > "$T/dyn.yml" <<'FIN'
http:
  routers:
    temoin:
      rule: "PathPrefix(`/`)"
      entryPoints: [web]
      service: temoin
  services:
    temoin:
      loadBalancer:
        servers:
          - url: "http://127.0.0.1:18081"
FIN
cas() { # cas <nom> <options supplémentaires…>
  local nom=$1; shift
  "$B" --entryPoints.web.address=127.0.0.1:18080 --entryPoints.traefik.address=127.0.0.1:18082 --api.insecure=true \
    --providers.file.filename="$T/dyn.yml" --global.checkNewVersion=false --global.sendAnonymousUsage=false --log.level=INFO "$@" > "$T/$nom.log" 2>&1 & TP=$!
  for _ in $(seq 30); do [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18080/temoin.txt)" = 200 ] && break; sleep 1; done
  echo "## K4b, cas $nom ($*)"
  echo "     /temoin.txt : HTTP $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18080/temoin.txt) ; /api/version : HTTP $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18082/api/version) ; /dashboard/ : HTTP $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18082/dashboard/) ; /api/overview : HTTP $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18082/api/overview)"
  sleep 1; kill "$TP" 2>/dev/null; wait "$TP" 2>/dev/null
  echo "     journal : $(wc -l < "$T/$nom.log") ligne(s) ; par niveau : $(awk '{print $2}' "$T/$nom.log" | grep -E '^[A-Z]{3}$' | sort | uniq -c | tr -s ' ' | paste -sd',' -)"
  grep -E ' (ERR|WRN|FTL) ' "$T/$nom.log" | cut -c1-260 | sed 's/^/       /'
  cp "$T/$nom.log" "$ICI/resultats/b21-traefik-$nom.log"
}
cas defaut
cas sans-tableau --api.dashboard=false
kill "$SP" 2>/dev/null; wait "$SP" 2>/dev/null
echo "## K5b : graines sur la fermeture des dérivations"
MOTIF='(^|[-_.])(rust|rustc|cargo)([-_.]|$)|bootstrap-tools|busybox|linux-amd64|unknown-linux'   # comme K2 de B15
nix-store --store "$S" -qR "$D" | sed 's|^/nix/store/[a-z0-9]*-||' > "$T/fermeture.txt"
echo "     chemins de la fermeture : $(wc -l < "$T/fermeture.txt") (dont .drv : $(grep -c '\.drv$' "$T/fermeture.txt")) ; noms suspects : $(grep -c -i -E "$MOTIF" "$T/fermeture.txt" || true)"
grep -i -E "$MOTIF" "$T/fermeture.txt" | head -10 | sed 's/^/       /'
echo "     hex0-seed : $(grep -c -E -- '(^|-)hex0-seed' "$T/fermeture.txt" || true) ; $(grep -E -- 'hex0-seed' "$T/fermeture.txt" | paste -sd' ' -)"
rm -rf -- "$T"
echo "fin : $(date -u +%FT%TZ)"
