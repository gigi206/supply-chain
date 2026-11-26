"""Avant un repassage qui change bom.json : copie de chaque bom.json et fermeture.json du cache (pour comparer les composants après), puis mise
de côté des fermetures qu'aucun banc ne refait de lui-même (C3 du 26/11 : les bancs git, Ruby, images et la partie roues du banc hors
réseau gardent leur fermeture si elle existe ; les restes de mise au point ne sont lus par aucun banc). Déplacées, rien n'est effacé.

Usage : mettre_de_cote.py <étiquette>   (dossiers ~/.cache/supply-chain-argo-l3/fermetures-<étiquette>-copie et -de-cote)
"""
import pathlib
import shutil
import sys

C = pathlib.Path.home() / ".cache/supply-chain-argo-l3/fermetures"
GARDEES = ("reel/git/*/nous", "reel/ruby/*/nous", "reel/img/*/nous*", "reel/pip-sigstore/nous-roues", "reel/vendor/fumee", "fumee-git", "reel/fumee-*")

if __name__ == "__main__":
    e = sys.argv[1]
    copie, cote = C.parent / f"fermetures-{e}-copie", C.parent / f"fermetures-{e}-de-cote"
    if copie.exists() or cote.exists():
        sys.exit(f"{copie} ou {cote} existe déjà")
    n = 0
    for fj in sorted(C.rglob("fermeture.json")):
        if (fj.parent / "bom.json").exists():
            d = copie / fj.parent.relative_to(C)
            d.mkdir(parents=True)
            shutil.copy2(fj, d / "fermeture.json")
            shutil.copy2(fj.parent / "bom.json", d / "bom.json")
            n += 1
    print(f"copiés : {n} couples fermeture.json et bom.json -> {copie}")
    m = 0
    for motif in GARDEES:
        for d in sorted(C.glob(motif)):
            if d.is_dir():
                cible = cote / d.relative_to(C)
                cible.parent.mkdir(parents=True, exist_ok=True)
                d.rename(cible)
                m += 1
                print("mis de côté", d.relative_to(C))
    print(f"BILAN|{n} copiés, {m} dossiers mis de côté")
