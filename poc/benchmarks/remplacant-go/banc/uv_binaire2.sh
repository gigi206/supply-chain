#!/usr/bin/env bash
# Compléments UV-5 à UV-7 (cadrage-uv-binaire.md) : empreinte contrôlée par uv, voie A (closure --wheels sur un uv.lock, roues
# par le vrai pip), commandes d'uv 0.13.9. Isolement d'uv : celui de uv_binaire.sh. Rien n'est installé.
# Usage : bash uv_binaire2.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd); M=$BANC/../fermeture
UV=/nix/store/4hiil2hmzqxn2hj1mniz5xixqxwmzwhz-uv-0.13.9/bin/uv
PY=$(mise where python@3.13.12)/bin/python3.13
. "$(dirname "$0")/go_closure.sh"; GO=$GO_CLOSURE  # chaîne qui compile closure
CAS=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/uv-docker
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
for p in "$UV" "$PY" "$GO" "$CAS/src/uv.lock" "$CAS/nous/deps"; do [ -e "$p" ] || { echo "ARRÊT : $p absent"; exit 1; }; done
mkdir -p "$W"
propre() { sed "s|$W|<W>|g; s|$HOME|~|g; s/\x1b\[[0-9;]*m//g"; }
isole() { env -i HOME="$W/maison" TMPDIR="$W/tmp" UV_CACHE_DIR="$W/cache" UV_PROJECT_ENVIRONMENT="$W/venv" UV_PYTHON="$PY" \
  UV_PYTHON_DOWNLOADS=never UV_NO_CONFIG=1 UV_NO_PROGRESS=1 PATH=/usr/bin:/bin LANG=C.UTF-8 "$@"; }
mkdir -p "$W/maison" "$W/tmp"
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"

echo "-- UV-7 : commandes d'uv ($(isole "$UV" --version))"
for a in "" pip; do
  isole unshare -rn "$UV" $a --help > "$W/aide-$a.txt" 2>&1; echo "   uv $a --help : code $? ; $(sed -n '/^Commands:/,/^$/p' "$W/aide-$a.txt" | awk 'NR>1 && NF {print $1}' | tr '\n' ' ')"
  echo "   lignes qui portent « download » : $(grep -ic download "$W/aide-$a.txt")"; grep -i download "$W/aide-$a.txt" | sed 's/^/     /'
done

echo "-- UV-5 : empreinte de la roue click changée d'un chiffre"
cp -r "$CAS/src" "$W/projet"; chmod -R u+w "$W/projet"
python3 -I - "$W/projet/uv.lock" <<'PY'
import sys
f = sys.argv[1]; s = open(f).read()
v = "9b9f285302c6e3064f4330c05f05b81945b2a39544279343e6e7c5f27a9baddc"  # click-8.3.0-py3-none-any.whl
assert s.count(v) == 1
open(f, "w").write(s.replace(v, "8" + v[1:]))
PY
(cd "$W/projet" && isole "$UV" sync --frozen --no-build --no-install-project > "$W/uv5.log" 2>&1); echo "   code $?"
grep -v -e '^Downloading' -e '^ + ' "$W/uv5.log" | propre | cut -c1-260 | head -12 | sed 's/^/     /'
echo "   click dans l'environnement : $(find "$W/venv" -iname 'click-*' | wc -l) ; arbres click du cache : $(find "$W/cache" -iname 'click-*.dist-info' | wc -l)"

echo "-- UV-6 : closure fetch --wheels sur uv-docker, roues par le vrai pip"
(cd "$M" && env -u GOROOT CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod "$GO" build -trimpath -buildvcs=false -ldflags='-s -w -buildid=' \
  -o "$W/closure" ./cmd/closure) || exit 1
echo "   binaire : $(sha256sum "$W/closure" | cut -c1-64) ; pip : $("$PY" -I -B -m pip --version | cut -d' ' -f1,2)"
touch "$W/repere"
for v in avec sans; do
  o=(); [ $v = avec ] && o=(--wheels)
  t0=$(date +%s.%N)
  strace -f -qq -e trace=execve -o "$W/strace-$v" env CLOSURE_PYTHON="$PY" "$W/closure" fetch "$CAS/src" "$W/sortie-$v" \
    '[{"type": "uv"}]' ${o[@]+"${o[@]}"} > "$W/closure-$v.log" 2>&1; r=$?
  echo "== $v --wheels : code $r ; durée $(awk -v a="$t0" -v b="$(date +%s.%N)" 'BEGIN {printf "%.1f", b - a}') s"
  tail -n 4 "$W/closure-$v.log" | propre | cut -c1-260 | sed 's/^/     /'
  python3 -I - "$CAS/src/uv.lock" "$W/sortie-$v" "$CAS/nous" "$W/strace-$v" <<'PY'
import hashlib, json, pathlib, re, sys, tomllib
verrou, sortie, nous, trace = map(pathlib.Path, sys.argv[1:])
emp = {}
for p in tomllib.loads(verrou.read_text())["package"]:
    for a in p.get("wheels", []) + ([p["sdist"]] if "sdist" in p else []):
        emp[a["hash"].split(":")[1]] = a["url"].rsplit("/", 1)[1]
def sommes(d):
    return {x.name: hashlib.sha256(x.read_bytes()).hexdigest() for x in d.iterdir() if x.is_file()} if d.is_dir() else {}
pip, crates = sommes(sortie / "deps/pip"), sommes(sortie / "deps/cargo")
j = json.loads((sortie / "closure.json").read_text())
print(f"   closure.json : " + ", ".join(f"{k} {len(v)}" for k, v in j.items() if isinstance(v, list)))
roues = [n for n in pip if n.endswith(".whl")]
print(f"   deps/pip : {len(roues)} roues, {len(pip) - len(roues)} autres ; deps/cargo : {len(crates)}")
print(f"   empreintes du verrou présentes : {len(set(emp) & set(pip.values()))} sur {len(emp)} ; fichiers hors verrou : {sum(h not in emp for h in pip.values())}")
op, oc = sommes(nous / "deps/pip"), sommes(nous / "deps/cargo")
print(f"   identiques à l'oracle : sdists {sum(pip.get(n) == h for n, h in op.items())} sur {len(op)}, crates {sum(crates.get(n) == h for n, h in oc.items())} sur {len(oc)}")
ok, nok = {}, 0
suspens = {}
for l in trace.read_text(errors="replace").splitlines():
    m = re.match(r'(\d+) +execve\("([^"]+)".*?(<unfinished \.\.\.>|= (-?\d+).*)$', l)
    if m and m.group(4) is None:
        suspens[m.group(1)] = m.group(2)
        continue
    if m:
        p, code = m.group(2), m.group(4)
    else:
        m = re.match(r'(\d+) +<\.\.\. execve resumed>.*= (-?\d+)', l)
        if not m:
            continue
        p, code = suspens.pop(m.group(1)), m.group(2)
    if code == "0":
        k = "python3 (lien de closure)" if p.endswith("/bin/python3") else pathlib.Path(p).name
        ok[k] = ok.get(k, 0) + 1
    else:
        nok += 1
print(f"   programmes lancés : {ok} ; tentatives échouées : {nok}")
PY
done
echo "   Python de mise : $(find "$(dirname "$(dirname "$PY")")" -newer "$W/repere" | wc -l) entrée(s) modifiée(s)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
