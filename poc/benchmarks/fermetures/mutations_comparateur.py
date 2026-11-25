"""Le comparateur voit-il chaque altération ? Sur chaque scénario du corpus (hors rpm) et chaque dépendance de Hermeto :
candidat parfait (tiré du SBOM de Hermeto), puis une altération à la fois. Une altération non vue est un angle mort du banc.
"""
import copy
import sys
from urllib.parse import quote

import comparer as C
import corpus

ATTENDU = {"rien": (), "retirer": ("ABSENT",), "version": ("ABSENT", "EN_PLUS"), "renommer": ("ABSENT", "EN_PLUS"),
           "type": ("ABSENT", "EN_PLUS"), "ajouter": ("EN_PLUS",), "empreinte": ("DESACCORD",), "empreinte-retiree": ("HERMETO_SEULE",),
           "algorithme": ("HERMETO_SEULE",), "commit": ("DESACCORD",), "commit-retire": ("HERMETO_SEULE",), "propriete": ("PROPRIETE",)}


def variante(c):
    return C.lire_purl(c["purl"])[:3] + (c.get("commit"),)


def muter(quoi, comps, i):
    x = copy.deepcopy(comps)
    cle = variante(x[i])
    if quoi == "retirer":
        return [c for c in x if variante(c) != cle]
    if quoi == "ajouter":
        return x + [{"purl": "pkg:npm/intrus@9.9.9", "hashes": {}}]
    for c in x:
        if variante(c) != cle:
            continue
        p = c["purl"]
        t, n, v, _, _ = C.lire_purl(p)
        if quoi == "version":
            c["purl"] = f"pkg:{t}/{quote(n)}@{quote(v)}.9" if v else f"pkg:{t}/{quote(n)}@9"
        elif quoi == "renommer":
            c["purl"] = f"pkg:{t}/{quote(n)}x" + (f"@{quote(v)}" if v else "")
        elif quoi == "type":
            c["purl"] = f"pkg:autre/{quote(n)}" + (f"@{quote(v)}" if v else "")
        elif quoi == "empreinte":
            c["hashes"] = {a: ("0" if h[0] != "0" else "1") + h[1:] for a, h in c["hashes"].items()}
        elif quoi == "empreinte-retiree":
            c["hashes"] = {}
        elif quoi == "algorithme":
            c["hashes"] = {"md5": h for h in c["hashes"].values()}
        elif quoi == "commit":
            c["commit"] = ("0" if c["commit"][0] != "0" else "1") + c["commit"][1:]
        elif quoi == "commit-retire":
            c.pop("commit")
        elif quoi == "propriete":
            c["props"] = ["inventee"]
    return x


def vues(r):
    return tuple(k for k in ("ABSENT", "EN_PLUS", "DESACCORD", "HERMETO_SEULE", "PROPRIETE") if r[k])


corpus.controler()
ko = n = 0
orphelins = {}
for fam, nom, _, _, bom in corpus.scenarios():
    if not bom or fam == "rpm":
        continue
    base = C.depuis_hermeto(bom)
    h = C.hermeto(bom)
    r = C.comparer(bom, base)
    if r["PAQUET_ORPHELIN"]:
        orphelins[nom] = r["PAQUET_ORPHELIN"]
    n += 1
    if vues(r) or r["LOCAL_ABSENT"]:
        ko += 1
        print("KO|rien|" + nom, {k: v[:3] for k, v in r.items() if v and k in ("ABSENT", "EN_PLUS", "DESACCORD", "HERMETO_SEULE", "LOCAL_ABSENT", "PROPRIETE")})
    faits = set()
    for i, c in enumerate(base):
        cle = variante(c)
        if cle in faits or cle[3] not in h["DEP"].get(cle[:3], {}):
            continue
        faits.add(cle)
        e = h["DEP"][cle[:3]][cle[3]]
        double = len(h["DEP"][cle[:3]]) > 1 or cle[:3] in h["LOCAL"]  # une autre variante reste : l'absence se voit autrement
        for quoi in ATTENDU:
            if quoi == "rien" or (quoi.startswith(("empreinte", "algo")) and not e["hashes"]) or (quoi.startswith("commit") and not cle[3]):
                continue
            n += 1
            v = vues(C.comparer(bom, muter(quoi, base, i)))
            attendu = ATTENDU[quoi]
            if double and "ABSENT" in attendu:
                attendu = tuple(a for a in attendu if a != "ABSENT")
                if quoi == "retirer" and not v:
                    attendu = ("ABSENT",)
            if double and quoi == "commit" and v:
                attendu = v  # la variante du registre porte la même clé : vu comme HERMETO_SEULE, éliminatoire aussi
            if not set(attendu) <= set(v):
                ko += 1
                print(f"KO|{quoi}|{nom}|{cle}|vues {v}")
print("ORPHELINS|" + str(orphelins))
print(f"BILAN|{n} essais, {ko} KO")
sys.exit(ko != 0)
