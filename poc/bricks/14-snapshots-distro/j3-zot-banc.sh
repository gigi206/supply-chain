#!/usr/bin/env bash
# Brique 14, J3 : banc hors ligne de la voie « Zot sert la copie », sans accord (aucune requête réseau, rien d'installé, ni le vrai
# Zot ni le cluster). Copie d'extras du banc réseau (66 fichiers : repodata et 58 rpm), Zot 2.1.22 et oras 1.3.6 de mise.toml.
# Zot jetable (dedupe comme le modèle stockage/zot.json, gc coupé), stockage sous ~/.cache/supply-chain-poc/14/j3/zot-banc-<horodatage>/,
# écoute sur 127.0.0.1 dans un espace de noms sans réseau (lo seul, monté ici). oras lit un fichier d'identifiants vide.
#   1. push des 66 fichiers, un par couche, chemins relatifs gardés ; nombre de couches, taille du manifeste, durée.
#   2. pull dans un dossier neuf ; liste et sha256 des fichiers comparés à ceux de la copie.
#   3. métadonnées seules : push et pull du seul dossier repodata ; repomd.xml et repomd.xml.asc à l'identique.
#   4. témoin : un octet d'un blob de rpm changé dans le stockage de Zot ; le pull doit échouer.
# Usage (racine du dépôt) : unshare --map-auto --map-root-user --net bash poc/bricks/14-snapshots-distro/j3-zot-banc.sh > poc/bricks/14-snapshots-distro/resultats/j3-zot-banc.log 2>&1
set -euo pipefail
export LC_ALL=C
ZOT=${ZOT:-$HOME/.local/share/mise/installs/aqua-project-zot-zot/2.1.22/zot}
ORAS=${ORAS:-$HOME/.local/share/mise/installs/aqua-oras-project-oras/1.3.6/oras}
J=$HOME/.cache/supply-chain-poc/14/j3
EXTRAS=$(find "$J" -maxdepth 1 -type d -name 'reseau-extras-*' | sort | tail -1)/copie/extras
court() { echo "~/${1#"$HOME"/}"; }
echo "# j3-zot-banc.sh, début $(date -u +%FT%TZ)"
i=$(awk 'NR > 2 {sub(":", "", $1); print $1}' /proc/self/net/dev | tr '\n' ' ')
[ "$i" = 'lo ' ] || { echo "KO   le banc doit tourner sans réseau (interfaces : $i)"; exit 1; }
ip link set lo up
Z=$J/zot-banc-$(date -u +%Y%m%dT%H%M%SZ); mkdir -p "$Z/store"
echo "sortie : $(court "$Z") ; interfaces : $i(lo monté)"
echo "zot : $(sha256sum "$ZOT" | cut -c1-16)… ; oras : $(sha256sum "$ORAS" | cut -c1-16)… ; $("$ORAS" version | head -1 | tr -s ' ')"
echo "copie : $(court "$EXTRAS") ; $(find "$EXTRAS" -type f | wc -l) fichiers ; $(du -sb "$EXTRAS" | cut -f1) octets"
cat > "$Z/zot.json" <<EOF
{"distSpecVersion": "1.1.1",
 "storage": {"rootDirectory": "$Z/store", "dedupe": true, "gc": false},
 "http": {"address": "127.0.0.1", "port": "5099"},
 "log": {"level": "warn", "output": "$Z/zot.log"}}
EOF
echo '{}' > "$Z/identifiants.json"
"$ZOT" serve "$Z/zot.json" > "$Z/zot.out" 2>&1 & zp=$!
trap 'kill $zp 2>/dev/null || true' EXIT
for n in $(seq 50); do curl -s -o /dev/null http://127.0.0.1:5099/v2/ && break; sleep 0.2; done
echo "zot : HTTP $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:5099/v2/) sur /v2/"
op() { "$ORAS" "$1" --plain-http --registry-config "$Z/identifiants.json" "${@:2}"; }
empreintes() { (cd "$1" && find . -type f -printf '%P\n' | sort | xargs -d '\n' sha256sum); }

echo "## 1. push de la copie d'extras, un fichier par couche"
mapfile -t F < <(cd "$EXTRAS" && find . -type f -printf '%P\n' | sort)
t0=$(date +%s.%N)
(cd "$EXTRAS" && op push 127.0.0.1:5099/banc/extras:v1 --artifact-type application/vnd.supply-chain-poc.depot-rpm \
  --export-manifest "$Z/manifeste-extras.json" "${F[@]}") > "$Z/push.out" 2>&1 || { echo "KO   push"; tail -3 "$Z/push.out"; exit 1; }
echo "push : $(python3 -I -c 'import sys; print(f"{float(sys.argv[2]) - float(sys.argv[1]):.2f}".replace(".", ","))' "$t0" "$(date +%s.%N)") s"
python3 -I - "$Z/manifeste-extras.json" "${#F[@]}" <<'PY'
import json, os, sys
m = json.load(open(sys.argv[1])); c = m.get('layers', [])
t = [l.get('annotations', {}).get('org.opencontainers.image.title', '') for l in c]
print(f"manifeste : {os.path.getsize(sys.argv[1])} octets ; {len(c)} couches pour {sys.argv[2]} fichiers ; {os.path.getsize(sys.argv[1]) / max(len(c), 1):.0f} octets par couche".replace('.', ','))
print(f"titres avec sous-dossier : {sum('/' in x for x in t)} ; exemple : {next((x for x in t if x.endswith('.rpm')), '-')}")
PY

echo "## 2. pull dans un dossier neuf, comparé à la copie"
t0=$(date +%s.%N)
op pull 127.0.0.1:5099/banc/extras:v1 -o "$Z/pull" > "$Z/pull.out" 2>&1 || { echo "KO   pull"; tail -3 "$Z/pull.out"; exit 1; }
echo "pull : $(python3 -I -c 'import sys; print(f"{float(sys.argv[2]) - float(sys.argv[1]):.2f}".replace(".", ","))' "$t0" "$(date +%s.%N)") s"
empreintes "$EXTRAS" > "$Z/copie.sha256"; empreintes "$Z/pull" > "$Z/pull.sha256"
if cmp -s "$Z/copie.sha256" "$Z/pull.sha256"; then echo "OK   $(wc -l < "$Z/pull.sha256") fichiers, mêmes chemins et mêmes sha256 (liste : $(sha256sum "$Z/pull.sha256" | cut -c1-16)…)"; else echo "KO   copie et pull diffèrent"; diff "$Z/copie.sha256" "$Z/pull.sha256" | head -5; exit 1; fi

echo "## 3. métadonnées seules"
mapfile -t R < <(cd "$EXTRAS" && find repodata -type f | sort)
(cd "$EXTRAS" && op push 127.0.0.1:5099/banc/extras-meta:v1 --artifact-type application/vnd.supply-chain-poc.depot-rpm-meta "${R[@]}") > "$Z/push-meta.out" 2>&1 || { echo "KO   push des métadonnées"; exit 1; }
op pull 127.0.0.1:5099/banc/extras-meta:v1 -o "$Z/pull-meta" > "$Z/pull-meta.out" 2>&1 || { echo "KO   pull des métadonnées"; exit 1; }
for f in repodata/repomd.xml repodata/repomd.xml.asc; do cmp -s "$EXTRAS/$f" "$Z/pull-meta/$f" && echo "OK   $f à l'identique" || { echo "KO   $f diffère"; exit 1; }; done
echo "métadonnées : $(find "$Z/pull-meta" -type f | wc -l) fichiers, $(du -sb "$Z/pull-meta" | cut -f1) octets"

echo "## 4. témoin : blob de rpm altéré dans le stockage de Zot"
d=$(python3 -I -c 'import json, sys; print(next(l["digest"] for l in json.load(open(sys.argv[1]))["layers"] if l.get("annotations", {}).get("org.opencontainers.image.title", "").endswith(".rpm")))' "$Z/manifeste-extras.json")
b=$(find "$Z/store" -type f -path "*/blobs/sha256/${d#sha256:}" | head -1)
echo "blob visé : ${d:0:23}… ($(stat -c %s "$b") octets, $(find "$Z/store" -type f -path "*/blobs/sha256/${d#sha256:}" | wc -l) emplacement(s))"
python3 -I - "$b" <<'PY'
import sys
p = sys.argv[1]; d = bytearray(open(p, 'rb').read()); d[len(d) // 2] ^= 0xff; open(p, 'wb').write(bytes(d))
PY
if op pull 127.0.0.1:5099/banc/extras:v1 -o "$Z/pull-altere" > "$Z/pull-altere.out" 2>&1; then
  echo "KO   pull passé malgré le blob altéré"
  n=$(cd "$Z/pull-altere" && sha256sum -c --quiet "$Z/copie.sha256" 2>/dev/null | grep -c FAILED || true); echo "     fichiers différents après le pull : $n"; exit 1
fi
echo "OK   pull refusé : $(grep -i -m1 -E 'error|mismatch|digest' "$Z/pull-altere.out" | sed "s#$HOME#~#g" | cut -c1-200)"
echo "OK   banc tenu"
echo "# fin $(date -u +%FT%TZ)"
