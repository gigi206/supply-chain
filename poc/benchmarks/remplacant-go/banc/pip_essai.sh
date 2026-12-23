#!/usr/bin/env bash
# Essai du code pip (cadrage-pip-binaire.md, « Prédictions des tests et de l'essai », écrites avant le code) : closure fetch
# --wheels sur pip-sigstore (réseau ouvert, PyPI), python3.13 de mise en tête du PATH, sous strace (execve) ; puis contrôles :
# code, refus, closure.json face à nous-roues/fermeture.json traduit (même demande, sans complément : hors_reseau.py:196),
# deps/ face à nous-roues/deps, nombre d'invocations de pip, programmes lancés, écritures sous le dossier de Python de mise.
# Usage : bash pip_essai.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
M=$(cd "$BANC/../fermeture" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/bin" "$W/maison"
MI=$HOME/.local/share/mise/installs
PY=$MI/python/3.13.12/bin
. "$(dirname "$0")/go_closure.sh"; GO=$GO_CLOSURE  # chaîne qui compile closure
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/pip-sigstore
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; commit $(git -C "$M" rev-parse --short HEAD)"
(cd "$M" && env -u GOROOT CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod "$GO" build -trimpath -buildvcs=false -ldflags='-s -w -buildid=' -o "$W/bin/closure" ./cmd/closure) || { echo "ARRÊT : construction"; exit 1; }
echo "binaire : $(sha256sum "$W/bin/closure" | cut -c1-16)"
touch "$W/repere"
o=$W/out
t0=$(date +%s)
env -i HOME="$W/maison" PATH="$PY:/usr/bin:/bin" strace -f -qq -e trace=execve -o "$W/strace.txt" \
  "$W/bin/closure" fetch "$F/src" "$o" '[{"type": "pip", "path": "install"}]' --wheels > "$W/essai.log" 2>&1; r=$?
echo "== pip-sigstore --wheels : code $r en $(( $(date +%s) - t0 )) s"
sed "s#$HOME#~#g; s#$W#<W>#g" "$W/essai.log" | grep -iE 'pip|refus|files,' | cut -c1-260 | sed 's/^/  journal : /'
python3 -I - "$o" "$F/nous-roues" "$W/strace.txt" "$W" "$HOME" "$BANC" <<'PY'
import collections, hashlib, json, os, pathlib, re, sys
o, nr, st, w, home, banc = sys.argv[1:7]
sys.path.insert(0, banc)
import diff_fermetures as D
o, nr = pathlib.Path(o), pathlib.Path(nr)
c = json.loads((o / "closure.json").read_text())
fs = c["files"]
print(f"  closure.json : {len(fs)} fichiers ; refus {len(c['refused'])} ; sous pip/ : {sum(1 for f in fs if f['path'].startswith('pip/'))} "
      f"(roues {sum(1 for f in fs if f['path'].startswith('pip/') and f['path'].endswith('.whl'))})")
ta = D.fermeture_traduite(nr / "fermeture.json")
print(f"  closure.json égal octet pour octet à nous-roues/fermeture.json traduit : {ta == (o / 'closure.json').read_text()}")
if ta != (o / "closure.json").read_text():
    a = {x["path"]: x for x in json.loads(ta)["files"]}
    b = {x["path"]: x for x in fs}
    print(f"    en moins {sorted(set(a) - set(b))[:3]} ; en plus {sorted(set(b) - set(a))[:3]} ; différents {[k for k in a if k in b and a[k] != b[k]][:3]}")
do, dg = D.deps(nr), D.deps(o)
print(f"  deps/ égaux à nous-roues/deps : {do == dg} ({len(dg)} fichiers)")
progs, echecs = collections.Counter(), collections.Counter()
suspens = {}  # strace -f : « execve(…) <unfinished ...> » puis « <... execve resumed> … = N » (passage 1 : 54 lancements perdus)


def compte(p, r):
    p = p.replace(w, "<W>").replace(home, "~")
    p = re.sub(r"<W>/out/tmp-pip/bin/python3", "<sortie>/tmp-pip/bin/python3", p)
    (progs if r == "0" else echecs)[p] += 1


for l in open(st):
    m = re.match(r'(\d+) +execve\("([^"]+)", .*\) = (-?\d+)', l)
    if m:
        compte(m.group(2), m.group(3))
        continue
    m = re.match(r'(\d+) +execve\("([^"]+)", .*<unfinished \.\.\.>', l)
    if m:
        suspens[m.group(1)] = m.group(2)
        continue
    m = re.match(r'(\d+) +<\.\.\. execve resumed>.*= (-?\d+)', l)
    if m:
        compte(suspens.pop(m.group(1)), m.group(2))
pip = sum(n for p, n in progs.items() if p.endswith("tmp-pip/bin/python3"))
print(f"  invocations de python3 (lien de closure) : {pip} (sonde comprise)")
print(f"  programmes lancés : {dict(sorted(progs.items()))}")
print(f"  tentatives échouées (execve ≠ 0) : {dict(sorted(echecs.items()))}")
print(f"  dossier tmp-pip restant : {(o / 'tmp-pip').exists()}")
PY
n=$(find "$MI/python/3.13.12" -newer "$W/repere" | wc -l)
echo "  dossier de Python de mise : $n entrée(s) modifiée(s) depuis le début"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
