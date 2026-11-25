"""Complément relu : les gems de bundler_e2e_missing_gemspec (verrou sans CHECKSUMS) et sample-app de bout en bout.

1. sans complément : tout gem sans empreinte est refusé, rien n'est écrit pour lui ;
2. fermer.py --proposer : empreintes publiées par rubygems.org ;
3. avec ce complément : téléchargement vérifié ; 4. une empreinte du complément changée : refus de ce seul gem.

Usage : complement.py
"""
import datetime
import json
import shutil

import corpus
import fermer as F
import syft_source as S

W = S.CACHE / "complement"
W.mkdir(parents=True, exist_ok=True)
print(datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
d = next(x for x in corpus.scenarios() if x[1] == "bundler_e2e_missing_gemspec")[2]
src = corpus.arbre(d, W / "src")
P = [{"type": "bundler", "path": "."}]


def un(nom, comp):
    out = W / nom
    shutil.rmtree(out, ignore_errors=True)
    f, faits, b = F.fermer(src, out, P, complement=comp)
    print(f"{nom}|{len(f.fichiers)} fichiers|{len(b['components'])} composants|{len(f.refus)} refus|", [x["purl"] + " : " + x["raison"] for x in f.refus[:3]])
    return f


un("sans", {})
c, refus = F.proposer(src, P)
print(f"proposer|{len(c)} empreintes|{len(refus)} sans registre|", [x["purl"] + " : " + x["raison"][:90] for x in refus[:4]])
(W / "complement.json").write_text(json.dumps(c, indent=1, sort_keys=True))
f = un("avec", c)
purl = next(p for p in sorted(c) if "/rake-" in p)
faux = {**c, purl: {"sha256": "0" * 64}}
f = un("altéré", faux)
print("altérée :", purl, "; refus :", [x["purl"] for x in f.refus])
