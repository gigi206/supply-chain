"""Arêtes rpm de l'outil face au solveur de dnf (libsolv) : pour chaque paquet X de la fermeture, l'ensemble atteint depuis X par les
arêtes RUNTIME_DEPENDENCY_OF du SPDX de l'outil est comparé à l'ensemble que dnf installerait pour X dans une racine vide, sans
dépendances faibles, avec le repodata de « closure env » pour seule source, hors réseau (podman --network none), dans une racine
Rocky 9.8 locale (dnf 4, jamais lancé par l'outil). dnf choisit un fournisseur quand plusieurs conviennent ; l'outil les relie tous :
un écart est rapporté tel quel.

Témoin négatif : une arête retirée du SPDX doit faire apparaître au moins un écart.

Usage : python3 -I aretes_rpm.py <sortie de closure fetch> <dossier de travail de closure env> <image> <journal>
"""
import json
import pathlib
import random
import subprocess
import sys

sortie, travail, image, journal = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), sys.argv[3], pathlib.Path(sys.argv[4])
spdx = json.loads((sortie / "bom.spdx.json").read_text())
noms = {p["SPDXID"]: p["name"].split("/")[-1] for p in spdx["packages"] if p.get("versionInfo") and p["SPDXID"] != "SPDXRef-root"}
aretes = {n: set() for n in noms.values()}
for r in spdx["relationships"]:
    if r["relationshipType"] == "RUNTIME_DEPENDENCY_OF" and r["spdxElementId"] in noms and r["relatedSpdxElement"] in noms:
        aretes[noms[r["relatedSpdxElement"]]].add(noms[r["spdxElementId"]])
paquets = sorted(aretes)

DANS = r'''
import dnf, json, os, sys
b = dnf.Base()
b.conf.installroot = "/tmp/vide"
b.conf.reposdir = [os.environ["R"]]
b.conf.install_weak_deps = False
b.conf.substitutions["releasever"] = "9"
b.read_all_repos()
b.fill_sack(load_system_repo=False)
r = {}
for n in sys.stdin.read().split():
    b.reset(goal=True)
    b.install(n)
    try:
        b.resolve()
        r[n] = sorted(p.name for p in b.transaction.install_set)
    except Exception as e:
        r[n] = ["ERREUR " + str(e)]
print(json.dumps(r))
'''
reposdir = (travail / "rpm" / "x86_64" / "repos.d")
p = subprocess.run(["podman", "run", "--rm", "-i", "--network", "none", "-v", f"{sortie}:{sortie}:ro", "-v", f"{travail}:{travail}:ro",
                    "-e", f"R={reposdir}", image, "python3", "-c", DANS], input=" ".join(paquets), capture_output=True, text=True)
dnf = json.loads(p.stdout) if p.returncode == 0 else {}


def atteint(graphe, x):
    vu, pile = {x}, [x]
    while pile:
        for y in graphe[pile.pop()]:
            if y not in vu:
                vu.add(y)
                pile.append(y)
    return vu


def comparer(graphe):
    egaux, ecarts = 0, []
    for n in paquets:
        a, o = set(dnf.get(n, ["ABSENT"])), atteint(graphe, n)
        if a == o:
            egaux += 1
        else:
            ecarts.append((n, sorted(a - o), sorted(o - a)))
    return egaux, ecarts


egaux, ecarts = comparer(aretes)
lignes = [f"code podman {p.returncode} {p.stderr.strip()[-300:]}", f"{len(dnf)} paquets résolus par dnf",
          f"arêtes rpm : {egaux} ensembles égaux sur {len(paquets)} ; {len(ecarts)} écarts"]
for n, moins, plus in ecarts:
    lignes.append(f"  ÉCART {n} : dnf seul {moins[:8]} ; outil seul {plus[:8]}")
rnd = random.Random(1)
candidats = [(x, y) for x in sorted(aretes) for y in sorted(aretes[x])]
rnd.shuffle(candidats)
vu = None
for x, y in candidats:
    g = {k: set(v) for k, v in aretes.items()}
    g[x].discard(y)
    e2, _ = comparer(g)
    if e2 < egaux:
        vu = (x, y, egaux - e2)
        break
lignes.append(f"témoin : arête {vu[0]} -> {vu[1]} retirée, {vu[2]} ensembles deviennent différents" if vu else "témoin : AUCUNE arête retirée n'est vue")
journal.write_text("\n".join(lignes) + "\n")
print("\n".join(lignes[:3] + lignes[3:12] + lignes[-1:]))
