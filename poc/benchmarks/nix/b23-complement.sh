#!/usr/bin/env bash
# Jalon B23, additif (27/11/2026) : S1b (drapeaux sur des clés absentes du fichier), P1 (fichiers ajoutés à webui/static
# comparés à webui/public du commit), X1 (--exclude-vcs de GNU tar sur un arbre témoin). Même banc et mêmes précautions
# que b23-archive.sh et b23-config.sh ; tout est effacé à la fin. Prédictions : resultats/b23-predictions.md (additif).
# Usage (racine du dépôt) : poc/benchmarks/nix/b23-complement.sh > poc/benchmarks/nix/resultats/b23-complement.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
cd "$ICI" || exit 1
W=$HOME/.cache/supply-chain-poc/nix-b23
R22=$HOME/.cache/supply-chain-poc/nix-b22/racine
GIT=$HOME/.cache/supply-chain-poc/nix-b21/racine$(nix eval --raw ./b21#traefik.src.outPath)
V=3.7.16
echo "début : $(date -u +%FT%TZ) ; b23-complement.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)… ; $(podman --version) ; $(tar --version | head -1)"
[ -e "$W" ] && { echo "KO   $W existe déjà : rien n'est lancé"; exit 1; }
podman image exists localhost/traefik:3.7.16 && { echo "KO   une image localhost/traefik:3.7.16 existe déjà : rien n'est lancé"; exit 1; }
[ -z "$(podman ps -a -q --filter name=nix-b23-)" ] || { echo "KO   des conteneurs nix-b23-* existent déjà : rien n'est lancé"; exit 1; }
mkdir -p "$W/racine" "$W/archive" "$W/conf" "$W/x1/arbre/sous/.git" "$W/x1/sortie"

echo "## S1b : fichier /etc/traefik/traefik.yml + drapeaux sur des clés absentes du fichier"
cat > "$W/conf/traefik.yml" <<'EOF'
global:
  checkNewVersion: false
  sendAnonymousUsage: false
log:
  level: INFO
entryPoints:
  web:
    address: ":8000"
ping:
  entryPoint: web
EOF
chmod 0755 "$W/conf"; chmod 0644 "$W/conf/traefik.yml"
I=$(nix eval --raw ./b22#image.outPath)
ID=$(podman load -q -i "$R22$I" | sed -n 's/^Loaded image: //p'); ID=$(podman images -q --no-trunc "$ID" | head -1); podman untag "$ID" > /dev/null
code() { curl -s -o /dev/null -w '%{http_code}' "$1"; }
podman run -d --name nix-b23-s1b --read-only --cap-drop=ALL --security-opt=no-new-privileges -p 127.0.0.1:18090:8000 -p 127.0.0.1:18092:8002 \
  -v "$W/conf/traefik.yml:/etc/traefik/traefik.yml:ro" "$ID" --api.insecure=true --entryPoints.traefik.address=:8002 > /dev/null
for _ in $(seq 40); do [ "$(code http://127.0.0.1:18090/ping)" = 200 ] && break; sleep 0.25; done; sleep 0.5
echo "     /ping sur :8000 : HTTP $(code http://127.0.0.1:18090/ping) ; /api/version sur :8002 : HTTP $(code http://127.0.0.1:18092/api/version)"
podman logs nix-b23-s1b 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > "$W/s1b.log"
echo "     état : $(podman inspect -f '{{.State.Status}}' nix-b23-s1b) ; journal : $(grep -c ' ERR ' "$W/s1b.log" || true) ERR ; points d'entrée : $(grep -o -E 'entryPointName=[a-z]+' "$W/s1b.log" | sort -u | paste -sd' ' -)"
podman rm -f nix-b23-s1b > /dev/null 2>&1; podman rmi -f "$ID" > /dev/null 2>&1
echo "     conteneurs restants : $(podman ps -a --format '{{.Names}}' | grep -c 'nix-b23-' || true) ; image restante : $(podman images -q --no-trunc | grep -c -e "$ID" || true)"

echo "## P1 : fichiers de webui/static absents du commit, comparés à webui/public"
J=$(nix store prefetch-file --store "local?root=$W/racine" --json --hash-type sha256 "https://github.com/traefik/traefik/releases/download/v$V/traefik-v$V.src.tar.gz")
F=$W/racine$(jq -r .storePath <<<"$J")
echo "     archive : sha256 $(sha256sum < "$F" | cut -c1-16)…"
tar -xzf "$F" -C "$W/archive" --no-same-owner --no-same-permissions
n_id=0; n_autre=0
while IFS= read -r f; do
  [ -e "$GIT/webui/$f" ] && continue
  rel=${f#static/}
  if [ -f "$GIT/webui/public/$rel" ] && cmp -s "$GIT/webui/public/$rel" "$W/archive/webui/$f"; then n_id=$((n_id+1))
  else n_autre=$((n_autre+1)); echo "       sans double identique sous public : $f ($(stat -c %s "$W/archive/webui/$f") octets)"; fi
done < <(cd "$W/archive/webui" && find static -type f | sort)
echo "     identiques à webui/public : $n_id ; sans double identique : $n_autre"
echo "     JS : $(cd "$W/archive/webui" && find static -type f -name '*.js' -printf '%P (%s octets) ' )"

echo "## X1 : --exclude-vcs de GNU tar sur un arbre témoin"
cd "$W/x1/arbre" || exit 1
printf 'x\n' > fichier; printf 'x\n' > .gitignore; printf 'x\n' > .gitattributes; printf 'x\n' > .git/HEAD
printf 'x\n' > sous/fichier; printf 'x\n' > sous/.gitignore; printf 'x\n' > sous/.gitattributes; printf 'x\n' > sous/.git/HEAD
tar cf "$W/x1/t.tar" --exclude-vcs .
echo "     entrées gardées : $(tar tf "$W/x1/t.tar" | sort | paste -sd' ' -)"
cd "$ICI" || exit 1

echo "## Nettoyage"
chmod -R u+w "$W" 2>/dev/null; rm -rf -- "$W"
echo "     banc restant : $([ -e "$W" ] && echo OUI || echo non)"
echo "fin : $(date -u +%FT%TZ)"
