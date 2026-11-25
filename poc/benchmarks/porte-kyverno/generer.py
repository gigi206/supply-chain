"""Politiques Kyverno générées, une ValidatingPolicy par code (le CLI ne rend que la première validation refusée d'une politique).
Une règle est une expression qui rend la liste des termes en violation (vide : respectée) ; le message la rend en JSON.
Usage : generer.py <module de règles> <dossier de sortie> ; écrit <code>.yaml et codes.json (nom de politique -> règle)."""
import importlib.util, json, pathlib, re, sys


def charger(module):
    chemin = pathlib.Path(__file__).resolve().parent / f"{module}.py"
    s = importlib.util.spec_from_file_location(module, chemin)
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


def nom(code):
    return code.replace(".", "-").replace("_", "-")


def bloc(texte, marge):
    return "\n".join(" " * marge + l for l in texte.split("\n"))


def utiles(m, code):
    """Variables dont la règle a besoin, de proche en proche, dans leur ordre : le reste ne ferait que ralentir la compilation."""
    d, vues, file = dict(m.VARIABLES), set(), [m.REGLES[code][0]]
    while file:
        for n in re.findall(r"variables\.([A-Za-z_]+)", file.pop()):
            if n not in vues:
                vues.add(n)
                file.append(d[n])
    return [(n, e) for n, e in m.VARIABLES if n in vues]


def rendre(m, code):
    v = "".join(f"    - name: {n}\n      expression: >-\n{bloc(e, 8)}\n" for n, e in [*utiles(m, code), ("termes", m.REGLES[code][0])])
    return ("apiVersion: policies.kyverno.io/v1\nkind: ValidatingPolicy\nmetadata:\n"
            f"  name: {nom(code)}\n  annotations:\n    porte/code: {code}\nspec:\n  evaluation:\n    mode: JSON\n"
            f"  variables:\n{v}  validations:\n    - expression: size(variables.termes) == 0\n      messageExpression: json.marshal(variables.termes)\n")


def generer(module, sortie):
    m = charger(module)
    d = pathlib.Path(sortie)
    d.mkdir(parents=True, exist_ok=True)
    prealable, variable = getattr(m, "PREALABLE", ("", ""))
    codes = {nom(c): {"code": c, "niveau": x.get("niveau", "refus"), "intouchable": x.get("intouchable", False),
                      "prealable": prealable if c != prealable and variable in dict(utiles(m, c)) else "",
                      "collections": sorted(k for k, l in m.COLLECTIONS.items() if c in l)} for c, (_, x) in m.REGLES.items()}
    assert len(codes) == len(m.REGLES), "deux codes donnent le même nom de politique"
    for f in d.glob("*.yaml"):
        f.unlink()
    for c in m.REGLES:
        (d / f"{nom(c)}.yaml").write_text(rendre(m, c))
    (d / "codes.json").write_text(json.dumps(codes, indent=1, sort_keys=True) + "\n")
    return codes


if __name__ == "__main__":
    print(len(generer(sys.argv[1], sys.argv[2])), "politiques")
