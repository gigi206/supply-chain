"""Relevé PB-H5 du chapitre pnpm (cadrage-pnpm-binaire.md, prédictions avant ce script) : pour chaque entrée de `packages:` du
verrou, un package.json sous <copie>/node_modules/.pnpm/*/node_modules/<nom>/ dont name et version s'accordent ; son sha512 face
aux noms des fichiers du magasin ; présence d'un champ license (ou licenses).
Usage : python3 -I pnpm_licences.py <pnpm-lock.yaml> <copie où pnpm a installé> <magasin>"""
import collections, glob, hashlib, json, os, re, sys

verrou, copie, magasin = sys.argv[1:4]
t = open(verrou, encoding="utf-8").read()
partie = t.split("\npackages:\n", 1)[1].split("\nsnapshots:\n", 1)[0]
cles = re.findall(r"\n  '?([^\n']+?)'?:\n    resolution:", "\n" + partie)
voulu = set()
for k in cles:
    i = k.index("@", 1)
    voulu.add((k[:i], k[i + 1:]))
trouve = collections.defaultdict(set)  # (nom, version) -> sha512 des package.json trouvés
licence = {}
for p in glob.glob(os.path.join(copie, "node_modules", ".pnpm", "*", "node_modules", "**", "package.json"), recursive=True):
    rel = p.split(os.sep + "node_modules" + os.sep)[-1]
    nom = rel[: -len("/package.json")]
    if nom.count("/") > (1 if nom.startswith("@") else 0):
        continue  # un package.json plus profond que la racine du paquet
    try:
        b = open(p, "rb").read()
        j = json.loads(b)
    except (OSError, ValueError):
        continue
    if not isinstance(j, dict) or j.get("name") != nom:
        continue
    cle = (nom, j.get("version"))
    if cle in voulu:
        trouve[cle].add(hashlib.sha512(b).hexdigest())
        licence[cle] = "license" in j or "licenses" in j
r = collections.Counter()
for cle in voulu:
    hs = trouve.get(cle, set())
    if not hs:
        r["sans package.json"] += 1
        continue
    r[f"{len(hs)} contenu(s)"] += 1
    r["sha512 au magasin" if all(os.path.isfile(os.path.join(magasin, "v11", "files", h[:2], h[2:])) for h in hs) else "sha512 HORS magasin"] += 1
    r["avec license(s)" if licence[cle] else "sans license"] += 1
manque = sorted(f"{n}@{v}" for n, v in voulu if not trouve.get((n, v)))
print(f"PB-H5 : {len(voulu)} entrées ; " + " ; ".join(f"{k} {v}" for k, v in sorted(r.items())) + (f" ; sans : {manque[:8]}" if manque else ""))
