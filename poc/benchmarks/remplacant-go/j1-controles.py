"""J1, contrôles demandés par la relecture du conseiller (03/12) : lecture seule du corpus de Hermeto 0.64.0.

1. yarn_e2e : package.json entier (resolutions, dependencies…) et toute mention de ccto-wo-deps hors de yarn.lock.
2. P2 : le resolved des entrées npm rangées « git avec integrity » et « registre npmjs sans integrity ».

Usage : python3 -I j1-controles.py [racine]
"""
import json
import pathlib
import sys

ICI = pathlib.Path(__file__).resolve().parent
sys.path[:0] = [str(ICI.parent / "fermetures")]
import corpus  # noqa: E402

RACINE = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else corpus.RACINE
SCEN = RACINE / "src/tests/integration"

corpus.controler(RACINE)
print(f"# archive contrôlée ({corpus.ARCHIVE[:16]}…)")

print("\n## 1. yarn_e2e")
d = SCEN / "yarn/scenarios/yarn_e2e/in"
pj = json.loads((d / "package.json").read_text())
print("clés de package.json :", sorted(pj))
print("resolutions :", json.dumps(pj.get("resolutions"), ensure_ascii=False))
print("dependencies.ccto-wo-deps :", (pj.get("dependencies") or {}).get("ccto-wo-deps"))
for f in sorted(d.rglob("*")):
    if f.is_file() and f.name != "yarn.lock" and ".yarn/cache" not in str(f):
        try:
            t = f.read_text()
        except UnicodeDecodeError:
            continue
        for n, s in enumerate(t.split("\n"), 1):
            if "ccto" in s:
                print(f"{f.relative_to(d)}:{n}: {s.strip()[:200]}")

print("\n## 2. P2 : entrées npm")
for f in sorted(SCEN.glob("*/scenarios/**/package-lock.json")):
    if "out" in f.relative_to(SCEN).parts:
        continue
    p = json.loads(f.read_text()).get("packages") or {}
    for k, e in p.items():
        if k == "" or e.get("link"):
            continue
        res = e.get("resolved") or ""
        git = res.startswith(("git+", "git://", "github:")) or "codeload.github.com" in res
        npmjs = res.startswith("https://registry.npmjs.org/")
        if (git and e.get("integrity")) or (npmjs and not e.get("integrity")):
            print(f"{f.relative_to(SCEN)} : {k} : resolved {res} ; integrity {'oui' if e.get('integrity') else 'non'}")
