"""Partie B branchée sur fermer.py : chaque verrou de la partie B (lu à son commit fixé) est fermé par l'outil, sans réglage ni complément.
Mesure ce qui est téléchargé et vérifié, et pourquoi le reste est refusé (B2, B3, B4). Les sous-modules (grpc) ne sont pas fermés ici.

Usage : partie_b_fermer.py [motif]
"""
import collections
import json
import subprocess
import sys

import fermer as F
import partie_b as P
from verrous import commun as X

W = P.W.parent / "partie-b-fermer"


def raison(x):
    """Raison ramenée à sa famille, pour compter."""
    r = x["raison"]
    for k in ("hors de la liste", "aucune empreinte", "sha1 seulement", "md5", "ne dit pas le dépôt", "fausse", "valeur calculée", "sans commit", ": 404", "sans révision"):
        if k in r:
            return k
    return r[:60]


if __name__ == "__main__":
    print(subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip())
    motif = sys.argv[1] if len(sys.argv) > 1 else ""
    tot = collections.Counter()
    for nom, depot, commit, sous, fs, genre, cat in P.CAS:
        if motif not in nom or genre == "sousmodules":
            continue
        d = P.prendre(nom, depot, commit, sous, fs)
        sortie = W / nom
        subprocess.run(["rm", "-rf", str(sortie)])
        try:
            f, faits, b = F.fermer(d, sortie, [{"type": genre}])
        except X.Refus as e:
            print(f"{nom}|{genre}|REFUS : {e}", flush=True)
            tot["refus entiers"] += 1
            continue
        familles = collections.Counter(raison(x) for x in f.refus)
        formes = collections.Counter(x["chemin"].split("/")[0] + ("/.git.tar" if x["chemin"].endswith(".git.tar") else "") for x in f.fichiers)
        preuves = collections.Counter("+".join(x["preuve"]) for x in f.fichiers)
        print(f"{nom}|{genre}|{len(f.fichiers)} fichiers, {sum(x['taille'] for x in f.fichiers)} octets|{dict(formes)}|preuves {dict(preuves)}|{len(b['components'])} composants|"
              f"{len(f.refus)} refus {dict(familles)}|{[(x['purl'][:70], x['raison'][:90]) for x in f.refus[:2]]}", flush=True)
        tot["cas"] += 1
        tot["fichiers"] += len(f.fichiers)
        tot["refus"] += len(f.refus)
        subprocess.run(["rm", "-rf", str(sortie / "deps")])  # gros, non relus : fermeture.json et bom.json gardés
    print("BILAN|" + json.dumps(tot, ensure_ascii=False))
