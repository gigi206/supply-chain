#!/usr/bin/env bash
# Jalon B22 (27/11/2026) : contrôles de l'image non root de traefik, construite par b17.sh (DOSSIER=b22 NOM=b22
# CIBLES_B17="traefik image") dans le store neuf ~/.cache/supply-chain-poc/nix-b22/racine. Prédictions : resultats/b22-predictions.md.
# Rien n'est publié ni signé, rien ne touche le cluster ; podman sans root, ports liés à 127.0.0.1, images lancées par
# identifiant (étiquette retirée dès le chargement), conteneurs et images effacés à la fin.
#   C1 traefik identique à B21 (chemin, NarHash, sha256) ; C2 configuration et couches ; C3 exécution ; C4 nettoyage ;
#   C5 nix build --rebuild de l'image.
# Usage (racine du dépôt) : poc/benchmarks/nix/b22-temoin.sh > poc/benchmarks/nix/resultats/b22-temoin.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
W=$HOME/.cache/supply-chain-poc/nix-b22
R=$W/racine; S="local?root=$R"
R21=$HOME/.cache/supply-chain-poc/nix-b21/racine
export XDG_CACHE_HOME=$W/xdg
T=$HOME/.cache/supply-chain-poc/nix-b22-temoin
ko() { echo "KO   $*"; }
cd "$ICI" || exit 1
echo "début : $(date -u +%FT%TZ) ; b22-temoin.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)… ; $(podman --version)"
podman image exists localhost/traefik:3.7.16 && { ko "une image localhost/traefik:3.7.16 existe déjà : rien n'est lancé"; exit 1; }
[ -z "$(podman ps -a -q --filter name=nix-b22-)" ] || { ko "des conteneurs nix-b22-* existent déjà : rien n'est lancé"; exit 1; }
rm -rf -- "$T"; mkdir -p "$T/x" "$T/config"
P=$(nix eval --raw ./b22#traefik.outPath); I=$(nix eval --raw ./b22#image.outPath)
[ -f "$R$I" ] || { ko "image absente : $R$I"; exit 1; }
narhash() { nix path-info --store "local?root=$1" --json --json-format 1 "$2" | jq -r '.[].narHash'; }

echo "## C1 : traefik dans les stores b21 et b22"
echo "     chemin b21 : $(nix eval --raw ./b21#traefik.outPath) ; b22 : $P"
echo "     NarHash b21 : $(narhash "$R21" "$P") ; b22 : $(narhash "$R" "$P")"
echo "     sha256 du binaire b21 : $(sha256sum < "$R21$P/bin/traefik" | cut -c1-16)… ; b22 : $(sha256sum < "$R$P/bin/traefik" | cut -c1-16)…"
echo "     image : $I ; NarHash $(narhash "$R" "$I") ; $(stat -c %s "$R$I") octets"

echo "## C2 : configuration et couches"
tar -xzf "$R$I" -C "$T/x"
C=$(jq -r '.[0].Config' "$T/x/manifest.json")
jq -c '.config | {Entrypoint, Cmd, User, ExposedPorts, Env}' "$T/x/$C" | sed 's/^/     config : /'
for l in $(jq -r '.[0].Layers[]' "$T/x/manifest.json"); do tar -tvf "$T/x/$l" 2>/dev/null; done > "$T/couches.txt"
echo "     couches : $(jq -r '.[0].Layers | length' "$T/x/manifest.json") ; entrées : $(wc -l < "$T/couches.txt")"
for f in etc/passwd etc/group; do
  t=$(grep -E " \.?/?$f( |$)" "$T/couches.txt" | head -1)
  echo "     $f : $(cut -c1 <<<"$t" | sed 's/-/fichier ordinaire/; s/l/lien symbolique/') ($(awk '{print $1, $2}' <<<"$t"))"
done
mkdir -p "$T/etc-x"
for l in $(jq -r '.[0].Layers[]' "$T/x/manifest.json"); do tar -xf "$T/x/$l" -C "$T/etc-x" --wildcards '*etc/passwd' '*etc/group' 2>/dev/null; done
echo "     passwd : $(tr '\n' '|' < "$T/etc-x/etc/passwd")"
echo "     group : $(tr '\n' '|' < "$T/etc-x/etc/group")"
echo "     /etc/traefik ou traefik.yml/.toml : $(grep -c -E '(^|/)etc/traefik(/|$)|traefik\.(ya?ml|toml)$' <(awk '{print $NF}' "$T/couches.txt") || true)"
echo "     chemins de store : $(sed -n 's|.*\(nix/store/[a-z0-9]\{32\}-[^/]*\).*|\1|p' "$T/couches.txt" | sort -u | sed 's|nix/store/[a-z0-9]*-||' | paste -sd' ' -)"
echo "     shell : $(grep -c -E '(^|/)(sh|bash|busybox)$' <(awk '{print $NF}' "$T/couches.txt") || true) ; ca-bundle.crt : $(grep -c 'ca-bundle.crt' "$T/couches.txt" || true)"

echo "## C3 : exécution par podman sans root (lecture seule, sans capacités, no-new-privileges, 127.0.0.1)"
ID=$(podman load -q -i "$R$I" | sed -n 's/^Loaded image: //p'); ID=$(podman images -q --no-trunc "$ID" | head -1); podman untag "$ID" > /dev/null
echo "     identifiant : ${ID:7:12} ; étiquette traefik:3.7.16 restante : $(podman image exists localhost/traefik:3.7.16 && echo OUI || echo non)"
DURCI=(--read-only --cap-drop=ALL --security-opt=no-new-privileges)
echo "     podman run ID version : $(podman run --rm "${DURCI[@]}" "$ID" version 2>&1 | tr -s ' ' | paste -sd';' -)"
cat > "$T/config/dyn.yml" <<'EOF'
http:
  routers:
    relais:
      rule: "PathPrefix(`/`)"
      entryPoints: [web]
      service: relais
  services:
    relais:
      loadBalancer:
        servers:
          - url: "http://127.0.0.1:8001"
EOF
chmod 0755 "$T/config"; chmod 0644 "$T/config/dyn.yml"
COMMUN=(--global.checkNewVersion=false --global.sendAnonymousUsage=false --log.level=INFO)
podman run -d --name nix-b22-entree "${DURCI[@]}" -p 127.0.0.1:18090:8000 -p 127.0.0.1:18092:8002 -v "$T/config/dyn.yml:/config/dyn.yml:ro" "$ID" \
  --entryPoints.web.address=:8000 --entryPoints.traefik.address=:8002 --api.insecure=true --api.dashboard=false \
  --providers.file.filename=/config/dyn.yml "${COMMUN[@]}" > /dev/null
podman run -d --name nix-b22-arriere "${DURCI[@]}" --network container:nix-b22-entree "$ID" \
  --entryPoints.web.address=:8001 --ping=true --ping.entryPoint=web "${COMMUN[@]}" > /dev/null
for _ in $(seq 40); do [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18090/ping)" = 200 ] && break; sleep 0.25; done
for n in nix-b22-entree nix-b22-arriere; do
  echo "     $n : état $(podman inspect -f '{{.State.Status}}' "$n") ; User déclaré « $(podman inspect -f '{{.Config.User}}' "$n") »"
  echo "     $n : podman top (user, uid, huser) : $(podman top "$n" user uid huser 2>&1 | tail -n +2 | tr -s ' ' | paste -sd';' -)"
  echo "     $n : /proc/<pid>/status Uid : $(awk '/^Uid:/ {print $2, $3, $4, $5}' "/proc/$(podman inspect -f '{{.State.Pid}}' "$n")/status" 2>/dev/null || echo illisible) ; CapEff : $(awk '/^CapEff:/ {print $2}' "/proc/$(podman inspect -f '{{.State.Pid}}' "$n")/status" 2>/dev/null)"
done
echo "     requête relayée /ping : HTTP $(curl -s -o "$T/p.txt" -w '%{http_code}' http://127.0.0.1:18090/ping) ; corps « $(cat "$T/p.txt") »"
echo "     /api/version : HTTP $(curl -s -o "$T/v.json" -w '%{http_code}' http://127.0.0.1:18092/api/version) ; $(jq -c . "$T/v.json" 2>/dev/null | cut -c1-200)"
echo "     /dashboard/ : HTTP $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18092/dashboard/)"
podman logs nix-b22-entree 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > "$T/entree.log"
echo "     journal de l'entrée : $(grep -c ' ERR ' "$T/entree.log" || true) ERR, $(grep -c ' WRN ' "$T/entree.log" || true) WRN, $(grep -c ' INF ' "$T/entree.log" || true) INF"
grep -E ' (ERR|WRN) ' "$T/entree.log" | cut -c1-220 | sed 's/^/       /' | head -5
echo "     exec /bin/sh : $(podman exec nix-b22-entree /bin/sh -c true > /dev/null 2>&1 && echo "ACCEPTÉ (anomalie)" || echo "refusé (pas de shell)")"
podman rm -f nix-b22-entree nix-b22-arriere > /dev/null 2>&1
echo "     sans argument :"
podman run -d --name nix-b22-nu "${DURCI[@]}" "$ID" > /dev/null; sleep 3
echo "       état $(podman inspect -f '{{.State.Status}} (code {{.State.ExitCode}})' nix-b22-nu)"
podman logs nix-b22-nu 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > "$T/nu.log"
echo "       journal : $(grep -c ' ERR ' "$T/nu.log" || true) ERR ; points d'entrée : $(grep -o -E 'entryPointName=[a-z]+|Starting provider[^ ]*' "$T/nu.log" | sort -u | paste -sd' ' -)"
grep -E ' (ERR|FTL) |permission denied|bind' "$T/nu.log" | sed 's/.*error opening listener: /…error opening listener: /' | cut -c1-300 | sed 's/^/       /' | head -3

echo "## C4 : nettoyage"
podman rm -f nix-b22-entree nix-b22-arriere nix-b22-nu > /dev/null 2>&1; podman rmi -f "$ID" > /dev/null 2>&1
echo "     conteneurs restants : $(podman ps -a --format '{{.Names}}' | grep -c 'nix-b22-' || true) ; image restante : $(podman images -q --no-trunc | grep -c -e "$ID" || true)"

echo "## C5 : reconstruction de l'image"
PUB=$(cat cache/cle-publique-openbao.txt)
mkdir -p "$W/build-c5"
if nix build --store "$S" --option substituters "" --option trusted-public-keys "$PUB" --option sandbox true --option sandbox-fallback false \
     --option build-dir "$W/build-c5" --rebuild --no-link ./b22#image > "$T/c5.log" 2>&1; then
  echo "     nix build --rebuild de l'image : sortie IDENTIQUE (code 0)"
else
  echo "     nix build --rebuild de l'image : ÉCHEC ou écart : $(grep -m2 -E 'error|differ' "$T/c5.log" | cut -c1-200 | paste -sd' ' -)"
fi
rm -rf -- "$T" "$W/build-c5"
echo "fin : $(date -u +%FT%TZ)"
