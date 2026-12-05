"""Prévision pour cadrage-local-dev.md : sur les cas sans altération et sur les altérations du banc des lecteurs
(diff_lecteurs.py --alterations N, même suite aléatoire, tous types parcourus pour la consommer), lectures pipfile, composer et
poetry dont closure read rend une entrée local, ou file pour poetry : ce sont les seules que la correction peut changer.

Usage : python3 -I alterations_local_dev.py <binaire closure> <N> <dossier de travail neuf>"""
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
TYPES = ("pipfile", "composer", "poetry")


def touchees(t, d):
    r = subprocess.run([binaire, "read", str(d), json.dumps([{"type": t}])], capture_output=True, text=True)
    try:
        sortie = json.loads(r.stdout)
    except ValueError:
        return []
    return [f"{e['name']} {e['source']} {e.get('url')!r}" for pk in sortie for e in pk.get("entries", [])
            if e["source"] == "local" or (t == "poetry" and e["source"] == "file")]


vus, avec = {"cas": 0, "altérations": 0}, {"cas": 0, "altérations": 0}
rnd = L.random.Random(1)  # la suite de diff_lecteurs (random.Random(1), un seul générateur pour tous les cas)
cas = list(L.cas())
for t, racine in cas:
    if t in TYPES:
        vus["cas"] += 1
        x = touchees(t, racine)
        if x:
            avec["cas"] += 1
            print(f"{racine.relative_to(L.CACHE)} [{t}] : {x}")
for t, racine in cas:
    for k, d in enumerate(L.alterations(t, racine, n, travail, rnd)):
        if t not in TYPES:
            continue
        vus["altérations"] += 1
        x = touchees(t, d)
        if x:
            avec["altérations"] += 1
            print(f"{racine.relative_to(L.CACHE)} [{t}] (altération {k}) : {x}")
for k in vus:
    print(f"{k} pipfile, composer, poetry : {vus[k]} ; dont une entrée local (ou file de poetry) : {avec[k]}")
