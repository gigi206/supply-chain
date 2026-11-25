"""Comparateur de SBOM : celui de Hermeto (attendu d'un scénario) face à un candidat. Défini et figé avant toute mesure.

Clé : (type, nom complet, version), sans qualificatifs ni sous-chemin, sauf golang « #vN » (forme de Syft) rattaché au nom.
pypi : nom selon la PEP 503. Catégories des composants de Hermeto :
  LOCAL   : vcs_url vers le dépôt du scénario (le projet et ses paquets internes) ;
  PAQUET  : golang type=package (paquet Go importé) : pas une dépendance en soi, on vérifie seulement qu'il appartient à un
            module présent dans le SBOM de Hermeto ou à la bibliothèque standard ;
  RPM     : hors périmètre (briques 05 et 06) ;
  DEP     : tout le reste. C'est ce qui est comparé.
Empreintes : qualificatif checksum (sha256, sha512, sha1) ; pour une dépendance git, le commit de vcs_url.

Verdicts d'un scénario, éliminatoires sauf motif écrit (MOTIFS de motifs.py) :
  ABSENT            DEP de Hermeto sans composant de même clé chez le candidat ;
  DESACCORD         même clé, empreinte ou commit différent ;
  HERMETO_SEULE     même clé, empreinte ou commit chez Hermeto et rien chez le candidat.
Comptés, non éliminatoires, à expliquer : EN_PLUS (candidat seul), NOTRE_SEULE (empreinte chez le candidat seul), PROPRIETE.

Une même clé peut avoir plusieurs variantes (registre, et dépôt git à un commit) : elles sont comparées une à une, par le commit.

Composant d'un candidat : {"purl": …, "hashes": {"sha512": hex, …}, "commit": hex ou absent, "props": [noms], "local": bool ou absent}.
Un composant local du candidat (le projet et ses paquets internes) n'est jamais EN_PLUS : il est compté dans LOCAL_EN_PLUS.
"""
import base64
import re
from urllib.parse import unquote

ORIGINE = "git.example.invalid/hermeto-tests/"
PROPS = {"cdx:npm:package:development": "dev", "cdx:npm:package:bundled": "bundled",
         "hermeto:pip:package:build-dependency": "build", "hermeto:uv:package:build-dependency": "build",
         "hermeto:pip:package:binary": "binaire", "hermeto:uv:package:binary": "binaire",
         "hermeto:bundler:package:binary": "binaire", "hermeto:missing_hash:in_file": "sans-empreinte"}


def lire_purl(p):
    """(type, nom, version ou None, qualificatifs, sous-chemin)."""
    m = re.fullmatch(r"pkg:([^/]+)/([^@?#]+)(?:@([^?#]*))?(?:\?([^#]*))?(?:#(.*))?", p or "")
    if not m:
        raise ValueError(f"PURL illisible : {p!r}")
    t, nom, ver, q, sous = m.groups()
    quals = {}
    for x in (q or "").split("&"):
        if x:
            k, _, v = x.partition("=")
            quals[k] = unquote(v)
    nom, ver = unquote(nom), unquote(ver) if ver else None
    if t == "golang" and sous and re.fullmatch(r"v\d+", sous):
        nom, sous = f"{nom}/{sous}", None
    if t == "pypi":
        nom = re.sub(r"[-_.]+", "-", nom).lower()
    return t, nom, ver, quals, sous


def empreinte(v):
    """(algorithme, hex) d'un checksum de PURL ou d'une chaîne SRI ; un hex nu de 64 caractères est un sha256 (cargo)."""
    if re.fullmatch(r"[0-9a-f]{64}", v):
        return "sha256", v
    m = re.fullmatch(r"(sha\d+):([0-9a-f]+)", v)
    if m:
        return m.groups()
    m = re.fullmatch(r"(sha\d+)-([A-Za-z0-9+/=]+)", v)
    if m:
        return m.group(1), base64.b64decode(m.group(2)).hex()
    raise ValueError(f"empreinte illisible : {v!r}")


def commit(vcs):
    m = re.search(r"@([0-9a-f]{40})(?:#|$)", vcs or "")
    return m.group(1) if m else None


def hermeto(bom):
    """{"DEP": {clé: {commit ou None: {"hashes", "props"}}}, "LOCAL": set de clés, "PAQUET": [(nom, version)], "RPM": n}."""
    r = {"DEP": {}, "LOCAL": set(), "PAQUET": [], "RPM": 0}
    for c in bom["components"]:
        t, nom, ver, q, _ = lire_purl(c["purl"])
        props = sorted({PROPS[p["name"]] for p in c.get("properties", []) if p["name"] in PROPS})
        if t == "rpm":
            r["RPM"] += 1
        elif ORIGINE in q.get("vcs_url", ""):
            r["LOCAL"].add((t, nom, ver))
        elif t == "golang" and q.get("type") == "package":
            r["PAQUET"].append((nom, ver))
        else:
            e = r["DEP"].setdefault((t, nom, ver), {}).setdefault(commit(q.get("vcs_url")), {"hashes": {}, "props": set()})
            if "checksum" in q:
                alg, h = empreinte(q["checksum"])
                e["hashes"].setdefault(alg, set()).add(h)
            e["props"] |= set(props)
    return r


def candidat(comps):
    r = {}
    for c in comps:
        t, nom, ver, _, _ = lire_purl(c["purl"])
        e = r.setdefault((t, nom, ver), {}).setdefault(c.get("commit"), {"hashes": {}, "props": set(), "n": 0, "local": True})
        for alg, h in c.get("hashes", {}).items():
            e["hashes"].setdefault(alg, set()).add(h)
        e["props"] |= set(c.get("props", []))
        e["n"] += 1
        e["local"] &= c.get("local") is True
    return r


def paquets_orphelins(h):
    """Paquets Go de Hermeto hors de tout module du SBOM et de la bibliothèque standard."""
    mods = {n for (t, n, _) in h["DEP"] if t == "golang"} | {n for (t, n, _) in h["LOCAL"] if t == "golang"}
    std = lambda n: "." not in n.split("/")[0]
    return sorted({n for n, _ in h["PAQUET"] if not std(n) and not any(n == m or n.startswith(m + "/") for m in mods)})


def comparer(bom, comps):
    h, c = hermeto(bom), candidat(comps)
    r = {k: [] for k in ("IDENTIQUE", "ABSENT", "EN_PLUS", "DESACCORD", "HERMETO_SEULE", "NOTRE_SEULE", "ACCORD", "SANS_EMPREINTE",
                         "PROPRIETE", "LOCAL_TROUVE", "LOCAL_ABSENT", "LOCAL_EN_PLUS", "PAQUET_ORPHELIN")}
    for k, variantes in sorted(h["DEP"].items(), key=str):
        for com, e in sorted(variantes.items(), key=str):
            if k not in c:
                r["ABSENT"].append(k)
                continue
            n = c[k].get(com)
            if n is None:
                # même clé, mais pas de variante à ce commit : le candidat dit autre chose, ou ne dit pas d'où elle vient
                r["HERMETO_SEULE" if com and None in c[k] else "DESACCORD"].append(k)
                continue
            r["IDENTIQUE"].append(k)
            if com:
                r["ACCORD"].append(k)
            if e["hashes"]:
                communs = set(e["hashes"]) & set(n["hashes"])
                if not communs:
                    r["HERMETO_SEULE"].append(k)
                else:
                    r["ACCORD" if all(e["hashes"][a] <= n["hashes"][a] for a in communs) else "DESACCORD"].append(k)
            if not e["hashes"] and not com:
                r["NOTRE_SEULE" if n["hashes"] else "SANS_EMPREINTE"].append(k)
            if e["props"] != n["props"]:
                r["PROPRIETE"].append((k, sorted(e["props"]), sorted(n["props"])))
    for k in sorted(h["LOCAL"], key=str):
        trop = sum(v["n"] for v in c.get(k, {}).values()) > len(h["DEP"].get(k, {}))
        r["LOCAL_TROUVE" if trop else "LOCAL_ABSENT"].append(k)
    seuls = [k for k in sorted(c, key=str) if k not in h["DEP"] and k not in h["LOCAL"]]
    r["EN_PLUS"] = [k for k in seuls if not all(v["local"] for v in c[k].values())]
    r["LOCAL_EN_PLUS"] = [k for k in seuls if k not in r["EN_PLUS"]]
    r["PAQUET_ORPHELIN"] = paquets_orphelins(h)
    return r


def candidat_bom(bom):
    """Composants du candidat relus dans un bom.json CycloneDX écrit par fermer.sbom : c'est lui qu'on compare, pas les entrées internes."""
    alg = {"MD5": "md5", "SHA-1": "sha1", "SHA-256": "sha256", "SHA-384": "sha384", "SHA-512": "sha512"}
    cdx = {"cdx:npm:package:development": "dev", "cdx:npm:package:bundled": "bundled"}
    r = []
    for c in bom["components"]:
        props = {p["name"]: p["value"] for p in c.get("properties", [])}
        x = {"purl": c["purl"], "hashes": {}, "props": [], "local": props.pop("supply-chain:interne", None) == "true"}
        for h in c.get("hashes", []):
            x["hashes"][alg[h["alg"]]] = h["content"]
        if "supply-chain:go:h1" in props:
            x["hashes"]["h1"] = props["supply-chain:go:h1"]
        if "supply-chain:commit" in props:
            x["commit"] = props["supply-chain:commit"]
        for n, v in props.items():
            if n in cdx:
                x["props"].append(cdx[n])
            elif v == "true" and n.startswith("supply-chain:"):
                x["props"].append(n[13:])
        motif = props.get("supply-chain:a-completer")
        if motif and motif != "embarqué dans l'archive de son parent" and not x["hashes"] and not x.get("commit"):
            x["props"].append("sans-empreinte")
        r.append(x)
    return r


ELIMINATOIRES = ("ABSENT", "DESACCORD", "HERMETO_SEULE")


def depuis_hermeto(bom):
    """Candidat parfait, dérivé du SBOM de Hermeto lui-même (sert à éprouver le comparateur)."""
    r = []
    for c in bom["components"]:
        t, _, _, q, _ = lire_purl(c["purl"])
        if t == "rpm" or (t == "golang" and q.get("type") == "package" and ORIGINE not in q.get("vcs_url", "")):
            continue
        x = {"purl": c["purl"], "hashes": {}, "props": [PROPS[p["name"]] for p in c.get("properties", []) if p["name"] in PROPS]}
        if "checksum" in q:
            alg, h = empreinte(q["checksum"])
            x["hashes"][alg] = h
        if commit(q.get("vcs_url")):
            x["commit"] = commit(q["vcs_url"])
        r.append(x)
    return r
