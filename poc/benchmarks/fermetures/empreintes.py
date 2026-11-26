"""empreintes.py <étiquette> : sha256 de chaque fichier livré par les fermetures restées dans le cache des bancs
(fermeture.json, bom.json, maven-sommes/, deps/**), une ligne par fichier, dans ~/.cache/supply-chain-argo-l3/fermetures-empreintes/<étiquette>.txt.
empreintes.py --comparer <avant> <après> : fermetures égales, différentes, absentes d'un côté."""
import hashlib
import pathlib
import sys

C = pathlib.Path.home() / ".cache/supply-chain-argo-l3/fermetures"
E = pathlib.Path.home() / ".cache/supply-chain-argo-l3/fermetures-empreintes"


def sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def relever(etiquette):
    E.mkdir(parents=True, exist_ok=True)
    lignes = []
    for fj in sorted(C.rglob("fermeture.json")):
        d = fj.parent
        nom = str(d.relative_to(C))
        if nom.startswith(("fumee", "reel/fumee", "tmp")):
            continue
        for p in sorted(x for x in d.rglob("*") if x.is_file() and not x.is_symlink()):
            r = p.relative_to(d)
            if r.parts[0] in ("deps", "maven-sommes") or str(r) in ("fermeture.json", "bom.json"):
                lignes.append(f"{nom}\t{r}\t{sha(p)}")
    (E / f"{etiquette}.txt").write_text("\n".join(lignes) + "\n")
    print(f"{etiquette} : {len({l.split(chr(9))[0] for l in lignes})} fermetures, {len(lignes)} fichiers -> {E / (etiquette + '.txt')}")


def lire(etiquette):
    r = {}
    for l in (E / f"{etiquette}.txt").read_text().splitlines():
        nom, chemin, h = l.split("\t")
        r.setdefault(nom, {})[chemin] = h
    return r


def comparer(a, b):
    x, y = lire(a), lire(b)
    egales = [n for n in x if n in y and x[n] == y[n]]
    autres = [n for n in x if n in y and x[n] != y[n]]
    print(f"BILAN|{len(x)} fermetures avant, {len(y)} après : {len(egales)} égales à l'octet, {len(autres)} différentes, "
          f"{len(set(x) - set(y))} absentes après, {len(set(y) - set(x))} nouvelles")
    for n in autres:
        d = sorted(c for c in set(x[n]) | set(y[n]) if x[n].get(c) != y[n].get(c))
        print("DIFFÉRENTE", n, len(d), "fichiers :", d[:5])
    for n in sorted(set(x) ^ set(y)):
        print("D'UN SEUL CÔTÉ", n, "avant" if n in x else "après")


if __name__ == "__main__":
    if sys.argv[1] == "--comparer":
        comparer(sys.argv[2], sys.argv[3])
    else:
        relever(sys.argv[1])
