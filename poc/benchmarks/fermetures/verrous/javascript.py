"""npm (verrou v2 et v3), yarn 1, yarn 2 et suivants, pnpm 9 : lecture seule, rien n'est exécuté."""
import pathlib
import re
from urllib.parse import quote, unquote, urlsplit

from . import commun as X
from . import yaml_strict

REGISTRES = ("registry.npmjs.org", "registry.yarnpkg.com", "npm.jsr.io")
NOM = re.compile(r"(?:@[a-z0-9~_.][a-z0-9-~_.]*/)?[a-zA-Z0-9~_.-]+")


def _url(u):
    """("registre" | "url" | "git" | "fichier", url, commit)."""
    if not isinstance(u, str):
        raise X.Refus(f"resolved illisible : {u!r}")
    if u.startswith(("git+", "git:", "git@")) or re.search(r"\.git#[0-9a-f]{40}$", u):
        depot, _, com = u.partition("#")
        return "git", depot.removeprefix("git+"), com or None
    if u.startswith(("file:", "./", "../")):
        return "fichier", u.removeprefix("file:").partition("#")[0], None
    p = urlsplit(u)
    if p.scheme not in ("https", "http") or not p.hostname or p.username:
        raise X.Refus(f"URL non prévue : {u!r}")
    return ("registre" if p.hostname in REGISTRES else "url"), u.partition("#")[0], None


def _nom(n):
    if not isinstance(n, str) or not NOM.fullmatch(n):
        raise X.Refus(f"nom npm illisible : {n!r}")
    return n


def _local(racine, sous):
    """Paquet interne d'après son package.json (nom absent : celui du dossier n'est pas deviné)."""
    f = X.dans(racine, pathlib.PurePosixPath(sous) / "package.json")
    if not f.is_file():
        return None
    d = X.est_dict(X.lire_json(X.texte(f)), "package.json")
    if not d.get("name"):
        return None
    return X.entree("npm", d["name"], d.get("version"), "local", url=str(sous))


# --- npm ---

def npm(racine, sous=".", options=None):
    base = X.dans(racine, sous)
    f = base / "npm-shrinkwrap.json"
    f = f if f.is_file() else base / "package-lock.json"
    d = X.est_dict(X.lire_json(X.texte(f)), "package-lock.json")
    if d.get("lockfileVersion") not in (2, 3) or not isinstance(d.get("packages"), dict):
        raise X.Refus(f"verrou npm de version {d.get('lockfileVersion')!r} non prévue")
    r, paquets = [], d["packages"]
    for chemin, p in paquets.items():
        X.est_dict(p, chemin)
        if "node_modules" not in chemin.split("/"):
            f = X.dans(base, chemin or ".") / "package.json"
            if not f.is_file():
                raise X.Refus(f"package-lock.json : {chemin or '.'} sans package.json")
            pj = X.est_dict(X.lire_json(X.texte(f)), "package.json")
            for s in ("dependencies", "devDependencies", "optionalDependencies"):
                if (pj.get(s) or {}) != (p.get(s) or {}):
                    raise X.Refus(f"package-lock.json ne suit pas package.json : {chemin or '.'} {s}")
        if "node_modules/" not in chemin and not chemin.startswith("node_modules"):
            nom = p.get("name") or (chemin.rsplit("/", 1)[-1] if chemin else d.get("name"))
            r.append(X.entree("npm", _nom(nom), p.get("version"), "local", url=chemin or "."))
            continue
        if p.get("link") is True:
            cible = p.get("resolved")
            if cible not in paquets:
                raise X.Refus(f"lien npm sans cible dans le verrou : {chemin} -> {cible!r}")
            continue
        nom = _nom(p.get("name") or chemin.rsplit("node_modules/", 1)[1])
        props = ["dev"] if p.get("dev") is True else []
        if p.get("inBundle") is True and "resolved" not in p:
            # avec une adresse, npm peut aussi le télécharger : il suit alors la voie normale
            r.append(X.entree("npm", nom, p.get("version"), "registre", props=props + ["bundled"], motif=X.EMBARQUE))
            continue
        h = X.sri(p["integrity"]) if "integrity" in p else {}
        if "resolved" not in p:
            raise X.Refus(f"paquet sans adresse : {chemin}")
        source, url, com = _url(p["resolved"])
        if source == "git":
            r.append(X.entree("npm", nom, p.get("version"), "git", commit=com, depot=url, props=props))
        else:
            r.append(X.entree("npm", nom, p.get("version"), source, url=url, hashes=h, props=props))
    return r


# --- yarn 1 ---

def _yarn1(t):
    """Blocs de yarn.lock v1 : [(descripteurs, champs)]."""
    if not re.search(r"^# yarn lockfile v1$", t, re.M):
        raise X.Refus("yarn.lock : en-tête v1 absent")
    r, cour, sous = [], None, None

    def chaine(x):
        if x.startswith('"'):
            return X.lire_json(x)
        if not re.fullmatch(r"[^\s\"]+", x):
            raise X.Refus(f"yarn.lock : {x!r}")
        return x

    for n, l in enumerate(t.split("\n"), 1):
        l = l.rstrip("\r")
        if not l.strip() or l.startswith("#"):
            continue
        if not l.startswith(" "):
            if not l.endswith(":"):
                raise X.Refus(f"yarn.lock ligne {n}")
            descs = [chaine(x.strip()) for x in re.findall(r'"(?:[^"\\]|\\.)*"|[^,"\s][^,]*', l[:-1])]
            cour, sous = {}, None
            r.append((descs, cour))
            continue
        if cour is None:
            raise X.Refus(f"yarn.lock ligne {n}")
        m = re.fullmatch(r"  (\S+)(?: (.+))?", l)
        if m:
            k, v = m.groups()
            if v is None:
                if not k.endswith(":") or k[:-1] in cour:
                    raise X.Refus(f"yarn.lock ligne {n}")
                sous = cour[k[:-1]] = {}
            else:
                if k in cour:
                    raise X.Refus(f"yarn.lock ligne {n} : champ en double")
                sous, cour[k] = None, chaine(v)
            continue
        m = re.fullmatch(r'    ("(?:[^"\\]|\\.)*"|\S+) (.+)', l)
        if not m or sous is None or chaine(m.group(1)) in sous:
            raise X.Refus(f"yarn.lock ligne {n}")
        sous[chaine(m.group(1))] = chaine(m.group(2))
    return r


def _desc(d):
    """(nom, portée) d'un descripteur nom@portée."""
    i = d.find("@", 1)
    return (d, "") if i < 0 else (d[:i], d[i + 1:])


def _deps(p, *sections):
    r = {}
    for s in sections:
        r.update(X.est_dict(p.get(s) or {}, s))
    return r


def _espaces(base, pj):
    """Espaces de travail déclarés : [(chemin, package.json)]."""
    w = pj.get("workspaces") or []
    w = w.get("packages", []) if isinstance(w, dict) else w
    r = []
    for motif in w:
        if not isinstance(motif, str) or ".." in pathlib.PurePosixPath(motif).parts or motif.startswith("/"):
            raise X.Refus(f"espace de travail non prévu : {motif!r}")
        for d in sorted(base.glob(motif)):
            f = d / "package.json"
            if f.is_file() and "node_modules" not in d.parts:
                r.append((d.relative_to(base).as_posix(), X.est_dict(X.lire_json(X.texte(f)), "package.json")))
    return r


def yarn1(racine, sous=".", options=None):
    base = X.dans(racine, sous)
    blocs = _yarn1(X.texte(base / "yarn.lock"))
    pj = X.est_dict(X.lire_json(X.texte(base / "package.json")), "package.json")
    esp = _espaces(base, pj)
    par_desc, graphe = {}, {}
    for i, (descs, c) in enumerate(blocs):
        for d in descs:
            if d in par_desc:
                raise X.Refus(f"yarn.lock : descripteur en double {d!r}")
            par_desc[d] = i
    for i, (_, c) in enumerate(blocs):
        graphe[i] = [par_desc[f"{n}@{v}"] for n, v in {**c.get("dependencies", {}), **c.get("optionalDependencies", {})}.items()
                     if f"{n}@{v}" in par_desc]
    prod = [par_desc[f"{n}@{v}"] for p in [pj] + [e for _, e in esp] for n, v in _deps(p, "dependencies", "optionalDependencies").items()
            if f"{n}@{v}" in par_desc]
    internes = {e.get("name") for _, e in esp} | {pj.get("name")}
    for p in [pj] + [e for _, e in esp]:
        for n, v in _deps(p, "dependencies", "devDependencies", "optionalDependencies").items():
            if n not in internes and f"{n}@{v}" not in par_desc:
                raise X.Refus(f"yarn.lock ne suit pas package.json : {n}@{v}")
    servent = X.atteints(graphe, prod)
    r = [e for e in [_local(racine, pathlib.PurePosixPath(sous))] + [_local(racine, pathlib.PurePosixPath(sous) / c) for c, _ in esp] if e]
    for i, (descs, c) in enumerate(blocs):
        noms = set()
        for d in descs:
            n, portee = _desc(d)
            noms.add(_desc(portee[4:])[0] if portee.startswith("npm:") else n)
        portees = {_desc(d)[1].partition(":")[0] for d in descs}
        if portees == {"link"}:
            for d in descs:
                chemin = _desc(d)[1][5:]
                r.append(_local(racine, pathlib.PurePosixPath(sous) / chemin) or X.entree("npm", _desc(d)[0], None, "local", url=chemin))
            continue
        if len(noms) != 1 or "version" not in c or "resolved" not in c:
            raise X.Refus(f"yarn.lock : entrée non prévue {descs!r}")
        props = [] if i in servent else ["dev"]
        source, url, com = _url(c["resolved"])
        h = X.sri(c["integrity"]) if "integrity" in c else {}
        fin = c["resolved"].partition("#")[2]
        if source != "git" and re.fullmatch(r"[0-9a-f]{40}", fin):
            h = {"sha1": fin, **h}
        nom = _nom(noms.pop())
        if source == "git":
            r.append(X.entree("npm", nom, c["version"], "git", commit=com, depot=url, props=props))
        else:
            if source == "fichier":
                f = X.dans(base, url)
                nom = (X.nom_archive(f)[0] if f.is_file() else None) or nom
            r.append(X.entree("npm", nom, c["version"], source, url=url, hashes=h, props=props))
    return r


# --- yarn 2 et suivants ---

def yarn2(racine, sous=".", options=None):
    base = X.dans(racine, sous)
    if (base / ".yarnrc.yml").is_file():
        rc = X.est_dict(yaml_strict.lire(X.texte(base / ".yarnrc.yml")) or {}, ".yarnrc.yml")
        if rc.get("lockfileFilename") not in (None, "yarn.lock"):
            raise X.Refus(f"autre verrou déclaré dans .yarnrc.yml : {rc['lockfileFilename']!r}")
    d = X.est_dict(yaml_strict.lire(X.texte(base / "yarn.lock")), "yarn.lock")
    meta = X.est_dict(d.pop("__metadata", None), "__metadata")
    if meta.get("version") not in ("6", "7", "8", "9", "10"):
        raise X.Refus(f"yarn.lock de version {meta.get('version')!r} non prévue")
    par_desc, espaces = {}, {}
    for cle, c in d.items():
        for x in cle.split(", "):
            if x in par_desc:
                raise X.Refus(f"yarn.lock : descripteur en double {x!r}")
            par_desc[x] = cle
        m = re.fullmatch(r"(.+?)@workspace:(.+)", c.get("resolution", ""))
        if m:
            espaces[cle] = (m.group(1), m.group(2))

    def cible(n, v, espace=None):
        loc = "::locator=" + quote(f"{espace[0]}@workspace:{espace[1]}", safe=".-_") if espace else ""
        for x in (f"{n}@{v}", f"{n}@npm:{v}", f"{n}@{v}{loc}"):
            if x in par_desc:
                return par_desc[x]
        return None

    graphe = {cle: [k for n, v in {**(c.get("dependencies") or {})}.items() if (k := cible(n, v))] for cle, c in d.items()}
    par_nom = {}
    for cle, c in d.items():
        par_nom.setdefault(_desc(c.get("resolution", ""))[0], []).append(cle)
    for cle, c in d.items():
        # dépendance de pair : le verrou ne dit pas laquelle est prise ; toutes celles de ce nom servent (sens prudent pour « dev »)
        if cle not in espaces:
            graphe[cle] += [k for n in (c.get("peerDependencies") or {}) for k in par_nom.get(n, [])]
        # un paquet corrigé (patch:) dépend du paquet de base, qui a sa propre entrée
        m = re.fullmatch(r"(.+?)@patch:([^#]+)#.*", c.get("resolution", ""))
        if m:
            bn, bv = _desc(unquote(m.group(2)))
            graphe[cle] += [k for k, x in d.items() if x.get("resolution") == f"{bn}@{bv}"]
    # le verrou mêle dépendances et dépendances de développement des espaces : le package.json les départage
    prod, tout = [], []
    choisis = (options or {}).get("workspaces")
    pour = []
    for cle, (nom, chemin) in espaces.items():
        pj = X.est_dict(X.lire_json(X.texte(X.dans(base, chemin) / "package.json")), "package.json")
        dev = set(pj.get("devDependencies") or {}) - set(pj.get("dependencies") or {})
        deps = d[cle].get("dependencies") or {}
        voulu = _deps(pj, "optionalDependencies", "devDependencies", "dependencies")
        if set(voulu) != set(deps):
            raise X.Refus(f"yarn.lock ne suit pas package.json : {chemin} {sorted(set(voulu) ^ set(deps))[:3]}")
        for n, v in voulu.items():
            if re.fullmatch(r"[\^~]?\d[0-9A-Za-z.+-]*", v) and deps[n] not in (v, f"npm:{v}"):
                raise X.Refus(f"yarn.lock ne suit pas package.json : {chemin} {n}@{v}")
        graphe[cle] = [k for n, v in deps.items() if n not in dev and (k := cible(n, v, (nom, chemin)))]
        graphe[("dev", cle)] = [k for n, v in deps.items() if n in dev and (k := cible(n, v, (nom, chemin)))]
        pour.append((cle, nom))
    if choisis is not None:
        gardes = [cle for cle, nom in pour if nom in choisis]
        if len(gardes) != len(set(choisis)):
            raise X.Refus(f"espace de travail inconnu : {choisis!r}")
    else:
        gardes = [cle for cle, _ in pour]
    prod = X.atteints(graphe, gardes)
    tout = X.atteints(graphe, gardes + [("dev", c) for c in gardes])
    r = []
    for cle, c in d.items():
        res, ver = c.get("resolution"), c.get("version")
        if not isinstance(res, str) or not isinstance(ver, str):
            raise X.Refus(f"yarn.lock : entrée non prévue {cle!r}")
        if choisis is not None and cle not in tout:
            continue
        nom, ref = _desc(res)
        props = [] if cle in prod else ["dev"]
        genre = ref.partition(":")[0]
        if genre == "workspace":
            e = _local(racine, pathlib.PurePosixPath(sous) / ref[10:])
            r.append(e or X.entree("npm", nom, None, "local", url=ref[10:]))
        elif genre == "patch":
            continue  # la base corrigée a sa propre entrée ; le correctif est un fichier du projet
        elif genre in ("link", "portal"):
            chemin = unquote(ref[len(genre) + 1:].partition("::")[0])
            e = _local(base, _depuis(ref) / chemin)
            r.append(e or X.entree("npm", nom, None, "local", url=chemin))
        elif genre == "file":
            chemin = unquote(re.split("#|::", ref[5:])[0])
            p = _depuis(ref) / chemin
            f = X.dans(base, p)
            if f.is_dir():
                r.append(_local(base, p) or X.entree("npm", nom, ver, "local", url=p.as_posix()))
            else:
                n, v = X.nom_archive(f) if f.is_file() else (None, None)
                r.append(X.entree("npm", n or nom, v or ver, "fichier", url=p.as_posix(), hashes=_yarn_checksum(c), props=props, forme=X.YARN_ZIP))
        elif genre == "npm":
            v, _, reste = ref[4:].partition("::")
            if v != ver or (reste and not reste.startswith("__archiveUrl=")):
                raise X.Refus(f"yarn.lock : résolution non prévue {res!r}")
            motif = None if c.get("checksum") else ("sans empreinte, paquet à conditions" if c.get("conditions") else None)
            r.append(X.entree("npm", _nom(nom), ver, "registre", url=unquote(reste[13:]) or None, hashes=_yarn_checksum(c), props=props, motif=motif, forme=X.YARN_ZIP))
        elif genre in ("https", "http", "git", "git+ssh", "git+https", "ssh") or ref.startswith("git@"):
            m = re.search(r"#(?:.*&)?commit=([0-9a-f]{40})", ref)
            if m:
                r.append(X.entree("npm", nom, ver, "git", commit=m.group(1), depot=ref.partition("#")[0], props=props))
            else:
                source, url, com = _url(ref)
                r.append(X.entree("npm", nom, ver, source, url=url, commit=com, hashes=_yarn_checksum(c), props=props, forme=X.YARN_ZIP))
        else:
            raise X.Refus(f"yarn.lock : protocole non prévu {res!r}")
    return r


def _depuis(ref):
    """Dossier de l'espace de travail d'où part un chemin relatif (locator=…@workspace:chemin)."""
    m = re.search(r"locator=[^&]*?%40workspace%3A([^&]*)", ref)
    return pathlib.PurePosixPath(unquote(m.group(1)) if m else ".")


def _yarn_checksum(c):
    """yarn note le sha512 de l'archive zip convertie dans son cache, préfixé par la clé du cache."""
    v = c.get("checksum")
    if v is None:
        return {}
    m = re.fullmatch(r"(?:[0-9a-z]+/)?([0-9a-f]{128})", v)
    if not m:
        raise X.Refus(f"yarn.lock : checksum illisible {v!r}")
    return {"sha512": m.group(1)}


def yarn(racine, sous=".", options=None):
    t = X.texte(X.dans(racine, sous) / "yarn.lock")
    return (yarn2 if re.search(r"^__metadata:", t, re.M) else yarn1)(racine, sous, options)


# --- pnpm 9 ---

def _pnpm_cle(cle):
    """(nom, référence) d'une clé de packages : nom@version ou nom@adresse."""
    i = cle.find("@", 1)
    if i < 0:
        raise X.Refus(f"pnpm-lock.yaml : clé {cle!r}")
    return _nom(cle[:i]), cle[i + 1:]


def _jsr(nom):
    m = re.fullmatch(r"@jsr/([^_]+)__(.+)", nom)
    return f"@{m.group(1)}/{m.group(2)}" if m else nom


def pnpm(racine, sous=".", options=None):
    base = X.dans(racine, sous)
    d = X.est_dict(yaml_strict.lire(X.texte(base / "pnpm-lock.yaml")), "pnpm-lock.yaml")
    if d.get("lockfileVersion") != "9.0":
        raise X.Refus(f"pnpm-lock.yaml de version {d.get('lockfileVersion')!r} non prévue")
    w = base / "pnpm-workspace.yaml"
    if d.get("catalogs"):
        ws = X.est_dict(yaml_strict.lire(X.texte(w)) or {}, "pnpm-workspace.yaml")
        voulus = {"default": ws.get("catalog") or {}, **X.est_dict(ws.get("catalogs") or {}, "catalogs")}
        for c, ps in X.est_dict(d["catalogs"], "catalogs").items():
            for n, v in X.est_dict(ps, c).items():
                if X.est_dict(voulus.get(c) or {}, c).get(n) != X.est_dict(v, n).get("specifier"):
                    raise X.Refus(f"pnpm-lock.yaml ne suit pas pnpm-workspace.yaml : catalogue {c}, {n}")
    sans_pairs = lambda k: re.sub(r"\(.*\)$", "", k)
    snaps = d.get("snapshots") or {}
    graphe = {}

    def ref(n, v):
        v = sans_pairs(v)
        return v if v in (d.get("packages") or {}) else f"{n}@{v}"

    for k, s in snaps.items():
        s = X.est_dict(s or {}, k)
        graphe.setdefault(sans_pairs(k), []).extend(ref(n, v) for n, v in _deps(s, "dependencies", "optionalDependencies").items())
    prod, r = [], []
    for chemin, imp in X.est_dict(d.get("importers"), "importers").items():
        imp = X.est_dict(imp or {}, chemin)
        f = X.dans(base, chemin) / "package.json"
        pj = X.est_dict(X.lire_json(X.texte(f)), "package.json")
        for s in ("dependencies", "devDependencies", "optionalDependencies"):
            if {n: v["specifier"] for n, v in (imp.get(s) or {}).items()} != (pj.get(s) or {}):
                raise X.Refus(f"pnpm-lock.yaml ne suit pas package.json : {chemin} {s}")
        prod += [ref(n, X.est_dict(v, n)["version"]) for n, v in _deps(imp, "dependencies", "optionalDependencies").items()]
        e = _local(racine, pathlib.PurePosixPath(sous) / chemin)
        if e:
            r.append(e)
    servent = X.atteints(graphe, prod)
    for k, p in X.est_dict(d.get("packages") or {}, "packages").items():
        nom, reste = _pnpm_cle(k)
        res = X.est_dict(X.est_dict(p, k).get("resolution"), f"résolution de {k}")
        if set(res) - {"integrity", "tarball", "type", "repo", "commit", "directory", "gitHosted", "path"}:
            raise X.Refus(f"pnpm-lock.yaml : résolution non prévue {k} {sorted(res)}")
        ver = p.get("version") or reste
        props = [] if k in servent else ["dev"]
        h = X.sri(res["integrity"]) if "integrity" in res else {}
        if res.get("type") == "git":
            r.append(X.entree("npm", nom, ver, "git", commit=res.get("commit"), depot=res.get("repo"), props=props))
        elif res.get("type") == "directory" or "directory" in res:
            r.append(_local(base, res["directory"]) or X.entree("npm", nom, p.get("version"), "local", url=res["directory"]))
        elif "type" in res:
            raise X.Refus(f"pnpm-lock.yaml : résolution non prévue {k} {res['type']!r}")
        elif "tarball" in res:
            source, url, com = _url(res["tarball"])
            r.append(X.entree("npm", _jsr(nom), ver, source, url=url, hashes=h, commit=com, props=props))
        else:
            if not re.fullmatch(r"\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.+-]+)?", ver):
                raise X.Refus(f"pnpm-lock.yaml : version {ver!r}")
            r.append(X.entree("npm", nom, ver, "registre", hashes=h, props=props))
    return r
