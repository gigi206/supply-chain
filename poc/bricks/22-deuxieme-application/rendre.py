#!/usr/bin/env python3
"""Brique 22 : rend la pipeline d'une application depuis le modèle unique pipelines/application.yaml.

Usage : python3 -I rendre.py <modèle> <recette> <sortie> CLÉ=valeur…
  clés : NOM PREPARER CONSTRUIRE PUBLIER FERMETURE BUILDER IMAGE VERSION RACINE_MO
RECETTE_SHA256 et BUILDER_DIGEST sont calculés ici. Toute valeur hors de sa forme, toute clé absente ou en trop est refusée.
"""
import hashlib
import re
import sys

REF = r"[a-z0-9.-]+(:[0-9]+)?(/[a-z0-9._-]+)+@sha256:[0-9a-f]{64}"
FORMES = {
    "NOM": r"[a-z0-9]([a-z0-9-]{0,38}[a-z0-9])?", "PREPARER": REF, "CONSTRUIRE": REF, "PUBLIER": REF, "BUILDER": REF,
    "FERMETURE": f"aucune|{REF}", "IMAGE": r"[a-z0-9.-]+(:[0-9]+)?(/[a-z0-9._-]+)+", "VERSION": r"v?[0-9]+\.[0-9]+\.[0-9]+",
    "RACINE_MO": r"[1-9][0-9]{2,3}",
}


def rendre(modele, recette, valeurs):
    if set(valeurs) != set(FORMES):
        raise ValueError(f"clés {sorted(valeurs)}, attendues {sorted(FORMES)}")
    for cle, v in valeurs.items():
        if not re.fullmatch(FORMES[cle], v):
            raise ValueError(f"{cle} : valeur refusée {v[:80]!r}")
    if not recette.endswith("\n") or recette.endswith("\n\n") or re.search(r"[^\n\x20-\x7e\u00a0-\ud7ff\ue000-\ufffd]", recette):
        raise ValueError("recette : un seul saut de ligne final, ni tabulation ni caractère de contrôle")
    valeurs = {**valeurs, "RECETTE_SHA256": "sha256:" + hashlib.sha256(recette.encode()).hexdigest(),
               "BUILDER_DIGEST": valeurs["BUILDER"].split("@")[1]}
    lignes = []
    for ligne in modele.split("\n"):
        if ligne.startswith("#"):
            continue
        if ligne.strip() == "@RECETTE@":
            retrait = ligne[: ligne.index("@")]
            lignes += [retrait + x if x else "" for x in recette[:-1].split("\n")]
            continue
        lignes.append(re.sub(r"@([A-Z0-9_]+)@", lambda m: valeurs[m[1]], ligne))
    return "\n".join(lignes)


if __name__ == "__main__":
    try:
        modele, recette = (open(x, encoding="utf-8").read() for x in sys.argv[1:3])
        texte = rendre(modele, recette, dict(x.split("=", 1) for x in sys.argv[4:]))
        with open(sys.argv[3], "w", encoding="utf-8") as f:
            f.write(texte)
    except (ValueError, KeyError) as e:
        print(f"REFUS {e}", file=sys.stderr)
        sys.exit(1)
