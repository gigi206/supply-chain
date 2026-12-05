"""Prévision pour cadrage-pipfile-formes.md : parmi les altérations du banc des lecteurs (diff_lecteurs.py --alterations N, même
suite aléatoire, tous types parcourus pour la consommer), celles des Pipfile.lock dont une entrée n'est ni git, ni version, ni
path seul (chaîne) : ce sont les seules que la règle proposée peut faire passer d'admis à refusé. Pour chacune : sortie de
closure read (binaire donné) et forme de l'entrée.

Usage : python3 -I alterations_pipfile.py <binaire closure> <N> <dossier de travail neuf>"""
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
rnd = L.random.Random(1)  # la suite de diff_lecteurs (random.Random(1), un seul générateur pour tous les cas)
vus, touchees = 0, 0
for t, racine in L.cas():
    for k, d in enumerate(L.alterations(t, racine, n, travail, rnd)):
        if t != "pipfile":
            continue
        vus += 1
        texte = (d / "Pipfile.lock").read_text(encoding="utf-8")
        try:
            j = json.loads(texte)
        except ValueError:
            continue
        formes = []
        if isinstance(j, dict):
            for s in ("default", "develop"):
                sec = j.get(s)
                if isinstance(sec, dict):
                    for nom, p in sec.items():
                        if isinstance(p, dict) and not ("git" in p or "version" in p) and not (isinstance(p.get("path"), str) and "file" not in p):
                            formes.append(f"{s}/{nom} {sorted(p)}")
        if formes:
            touchees += 1
            r = subprocess.run([binaire, "read", str(d), json.dumps([{"type": "pipfile"}])], capture_output=True, text=True)
            print(f"{racine.relative_to(L.CACHE)} (altération {k}) : {formes} ; closure read code {r.returncode} {r.stderr.strip()[:120]}")
print(f"altérations de Pipfile.lock : {vus} ; dont une entrée hors des formes git, version, path seul : {touchees}")
