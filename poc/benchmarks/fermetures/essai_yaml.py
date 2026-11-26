"""yaml_strict face à PyYAML (BaseLoader : tout est chaîne), sur tous les YAML du corpus et sur des altérations de ligne.

Règle : ce que yaml_strict accepte, PyYAML l'accepte avec la même valeur. L'inverse n'est pas demandé (il refuse plus).
À lancer par /usr/bin/python3 (PyYAML du système, témoin seulement ; jamais une dépendance du candidat).
"""
import pathlib
import random
import sys

import yaml

import corpus
from verrous import yaml_strict as Y


def norme(x):
    if isinstance(x, dict):
        return {k: norme(v) for k, v in x.items()}
    if isinstance(x, list):
        return [norme(v) for v in x]
    return None if x in ("", None, "null", "~") else x


class SansDouble(yaml.CBaseLoader if hasattr(yaml, "CBaseLoader") else yaml.BaseLoader):
    pass


def _dict(loader, node, deep=False):
    r = {}
    for k, v in node.value:
        c = loader.construct_object(k, deep=True)
        if c in r:
            raise yaml.YAMLError(f"clé en double {c!r}")
        r[c] = loader.construct_object(v, deep=True)
    return r


SansDouble.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, _dict)


def temoin(t):
    return norme(yaml.load(t, Loader=SansDouble))


def mien(t):
    return norme(Y.lire(t))


# Cas fixes, hors du flux aléatoire (qui reste le même) : marqueurs de document en colonne 0, que alterer ne produit presque jamais.
FIXES = ["--- :\n", "--- {a: b}\n", "--- a: b\n", "---\t:\n", "... :\n", "... {a: b}\n", "--- :\r\n", "a: 1\n--- :\n", "a: 1\n... x: y\n",
         "a: |\n  x\n--- : y\n", "---\na: 1\n", "--- \r\na: 1\n", "---: x\n", "...: x\n", "a:\n  --- : x\n"]


def alterer(t, rnd):
    l = t.split("\n")
    i = rnd.randrange(len(l))
    quoi = rnd.randrange(9)
    if quoi == 0:
        l[i] = " " + l[i]
    elif quoi == 1:
        l[i] = l[i][1:]
    elif quoi == 2:
        del l[i]
    elif quoi == 3:
        l.insert(i, l[rnd.randrange(len(l))])
    elif quoi == 4 and l[i]:
        j = rnd.randrange(len(l[i]))
        l[i] = l[i][:j] + rnd.choice("'\"{}[],:#&*!|>-? \\@%`~<=") + l[i][j:]
    elif quoi == 5 and l[i]:
        j = rnd.randrange(len(l[i]))
        l[i] = l[i][:j] + l[i][j + 1:]
    elif quoi == 6:
        l[i] = l[i] + rnd.choice([" # x", "#x", ": x", " :", " 'a'", " \"a\"", ",", " |", " >-", " {}", " []"])
    elif quoi == 7:
        l[i] = l[i].replace(": ", ":", 1)
    else:
        l[i] = l[i].replace(" ", "\t", 1)
    return "\n".join(l)


if __name__ == "__main__":
    n_alt = int(sys.argv[1]) if len(sys.argv) > 1 else 300
    corpus.controler()
    base = corpus.RACINE / "src/tests/integration"
    fichiers = []
    for f in sorted(base.rglob("*")):
        if not f.is_file():
            continue
        if f.suffix in (".yaml", ".yml") or (f.name == "yarn.lock" and "__metadata" in f.read_text()):
            fichiers.append(f)
    ko = ok = refus = alt = alt_ok = alt_ko = 0
    rnd = random.Random(1)
    for f in fichiers:
        t = f.read_text()
        try:
            a = mien(t)
        except Y.Illisible as e:
            refus += 1
            print("REFUS", f.relative_to(base), e)
            continue
        if a == temoin(t):
            ok += 1
        else:
            ko += 1
            print("KO", f.relative_to(base))
        vus = set()
        for _ in range(n_alt):
            u = alterer(t, rnd)
            if u in vus or u == t:
                continue
            vus.add(u)
            alt += 1
            try:
                a = mien(u)
            except Y.Illisible:
                continue
            try:
                b = temoin(u)
            except yaml.YAMLError as e:
                b = e
            if a == b:
                alt_ok += 1
            else:
                alt_ko += 1
                if alt_ko <= 12:
                    diff = [(x, y) for x, y in zip(t.split("\n"), u.split("\n")) if x != y][:1]
                    print("KO altéré", f.relative_to(base), diff, str(b)[:120].replace("\n", " ") if not isinstance(b, (dict, list)) else "valeur différente")
    fix_ok = fix_ko = 0
    for u in FIXES:
        try:
            a = mien(u)
        except Y.Illisible:
            continue
        try:
            b = temoin(u)
        except yaml.YAMLError as e:
            b = e
        if a == b:
            fix_ok += 1
        else:
            fix_ko += 1
            print("KO fixe", repr(u), str(b)[:120].replace("\n", " ") if not isinstance(b, (dict, list)) else "valeur différente")
    print(f"BILAN|{len(fichiers)} fichiers : {ok} égaux, {ko} KO, {refus} refusés ; {alt} altérations : {alt_ok} acceptées à l'identique, {alt_ko} acceptées à tort"
          f" ; {len(FIXES)} cas fixes : {fix_ok} acceptés à l'identique, {fix_ko} acceptés à tort")
    sys.exit(bool(ko or alt_ko or fix_ko))
