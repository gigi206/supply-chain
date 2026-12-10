"""« Égal » des sorties pour le magasin de pnpm (cadrage-pnpm-binaire.md, additif de 18:34) : l'index.db du magasin
(pnpm/store/v11/index.db sous deps/) change d'un lancement à l'autre (PB-RP) ; il est comparé par les clés de son package_index,
lues sans rien écrire à côté (immutable=1), et closure.json est comparé une fois retirés sa taille et son sha256. Sans magasin de
pnpm, la comparaison est celle d'avant (octets).
  arbres <a> <b>  : deux arbres, fichier par fichier ; le chemin du dossier du cas (avant « /output ») est neutralisé dans le
                    contenu (règle d'egal() de mandataires_temoins.sh) ; closure.json par la règle ci-dessus.
  closure <a> <b> : deux closure.json.
Usage : python3 -I pnpm_egal.py arbres|closure <a> <b>"""
import json, os, sqlite3, sys

INDEX = "pnpm/store/v11/index.db"


def cles(p):
    c = sqlite3.connect(f"file:{p}?mode=ro&immutable=1", uri=True)
    try:
        return sorted(k for (k,) in c.execute("select key from package_index"))
    finally:
        c.close()


def cj(b):
    """closure.json sans la taille ni le sha256 d'index.db (octets d'origine s'il n'y en a pas)."""
    j = json.loads(b)
    touche = False
    for f in j.get("files", []):
        if f.get("path") == INDEX:
            f.pop("size", None)
            f.pop("sha256", None)
            touche = True
    return json.dumps(j, sort_keys=True).encode() if touche else b


def arbres(a, b):
    def arbre(d):
        cas = d.split("/output")[0].encode()
        r = {}
        for base, _, fs in os.walk(d):
            for f in fs:
                p = os.path.join(base, f)
                rel = os.path.relpath(p, d)
                if os.path.islink(p):
                    v = ("lien:" + os.readlink(p)).encode()
                elif rel.endswith(INDEX):
                    v = ("clés:" + "\n".join(cles(p))).encode()
                else:
                    v = open(p, "rb").read()
                    if os.path.basename(rel) == "closure.json":
                        v = cj(v)
                r[rel] = v.replace(cas, b"<cas>")
        return r
    x, y = arbre(a), arbre(b)
    dif = sorted(k for k in set(x) | set(y) if x.get(k) != y.get(k))
    pn = any(k.endswith(INDEX) for k in x)
    print(f"égal ({len(x)} fichiers{', égal de pnpm' if pn else ''})" if not dif else f"DIFFÉRENT ({len(dif)} fichiers : {', '.join(dif[:4])})")


def closure(a, b):
    print("égal" if cj(open(a, "rb").read()) == cj(open(b, "rb").read()) else "DIFFÉRENT")


if __name__ == "__main__":
    {"arbres": arbres, "closure": closure}[sys.argv[1]](*sys.argv[2:])
