"""Pour chaque paquet de la table : le produit existe-t-il, sous ce nom exact, dans la base Grype ? Liste les éditeurs que la table n'essaie pas."""
import glob, sqlite3, sys
T, table = sys.argv[1:]
c = sqlite3.connect("file:" + glob.glob(T + "/db/*/vulnerability.db")[0] + "?mode=ro", uri=True)
base = {}
for p, v in c.execute("select distinct product, vendor from cpes where part='a'"): base.setdefault(p.lower().replace("_", "-"), set()).add(v)
inconnus = []
for l in open(table):
    if l.startswith("#") or "donnees" in l: continue
    nom, *cs = l.split(); cs = [x.split("=")[0] for x in cs]; vus = set()
    for p in {x.split(":")[1].replace("_", "-") for x in cs} | {nom, "lib" + nom, nom.removeprefix("lib")}:
        vus |= {f"{v}:{p}" for v in base.get(p, ())}
    essayes = {x.replace("_", "-") for x in cs}
    if not vus: inconnus.append(nom)
    autres = sorted(x for x in vus if x.replace("_", "-") not in essayes)
    if autres: print(f"  {nom} : non essayés {' '.join(autres)}")
print("produit absent de la base, « aucun avis » non probant :", " ".join(inconnus))
