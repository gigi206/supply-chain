#!/usr/bin/env bash
# Jalon B23 (27/11/2026) : sources de configuration de traefik sur l'image de B22 (store ~/.cache/supply-chain-poc/nix-b22).
# Podman sans root, conteneurs durcis comme en B22, ports liés à 127.0.0.1, image lancée par identifiant (étiquette retirée
# dès le chargement), conteneurs et image effacés à la fin. Rien ne touche le cluster. Prédictions : resultats/b23-predictions.md (S1-S5).
# Usage (racine du dépôt) : poc/benchmarks/nix/b23-config.sh > poc/benchmarks/nix/resultats/b23-config.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
cd "$ICI" || exit 1
R=$HOME/.cache/supply-chain-poc/nix-b22/racine
T=$HOME/.cache/supply-chain-poc/nix-b23-config
echo "début : $(date -u +%FT%TZ) ; b23-config.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)… ; $(podman --version)"
podman image exists localhost/traefik:3.7.16 && { echo "KO   une image localhost/traefik:3.7.16 existe déjà : rien n'est lancé"; exit 1; }
[ -z "$(podman ps -a -q --filter name=nix-b23-)" ] || { echo "KO   des conteneurs nix-b23-* existent déjà : rien n'est lancé"; exit 1; }
I=$(nix eval --raw ./b22#image.outPath)
[ -f "$R$I" ] || { echo "KO   image absente : $R$I"; exit 1; }
rm -rf -- "$T"; mkdir -p "$T"; chmod 0755 "$T"
ID=$(podman load -q -i "$R$I" | sed -n 's/^Loaded image: //p'); ID=$(podman images -q --no-trunc "$ID" | head -1); podman untag "$ID" > /dev/null
echo "     image : $I ; identifiant ${ID:7:12} ; WorkingDir « $(podman image inspect -f '{{.Config.WorkingDir}}' "$ID") »"
DURCI=(--read-only --cap-drop=ALL --security-opt=no-new-privileges -p 127.0.0.1:18090:8000 -p 127.0.0.1:18092:8002 -p 127.0.0.1:18093:8003)
COMMUN=(--global.checkNewVersion=false --global.sendAnonymousUsage=false --log.level=INFO)
cat > "$T/traefik.yml" <<'EOF'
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
chmod 0644 "$T/traefik.yml"
code() { curl -s -o /dev/null -w '%{http_code}' "$1"; }
attendre() { for _ in $(seq 40); do [ "$(code "$1")" != 000 ] && return; sleep 0.25; done; }
releve() { # $1 conteneur
  echo "       état : $(podman inspect -f '{{.State.Status}} (code {{.State.ExitCode}})' "$1")"
  podman logs "$1" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > "$T/$1.log"
  echo "       chargement : $(grep -o -E 'Configuration loaded from [^"]*' "$T/$1.log" | sed 's/ *$//' | sort -u | paste -sd';' -)"
  echo "       journal : $(grep -c ' ERR ' "$T/$1.log" || true) ERR, $(grep -c ' WRN ' "$T/$1.log" || true) WRN ; points d'entrée : $(grep -o -E 'entryPointName=[a-z]+' "$T/$1.log" | sort -u | paste -sd' ' -)"
  grep -E ' (ERR|FTL) ' "$T/$1.log" | cut -c1-220 | sed 's/^/         /' | head -3
}

echo "## S1 : fichier /etc/traefik/traefik.yml + drapeau --entryPoints.web.address=:8003"
podman run -d --name nix-b23-s1 "${DURCI[@]}" -v "$T/traefik.yml:/etc/traefik/traefik.yml:ro" "$ID" --entryPoints.web.address=:8003 "${COMMUN[@]}" > /dev/null
attendre http://127.0.0.1:18090/ping; sleep 0.5
echo "       /ping sur :8000 : HTTP $(code http://127.0.0.1:18090/ping) ; /ping sur :8003 : HTTP $(code http://127.0.0.1:18093/ping)"
releve nix-b23-s1; podman rm -f nix-b23-s1 > /dev/null 2>&1

echo "## S2 : drapeaux (API activée) + variable TRAEFIK_API_DASHBOARD=false"
podman run -d --name nix-b23-s2 "${DURCI[@]}" -e TRAEFIK_API_DASHBOARD=false "$ID" \
  --entryPoints.web.address=:8000 --entryPoints.traefik.address=:8002 --api.insecure=true "${COMMUN[@]}" > /dev/null
attendre http://127.0.0.1:18092/api/version; sleep 0.5
echo "       /api/version : HTTP $(code http://127.0.0.1:18092/api/version) ; /dashboard/ : HTTP $(code http://127.0.0.1:18092/dashboard/)"
releve nix-b23-s2; podman rm -f nix-b23-s2 > /dev/null 2>&1

echo "## S3 : variables seules, sans argument"
podman run -d --name nix-b23-s3 "${DURCI[@]}" -e TRAEFIK_ENTRYPOINTS_WEB_ADDRESS=:8000 -e TRAEFIK_ENTRYPOINTS_TRAEFIK_ADDRESS=:8002 \
  -e TRAEFIK_API_INSECURE=true -e TRAEFIK_API_DASHBOARD=false -e TRAEFIK_GLOBAL_CHECKNEWVERSION=false -e TRAEFIK_GLOBAL_SENDANONYMOUSUSAGE=false "$ID" > /dev/null
attendre http://127.0.0.1:18092/api/version; sleep 0.5
echo "       /api/version : HTTP $(code http://127.0.0.1:18092/api/version) ; /dashboard/ : HTTP $(code http://127.0.0.1:18092/dashboard/)"
releve nix-b23-s3; podman rm -f nix-b23-s3 > /dev/null 2>&1

echo "## S4 : fichier /traefik.yml (répertoire de travail), sans argument"
if podman run -d --name nix-b23-s4 "${DURCI[@]}" -v "$T/traefik.yml:/traefik.yml:ro" "$ID" > "$T/s4.out" 2>&1; then
  attendre http://127.0.0.1:18090/ping; sleep 0.5
  echo "       /ping sur :8000 : HTTP $(code http://127.0.0.1:18090/ping)"
  releve nix-b23-s4
else
  echo "       lancement refusé : $(tr '\n' ' ' < "$T/s4.out" | cut -c1-220)"
fi
podman rm -f nix-b23-s4 > /dev/null 2>&1

echo "## S5 : nettoyage"
podman rm -f nix-b23-s1 nix-b23-s2 nix-b23-s3 nix-b23-s4 > /dev/null 2>&1; podman rmi -f "$ID" > /dev/null 2>&1
echo "     conteneurs restants : $(podman ps -a --format '{{.Names}}' | grep -c 'nix-b23-' || true) ; image restante : $(podman images -q --no-trunc | grep -c -e "$ID" || true)"
rm -rf -- "$T"
echo "fin : $(date -u +%FT%TZ)"
