"""Après un repassage qui change bom.json : composants d'avant (copie de mettre_de_cote.py) face à ceux d'après, fermeture par fermeture.
Sans refus avant ni après : composants égaux attendus. Avec refus : les composants fermés d'après (sans la marque non-ferme) face aux
fermés d'avant ; un PURL de composant fermé peut changer (qualificatif file_name quand un refusé partage sa PURL).
Corrigé le 26/11/2026 après le repassage 4 (H6) : les fermés d'avant étaient pris comme tous les composants d'avant, ce qui ne valait que
pour le lot 12 (SBOM d'avant sans refusés) ; pour ce lot-là, le résultat est le même.

Usage : comparer_boms.py <étiquette>
"""
import collections
import json
import pathlib
import sys

C = pathlib.Path.home() / ".cache/supply-chain-argo-l3/fermetures"


def fermes(cs):
    return [c for c in cs if not any(p["name"] == "supply-chain:non-ferme" for p in c.get("properties", []))]


if __name__ == "__main__":
    copie = C.parent / f"fermetures-{sys.argv[1]}-copie"
    tot = collections.Counter()
    for fj in sorted(copie.rglob("fermeture.json")):
        rel = fj.parent.relative_to(copie)
        n = C / rel
        if not (n / "bom.json").exists():
            tot["absentes après"] += 1
            print("ABSENTE APRÈS", rel)
            continue
        a, b = json.loads((fj.parent / "bom.json").read_text()), json.loads((n / "bom.json").read_text())
        ra, rb = len(json.loads(fj.read_text())["refus"]), len(json.loads((n / "fermeture.json").read_text())["refus"])
        if ra == rb == 0:
            ok = a["components"] == b["components"]
            tot[f"sans refus : composants {'égaux' if ok else 'DIFFÉRENTS'}"] += 1
            if not ok:
                print("DIFFÉRENTS SANS REFUS", rel)
        else:
            fa, fb = fermes(a["components"]), fermes(b["components"])
            egal = fa == fb
            memes_empreintes = sorted(json.dumps(c.get("hashes"), sort_keys=True) for c in fa) == sorted(json.dumps(c.get("hashes"), sort_keys=True) for c in fb)
            tot[f"avec refus : fermés {'égaux' if egal else ('mêmes empreintes, PURL changées' if memes_empreintes else 'DIFFÉRENTS')}"] += 1
            print(f"AVEC REFUS {rel}|refus {ra} -> {rb}|composants {len(a['components'])} -> {len(b['components'])} (fermés {len(fb)})|{'égaux' if egal else 'mêmes empreintes' if memes_empreintes else 'DIFFÉRENTS'}")
    print("BILAN|" + json.dumps(dict(sorted(tot.items())), ensure_ascii=False))
