"""Chapitre gomod par le vrai go : GM37 (cadrage-gomod-binaire.md). « closure fetch » sur les scénarios gomod du corpus de Hermeto
0.64.0 (tests/integration/gomod/test_gomod.py, paramètres lus par ast, sans rien exécuter du corpus), go du PATH, réseau réel.
Pour chacun : code, refus, et modules dont closure écrit le zip face aux modules (type=module, hors locaux) du bom.json attendu
de Hermeto. Un paquet vendorisé n'écrit rien (comparaison de vendor/ seulement).
Usage : python3 -I gomod_corpus.py <binaire closure> <dossier neuf>
"""
import ast
import json
import pathlib
import subprocess
import sys
import urllib.parse

binaire, travail = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
if travail.exists():
    sys.exit(f"ARRÊT : {travail} existe déjà")
travail.mkdir(parents=True)
T = pathlib.Path.home() / ".cache/supply-chain-argo-l3/hermeto/src/tests/integration/gomod"


def params():
    """[(id, paquets)] des pytest.param de test_gomod.py dont les paquets sont gomod."""
    r = []
    for n in ast.walk(ast.parse((T / "test_gomod.py").read_text())):
        if not (isinstance(n, ast.Call) and getattr(n.func, "attr", "") == "param"):
            continue
        ident = next((k.value.value for k in n.keywords if k.arg == "id" and isinstance(k.value, ast.Constant)), None)
        for a in n.args:
            if isinstance(a, ast.Call):
                for k in a.keywords:
                    if k.arg == "packages":
                        try:
                            p = ast.literal_eval(k.value)
                        except ValueError:
                            continue
                        p = [dict(x) for x in p]
                        if ident and p and all(x.get("type") == "gomod" for x in p):
                            r.append((ident, p))
    return r


def unesc(s):
    out, up = [], False
    for c in s:
        if c == "!":
            up = True
            continue
        out.append(c.upper() if up else c)
        up = False
    return "".join(out)


for ident, paquets in params():
    src = T / "scenarios" / ident / "in"
    if not src.is_dir():
        print(f"== {ident} : pas de scénario")
        continue
    sortie = travail / ident
    paquets = [{"type": "gomod", "path": x.get("path", ".")} for x in paquets]
    p = subprocess.run([str(binaire), "fetch", str(src), str(sortie), json.dumps(paquets)], capture_output=True, text=True)
    attendu = set()
    bom = T / "scenarios" / ident / "out" / "bom.json"
    if bom.exists():
        for c in json.loads(bom.read_text())["components"]:
            u = c["purl"]
            if "type=module" in u and "git.example.invalid" not in u:
                attendu.add(urllib.parse.unquote(u.split("?")[0].removeprefix("pkg:golang/")))
    d = sortie / "deps/gomod/pkg/mod/cache/download"
    pris = {unesc(str(z.relative_to(d)))[:-4].replace("/@v/", "@") for z in d.rglob("*.zip")} if d.is_dir() else set()
    j = json.loads((sortie / "closure.json").read_text()) if (sortie / "closure.json").exists() else {}
    refus = [f"{r['purl'][:60]} : {r['reason'][:110]}" for r in j.get("refused", [])]
    lancements = p.stderr.count("gomod: go mod download by")
    print(f"== {ident} : paquets {[x['path'] for x in paquets]} ; code {p.returncode} ; lignes « go mod download by » {lancements} ; "
          f"modules de Hermeto {len(attendu) if bom.exists() else 'sans bom.json'} ; zips de closure {len(pris)} ; "
          f"égaux {attendu == pris} ; vendor {j.get('vendor')}")
    if attendu != pris:
        print(f"   Hermeto seul {sorted(attendu - pris)[:4]} ; closure seul {sorted(pris - attendu)[:4]}")
    for x in refus[:3]:
        print("   refus", x)
    if p.returncode not in (0, 2):
        print("   " + (p.stderr.strip().splitlines() or [""])[-1][:200])
