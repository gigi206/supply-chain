#!/usr/bin/env bash
# Jalon B21 (27/11/2026) : contrôles de traefik construit par b17.sh (DOSSIER=b21 NOM=b21 CIBLES_B17=traefik), dans le store
# neuf ~/.cache/supply-chain-poc/nix-b21/racine. Rien n'est publié ni signé, rien ne touche le cluster ; tout écoute sur 127.0.0.1.
#   K1 binaire statique ; K2 version ; K3 contenu embarqué de webui/static ; K4 exécution (une requête relayée, /dashboard/,
#   /api/version) ; K5 graines (noms suspects, hex0-seed, trace NONSOURCE) ; K6 reconstruction (nix build --rebuild).
# Usage (racine du dépôt) : poc/benchmarks/nix/b21-controles.sh > poc/benchmarks/nix/resultats/b21-controles.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
W=$HOME/.cache/supply-chain-poc/nix-b21
R=$W/racine; S="local?root=$R"
export XDG_CACHE_HOME=$W/xdg
T=$HOME/.cache/supply-chain-poc/nix-b21-controles; rm -rf -- "$T"; mkdir -p "$T/site"
echo "début : $(date -u +%FT%TZ) ; b21-controles.sh $(sha256sum < "$0" | cut -c1-16)…"
cd "$ICI" || exit 1
P=$(nix eval --raw ./b21#traefik.outPath)
B=$R$P/bin/traefik
[ -x "$B" ] || { echo "KO   binaire absent : $B"; exit 1; }
echo "sortie : $P"

echo "## K1 : binaire statique"
echo "     $(file -b "$B" | cut -c1-160)"
echo "     interpréteur ELF : $(readelf -l "$B" 2>/dev/null | grep -c 'Requesting program interpreter' || true) ; section .dynamic : $(readelf -S "$B" | grep -c '\.dynamic' || true)"
echo "     taille : $(stat -c %s "$B") octets ; sha256 $(sha256sum < "$B" | cut -c1-16)…"

echo "## K2 : version"
"$B" version 2>&1 | sed 's/^/     /'

echo "## K3 : webui/static embarqué"
echo "     fichier d'avertissement (« For more information see ») : $(strings -n 20 "$B" | grep -c 'For more information see .webui/readme.md.' || true)"
echo "     traces d'un build vite (index.html du tableau de bord, assets/index-) : $(strings -n 8 "$B" | grep -c -E '<div id="root"|assets/index-[A-Za-z0-9_-]+\.js' || true)"

echo "## K4 : exécution"
printf 'temoin B21\n' > "$T/site/temoin.txt"
python3 -I -m http.server 18081 --bind 127.0.0.1 --directory "$T/site" > "$T/site.log" 2>&1 & SP=$!
cat > "$T/dyn.yml" <<'EOF'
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
EOF
"$B" --entryPoints.web.address=127.0.0.1:18080 --entryPoints.traefik.address=127.0.0.1:18082 --api.dashboard=true --api.insecure=true \
  --providers.file.filename="$T/dyn.yml" --global.checkNewVersion=false --global.sendAnonymousUsage=false --log.level=INFO > "$T/traefik.log" 2>&1 & TP=$!
arreter() { kill "$TP" "$SP" 2>/dev/null; wait "$TP" "$SP" 2>/dev/null; }
trap arreter EXIT
for _ in $(seq 30); do [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18080/temoin.txt)" = 200 ] && break; sleep 1; done
echo "     requête relayée /temoin.txt : HTTP $(curl -s -o "$T/r.txt" -w '%{http_code}' http://127.0.0.1:18080/temoin.txt) ; corps « $(cat "$T/r.txt") »"
echo "     /api/version : HTTP $(curl -s -o "$T/v.json" -w '%{http_code}' http://127.0.0.1:18082/api/version) ; $(jq -c . "$T/v.json" 2>/dev/null | cut -c1-200)"
echo "     /dashboard/ : HTTP $(curl -s -o "$T/d.out" -w '%{http_code}' http://127.0.0.1:18082/dashboard/) ; $(wc -c < "$T/d.out") octets ; début « $(head -c 120 "$T/d.out" | tr '\n' ' ') »"
echo "     journal de traefik (niveaux) : $(grep -o -E '"?level"?[=:]"?[A-Za-z]+' "$T/traefik.log" | sort | uniq -c | tr -s ' ' | paste -sd',' -) ; ERR/WRN :"
grep -E ' (ERR|WRN) |level=(error|warn)' "$T/traefik.log" | cut -c1-220 | sed 's/^/       /' | head -5
echo "     connexions sortantes hors boucle locale pendant l'essai : $(ss -tnp 2>/dev/null | grep "pid=$TP," | grep -v -c '127.0.0.1' || true)"
arreter; trap - EXIT

echo "## K5 : graines"
MOTIF='(^|[-_.])(rust|rustc|cargo)([-_.]|$)|bootstrap-tools|busybox|linux-amd64|unknown-linux'   # comme K2 de B15
nix path-info --store "$S" --all | grep -v '\.drv$' | sed 's|^/nix/store/[a-z0-9]*-||' > "$T/noms.txt"
echo "     chemins du store : $(wc -l < "$T/noms.txt") ; noms suspects : $(grep -c -i -E "$MOTIF" "$T/noms.txt" || true)"
grep -i -E "$MOTIF" "$T/noms.txt" | head -5 | sed 's/^/       /'
echo "     hex0-seed : $(grep -c -- '-hex0-seed' "$T/noms.txt" || true) chemin(s)"
echo "     trace NONSOURCE de b21#traefik : $(nix eval --no-eval-cache --raw ./b21#legacyPackages.x86_64-linux.trace.traefik.drvPath 2>&1 >/dev/null | grep -c NONSOURCE || true) ligne(s)"
echo "     (ces contrôles lisent les chemins du store : ils ne verraient pas des fichiers précompilés DANS une archive de sources)"

echo "## K6 : reconstruction"
PUB=$(cat cache/cle-publique-openbao.txt)
mkdir -p "$W/build-k6"
if nix build --store "$S" --option substituters "" --option trusted-public-keys "$PUB" --option sandbox true --option sandbox-fallback false \
     --option build-dir "$W/build-k6" --rebuild --no-link ./b21#traefik > "$T/k6.log" 2>&1; then
  echo "     nix build --rebuild : sortie IDENTIQUE (code 0)"
else
  echo "     nix build --rebuild : ÉCHEC ou écart : $(grep -m2 -E 'error|differ' "$T/k6.log" | cut -c1-200 | paste -sd' ' -)"
fi
rm -rf -- "$T" "$W/build-k6"
echo "fin : $(date -u +%FT%TZ)"
