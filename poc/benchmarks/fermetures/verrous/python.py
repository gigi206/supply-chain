"""pip (requirements.txt figé) et uv (uv.lock) : lecture seule, rien n'est exécuté (ni setup.py, ni métadonnées de paquet)."""
import pathlib
import re
import tomllib
from urllib.parse import urlsplit

from . import commun as X

OPTIONS_SUR_LIGNE = ("--index-url", "-i", "--extra-index-url", "--trusted-host", "--no-binary", "--only-binary", "--prefer-binary",
                     "--pre", "--require-hashes", "--no-index", "--use-feature")
NOM = r"[A-Za-z0-9](?:[A-Za-z0-9._-]*[A-Za-z0-9])?"


def lire_toml(t):
    try:
        return tomllib.loads(t)
    except tomllib.TOMLDecodeError as e:
        raise X.Refus(f"TOML illisible : {e}")


def _lignes(t):
    """Lignes logiques : continuations recollées, commentaires retirés."""
    r, cour = [], ""
    for l in t.replace("\r\n", "\n").split("\n"):
        if l.strip().startswith("#") and not cour:
            continue
        l = re.sub(r"(^|\s)#.*$", "", l)
        if l.endswith("\\"):
            cour += l[:-1] + " "
            continue
        cour += l
        if cour.strip():
            r.append(cour.strip())
        cour = ""
    if cour.strip():
        raise X.Refus("requirements : continuation sans suite")
    return r


def _git(u):
    """git+https://hôte/dépôt@commit[#egg=…] -> (dépôt, commit)."""
    m = re.fullmatch(r"git\+([a-z]+://[^@#]+(?:@[^@#/]+/[^@#]+)?)@([0-9a-f]{40})(?:#.*)?", u)
    if not m:
        raise X.Refus(f"dépendance git sans commit entier : {u!r}")
    return m.group(1), m.group(2)


def _exigence(l, props, e_index):
    hs = re.findall(r"\s--hash[= ](\S+)", l)
    corps = re.sub(r"\s--hash[= ]\S+", "", l).strip()
    corps, _, _ = corps.partition(" ;") if " ;" in corps else corps.partition(";") if not re.search(r"://", corps) else (corps, "", "")
    corps = corps.strip()
    h = {}
    for x in hs:
        alg, _, v = x.partition(":")
        h.setdefault(alg, set()).update(X.hexa(alg, v).values())
    m = re.fullmatch(rf"({NOM})\s*(?:\[[^\]]*\])?\s*===?\s*([A-Za-z0-9][A-Za-z0-9.!+_-]*)", corps)
    if m:
        # plusieurs empreintes : une par fichier publié (archive source, roues)
        r = [X.entree("pypi", X.nom_pypi(m.group(1)), m.group(2), "registre", hashes={alg: v}, props=props, url=e_index)
             for alg, vs in sorted(h.items()) for v in sorted(vs)]
        return r or [X.entree("pypi", X.nom_pypi(m.group(1)), m.group(2), "registre", props=props, url=e_index)]
    m = re.fullmatch(rf"({NOM})\s*(?:\[[^\]]*\])?\s*@\s*(\S+)", corps)
    nom, u = (m.group(1), m.group(2)) if m else (None, corps)
    if u.startswith("git+"):
        depot, com = _git(u)
        egg = re.search(r"#(?:.*&)?egg=([^&\[]+)", u)
        nom = nom or (egg.group(1) if egg else None)
        if not nom:
            raise X.Refus(f"dépendance git sans nom : {u!r}")
        return [X.entree("pypi", X.nom_pypi(nom), None, "git", commit=com, depot=depot, props=props)]
    p = urlsplit(u)
    if p.scheme in ("http", "https") and p.hostname:
        frag = dict(x.split("=", 1) for x in p.fragment.split("&") if "=" in x)
        if not nom and "egg" in frag:
            nom = frag["egg"].partition("[")[0]
        if not nom:
            raise X.Refus(f"URL sans nom : {u!r}")
        for alg in ("sha256", "sha512", "cachito_hash"):
            if alg in frag:
                a, v = frag[alg].split(":", 1) if ":" in frag[alg] else (alg, frag[alg])
                h.setdefault(a, set()).update(X.hexa(a, v).values())
        if sum(len(v) for v in h.values()) > 1 and any(len(v) > 1 for v in h.values()):
            raise X.Refus(f"URL à plusieurs empreintes : {u!r}")
        return [X.entree("pypi", X.nom_pypi(nom), None, "url", url=u.partition("#")[0], hashes={a: next(iter(v)) for a, v in h.items()}, props=props)]
    raise X.Refus(f"exigence non figée ou chemin local : {l[:120]!r}")


def requirements(base, f, props, vus=None):
    vus = vus if vus is not None else set()
    p = X.dans(base, f)
    if p in vus:
        raise X.Refus(f"requirements : inclusion en boucle {f}")
    vus.add(p)
    lignes, r, index = _lignes(X.texte(p)), [], None
    for l in lignes:
        m = re.match(r"(?:--index-url|-i)[= ]\s*(\S+)", l)
        index = m.group(1) if m else index
    for l in lignes:
        m = re.fullmatch(r"(?:-r|--requirement)[= ]?\s*(\S+)", l)
        if m:
            r += requirements(base, (p.parent / m.group(1)).relative_to(pathlib.Path(base).resolve()), props, vus)
        elif l.startswith("-"):
            if re.split(r"[= ]", l)[0] not in OPTIONS_SUR_LIGNE:
                raise X.Refus(f"requirements : option non prévue {l!r}")
        else:
            r += _exigence(l, props, index)
    return r


def _projet(base, sous):
    f = base / "pyproject.toml"
    if f.is_file():
        p = lire_toml(X.texte(f)).get("project") or {}
        if p.get("name"):
            v = p.get("version")
            return [X.entree("pypi", X.nom_pypi(p["name"]), v if isinstance(v, str) else None, "local", url=str(sous))]
    return []


def pip(racine, sous=".", options=None):
    base, o = X.dans(racine, sous), options or {}
    fichiers = o.get("requirements_files")
    build = o.get("requirements_build_files")
    fichiers = fichiers if fichiers is not None else [f for f in ["requirements.txt"] if (base / f).is_file()]
    build = build if build is not None else [f for f in ["requirements-build.txt"] if (base / f).is_file()]
    r = _projet(base, sous)
    for f in fichiers:
        r += requirements(base, f, [])
    for f in build:
        r += requirements(base, f, ["build"])
    return r


def uv(racine, sous=".", options=None):
    base = X.dans(racine, sous)
    d = lire_toml(X.texte(base / "uv.lock"))
    if d.get("version") != 1:
        raise X.Refus(f"uv.lock de version {d.get('version')!r} non prévue")
    r = []
    for p in d.get("package", []):
        nom, ver, s = X.nom_pypi(p["name"]), p.get("version"), X.est_dict(p.get("source"), "source")
        fich = ([p["sdist"]] if "sdist" in p else []) + p.get("wheels", [])
        emp = lambda x: dict([tuple(x["hash"].split(":", 1))]) if "hash" in x else {}
        genres = set(s) & {"registry", "git", "url", "path", "editable", "virtual", "directory"}
        if len(genres) != 1:
            raise X.Refus(f"uv.lock : source non prévue {s!r}")
        g = genres.pop()
        if g == "registry":
            for x in fich:
                r.append(X.entree("pypi", nom, ver, "registre", url=x.get("url"), hashes={k: v for a, b in emp(x).items() for k, v in X.hexa(a, b).items()}))
            if not fich:
                raise X.Refus(f"uv.lock : {nom} sans fichier")
        elif g == "git":
            m = re.fullmatch(r"([^#?]+)(?:\?[^#]*)?#([0-9a-f]{40})", s["git"])
            if not m:
                raise X.Refus(f"uv.lock : git sans commit {s!r}")
            r.append(X.entree("pypi", nom, ver, "git", commit=m.group(2), depot=m.group(1)))
        elif g == "url":
            h = [emp(x) for x in fich if emp(x)]
            r.append(X.entree("pypi", nom, ver, "url", url=s["url"], hashes={k: v for x in h for a, b in x.items() for k, v in X.hexa(a, b).items()}))
        elif g == "path":
            h = [emp(x) for x in fich if emp(x)]
            r.append(X.entree("pypi", nom, ver, "fichier", url=s["path"], hashes={k: v for x in h for a, b in x.items() for k, v in X.hexa(a, b).items()}))
        else:
            r.append(X.entree("pypi", nom, ver, "local", url=s[g]))
    if (base / "requirements-build.txt").is_file():
        r += requirements(base, "requirements-build.txt", ["build"])
    return r
