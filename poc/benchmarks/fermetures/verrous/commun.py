"""Commun aux lecteurs de verrou : une entrée par composant, aucune commande lancée, aucun accès au réseau.

Entrée (dict) : type (de PURL), nom, version (ou None), source, url, hashes {alg: hex}, commit, depot, props, motif.
  source : registre | git | url | local | fichier (fichier : archive posée dans le dépôt du projet)
  motif  : pourquoi l'entrée ne peut pas être téléchargée telle quelle (empreinte absente, par exemple). Une entrée avec un
           motif est dans le SBOM, mais la fermeture la refuse tant qu'un complément relu ne lui donne pas d'empreinte.
Un verrou mal formé ou d'une forme non prévue lève Refus : on ne devine pas.
"""
import base64
import binascii
import json
import pathlib
import re
from urllib.parse import quote

SANS_EMPREINTE = "aucune empreinte dans le verrou"


class Refus(ValueError):
    pass


def entree(type_, nom, version, source, url=None, hashes=None, commit=None, depot=None, props=(), motif=None):
    if not nom or (version is not None and not isinstance(version, str)):
        raise Refus(f"entrée sans nom ou de version illisible : {type_} {nom!r} {version!r}")
    if commit is not None and not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise Refus(f"commit illisible : {nom} {commit!r}")
    hashes = dict(hashes or {})
    if motif is None and source in ("registre", "url", "fichier") and not hashes:
        motif = SANS_EMPREINTE
    if motif is None and source == "git" and not commit:
        motif = "dépendance git sans commit"
    return {"type": type_, "nom": nom, "version": version, "source": source, "url": url, "hashes": hashes, "commit": commit,
            "depot": depot, "props": sorted(set(props)), "motif": motif}


TAILLES = {"md5": 32, "sha1": 40, "sha256": 64, "sha384": 96, "sha512": 128}


def hexa(alg, h):
    alg = alg.lower().replace("sha-", "sha")
    if alg not in TAILLES or not re.fullmatch(r"[0-9a-f]+", h or "") or len(h) != TAILLES[alg]:
        raise Refus(f"empreinte illisible : {alg}:{h!r}")
    return {alg: h}


def sri(v):
    """Chaîne SRI (une ou plusieurs empreintes) vers {alg: hex}."""
    r = {}
    for x in v.split():
        m = re.fullmatch(r"(sha1|sha256|sha384|sha512)-([A-Za-z0-9+/]+={0,2})", x)
        if not m:
            raise Refus(f"empreinte SRI illisible : {v!r}")
        try:
            b = base64.b64decode(m.group(2), validate=True)
        except binascii.Error:
            raise Refus(f"empreinte SRI illisible : {v!r}")
        d = hexa(m.group(1), b.hex())
        if r.keys() & d.keys() and r != {**r, **d}:
            raise Refus(f"deux empreintes {m.group(1)} différentes : {v!r}")
        r |= d
    return r


def texte(f):
    try:
        return pathlib.Path(f).read_bytes().decode("utf-8")
    except FileNotFoundError:
        raise Refus(f"fichier absent : {f.name}")
    except UnicodeDecodeError:
        raise Refus(f"fichier non UTF-8 : {f.name}")


def _sans_double(paires):
    r = {}
    for k, v in paires:
        if k in r:
            raise Refus(f"clé JSON en double : {k!r}")
        r[k] = v
    return r


def lire_json(t):
    try:
        return json.loads(t, object_pairs_hook=_sans_double)
    except json.JSONDecodeError as e:
        raise Refus(f"JSON illisible : {e}")


def dans(racine, chemin):
    """Chemin sous racine ; refuse les chemins absolus, les remontées et les liens qui sortent."""
    racine = pathlib.Path(racine).resolve()
    p = (racine / chemin).resolve()
    if p != racine and racine not in p.parents:
        raise Refus(f"chemin hors des sources : {chemin!r}")
    return p


def est_dict(x, quoi):
    if not isinstance(x, dict):
        raise Refus(f"{quoi} : dictionnaire attendu")
    return x


def purl(e):
    """PURL de l'entrée, avec commit et URL en qualificatifs (pas d'empreinte : elle est dans hashes)."""
    q = {}
    if e["source"] == "git" and e["depot"]:
        q["vcs_url"] = f"git+{e['depot']}@{e['commit']}" if e["commit"] else f"git+{e['depot']}"
    elif e["source"] == "url" and e["url"]:
        q["download_url"] = e["url"]
    nom = quote(e["nom"], safe="/")
    p = f"pkg:{e['type']}/{nom}" + (f"@{quote(e['version'], safe='')}" if e["version"] else "")
    return p + ("?" + "&".join(f"{k}={quote(v, safe=':/')}" for k, v in sorted(q.items())) if q else "")


def candidat(entrees):
    """Forme du comparateur."""
    r = []
    for e in entrees:
        x = {"purl": purl(e), "hashes": e["hashes"], "props": e["props"]}
        if e["commit"]:
            x["commit"] = e["commit"]
        r.append(x)
    return r


def nom_pypi(n):
    return re.sub(r"[-_.]+", "-", n).lower()


# --- graphe : quelles entrées ne servent qu'au développement ---

def atteints(graphe, depart):
    vus, pile = set(), list(depart)
    while pile:
        n = pile.pop()
        if n in vus:
            continue
        vus.add(n)
        pile += graphe.get(n, ())
    return vus
