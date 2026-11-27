#!/usr/bin/env bash
# Jalon B19 (27/11/2026) : image non root de sample-app (« Non root d'abord »). Prédictions : resultats/b19-predictions.md.
# Construit l'image b19 dans le store d'ITÉRATION de B18 (jamais publié depuis ce store), lit ses couches et sa configuration,
# puis l'exécute avec podman sans root, à côté de l'image b18 (témoin : root). Images lancées par identifiant (les deux portent
# sample-app:1.0.0), étiquette retirée aussitôt, conteneurs et images effacés à la fin.
# NE SE RELANCE PLUS TEL QUEL depuis le 27/11/2026 : le store d'itération nix-b18 a été effacé (ménage, après la construction de
# référence de B19, NarHash identique). Mesures dans resultats/b19-temoin.log et resultats/b19.md.
# Usage (racine du dépôt) : poc/benchmarks/nix/b19-temoin.sh > poc/benchmarks/nix/resultats/b19-temoin.log 2>&1
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
B18=$HOME/.cache/supply-chain-poc/nix-b18
R=$B18/racine; S="local?root=$R"
W=$HOME/.cache/supply-chain-poc/nix-b19-temoin
export XDG_CACHE_HOME=$B18/xdg
ko() { echo "KO   $*"; }
echo "début : $(date -u +%FT%TZ) ; b19-temoin.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)… ; $(podman --version)"
podman image exists localhost/sample-app:1.0.0 && { ko "une image localhost/sample-app:1.0.0 existe déjà : rien n'est lancé"; exit 1; }
rm -rf -- "$W"; mkdir -p "$W"

echo "## C1 : construction dans le store d'itération (B18)"
I19=$(nix build --store "$S" --option substituters "" --option sandbox true --option sandbox-fallback false \
  --option build-dir "$B18/build" --no-link --print-out-paths ./b19#image 2> "$W/build.err") || { ko "construction : $(grep -m1 error "$W/build.err")"; exit 1; }
I18=$(nix path-info --store "$S" "$(nix eval --raw ./b18#image.outPath)")
W19=$(nix eval --raw ./b19#web.outPath)
echo "     b19 : $I19 ; NarHash $(nix path-info --store "$S" --json --json-format 1 "$I19" | jq -r '.[].narHash')"
echo "     b18 (témoin) : $I18"

echo "## C2 : couches et configuration de l'image b19"
mkdir -p "$W/x"; tar -xzf "$R$I19" -C "$W/x"
C=$(jq -r '.[0].Config' "$W/x/manifest.json")
jq -c '.config | {User, ExposedPorts, Env, Cmd}' "$W/x/$C" | sed 's/^/     config : /'
for l in $(jq -r '.[0].Layers[]' "$W/x/manifest.json"); do tar -tvf "$W/x/$l" 2>/dev/null; done > "$W/couches.txt"
for f in etc/passwd etc/group; do
  t=$(grep -E " \.?/?$f( |$)" "$W/couches.txt" | head -1)
  echo "     $f : $(cut -c1 <<<"$t" | sed 's/-/fichier ordinaire/; s/l/lien symbolique/') ($(awk '{print $1, $2}' <<<"$t"))"
done
for l in $(jq -r '.[0].Layers[]' "$W/x/manifest.json"); do tar -xf "$W/x/$l" -C "$W/x" --wildcards '*etc/passwd' '*etc/group' 2>/dev/null; done   # membres « ./etc/… »
echo "     passwd : $(tr '\n' '|' < "$W/x/etc/passwd")"
echo "     group : $(tr '\n' '|' < "$W/x/etc/group")"
echo "     chemins de store : $(sed -n 's|.*\(nix/store/[a-z0-9]\{32\}-[^/]*\).*|\1|p' "$W/couches.txt" | sort -u | sed 's|nix/store/[a-z0-9]*-||' | paste -sd' ' -)"
echo "     shell : $(grep -c -E '(^|/)(sh|bash)$' <(awk '{print $NF}' "$W/couches.txt") || true) ; ca-bundle.crt : $(grep -c 'ca-bundle.crt' "$W/couches.txt" || true)"

echo "## C3 : exécution par podman sans root (lecture seule, sans capacités, no-new-privileges, 127.0.0.1)"
charger() { local id; id=$(podman load -q -i "$1" | sed -n 's/^Loaded image: //p'); id=$(podman images -q --no-trunc "$id" | head -1); podman untag "$id" > /dev/null; echo "$id"; }
ID18=$(charger "$R$I18"); ID19=$(charger "$R$I19")
echo "     identifiants : b18 ${ID18:7:12} ; b19 ${ID19:7:12} ; étiquette sample-app:1.0.0 restante : $(podman image exists localhost/sample-app:1.0.0 && echo OUI || echo non)"
lancer() { # lancer <nom> <id> <port>
  podman run -d --name "$1" --read-only --cap-drop=ALL --security-opt=no-new-privileges -p "127.0.0.1:$3:8080" "$2" > /dev/null
  for _ in $(seq 40); do curl -sf "http://127.0.0.1:$3/version" > /dev/null && break; sleep 0.25; done
}
idx=$(sha256sum < "$R$W19/index.html" | cut -c1-64)
for c in "b18 $ID18 18080" "b19 $ID19 18081"; do
  set -- $c; n=nix-$1-temoin
  lancer "$n" "$2" "$3"
  echo "     $1 : état $(podman inspect -f '{{.State.Status}}' "$n") ; User déclaré « $(podman inspect -f '{{.Config.User}}' "$n") »"
  echo "     $1 : podman top (user, uid, huser) : $(podman top "$n" user uid huser 2>&1 | tail -n +2 | tr -s ' ' | paste -sd';' -)"
  echo "     $1 : /proc/<pid>/status Uid : $(awk '/^Uid:/ {print $2, $3, $4, $5}' "/proc/$(podman inspect -f '{{.State.Pid}}' "$n")/status" 2>/dev/null || echo illisible)"
  echo "     $1 : GET /version → « $(curl -s "http://127.0.0.1:$3/version" | tr -d '\n') » ; GET / sha256 $( [ "$(curl -s "http://127.0.0.1:$3/" | sha256sum | cut -c1-64)" = "$idx" ] && echo "égal à index.html de web" || echo DIFFÉRENT)"
  echo "     $1 : journal : $(podman logs "$n" 2>&1 | head -1)"
done
echo "     b19 : exec /bin/sh : $(podman exec nix-b19-temoin /bin/sh -c true > /dev/null 2>&1 && echo "ACCEPTÉ (anomalie)" || echo "refusé (pas de shell)")"

echo "## C4 : nettoyage"
podman rm -f nix-b18-temoin nix-b19-temoin > /dev/null 2>&1; podman rmi -f "$ID18" "$ID19" > /dev/null 2>&1
echo "     conteneurs restants : $(podman ps -a --format '{{.Names}}' | grep -c 'nix-b1[89]-temoin' || true) ; images restantes : $(podman images -q --no-trunc | grep -c -e "$ID18" -e "$ID19" || true)"
rm -rf -- "$W"
echo "fin : $(date -u +%FT%TZ)"
