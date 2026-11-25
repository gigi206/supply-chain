"""Chaque refus des lecteurs et du téléchargeur est-il tenu par un essai ? Un refus neutralisé à la fois (raise -> pass), dans une copie ;
tué si essai_fermer.py échoue, ou si lecteurs.py (corpus) ou essai_lecteurs.py rendent autre chose. Survivant : refus sans essai.

Usage : mutations.py
"""
import concurrent.futures
import hashlib
import os
import pathlib
import re
import shutil
import subprocess
import sys

import syft_source as S

ICI = pathlib.Path(__file__).resolve().parent
T = S.CACHE / "mutations"
FICHIERS = ["fermer.py", "verrous/commun.py", "verrous/javascript.py", "verrous/python.py", "verrous/autres.py", "verrous/au_dela.py"]
ENV = {**os.environ, "PYTHONDONTWRITEBYTECODE": "1"}


def sites():
    r = []
    for f in FICHIERS:
        l = (ICI / f).read_text().split("\n")
        for i, x in enumerate(l):
            if re.match(r"\s+raise X?\.?Refus\(|\s+raise Refus\(", x):
                fin = i
                while l[fin].count("(") and "\n".join(l[i:fin + 1]).count("(") > "\n".join(l[i:fin + 1]).count(")"):
                    fin += 1
                r.append((f, i, fin))
    return r


def mesurer(d):
    """Empreinte de ce que disent les essais ; None si les essais unitaires échouent."""
    for essai in ("essai_fermer.py", "essai_lecteurs.py"):
        if (d / essai).exists() and subprocess.run([sys.executable, essai], cwd=d, env=ENV, capture_output=True, timeout=120).returncode:
            return None
    p = subprocess.run([sys.executable, "lecteurs.py"], cwd=d, env=ENV, capture_output=True, timeout=300)
    return hashlib.sha256(p.stdout + str(p.returncode).encode()).hexdigest()


def copie(nom):
    d = T / nom
    shutil.rmtree(d, ignore_errors=True)
    shutil.copytree(ICI, d, ignore=shutil.ignore_patterns("resultats", "__pycache__"))
    return d


def un(k, site):
    f, i, fin = site
    d = copie(f"m{k}")
    p = d / f
    l = p.read_text().split("\n")
    ind = re.match(r"\s*", l[i]).group(0)
    quoi = l[i].strip()[:110]
    l[i:fin + 1] = [ind + "pass"]
    p.write_text("\n".join(l))
    try:
        r = mesurer(d)
    except subprocess.TimeoutExpired:
        r = None
    shutil.rmtree(d)
    return r, f, i + 1, quoi


if __name__ == "__main__":
    T.mkdir(parents=True, exist_ok=True)
    ref = mesurer(copie("ref"))
    assert ref, "les essais échouent sans mutation"
    ss = sites()
    vivants = 0
    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        for r, f, n, quoi in pool.map(lambda x: un(*x), enumerate(ss)):
            if r == ref:
                vivants += 1
                print(f"SURVIVANT|{f}:{n}|{quoi}")
                sys.stdout.flush()
    print(f"BILAN|{len(ss)} refus, {len(ss) - vivants} tenus, {vivants} sans essai")
    shutil.rmtree(T)
