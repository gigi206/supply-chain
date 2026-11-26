"""SBOM complet (décision du propriétaire, 26/11/2026) : contrôle de toutes les fermetures du cache des bancs, après un repassage.

Pour chaque fermeture (fermeture.json et bom.json) :
- chaque refus de fermeture.json se retrouve dans bom.json : composant marqué supply-chain:non-ferme de même raison (PURL égale, ou
  égale avant ses qualificatifs ajoutés), ou supply-chain:vendor-refuse sur le composant de même PURL, ou refus-hors-composant en tête ;
- aucun composant n'a à la fois des hashes et la marque non-ferme ; un composant non fermé n'a jamais de hashes ;
- la tête porte toujours fermeture-complete et refus ; refus = nombre de refus de fermeture.json ; complète = « oui » si et seulement si
  0 refus et 0 manque ;
- bom-ref uniques ; chaque fichier de fermeture.json a un composant qui porte son sha256 (hors go.mod du graphe, métadonnées).

Usage : sbom_complet.py [racine]   (par défaut, le cache des bancs)
"""
import collections
import json
import pathlib
import sys

C = pathlib.Path.home() / ".cache/supply-chain-argo-l3/fermetures"


def base(p):
    return p.split("?")[0]


def controler(d):
    f = json.loads((d / "fermeture.json").read_text())
    b = json.loads((d / "bom.json").read_text())
    ko = []
    tete = [(x["name"], x["value"]) for x in b.get("metadata", {}).get("properties", [])]
    t = dict(tete)
    if "supply-chain:fermeture-complete" not in t or "supply-chain:refus" not in t:
        return ["tête sans marque"], len(f["refus"])
    if t["supply-chain:refus"] != str(len(f["refus"])):
        ko.append(f"tête : {t['supply-chain:refus']} refus, fermeture.json : {len(f['refus'])}")
    manques = [v for n, v in tete if n == "supply-chain:manque"]
    if (t["supply-chain:fermeture-complete"] == "oui") != (not f["refus"] and not manques):
        ko.append("marque complète fausse")
    marques = collections.Counter()
    for c in b["components"]:
        ps = [(x["name"], x["value"]) for x in c.get("properties", [])]
        nf = [v for n, v in ps if n == "supply-chain:non-ferme"]
        if nf and c.get("hashes"):
            ko.append(f"{c['bom-ref']} : hashes et non fermé")
        for v in nf:
            marques[(base(c["purl"]), v)] += 1
        for n, v in ps:
            if n == "supply-chain:vendor-refuse":
                marques[(base(c["purl"]), v)] += 1
    for n, v in tete:
        if n == "supply-chain:refus-hors-composant":
            p, _, r = v.partition(" : ")
            marques[(base(p), r)] += 1
    refs = collections.Counter(c["bom-ref"] for c in b["components"])
    ko += [f"bom-ref en double : {r}" for r, n in refs.items() if n > 1]
    sha = {h["content"] for c in b["components"] for h in c.get("hashes", []) if h["alg"] == "SHA-256"}
    ko += [f"fichier sans composant : {x['chemin'][:80]}" for x in f["fichiers"] if x["sha256"] not in sha and "métadonnées du graphe" not in x["preuve"]]
    for x in f["refus"]:
        k = (base(x["purl"]), x["raison"])
        if not marques[k]:
            ko.append(f"refus absent du SBOM : {x['purl'][:80]} : {x['raison'][:60]}")
    return ko, len(f["refus"])


if __name__ == "__main__":
    C = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else C
    tot = collections.Counter()
    for fj in sorted(C.rglob("fermeture.json")):
        d = fj.parent
        if not (d / "bom.json").exists():
            continue
        ko, n = controler(d)
        tot["fermetures"] += 1
        tot["refus"] += n
        tot["fermetures KO"] += bool(ko)
        tot["complètes"] += json.loads((d / "bom.json").read_text()).get("metadata", {}).get("properties", [{}])[0].get("value") == "oui"
        for x in ko[:5]:
            print("KO", d.relative_to(C), x)
    print("BILAN|" + json.dumps(tot, ensure_ascii=False))
    sys.exit(bool(tot["fermetures KO"]))
