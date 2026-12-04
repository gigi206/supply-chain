"""Banc différentiel du lecteur TOML strict (Go) face à tomllib (Python 3.13, celui de l'oracle fermer.py).

Usage : python3 -I diff_toml.py <binaire sonde-toml> [--max-par-racine N] [--cas]

Pour chaque Cargo.lock, uv.lock, poetry.lock, pyproject.toml et Cargo.toml des corpus du cache (hors node_modules et .git) :
même valeur (ordre des clés compris, entiers et flottants par valeur, dates par leur isoformat()) ou refus des deux côtés.
--cas ajoute des cas écrits à la main (refus attendus de tomllib : clés en double, tables redéfinies, tables en ligne figées…).
Écrit un résumé, puis chaque écart. Code de sortie 1 s'il y a un écart.
"""
import datetime
import json
import math
import os
import pathlib
import subprocess
import sys
import tempfile
import tomllib

CACHE = pathlib.Path.home() / ".cache/supply-chain-argo-l3"
RACINES = ["hermeto/src", "fermetures/partie-b", "fermetures/inedits", "fermetures/arbre", "fermetures/sample-app", "fermetures/reel"]
NOMS = {"Cargo.lock", "uv.lock", "poetry.lock", "pyproject.toml", "Cargo.toml"}

CAS = {
    "double": 'a = 1\na = 2\n',
    "table-redefinie": '[a]\nx = 1\n[a]\ny = 2\n',
    "table-apres-pointee": '[a]\nb.c = 1\n[a.b]\nd = 2\n',
    "en-ligne-figee": 'a = {b = 1}\n[a.c]\n',
    "en-ligne-ajout": 'a = {b = 1}\na.c = 2\n',
    "tableau-statique-etendu": 'a = [1]\n[[a]]\n',
    "tableau-de-tables": '[[p]]\nn = "x"\n[p.s]\nk = 1\n[[p]]\nn = "y"\n[p.s]\nk = 2\n',
    "table-implicite": '[a.b.c]\nx = 1\n[a]\ny = 2\n',
    "table-implicite-deux-fois": '[a.b]\nx = 1\n[a]\ny = 2\n[a]\n',
    "virgule-finale-en-ligne": 'a = {b = 1,}\n',
    "tableau-multiligne": 'a = [\n  1, # un\n  2,\n]\n',
    "chaines": 'a = "x\\ty\\u00e9\\U0001F600"\nb = \'c:\\\\x\'\nc = """\nl1\nl2\\\n   suite"""\nd = \'\'\'\nbrut\\n\'\'\'\ne = """q""""\n',
    "nombres": 'a = 1_000\nb = 0xDEAD_beef\nc = 0o17\nd = 0b101\ne = -0\nf = 1.5e3\ng = inf\nh = -nan\ni = +1_0.0_1\nj = 3e400\n',
    "zero-tete": 'a = 01\n',
    "dates": 'a = 1979-05-27T07:32:00Z\nb = 1979-05-27 07:32:00.999999999-07:00\nc = 1979-05-27\nd = 07:32:00.5\ne = 1979-05-27t00:00:00\nf = 2000-01-01T00:00:00-00:00\n',
    "date-invalide": 'a = 2023-02-30\n',
    "cle-pointee-guillemets": '"a.b" = 1\n\'c\'.d = 2\n e . f = 3\n',
    "cle-vide": '"" = 1\n',
    "retour-cr": 'a = 1\r\nb = 2\r\n',
    "cr-seul": 'a = 1\rb = 2\n',
    "controle-commentaire": 'a = 1 # \x01\n',
    "echappement-invalide": 'a = "\\q"\n',
    "sans-egal": 'a 1\n',
    "valeur-invalide": 'a = truex\n',
    "entete-non-ferme": '[a\nb = 1\n',
    "surrogate": 'a = "\\uD800"\n',
    "en-ligne-pointee": 'a = {b.c = 1, b.d = 2}\n',
    "en-ligne-pointee-conflit": 'a = {b.c = 1, b = 2}\n',
    "en-ligne-figee-interne": 'a = {b = {c = 1}, b.d = 2}\n',
    "fin-sans-retour": 'a = 1',
    "vide": '',
}


CLES_SONDE = {"file": "fichier", "refusal": "refus", "value": "valeur", "default": "defaut", "other": "autre"}

def etiqueter(v):
    if isinstance(v, dict):
        return {"$o": [[k, etiqueter(x)] for k, x in v.items()]}
    if isinstance(v, list):
        return [etiqueter(x) for x in v]
    if isinstance(v, bool):
        return v
    if isinstance(v, int):
        return {"$i": str(v)}
    if isinstance(v, float):
        return {"$f": repr(v)}
    if isinstance(v, (datetime.datetime, datetime.date, datetime.time)):
        return {"$d": v.isoformat()}
    return v


def egal(a, b):
    if isinstance(a, dict) and isinstance(b, dict):
        if set(a) != set(b):
            return False
        if "$f" in a:
            x, y = float(a["$f"]), float(b["$f"])
            return (math.isnan(x) and math.isnan(y)) or x == y
        if "$o" in a:
            return len(a["$o"]) == len(b["$o"]) and all(p[0] == q[0] and egal(p[1], q[1]) for p, q in zip(a["$o"], b["$o"]))
        return all(egal(a[k], b[k]) for k in a)
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(egal(x, y) for x, y in zip(a, b))
    return type(a) is type(b) and a == b


def fichiers(maxi):
    r = []
    for rac in RACINES:
        base, n = CACHE / rac, 0
        for d, sous, fs in os.walk(base):
            sous[:] = sorted(x for x in sous if x not in ("node_modules", ".git"))
            for f in sorted(fs):
                if f in NOMS and n < maxi:
                    r.append(pathlib.Path(d) / f)
                    n += 1
        print(f"{rac} : {n} fichiers" + (" (borne atteinte)" if n >= maxi else ""))
    return r


def python(f):
    try:
        return {"valeur": etiqueter(tomllib.loads(f.read_bytes().decode("utf-8")))}
    except (tomllib.TOMLDecodeError, UnicodeDecodeError) as e:
        return {"refus": str(e)}


def sonde(binaire, fs):
    r = {}
    for i in range(0, len(fs), 200):
        p = subprocess.run([binaire, *map(str, fs[i:i + 200])], capture_output=True, text=True, check=True)
        for l in p.stdout.splitlines():
            d = {CLES_SONDE.get(k, k): v for k, v in json.loads(l).items()}  # clés de la sonde, passées en anglais
            r[d.pop("fichier")] = d
    return r


if __name__ == "__main__":
    a = sys.argv[1:]
    binaire = a[0]
    maxi = int(a[a.index("--max-par-racine") + 1]) if "--max-par-racine" in a else 400
    fs = fichiers(maxi)
    with tempfile.TemporaryDirectory(dir=os.environ.get("BANC_TMP")) as t:
        if "--cas" in a:
            for nom, texte in CAS.items():
                p = pathlib.Path(t) / f"cas-{nom}.toml"
                p.write_bytes(texte.encode("utf-8"))
                fs.append(p)
        go = sonde(binaire, fs)
        ecarts, egaux, refus_communs = [], 0, 0
        for f in fs:
            py, g = python(f), go[str(f)]
            if "refus" in py and "refus" in g:
                refus_communs += 1
                if f.name.startswith("cas-"):
                    print(f"  refus commun {f.name} : py « {py['refus']} » | go « {g['refus']} »")
            elif "valeur" in py and "valeur" in g and egal(py["valeur"], g["valeur"]):
                egaux += 1
            else:
                ecarts.append((f, py, g))
    print(f"{len(fs)} fichiers : {egaux} valeurs égales, {refus_communs} refus communs, {len(ecarts)} écarts")
    for f, py, g in ecarts:
        print("ÉCART", f, "| py :", json.dumps(py, ensure_ascii=False)[:300], "| go :", json.dumps(g, ensure_ascii=False)[:300])
    sys.exit(1 if ecarts else 0)
