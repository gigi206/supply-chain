"""Corpus de référence : les scénarios d'intégration de Hermeto au tag 0.64.0 (GPL-3.0, lus, jamais copiés dans le dépôt).

Chaque scénario a ses sources (in/) et, quand Hermeto réussit, le SBOM attendu (out/bom.json), contrôlé par la CI de Hermeto.
Les paramètres (chemins et types donnés à Hermeto, options, erreur attendue) sont lus dans test_*.py par ast : aucun code de
Hermeto n'est exécuté. L'archive est contrôlée par son sha256.

Usage : corpus.py [racine]   (défaut : ~/.cache/supply-chain-argo-l3/hermeto)   imprime un scénario par ligne.
"""
import ast
import hashlib
import json
import pathlib
import re
import shutil
import sys

RACINE = pathlib.Path.home() / ".cache/supply-chain-argo-l3/hermeto"
ARCHIVE = "b54a4c4fae6c89c3aaac13cd32ce8cbd664e93c602370ceda8248905575f4abc"  # gh api repos/hermetoproject/hermeto/tarball/0.64.0


def controler(racine=RACINE):
    h = hashlib.sha256((racine / "src.tgz").read_bytes()).hexdigest()
    if h != ARCHIVE:
        raise SystemExit(f"archive de Hermeto inattendue : {h}")


# Scénarios dont les paramètres ne sont pas dans un pytest.param, ou dont les sources sont celles d'un autre (lus dans test_*.py)
PARAMETRES = {("pip", "pip_binary_exclusions"): {"packages": [{"type": "pip"}], "check_output": False}}
SOURCES = {("legacy", "legacy_entrypoint_e2e_test"): ("cargo", "cargo_mixed_git_crate_dependency")}


def _litteral(n):
    """Valeur d'un littéral, ou le nom de l'attribut (ExitError.ERR_X), ou None."""
    try:
        return ast.literal_eval(n)
    except ValueError:
        return n.attr if isinstance(n, ast.Attribute) else None


def parametres(racine=RACINE):
    """{(famille, scénario): paramètres} d'après les pytest.param(utils.TestParameters(...), id=...)."""
    r = {}
    for f in sorted((racine / "src/tests/integration").glob("*/test_*.py")):
        for n in ast.walk(ast.parse(f.read_text())):
            if not (isinstance(n, ast.Call) and getattr(n.func, "attr", "") == "param"):
                continue
            nom = next((_litteral(k.value) for k in n.keywords if k.arg == "id"), None)
            tp = [a for a in n.args if isinstance(a, ast.Call) and getattr(a.func, "attr", "") == "TestParameters"]
            if not nom or not tp:
                continue
            r[(f.parent.name, nom)] = {k.arg: _litteral(k.value) for k in tp[0].keywords}
    return r


def arbre(d, dest):
    """Arbre de sources d'un scénario, assemblé dans dest : in/ (ou source_dir de repo.yaml) et les sous-modules."""
    conf = (d / "repo.yaml").read_text() if (d / "repo.yaml").exists() else ""
    haut = re.search(r"^source_dir: (\S+)$", conf, re.M)
    if dest.exists():
        shutil.rmtree(dest)
    shutil.copytree(d / (haut.group(1) if haut else "in"), dest)  # liens suivis, comme create_synthetic_repo
    sous = re.findall(r"^  - path_in_parent: (\S+)\n    source_dir: (\S+)$", conf, re.M)
    if conf.count("path_in_parent") != len(sous):
        raise SystemExit(f"repo.yaml non lu en entier : {d}")
    for chemin, source in sous:
        shutil.copytree(d / source, dest / chemin)
    return dest


def scenarios(racine=RACINE):
    """Liste de (famille, nom, dossier, paramètres, SBOM attendu ou None)."""
    p, r = parametres(racine), []
    for d in sorted((racine / "src/tests/integration").glob("*/scenarios/*")):
        fam = d.parts[-3]
        bom = d / "out/bom.json"
        s = SOURCES.get((fam, d.name))
        src = racine / "src/tests/integration" / s[0] / "scenarios" / s[1] if s else d
        param = p.get((fam, d.name)) or PARAMETRES.get((fam, d.name))
        # check_output=False : le bom.json présent n'est pas comparé par la CI de Hermeto, ce n'est pas un oracle (il peut être périmé)
        oracle = bom.exists() and (param or {}).get("check_output") is not False
        r.append((fam, d.name, src, param, json.loads(bom.read_text()) if oracle else None))
    return r


if __name__ == "__main__":
    racine = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else RACINE
    controler(racine)
    n = {"sbom": 0, "refus": 0, "sans paramètres": 0}
    for fam, nom, d, p, bom in scenarios(racine):
        n["sbom" if bom else "refus"] += 1
        n["sans paramètres"] += p is None
        print("|".join([fam, nom, f"{len(bom['components'])} composants" if bom else "sans SBOM",
                        json.dumps((p or {}).get("packages")), str((p or {}).get("expected_error"))]))
    print("BILAN|" + json.dumps(n, ensure_ascii=False))
