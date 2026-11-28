#!/usr/bin/env bash
# Jalon B34 (28/11/2026) : G6 et G7 (d après b33-temoin.sh), l'image imageFinale (traefik complet, interface compilée par Nix) sous podman sans root,
# d'après b22-temoin.sh. Store de banc ~/.cache/supply-chain-poc/nix-b25, au commit courant (arbre propre exigé).
# Rien n'est publié ni signé, rien ne touche le cluster ; ports liés à 127.0.0.1, image lancée par identifiant (étiquette
# retirée dès le chargement), conteneurs et image effacés à la fin. Prédictions : resultats/b34-predictions.md.
#   T1 configuration et couches ; T2 exécution, /dashboard/ SANS api.dashboard=false, fichiers servis comparés à
#   webuiFinale ; T3 nettoyage ; T4 nix build --rebuild des 7 attributs construits par B34.
# Usage (racine du dépôt) : poc/benchmarks/nix/b34-temoin.sh > poc/benchmarks/nix/resultats/b34-journaux/b34-temoin.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
cd "$ICI" || exit 1
[ -z "$(git status --porcelain)" ] || { echo "KO   arbre non propre : rien n'est lancé"; exit 1; }
DEPOT=$(git rev-parse --show-toplevel); REV=$(git rev-parse HEAD)
W=$HOME/.cache/supply-chain-poc/nix-b25
R=$W/racine; S="local?root=$R"
export XDG_CACHE_HOME=$W/xdg
F="git+file://$DEPOT?dir=poc/benchmarks/nix/b34&rev=$REV"
T=$HOME/.cache/supply-chain-poc/nix-b34-temoin
ko() { echo "KO   $*"; }
echo "début : $(date -u +%FT%TZ) ; b34-temoin.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)… ; commit $REV ; $(podman --version)"
podman image exists localhost/traefik:3.7.16-complet && { ko "une image localhost/traefik:3.7.16-complet existe déjà : rien n'est lancé"; exit 1; }
[ -z "$(podman ps -a -q --filter name=nix-b34-)" ] || { ko "des conteneurs nix-b34-* existent déjà : rien n'est lancé"; exit 1; }
rm -rf -- "$T"; mkdir -p "$T/x" "$T/config"
I=$(nix eval --store "$S" --raw "$F#imageFinale.outPath"); U=$(nix eval --store "$S" --raw "$F#webuiFinale.outPath")
P=$(nix eval --store "$S" --raw "$F#traefikFinal.outPath")
[ -f "$R$I" ] || { ko "image absente : $R$I"; exit 1; }
echo "     image : $I ; $(stat -c %s "$R$I") octets ; sha256 $(sha256sum < "$R$I" | cut -c1-16)…"
echo "     traefik : $P ; binaire sha256 $(sha256sum < "$R$P/bin/traefik" | cut -c1-16)… ; webuiFinale : $U"

echo "## T1 : configuration et couches"
tar -xzf "$R$I" -C "$T/x"
C=$(jq -r '.[0].Config' "$T/x/manifest.json")
jq -c '.config | {Entrypoint, Cmd, User, ExposedPorts, Env}' "$T/x/$C" | sed 's/^/     config : /'
for l in $(jq -r '.[0].Layers[]' "$T/x/manifest.json"); do tar -tvf "$T/x/$l" 2>/dev/null; done > "$T/couches.txt"
echo "     couches : $(jq -r '.[0].Layers | length' "$T/x/manifest.json") ; entrées : $(wc -l < "$T/couches.txt")"
echo "     chemins de store : $(sed -n 's|.*\(nix/store/[a-z0-9]\{32\}-[^/]*\).*|\1|p' "$T/couches.txt" | sort -u | sed 's|nix/store/[a-z0-9]*-||' | paste -sd' ' -)"
echo "     shell : $(grep -c -E '(^|/)(sh|bash|busybox)$' <(awk '{print $NF}' "$T/couches.txt") || true) ; node : $(grep -c -E '(^|/)node$' <(awk '{print $NF}' "$T/couches.txt") || true) ; rustc/cargo : $(grep -c -E '(^|/)(rustc|cargo)$' <(awk '{print $NF}' "$T/couches.txt") || true)"

echo "## T2 : exécution par podman sans root (lecture seule, sans capacités, no-new-privileges, 127.0.0.1)"
ID=$(podman load -q -i "$R$I" | sed -n 's/^Loaded image: //p'); ID=$(podman images -q --no-trunc "$ID" | head -1); podman untag "$ID" > /dev/null
echo "     identifiant : ${ID:7:12} ; étiquette restante : $(podman image exists localhost/traefik:3.7.16-complet && echo OUI || echo non)"
DURCI=(--read-only --cap-drop=ALL --security-opt=no-new-privileges)
echo "     podman run ID version : $(podman run --rm "${DURCI[@]}" "$ID" version 2>&1 | tr -s ' ' | paste -sd';' -)"
COMMUN=(--global.checkNewVersion=false --global.sendAnonymousUsage=false --log.level=INFO)
podman run -d --name nix-b34-complet "${DURCI[@]}" -p 127.0.0.1:18190:8000 -p 127.0.0.1:18192:8002 "$ID" \
  --entryPoints.web.address=:8000 --entryPoints.traefik.address=:8002 --api.insecure=true --ping=true --ping.entryPoint=web \
  "${COMMUN[@]}" > /dev/null
for _ in $(seq 40); do [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18190/ping)" = 200 ] && break; sleep 0.25; done
n=nix-b34-complet
echo "     état $(podman inspect -f '{{.State.Status}}' "$n") ; User déclaré « $(podman inspect -f '{{.Config.User}}' "$n") »"
echo "     /proc/<pid>/status Uid : $(awk '/^Uid:/ {print $2, $3, $4, $5}' "/proc/$(podman inspect -f '{{.State.Pid}}' "$n")/status" 2>/dev/null || echo illisible) ; CapEff : $(awk '/^CapEff:/ {print $2}' "/proc/$(podman inspect -f '{{.State.Pid}}' "$n")/status" 2>/dev/null)"
echo "     /ping : HTTP $(curl -s -o "$T/p.txt" -w '%{http_code}' http://127.0.0.1:18190/ping) ; corps « $(cat "$T/p.txt") »"
echo "     /api/version : HTTP $(curl -s -o "$T/v.json" -w '%{http_code}' http://127.0.0.1:18192/api/version) ; $(jq -c . "$T/v.json" 2>/dev/null | cut -c1-200)"
echo "     /dashboard/ : HTTP $(curl -s -o "$T/d.html" -w '%{http_code}' http://127.0.0.1:18192/dashboard/) ; $(stat -c %s "$T/d.html") octets"
for f in $(grep -oE '(\./)?assets/[A-Za-z0-9_.-]+\.js' "$T/d.html" | sed 's|^\./||' | sort -u) assets/scriptVerificationWorker-C9wwA5Qa.js; do
  c=$(curl -s -o "$T/f" -w '%{http_code}' "http://127.0.0.1:18192/dashboard/$f")
  echo "     /dashboard/$f : HTTP $c ; $(cmp -s "$T/f" "$R$U/$f" && echo "IDENTIQUE à webuiFinale" || echo "DIFFÉRENT de webuiFinale")"
done
echo "     index.html servi et index.html de webuiFinale : $(cmp -s "$T/d.html" "$R$U/index.html" && echo identiques || echo "différents (traefik peut réécrire la base)")"
podman logs "$n" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > "$T/complet.log"
echo "     journal : $(grep -c ' ERR ' "$T/complet.log" || true) ERR, $(grep -c ' WRN ' "$T/complet.log" || true) WRN, $(grep -c ' INF ' "$T/complet.log" || true) INF"
grep -E ' (ERR|WRN) ' "$T/complet.log" | cut -c1-220 | sed 's/^/       /' | head -5
echo "     exec /bin/sh : $(podman exec "$n" /bin/sh -c true > /dev/null 2>&1 && echo "ACCEPTÉ (anomalie)" || echo "refusé (pas de shell)")"

echo "## T3 : nettoyage"
podman rm -f "$n" > /dev/null 2>&1; podman rmi -f "$ID" > /dev/null 2>&1
echo "     conteneurs restants : $(podman ps -a --format '{{.Names}}' | grep -c 'nix-b34-' || true) ; image restante : $(podman images -q --no-trunc | grep -c -e "$ID" || true)"

echo "## T4 : reconstruction (--rebuild) des 2 vendor nettoyés, des 2 liaisons, de l'interface, de traefik et de l'image"
PUB=$(cat cache/cle-publique-openbao.txt)
mkdir -p "$W/build-t4"
for a in liaisonRolldownFinale.cargoDeps liaisonLightningcssFinale.cargoDeps liaisonRolldownFinale liaisonLightningcssFinale webuiFinale traefikFinal imageFinale; do
  if nix build --store "$S" --option substituters "" --option trusted-public-keys "$PUB" --option sandbox true --option sandbox-fallback false \
       --option build-dir "$W/build-t4" --rebuild --no-link "$F#$a" > "$T/t4.log" 2>&1; then
    echo "     $a : sortie IDENTIQUE (code 0) ; $(date -u +%FT%TZ)"
  else
    echo "     $a : ÉCHEC ou écart : $(grep -m2 -E 'error|differ' "$T/t4.log" | cut -c1-200 | paste -sd' ' -)"
  fi
done
rm -rf -- "$T" "$W/build-t4"
echo "fin : $(date -u +%FT%TZ)"
