"""Commun aux lecteurs de verrou : une entrée par composant, aucune commande lancée, aucun accès au réseau.

Entrée (dict) : type (de PURL), nom, version (ou None), source, url, hashes {alg: hex}, commit, depot, props, motif.
  source : registre | git | url | local | fichier (fichier : archive posée dans le dépôt du projet)
  forme  : ce que l'empreinte du verrou mesure, quand ce n'est pas le fichier téléchargé (YARN_ZIP : l'archive convertie par yarn ;
           NUGET_SANS_SIGNATURE : le .nupkg sans son entrée .signature.p7s, en-têtes recalés)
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
YARN_ZIP = "zip de yarn"
NUGET_SANS_SIGNATURE = "paquet NuGet sans sa signature de dépôt"
EMBARQUE = "embarqué dans l'archive de son parent"


class Refus(ValueError):
    pass


def entree(type_, nom, version, source, url=None, hashes=None, commit=None, depot=None, props=(), motif=None, forme=None, qualif=None):
    if not nom or (version is not None and not isinstance(version, str)):
        raise Refus(f"entrée sans nom ou de version illisible : {type_} {nom!r} {version!r}")
    if commit is not None and not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise Refus(f"commit illisible : {nom} {commit!r}")
    hashes = dict(hashes or {})
    if motif is None and source in ("registre", "url", "fichier") and not hashes:
        motif = SANS_EMPREINTE
    if motif is None and source == "git" and not commit:
        motif = "dépendance git sans commit"
    r = {"type": type_, "nom": nom, "version": version, "source": source, "url": url, "hashes": hashes, "commit": commit,
         "depot": depot, "props": sorted(set(props)), "motif": motif, "forme": forme}
    if qualif:
        r["qualif"] = dict(sorted(qualif.items()))
    return r


TAILLES = {"md5": 32, "sha1": 40, "sha224": 56, "sha256": 64, "sha384": 96, "sha512": 128, "sha3_224": 56, "sha3_256": 64, "sha3_384": 96, "sha3_512": 128}


def hexa(alg, h):
    alg = alg.lower().replace("sha3-", "sha3_").replace("sha-", "sha")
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
    q.update(e.get("qualif") or {})
    nom = quote(e["nom"], safe="/")
    p = f"pkg:{e['type']}/{nom}" + (f"@{quote(e['version'], safe='')}" if e["version"] else "")
    return p + ("?" + "&".join(f"{k}={quote(v, safe=':/')}" for k, v in sorted(q.items())) if q else "")


def candidat(entrees):
    """Forme du comparateur."""
    r = []
    for e in entrees:
        x = {"purl": purl(e), "hashes": e["hashes"], "props": e["props"], "local": e["source"] == "local"}
        if e["commit"]:
            x["commit"] = e["commit"]
        r.append(x)
    return r


def fusion(entrees):
    """Une entrée par (type, nom, version, commit, empreintes, adresse) ; « dev », « build » et « bundled » ne restent que si toutes les portent."""
    portees = {}
    for e in entrees:
        c = (e["type"], e["nom"], e["version"], e["commit"], tuple((e.get("qualif") or {}).items()))
        ici = set(e["props"]) & {"dev", "build", "bundled"}
        portees[c] = portees[c] & ici if c in portees else ici
    r, vus = [], {}
    for e in entrees:
        c = (e["type"], e["nom"], e["version"], e["commit"], tuple((e.get("qualif") or {}).items()))
        e = {**e, "props": sorted((set(e["props"]) - {"dev", "build", "bundled"}) | portees[c])}
        k = c + (e["source"], e["url"], tuple(sorted(e["hashes"].items())))
        if k not in vus:
            vus[k] = e
            r.append(e)
    return r


def nom_archive(f):
    """Nom et version d'une archive npm posée dans le dépôt, lus dans son package.json (sans extraction)."""
    import tarfile
    try:
        with tarfile.open(f, "r:gz") as t:
            for n in t:
                if n.isreg() and n.name.count("/") == 1 and n.name.endswith("/package.json") and n.size < 1 << 20:
                    d = est_dict(lire_json(t.extractfile(n).read().decode("utf-8")), "package.json")
                    return d.get("name"), d.get("version")
    except (OSError, tarfile.TarError, UnicodeDecodeError) as e:
        raise Refus(f"archive illisible : {f.name} : {e}")
    return None, None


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
