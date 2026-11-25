"""Candidat 2 : nos lecteurs de verrou (verrous/), face aux SBOM attendus de Hermeto et à ses refus attendus.

Mêmes chemins, types et options que Hermeto. Aucune commande lancée, aucun accès au réseau.
Un refus de notre lecteur sur un scénario que Hermeto accepte est compté à part (REFUS) : plus strict, à expliquer.

Usage : lecteurs.py [motif]
"""
import collections
import json
import sys

import comparer as C
import corpus
import syft_source as S
import verrous
from verrous import commun as X
from verrous import yaml_strict

OPT = ("requirements_files", "requirements_build_files", "workspaces")


def lire(d, p):
    r = []
    for pk in (p or {}).get("packages") or []:
        if pk["type"] == "rpm":
            continue
        r += verrous.LECTEURS[pk["type"]](d, pk.get("path", "."), {k: pk[k] for k in OPT if k in pk})
    return r


def prop_manquante(e):
    return {**e, "props": e["props"] + (["sans-empreinte"] if e["motif"] == X.SANS_EMPREINTE else [])}


if __name__ == "__main__":
    motif = sys.argv[1] if len(sys.argv) > 1 else ""
    corpus.controler()
    tot = collections.Counter()
    for fam, nom, d, p, bom in corpus.scenarios():
        if fam == "rpm" or motif not in nom:
            continue
        src = corpus.arbre(d, S.CACHE / "arbre" / nom)
        try:
            es = lire(src, p)
            refus = None
        except (X.Refus, yaml_strict.Illisible) as e:
            es, refus = [], f"{type(e).__name__} : {e}"
        if not bom:
            attendu = (p or {}).get("expected_error")
            motifs = sorted({e["motif"] for e in es if e["motif"]})
            quoi = "refusé" if refus else ("accepté, à compléter" if motifs else "accepté")
            hermeto = attendu if attendu not in (None, "ERR_OK") else "accepté"
            tot[f"sans SBOM : Hermeto {'refuse' if hermeto != 'accepté' else 'accepte'}, nous {quoi}"] += 1
            print("|".join(["SANS", fam, nom, f"Hermeto : {hermeto}", f"nous : {quoi}", (refus or "; ".join(motifs))[:200]]))
            continue
        tot["cas"] += 1
        if refus:
            tot["REFUS"] += 1
            print("|".join(["REFUS", fam, nom, refus[:220]]))
            continue
        r = C.comparer(bom, X.candidat([prop_manquante(e) for e in es]))
        print(S.ligne(fam, nom, r))
        for k in C.ELIMINATOIRES + ("EN_PLUS", "PROPRIETE"):
            for x in r[k][:60]:
                print(f"  {k}|{nom}|{'|'.join(str(y) for y in x)}")
        tot["cas KO"] += any(r[k] for k in C.ELIMINATOIRES)
        tot["entrées à compléter"] += sum(1 for e in es if e["motif"])
        for k in r:
            tot[k] += len(r[k])
    print("BILAN|" + json.dumps(tot, ensure_ascii=False))
