"""Candidat 2 : nos lecteurs de verrou (verrous/), face aux SBOM attendus de Hermeto et à ses refus attendus.

Mêmes chemins, types et options que Hermeto. Aucune commande lancée, aucun accès au réseau.
Un refus de notre lecteur sur un scénario que Hermeto accepte est compté à part (REFUS) : plus strict, à expliquer.

Usage : lecteurs.py [motif]
"""
import collections
import json
import os
import shutil
import sys

import comparer as C
import corpus
import fermer as F
import motifs as M
import syft_source as S
import verrous
from verrous import commun as X
from verrous import yaml_strict

ARBRES = S.CACHE / "arbre" / str(os.getpid())
OPT = ("requirements_files", "requirements_build_files", "workspaces")


def lire(d, p):
    r = []
    for pk in (p or {}).get("packages") or []:
        if pk["type"] == "rpm":
            continue
        r += verrous.LECTEURS[pk["type"]](d, pk.get("path", "."), {k: pk[k] for k in OPT if k in pk})
    return r


if __name__ == "__main__":
    motif = sys.argv[1] if len(sys.argv) > 1 else ""
    corpus.controler()
    tot, n_bom = collections.Counter(), {}
    for fam, nom, d, p, bom in corpus.scenarios():
        if fam == "rpm" or motif not in nom:
            continue
        src = corpus.arbre(d, ARBRES / nom)
        try:
            es = X.fusion(lire(src, p))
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
            tot["REFUS motivés" if nom in M.REFUS else "REFUS sans motif"] += 1
            print("|".join(["REFUS", fam, nom, refus[:220], M.REFUS.get(nom, "SANS MOTIF")]))
            continue
        ecrit = F.sbom(es, nom)
        r = C.comparer(bom, C.candidat_bom(ecrit))
        n_bom[nom] = ecrit
        sans = [(k, x) for k in C.ELIMINATOIRES for x in r[k] if not M.motif(nom, k, x)]
        print(S.ligne(fam, nom, r) + f"|sans motif {len(sans)}")
        tot["éliminatoires sans motif"] += len(sans)
        for k in C.ELIMINATOIRES + ("EN_PLUS", "PROPRIETE"):
            for x in r[k][:60]:
                print(f"  {k}|{nom}|{'|'.join(str(y) for y in x)}")
        tot["cas à écart motivé"] += bool(not sans and any(r[k] for k in C.ELIMINATOIRES))
        tot["cas KO"] += bool(sans)
        tot["entrées à compléter"] += sum(1 for e in es if e["motif"])
        for k in r:
            tot[k] += len(r[k])
    print("BILAN|" + json.dumps(tot, ensure_ascii=False))
    shutil.rmtree(ARBRES, ignore_errors=True)
    if os.environ.get("BOMS"):
        d = S.CACHE / "boms"
        d.mkdir(exist_ok=True)
        for nom, b in n_bom.items():
            (d / f"{nom}.json").write_text(json.dumps(b))
