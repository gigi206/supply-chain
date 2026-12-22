#!/usr/bin/env bash
# Mesures UV-1 à UV-4 (cadrage-uv-binaire.md, section 4) : ce que le vrai uv laisse sur le disque et ce qu'il exécute.
# uv 0.13.9 du magasin Nix, rien n'est installé hors du dossier de travail. Chaque lancement : env -i, copie neuve du projet,
# HOME, UV_CACHE_DIR, TMPDIR et environnement virtuel neufs, UV_PYTHON_DOWNLOADS=never, UV_NO_CONFIG=1, --frozen.
# Réseau ouvert vers PyPI pour UV-1, UV-2 et UV-4 ; UV-3 et son témoin sous unshare -rn.
# Usage : bash uv_binaire.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
UV=/nix/store/4hiil2hmzqxn2hj1mniz5xixqxwmzwhz-uv-0.13.9/bin/uv
PY=$(mise where python@3.13.12)/bin/python3.13
SRC=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/uv-docker/src
ROUES=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/img/uv-docker/nous/deps/pip
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
for p in "$UV" "$PY" "$SRC/uv.lock" "$ROUES"; do [ -e "$p" ] || { echo "ARRÊT : $p absent"; exit 1; }; done
mkdir -p "$W"
propre() { sed "s|$W|<W>|g; s|$HOME|~|g; s/\x1b\[[0-9;]*m//g"; }
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
echo "uv : $(env -i HOME="$W" UV_NO_CONFIG=1 "$UV" --version) ; .uv-wrapped $(sha256sum "$(dirname "$UV")/.uv-wrapped" | cut -c1-16)"
echo "python : $("$PY" --version) ; uv.lock $(sha256sum "$SRC/uv.lock" | cut -c1-16)"

preparer() { mkdir -p "$W/$1/maison" "$W/$1/tmp"; cp -r "$SRC" "$W/$1/projet"; chmod -R u+w "$W/$1/projet"; }
# lancer <nom> <ouvert|coupe> <options de uv sync>...
lancer() {
  local n=$1 res=$2 d=$W/$1; shift 2
  local pre=(); [ "$res" = coupe ] && pre=(unshare -rn)
  local avant; avant=$(sha256sum < "$d/projet/uv.lock")
  local t0 r; t0=$(date +%s.%N)
  (cd "$d/projet" && ${pre[@]+"${pre[@]}"} strace -f -qq -e trace=execve -o "$d/strace" \
    env -i HOME="$d/maison" TMPDIR="$d/tmp" UV_CACHE_DIR="$d/cache" UV_PROJECT_ENVIRONMENT="$d/venv" UV_PYTHON="$PY" \
    UV_PYTHON_DOWNLOADS=never UV_NO_CONFIG=1 UV_NO_PROGRESS=1 PATH=/usr/bin:/bin LANG=C.UTF-8 \
    "$UV" sync --frozen "$@" > "$d/log" 2>&1); r=$?
  echo "== $n : code $r ; réseau $res ; options : $* ; durée $(awk -v a="$t0" -v b="$(date +%s.%N)" 'BEGIN {printf "%.2f", b - a}') s"
  echo "   verrou inchangé : $([ "$avant" = "$(sha256sum < "$d/projet/uv.lock")" ] && echo oui || echo NON)"
  echo "   sortie (6 premières et 6 dernières lignes, $(wc -l < "$d/log") en tout) :"
  { head -n 6 "$d/log"; echo ...; tail -n 6 "$d/log"; } | propre | cut -c1-300 | sed 's/^/     /'
  echo "   programmes réussis : $(grep 'execve(' "$d/strace" | grep '= 0$' | grep -o 'execve("[^"]*"' | propre | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
}

echo "-- UV-1 et UV-4 : uv sync --frozen --no-build --no-install-project"
preparer uv1
lancer uv1 ouvert --no-build --no-install-project
python3 -I "$BANC/uv_cache.py" "$SRC/uv.lock" "$W/uv1/cache" "$W/uv1/maison" "$W/uv1/tmp" "$W/uv1/venv"
echo "-- UV-1, témoin : une roue du verrou posée dans une copie du cache doit être trouvée"
cp -r "$W/uv1/cache" "$W/temoin-cache"
T=$(find "$ROUES" -maxdepth 1 -name 'click-*.whl' | head -1); echo "   roue posée : $(basename "$T")"
cp "$T" "$W/temoin-cache/objet-sans-nom"
python3 -I "$BANC/uv_cache.py" "$SRC/uv.lock" "$W/temoin-cache"

echo "-- UV-2 : canari dans le backend de construction du projet, sous --no-build"
for v in sans avec; do
  preparer "uv2-$v"
  python3 -I - "$W/uv2-$v/projet" "$W/uv2-$v/canari" <<'PY'
import re, sys
p, c = sys.argv[1:]
f = p + "/pyproject.toml"
s = open(f).read()
n = s.replace('requires = ["hatchling"]\nbuild-backend = "hatchling.build"', 'requires = []\nbuild-backend = "backend_banc"\nbackend-path = ["."]')
assert n != s
open(f, "w").write(n)
open(p + "/backend_banc.py", "w").write(f"open({c!r}, 'w').write('charge')\nraise SystemExit('canari du banc')\n")
PY
done
lancer uv2-sans ouvert --no-build
echo "   canari : $([ -e "$W/uv2-sans/canari" ] && echo déclenché || echo non)"
lancer uv2-avec ouvert --no-build --no-install-project
echo "   canari : $([ -e "$W/uv2-avec/canari" ] && echo déclenché || echo non)"

echo "-- UV-3 : click sans roue au verrou, --no-build, cache vide, sans réseau ; témoin : verrou intact, sans réseau"
preparer uv3; preparer uv3-temoin
python3 -I - "$W/uv3/projet/uv.lock" <<'PY'
import re, sys
f = sys.argv[1]; s = open(f).read()
b = s.split("[[package]]\n")
i = [k for k, x in enumerate(b) if x.startswith('name = "click"\n')]
assert len(i) == 1
n = re.sub(r"wheels = \[\n(?:    .*\n)*\]\n", "", b[i[0]])
assert n != b[i[0]]
b[i[0]] = n
open(f, "w").write("[[package]]\n".join(b))
PY
lancer uv3 coupe --no-build --no-install-project
lancer uv3-temoin coupe --no-build --no-install-project
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
