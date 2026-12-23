"""Arêtes deb de l'outil face à apt (prédiction A4) : pour chaque paquet X de la fermeture, l'ensemble atteint depuis X par les arêtes
RUNTIME_DEPENDENCY_OF du SPDX de l'outil est comparé à l'ensemble qu'installerait « apt-get -s install X=version » sur un état dpkg
vide, avec le miroir de la fermeture pour seule source, sans recommandés, hors réseau (podman --network none), dans une racine
Debian 13 locale (apt de Debian, jamais lancé par l'outil). apt choisit une alternative et un fournisseur ; l'outil relie le premier
choix satisfait et tous ses fournisseurs : un écart est rapporté tel quel, avec sa cause quand elle se lit.

Témoin négatif (A5) : une arête retirée du SPDX doit faire apparaître au moins un écart.

Usage : python3 -I aretes_deb.py <sortie de closure fetch> <image> <journal>
"""
import json
import pathlib
import random
import subprocess
import sys

sortie, image, journal = pathlib.Path(sys.argv[1]), sys.argv[2], pathlib.Path(sys.argv[3])
spdx = json.loads((sortie / "bom.spdx.json").read_text())
noms = {p["SPDXID"]: (p["name"].split("/")[-1], p.get("versionInfo")) for p in spdx["packages"]
        if any(r["referenceLocator"].startswith("pkg:deb/") for r in p.get("externalRefs", []))}
aretes = {n: set() for n, _ in noms.values()}
for r in spdx["relationships"]:
    if r["relationshipType"] == "RUNTIME_DEPENDENCY_OF" and r["spdxElementId"] in noms and r["relatedSpdxElement"] in noms:
        aretes[noms[r["relatedSpdxElement"]][0]].add(noms[r["spdxElementId"]][0])


def atteint(graphe, x):
    vu, pile = {x}, [x]
    while pile:
        for y in graphe[pile.pop()]:
            if y not in vu:
                vu.add(y)
                pile.append(y)
    return vu


paquets = sorted(noms.values())
script = r"""set -e
mkdir -p /tmp/a/lists/partial /tmp/a/cache/archives/partial /tmp/a/parts
echo 'deb [signed-by=/usr/share/keyrings/debian-archive-keyring.gpg] file:/mirror trixie main' > /tmp/a/sources.list
: > /tmp/a/status
O="-o Dir::Etc::SourceList=/tmp/a/sources.list -o Dir::Etc::SourceParts=/tmp/a/parts -o Dir::State::Lists=/tmp/a/lists
   -o Dir::State::status=/tmp/a/status -o Dir::Cache=/tmp/a/cache -o Acquire::Languages=none -o APT::Install-Recommends=false
   -o Debug::NoLocking=1"
apt-get $O update 2>&1 | sed 's/^/UPDATE /'
while read -r n v; do
  echo "PKG $n"
  apt-get $O -s install "$n=$v" 2>&1 | grep -E '^(Inst|E:)' || true
done
"""
entree = "\n".join(f"{n} {v}" for n, v in paquets) + "\n"
p = subprocess.run(["podman", "run", "--rm", "-i", "--network", "none", "-v", f"{sortie / 'deps/deb/debian'}:/mirror:ro", image, "bash", "-c", script],
                   input=entree, capture_output=True, text=True)
apt, cur, maj = {}, None, []
for l in p.stdout.splitlines():
    if l.startswith("UPDATE "):
        maj.append(l[7:])
    elif l.startswith("PKG "):
        cur = l[4:]
        apt[cur] = set()
    elif l.startswith("Inst ") and cur:
        apt[cur].add(l.split()[1].split(":")[0])
    elif l.startswith("E:") and cur:
        apt[cur].add("ERREUR " + l)


def comparer(graphe):
    egaux, ecarts = 0, []
    for n, _ in paquets:
        a, o = apt.get(n, {"ABSENT"}), atteint(graphe, n)
        if a == o:
            egaux += 1
        else:
            ecarts.append((n, sorted(a - o), sorted(o - a)))
    return egaux, ecarts


egaux, ecarts = comparer(aretes)
lignes = [f"apt update : {' | '.join(x for x in maj if x.strip())[:400]}", f"code podman {p.returncode} ; {len(apt)} paquets lus par apt",
          f"A4 : {egaux} ensembles égaux sur {len(paquets)} ; {len(ecarts)} écarts"]
for n, moins, plus in ecarts:
    lignes.append(f"  ÉCART {n} : apt seul {moins[:8]} ; outil seul {plus[:8]}")
# témoin négatif : une arête retirée au hasard (graine 1) parmi celles dont la cible n'est atteinte que par elle
rnd = random.Random(1)
candidats = [(x, y) for x in sorted(aretes) for y in sorted(aretes[x])]
rnd.shuffle(candidats)
vu = None
for x, y in candidats:
    g = {k: set(v) for k, v in aretes.items()}
    g[x].discard(y)
    e2, ec2 = comparer(g)
    if e2 < egaux:
        vu = (x, y, egaux - e2)
        break
lignes.append(f"A5 témoin : arête {vu[0]} -> {vu[1]} retirée, {vu[2]} ensembles deviennent différents" if vu else "A5 témoin : AUCUNE arête retirée n'est vue")
journal.write_text("\n".join(lignes) + "\n")
print("\n".join(lignes[:3] + lignes[-1:]))
