"""Bornes restantes, septième passe (01/12/2026) : chaîne d'imports d'un paquet de départ jusqu'à un paquet cible.
Usage : python3 -I go-chaine-imports.py <source du module racine> <sortie proxyVendor (format cache/download)> <départ> <cible>
Lecture approchée, sans go : imports de tous les fichiers .go hors _test d'un dossier de paquet, sans tenir compte des
étiquettes de construction (elle peut donc trouver un chemin que go ne prendrait pas) ; la version de chaque module est
celle du require de go.mod de la source (module le plus long qui préfixe l'import) ; les archives sont lues dans la sortie
proxyVendor, sans rien extraire sur le disque. Parcours en largeur ; imprime le premier chemin trouvé, un maillon par
ligne, avec le fichier qui porte l'import."""
import os
import re
import sys
import zipfile

src, sortie, depart, cible = sys.argv[1:5]


def esc(p):
    return "".join("!" + c.lower() if c.isupper() else c for c in p)


gomod = open(os.path.join(src, "go.mod"), encoding="utf-8").read()
m = re.search(r"^module\s+(\S+)", gomod, re.M)
if m is None:
    sys.exit("go.mod sans ligne module")
racine = m.group(1)
req = {}
for ligne in gomod.splitlines():
    r = re.match(r"\s*(?:require\s+)?([A-Za-z0-9.\-_~]+\.[a-z]+/\S+)\s+(v\S+)", ligne)
    if r:
        req[r.group(1)] = r.group(2)
zips = {}


def archive(mod):
    if mod not in zips:
        p = os.path.join(sortie, esc(mod), "@v", esc(req[mod]) + ".zip")
        zips[mod] = zipfile.ZipFile(p) if os.path.isfile(p) else None
    return zips[mod]


def module_de(imp):
    if imp == racine or imp.startswith(racine + "/"):
        return racine
    meilleur = None
    for x in req:
        if (imp == x or imp.startswith(x + "/")) and (meilleur is None or len(x) > len(meilleur)):
            meilleur = x
    return meilleur


def sources(imp):
    mod = module_de(imp)
    if mod is None:
        return []
    rel = imp[len(mod):].lstrip("/")
    res = []
    if mod == racine:
        d = os.path.join(src, rel)
        if os.path.isdir(d):
            for f in sorted(os.listdir(d)):
                if f.endswith(".go") and not f.endswith("_test.go"):
                    res.append((f"{rel}/{f}", open(os.path.join(d, f), encoding="utf-8", errors="replace").read()))
        return res
    z = archive(mod)
    if z is None:
        return []
    pref = f"{mod}@{req[mod]}/" + (rel + "/" if rel else "")
    for n in sorted(z.namelist()):
        reste = n[len(pref):] if n.startswith(pref) else ""
        if reste and "/" not in reste and reste.endswith(".go") and not reste.endswith("_test.go"):
            res.append((n, z.read(n).decode("utf-8", "replace")))
    return res


def imports(txt):
    res = set()
    for bloc in re.findall(r"^import\s*\((.*?)\)", txt, re.M | re.S):
        res.update(re.findall(r'"([^"]+)"', bloc))
    res.update(re.findall(r'^import\s+(?:[\w.]+\s+)?"([^"]+)"', txt, re.M))
    return res


pere = {depart: ("", "")}
file = [depart]
trouve = False
while file and not trouve:
    p = file.pop(0)
    for nom, txt in sources(p):
        for i in sorted(imports(txt)):
            if "." not in i.split("/")[0] or i in pere:
                continue
            pere[i] = (p, nom)
            file.append(i)
            if i == cible:
                trouve = True
print(f"module racine {racine} ; modules du require {len(req)} ; paquets vus {len(pere)} ; cible {cible} atteinte : "
      f"{'oui' if trouve else 'non'}")
if trouve:
    chaine = []
    x = cible
    while x != depart:
        p, nom = pere[x]
        chaine.append((p, x, nom))
        x = p
    for p, x, nom in reversed(chaine):
        print(f"  {p} -> {x}  (import dans {nom})")
