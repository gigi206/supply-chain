"""Correction 15 : fermeture.json d'avant (copie de mettre_de_cote.py, ou autre racine) face à celui d'après, chemins ignorés.
Égales hors chemins : mêmes fichiers (adresse, taille, sha256, preuve, PURL), mêmes refus, mêmes autres clés. Les chemins changés sont
classés : Go (gomod/pkg/mod/cache/download/), npm à plat (npm/<fichier>.tgz), autres.

Usage : comparer_fermetures.py <étiquette>            (avant : fermetures-<étiquette>-copie ; après : le cache des bancs)
        comparer_fermetures.py --racines <avant> <après>
"""
import collections
import json
import pathlib
import re
import sys

C = pathlib.Path.home() / ".cache/supply-chain-argo-l3/fermetures"


def sans_chemins(j):
    fs = sorted(json.dumps({k: v for k, v in f.items() if k != "chemin"}, sort_keys=True, ensure_ascii=False) for f in j["fichiers"])
    return fs, {k: v for k, v in j.items() if k != "fichiers"}


def genre(c):
    if c.startswith("gomod/pkg/mod/cache/download/"):
        return "Go"
    if re.fullmatch(r"npm/[^/]+\.tgz", c):
        return "npm à plat"
    return "autre"


def comparer(avant, apres):
    tot, chemins = collections.Counter(), collections.Counter()
    for fj in sorted(apres.rglob("fermeture.json")):
        rel = fj.parent.relative_to(apres)
        a = avant / rel / "fermeture.json"
        if not a.exists():
            tot["sans avant"] += 1
            continue
        x, y = json.loads(a.read_text()), json.loads(fj.read_text())
        egal = sans_chemins(x) == sans_chemins(y)
        ca = {f["sha256"] + f["url"]: f["chemin"] for f in x["fichiers"]}
        cb = {f["sha256"] + f["url"]: f["chemin"] for f in y["fichiers"]}
        change = [(ca[k], cb[k]) for k in ca.keys() & cb.keys() if ca[k] != cb[k]]
        for _, c in change:
            chemins[genre(c)] += 1
        tot[f"{'égales' if egal else 'DIFFÉRENTES'} hors chemins, {'chemins changés' if change else 'mêmes chemins'}"] += 1
        if not egal or change:
            print(f"{'ÉGALE' if egal else 'DIFFÉRENTE'}|{rel}|{len(change)} chemins changés|{sorted(change)[:2]}")
    print("CHEMINS|" + json.dumps(dict(sorted(chemins.items())), ensure_ascii=False))
    print("BILAN|" + json.dumps(dict(sorted(tot.items())), ensure_ascii=False))


if __name__ == "__main__":
    if sys.argv[1] == "--racines":
        comparer(pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3]))
    else:
        comparer(C.parent / f"fermetures-{sys.argv[1]}-copie", C)
