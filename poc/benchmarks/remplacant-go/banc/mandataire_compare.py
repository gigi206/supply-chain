"""Comparaisons du banc du mandataire de registres.

  sorties <cachi2 sans mandataire> <cachi2 avec mandataire> : X1, même sortie hors marque (arbre deps/ par empreintes,
      closure.json, fichiers d'env, .build-config.json, bom.json sans externalReferences « proxy URL » ni sourceInfo) ;
      affiche aussi le nombre de composants marqués. « Égal » pour le magasin de pnpm (cadrage-pnpm-binaire.md, additif de
      18:34) : arbres égaux sauf les octets de pnpm/store/v11/index.db, clés de son package_index égales, closure.json égal une
      fois retirés la taille et le sha256 d'index.db (l'index change d'un lancement à l'autre, PB-RP).
  marques <bom de Hermeto> <bom de closure> : X3, composants marqués et URL de marque (CycloneDX ou SPDX), comparés sur les
      purls communs ; la racine (purl différent selon la source) est comptée à part.
"""
import hashlib
import json
import os
import sqlite3
import sys

INDEX = "pnpm/store/v11/index.db"


def cles_index(p):
    """Clés de package_index d'un index.db, lu sans rien écrire à côté (immutable=1)."""
    c = sqlite3.connect(f"file:{p}?mode=ro&immutable=1", uri=True)
    try:
        return sorted(k for (k,) in c.execute("select key from package_index"))
    finally:
        c.close()


def arbre(d):
    r = {}
    for base, _, fs in os.walk(d):
        for f in fs:
            p = os.path.join(base, f)
            if os.path.islink(p):
                r[os.path.relpath(p, d)] = "lien:" + os.readlink(p)
            else:
                r[os.path.relpath(p, d)] = hashlib.sha256(open(p, "rb").read()).hexdigest()
    return r


def sans_marque(bom):
    n = 0
    for c in bom.get("components", []):
        refs = c.get("externalReferences")
        if refs is not None:
            garde = [x for x in refs if x.get("comment") != "proxy URL"]
            n += len(garde) != len(refs)
            if garde:
                c["externalReferences"] = garde
            else:
                del c["externalReferences"]
    for p in bom.get("packages", []):
        if "sourceInfo" in p:
            del p["sourceInfo"]
            n += 1
    return bom, n


def sorties(a, b):
    ecarts = []
    ta, tb = arbre(os.path.join(a, "output", "deps")), arbre(os.path.join(b, "output", "deps"))
    pnpm = INDEX in ta and INDEX in tb
    if pnpm:  # « égal » de pnpm : l'index hors comparaison d'octets, ses clés comparées
        ta[INDEX] = tb[INDEX] = "index.db"
        if cles_index(os.path.join(a, "output", "deps", INDEX)) != cles_index(os.path.join(b, "output", "deps", INDEX)):
            ecarts.append("index.db de pnpm : clés différentes")
    if ta != tb:
        ecarts.append(f"deps/ : {len(set(ta) ^ set(tb))} chemins d'un seul côté, "
                      f"{sum(1 for k in set(ta) & set(tb) if ta[k] != tb[k])} contenus différents")
    # closure.json : champ par champ ; seule l'url des fichiers pip/ peut différer, et seulement vers le mandataire (phase 2 :
    # l'URL de fichier enregistrée pour pip est celle du mandataire, cadrage-mandataire-2.md)
    lire = lambda d: json.loads(open(os.path.join(d, "output", "closure.json")).read().replace(os.path.dirname(os.path.abspath(d)), "<passage>"))
    ca, cb = lire(a), lire(b)
    fa = {x["path"]: x for x in ca.get("files", [])}
    fb = {x["path"]: x for x in cb.get("files", [])}
    urls = 0
    if set(fa) != set(fb):
        ecarts.append(f"closure.json : {len(set(fa) ^ set(fb))} fichiers d'un seul côté")
    for k in set(fa) & set(fb):
        x, y = dict(fa[k]), dict(fb[k])
        if x.get("url") != y.get("url"):
            if k.startswith("pip/") and "127.0.0.1:" in str(y.get("url")):
                urls += 1
            else:
                ecarts.append(f"closure.json : url de {k} différente")
        x.pop("url", None); y.pop("url", None)
        if pnpm and k == INDEX:
            for z in (x, y):
                z.pop("size", None); z.pop("sha256", None)
        if x != y:
            ecarts.append(f"closure.json : {k} différent")
    if {k: v for k, v in ca.items() if k != "files"} != {k: v for k, v in cb.items() if k != "files"}:
        ecarts.append("closure.json hors fichiers : différent")
    for f in ["output/.build-config.json", "prefetch.env", "prefetch-env.json"]:
        pa, pb = os.path.join(a, f), os.path.join(b, f)
        if not (os.path.exists(pa) and os.path.exists(pb)):
            ecarts.append(f"{f} : absent ({os.path.exists(pa)}, {os.path.exists(pb)})")
        # le dossier de chaque passage (sources comprises) diffère : neutralisé
        elif (open(pa, "rb").read().replace(os.path.dirname(os.path.abspath(a)).encode(), b"<passage>")
              != open(pb, "rb").read().replace(os.path.dirname(os.path.abspath(b)).encode(), b"<passage>")):
            ecarts.append(f"{f} : différent")
    ba, na = sans_marque(json.load(open(os.path.join(a, "output", "bom.json"))))
    bb, nb = sans_marque(json.load(open(os.path.join(b, "output", "bom.json"))))
    if ba != bb:
        ecarts.append("bom.json hors marque : différent")
    print(f"{len(ta)} fichiers sous deps/ ; marqués : {na} sans mandataire, {nb} avec ; "
          + (f"url de fichiers pip vers le mandataire dans closure.json : {urls} ; " if urls else "")
          + ("égal de pnpm (index.db hors octets, clés égales) ; " if pnpm else "")
          + ("sortie identique hors marque" if not ecarts else "ÉCARTS : " + " ; ".join(ecarts)))
    return 1 if ecarts or na else 0


def marques(p):
    d = json.load(open(p))
    r = {}
    if "components" in d:
        for c in d["components"]:
            # Go : Hermeto liste aussi les paquets (type=package), closure les modules seuls ; les modules sont comparés sans
            # le qualificatif type=module
            if "?type=package" in c.get("purl", ""):
                r.setdefault("paquets Go (Hermeto seul)", []).append(bool(c.get("externalReferences")))
                continue
            if "?type=module" in c.get("purl", ""):
                c["purl"] = c["purl"].replace("?type=module&", "?").replace("?type=module", "")
            # cargo : Hermeto ajoute le qualificatif checksum au purl, closure non
            if c.get("purl", "").startswith("pkg:cargo/") and "checksum=" in c["purl"]:
                base, _, q = c["purl"].partition("?")
                q = "&".join(x for x in q.split("&") if not x.startswith("checksum="))
                c["purl"] = base + ("?" + q if q else "")
            refs = [x for x in c.get("externalReferences", []) if x.get("comment") == "proxy URL"]
            if any(x.get("type") != "distribution" for x in refs):
                r[c.get("purl")] = ["TYPE NON distribution"]
                continue
            r[c.get("purl")] = sorted(x["url"] for x in refs)
    else:
        for p_ in d["packages"]:
            purls = [x["referenceLocator"] for x in p_.get("externalRefs", []) if x.get("referenceType") == "purl"]
            for u in purls:
                r[u] = sorted(p_["sourceInfo"].split(";")) if "sourceInfo" in p_ else []
    return r


def comparer_marques(h, c):
    mh, mc = marques(h), marques(c)
    paquets = mh.pop("paquets Go (Hermeto seul)", None)
    if paquets:
        print(f"[paquets Go listés par Hermeto seul : {len(paquets)}, dont {sum(paquets)} marqués] ", end="")
    communs = set(mh) & set(mc)
    diff = sorted(p for p in communs if mh[p] != mc[p])
    seuls = sorted(set(mh) ^ set(mc))
    urls = sorted({u for v in mc.values() for u in v})
    print(f"Hermeto : {sum(1 for v in mh.values() if v)} marqués sur {len(mh)} ; closure : {sum(1 for v in mc.values() if v)} "
          f"sur {len(mc)} ; purls communs {len(communs)}, marques différentes {len(diff)} ; purls d'un seul côté {len(seuls)} "
          f"(marqués : {sum(1 for p in seuls if mh.get(p) or mc.get(p))}) ; URL de closure {urls}")
    for p in diff[:5]:
        print("   ", p, "Hermeto", mh[p], "closure", mc[p])
    for p in seuls[:4]:
        print("    seul :", p, mh.get(p, mc.get(p)))
    return 1 if diff else 0


if __name__ == "__main__":
    sys.exit({"sorties": sorties, "marques": comparer_marques}[sys.argv[1]](*sys.argv[2:]))
