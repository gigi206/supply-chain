"""Borne pour cadrage-local-dev-js.md : sur les cas et les altérations du banc des lecteurs (diff_lecteurs.py --alterations N, même
suite aléatoire, tous types parcourus pour la consommer), lectures npm, pnpm et yarn que closure read accepte et dont une entrée
local n'est pas la racine (url « . ») : seules celles-là peuvent gagner dev. Le compte est une borne haute des écarts voulus.

Usage : python3 -I alterations_local_dev_js.py <binaire closure> <N> <dossier de travail neuf>"""
import collections
import json
import pathlib
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import diff_lecteurs as L  # noqa: E402

binaire, n, travail = sys.argv[1], int(sys.argv[2]), pathlib.Path(sys.argv[3])
if travail.exists():
    sys.exit(f"ARRÊT : {travail} existe déjà")
travail.mkdir(parents=True)
TYPES = ("npm", "pnpm", "yarn")


def locales(t, d):
    r = subprocess.run([binaire, "read", str(d), json.dumps([{"type": t}])], capture_output=True, text=True)
    try:
        sortie = json.loads(r.stdout)
    except ValueError:
        return None
    if any(pk.get("kind") == "refusal" for pk in sortie):
        return None
    return [e["name"] for pk in sortie for e in pk.get("entries", []) if e["source"] == "local" and (e.get("url") or ".") != "."]


borne = collections.Counter()
rnd = L.random.Random(1)
cas = list(L.cas())
for t, racine in cas:
    if t in TYPES:
        x = locales(t, racine)
        if x:
            borne[("cas", t)] += 1
for t, racine in cas:
    par_cas = 0
    for k, d in enumerate(L.alterations(t, racine, n, travail, rnd)):
        if t not in TYPES:
            continue
        x = locales(t, d)
        if x:
            borne[("altérations", t)] += 1
            par_cas += 1
    if par_cas:
        print(f"{racine.relative_to(L.CACHE)} [{t}] : {par_cas} altérations lues avec une entrée local hors racine")
for k, v in sorted(borne.items()):
    print(f"borne {k[0]} {k[1]} : {v}")
