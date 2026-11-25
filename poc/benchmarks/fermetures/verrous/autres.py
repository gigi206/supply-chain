"""bundler, cargo, Go, maven (maven-lockfile), fichiers divers : lecture seule, rien n'est exécuté."""
import pathlib
import re
from urllib.parse import urlsplit

from . import commun as X
from . import yaml_strict
from .python import lire_toml


# --- bundler ---

def bundler(racine, sous=".", options=None):
    base = X.dans(racine, sous)
    X.texte(base / "Gemfile")  # exigé, jamais lu : c'est du Ruby
    sections, cour = [], None
    for n, l in enumerate(X.texte(base / "Gemfile.lock").replace("\r\n", "\n").split("\n"), 1):
        if not l.strip():
            cour = None
        elif not l.startswith(" "):
            cour = (l, [])
            sections.append(cour)
        elif cour is None:
            raise X.Refus(f"Gemfile.lock ligne {n}")
        else:
            cour[1].append(l)
    sommes, r = {}, []
    for titre, lignes in sections:
        if titre == "CHECKSUMS":
            for l in lignes:
                m = re.fullmatch(r"  (\S+) \(([^)]+)\)(?: (.+))?", l)
                if not m:
                    raise X.Refus(f"Gemfile.lock : somme illisible {l!r}")
                h = {}
                for x in (m.group(3) or "").split(","):
                    if x:
                        h |= X.hexa(*x.split("=", 1))
                sommes[(m.group(1), m.group(2))] = h
    for titre, lignes in sections:
        if titre in ("CHECKSUMS", "PLATFORMS", "DEPENDENCIES", "RUBY VERSION", "BUNDLED WITH"):
            continue
        if titre not in ("GEM", "GIT", "PATH"):
            raise X.Refus(f"Gemfile.lock : section non prévue {titre!r}")
        champs, specs, dans = {}, [], False
        for l in lignes:
            m = re.fullmatch(r"  (\w+):(?: (.*))?", l)
            if m and m.group(1) == "specs":
                dans = True
            elif m and not dans:
                champs.setdefault(m.group(1), []).append(m.group(2))
            elif re.fullmatch(r"    \S.*", l):
                m = re.fullmatch(r"    (\S+) \(([^)]+)\)", l)
                if not m or not dans:
                    raise X.Refus(f"Gemfile.lock : {l!r}")
                specs.append(m.groups())
            elif not re.fullmatch(r"      \S.*", l):
                raise X.Refus(f"Gemfile.lock : {l!r}")
        for nom, v in specs:
            ver, _, plateforme = v.partition("-")
            if titre == "GEM":
                rem = champs.get("remote", [None])
                r.append(X.entree("gem", nom, ver, "registre", url=(rem[0] or "").rstrip("/") + f"/downloads/{nom}-{v}.gem" if len(rem) == 1 and rem[0] else None,
                                  hashes=sommes.get((nom, v), {}), props=["binaire"] if plateforme else []))
            elif titre == "GIT":
                r.append(X.entree("gem", nom, v, "git", commit=(champs.get("revision") or [None])[0], depot=(champs.get("remote") or [None])[0]))
            else:
                r.append(X.entree("gem", nom, v, "local", url=(champs.get("remote") or ["."])[0]))
    return r


# --- cargo ---

CRATES = ("registry+https://github.com/rust-lang/crates.io-index", "sparse+https://index.crates.io/")


def cargo(racine, sous=".", options=None):
    return cargo_texte(X.texte(X.dans(racine, sous) / "Cargo.lock"))


def cargo_texte(t):
    d = lire_toml(t)
    if d.get("version", 1) not in (3, 4):
        raise X.Refus(f"Cargo.lock de version {d.get('version')!r} non prévue")
    r = []
    for p in d.get("package", []):
        nom, ver, s = p["name"], p["version"], p.get("source")
        if s is None:
            r.append(X.entree("cargo", nom, ver, "local"))
        elif s in CRATES:
            r.append(X.entree("cargo", nom, ver, "registre", url=f"https://static.crates.io/crates/{nom}/{nom}-{ver}.crate",
                              hashes=X.hexa("sha256", p["checksum"]) if "checksum" in p else {}))
        elif s.startswith("git+"):
            m = re.fullmatch(r"git\+([^#?]+)(?:\?[^#]*)?#([0-9a-f]{40})", s)
            if not m:
                raise X.Refus(f"Cargo.lock : git sans commit {s!r}")
            r.append(X.entree("cargo", nom, ver, "git", commit=m.group(2), depot=m.group(1)))
        else:
            raise X.Refus(f"Cargo.lock : source non prévue {s!r}")
    return r


# --- Go ---

def _gosum(t):
    """{(module, version): h1} pour les archives, {(module, version)} pour les go.mod seuls."""
    zips, mods = {}, {}
    for n, l in enumerate(t.split("\n"), 1):
        if not l.strip():
            continue
        m = re.fullmatch(r"(\S+) (\S+?)(/go\.mod)? h1:([A-Za-z0-9+/]{43}=)\s*", l)
        if not m:
            raise X.Refus(f"go.sum ligne {n}")
        (mods if m.group(3) else zips)[(m.group(1), m.group(2))] = m.group(4)
    return zips, mods


def _gomod(t):
    """module, [(chemin, version)] requis, {(chemin, version ou None): (cible, version ou None)} remplacés."""
    module, req, rempl, bloc = None, [], {}, None
    for n, l in enumerate(t.split("\n"), 1):
        l = re.sub(r"//.*$", "", l).strip()
        if not l:
            continue
        if bloc:
            if l == ")":
                bloc = None
                continue
            mots = [bloc] + l.split()
        else:
            mots = l.split()
            if len(mots) == 2 and mots[1] == "(" or l.endswith("("):
                bloc = mots[0].rstrip("(")
                continue
        mots = [x.strip('"`') for x in mots]
        if mots[0] == "module" and len(mots) == 2:
            module = mots[1]
        elif mots[0] == "require" and len(mots) == 3:
            req.append((mots[1], mots[2]))
        elif mots[0] == "replace" and "=>" in mots:
            i = mots.index("=>")
            g, d = mots[1:i], mots[i + 1:]
            if len(g) not in (1, 2) or len(d) not in (1, 2):
                raise X.Refus(f"go.mod ligne {n}")
            rempl[(g[0], g[1] if len(g) == 2 else None)] = (d[0], d[1] if len(d) == 2 else None)
        elif mots[0] not in ("go", "toolchain", "exclude", "retract", "tool", "godebug", "ignore", "use"):
            raise X.Refus(f"go.mod ligne {n} : {l!r}")
    return module, req, rempl


def _gowork(base, racine):
    """(dossier de go.work, modules utilisés) de l'espace de travail qui contient base, ou None."""
    d, racine = base, pathlib.Path(racine).resolve()
    while True:
        f = d / "go.work"
        if f.is_file():
            t = X.texte(f)
            bloc = re.findall(r"^use\s*\(([^)]*)\)", t, re.M | re.S)
            seuls = re.findall(r"^use\s+([^\s(]+)", t, re.M)
            return d, [x.strip().strip('"') for b in bloc for x in re.sub(r"//.*", "", b).split()] + seuls
        if d == racine:
            return None
        d = d.parent


def _modules_txt(t):
    """Modules de vendor/modules.txt : [(chemin, version ou None, cible de remplacement ou None, version ou None)]."""
    r = []
    for l in t.split("\n"):
        m = re.fullmatch(r"# (\S+)(?: (v\S+))?(?: => (\S+)(?: (v\S+))?)?", l.rstrip())
        if m:
            r.append(m.groups())
    return r


def gomod(racine, sous=".", options=None):
    racine = pathlib.Path(racine).resolve()
    base = X.dans(racine, sous)
    _, _, rempl = _gomod(X.texte(base / "go.mod"))
    rempl = {}
    w = _gowork(base, racine)
    tetes = [base]
    sommes = []
    if w:
        tetes = [X.dans(w[0], u) for u in w[1]]
        if base not in tetes:
            tetes, w = [base], None
        elif (w[0] / "go.work.sum").is_file():
            sommes.append(w[0] / "go.work.sum")
    zips, mods = {}, {}
    r = []
    req = []
    for d in tetes:
        m, rq, rp = _gomod(X.texte(d / "go.mod"))
        req += rq
        for k, (c, v) in rp.items():
            # un chemin de remplacement est relatif au go.mod qui le porte
            rempl[k] = ((d / c).as_posix(), None) if v is None else (c, v)
        r.append(X.entree("golang", m, None, "local", url=d.relative_to(pathlib.Path(racine).resolve()).as_posix()))
        if (d / "go.sum").is_file():
            sommes.append(d / "go.sum")
    for f in sommes:
        z, o = _gosum(X.texte(f))
        for src, dst in ((z, zips), (o, mods)):
            for k, v in src.items():
                if dst.setdefault(k, v) != v:
                    raise X.Refus(f"go.sum : deux empreintes pour {k}")
    for (g, _), (c, v) in rempl.items():
        if v is None:
            d = X.dans(racine, c)
            if not (d / "go.mod").is_file():
                raise X.Refus(f"go.mod : remplacement de {g} sans go.mod")
            r.append(X.entree("golang", g, None, "local", url=d.relative_to(pathlib.Path(racine).resolve()).as_posix()))
    vend = (w[0] if w else base) / "vendor/modules.txt"
    if (vend.parent.is_dir() and not vend.is_file()) and any((rempl.get(k) or rempl.get((k[0], None)) or (None, True))[1] for k in req):
        raise X.Refus("vendor/ sans modules.txt, alors que go.mod requiert des modules")
    if vend.is_file():
        # même contrôle que go build -mod=vendor : les versions requises sont celles de modules.txt
        la = {(c, v) for c, v, _, _ in _modules_txt(X.texte(vend))}
        for k in sorted(set(req)):
            if k not in la:
                raise X.Refus(f"vendor/modules.txt ne suit pas go.mod : {k[0]} {k[1]}")
        # dépendances dans le dépôt : leur contenu est celui du commit, sans téléchargement
        for chemin, ver, cible, cver in _modules_txt(X.texte(vend)):
            nom, v = (cible, cver) if cible else (chemin, ver)
            if v is None:
                continue
            r.append(X.entree("golang", nom, v, "fichier", url="vendor/" + chemin, hashes={"h1": zips[(nom, v)]} if (nom, v) in zips else {},
                              motif=None, props=["vendor"]))
    else:
        for (nom, v), h in sorted(zips.items()):
            r.append(X.entree("golang", nom, v, "registre", url=f"https://proxy.golang.org/{echappe(nom)}/@v/{echappe(v)}.zip", hashes={"h1": h}))
        # requis directement, sans empreinte d'archive : à refuser si la construction en a besoin
        for nom, v in req:
            c = rempl.get((nom, v)) or rempl.get((nom, None))
            if c:
                nom, v = c
            if v and (nom, v) not in zips:
                r.append(X.entree("golang", nom, v, "registre", motif="requis par go.mod, sans empreinte d'archive dans go.sum"))
    return r


def echappe(x):
    """Échappement des majuscules du protocole GOPROXY."""
    return re.sub(r"[A-Z]", lambda m: "!" + m.group(0).lower(), x)


# --- maven (verrou de maven-lockfile) ---

def maven(racine, sous=".", options=None):
    base = X.dans(racine, sous)
    d = X.est_dict(X.lire_json(X.texte(base / "lockfile.json")), "lockfile.json")
    if d.get("lockFileVersion") not in (1, 2):
        raise X.Refus(f"lockfile.json de version {d.get('lockFileVersion')!r} non prévue")
    vus, r = {}, []

    def noeud(x, racine_=False):
        X.est_dict(x, "artefact maven")
        g, a, v = x.get("groupId"), x.get("artifactId"), x.get("version")
        if not all(isinstance(y, str) and y for y in (g, a, v)):
            raise X.Refus(f"artefact maven illisible : {g!r} {a!r} {v!r}")
        if not racine_:
            url = x.get("resolved")
            if not isinstance(url, str) or urlsplit(url).scheme != "https":
                raise X.Refus(f"artefact maven sans adresse https : {g}:{a}:{v}")
            h = X.hexa(x["checksumAlgorithm"], x["checksum"]) if x.get("checksum") else {}
            if vus.setdefault(url, h) != h:
                raise X.Refus(f"deux empreintes pour {url}")
            r.append(X.entree("maven", f"{g}/{a}", v, "registre", url=url, hashes=h))
        for k in ("children", "boms", "dependencies"):
            for y in x.get(k) or []:
                noeud(y)
        for k in ("parentPom",):
            if x.get(k):
                noeud(x[k])
        p = x.get("parent")
        if isinstance(p, dict):
            noeud(p)

    for k in ("dependencies", "mavenPlugins", "mavenExtensions", "boms"):
        for y in d.get(k) or []:
            noeud(y)
    if d.get("pom"):
        noeud(d["pom"], racine_=True)
        pom = d["pom"]
        r.append(X.entree("maven", f"{pom['groupId']}/{pom['artifactId']}", pom.get("version"), "local", url="pom.xml"))
    sans = {}
    for e in r:
        sans.setdefault((e["nom"], e["version"], e["url"]), e)
    return list(sans.values())


# --- fichiers divers (artifacts.lock.yaml, la liste relue de Hermeto) ---

def fichiers(racine, sous=".", options=None):
    base = X.dans(racine, sous)
    d = X.est_dict(yaml_strict.lire(X.texte(base / "artifacts.lock.yaml")), "artifacts.lock.yaml")
    if X.est_dict(d.get("metadata"), "metadata").get("version") not in ("1.0", "1.1", "2.0"):
        raise X.Refus("artifacts.lock.yaml de version non prévue")
    r = []
    for a in d.get("artifacts") or []:
        X.est_dict(a, "artefact")
        alg, _, v = str(a.get("checksum")).partition(":")
        h = X.hexa(alg, v)
        if a.get("type") == "maven":
            t = X.est_dict(a.get("attributes"), "attributes")
            g, n, ver = t["group_id"], t["artifact_id"], t["version"]
            ext, cl = t.get("type") or "jar", t.get("classifier") or ""
            f = f"{n}-{ver}{'-' + cl if cl else ''}.{ext}"
            url = f"{t['repository_url'].rstrip('/')}/{g.replace('.', '/')}/{n}/{ver}/{f}"
            r.append(X.entree("maven", f"{g}/{n}", ver, "registre", url=url, hashes=h))
        elif a.get("type") is None:
            url = a.get("download_url")
            if not isinstance(url, str) or urlsplit(url).scheme not in ("https", "http"):
                raise X.Refus(f"adresse non prévue : {url!r}")
            f = a.get("filename") or pathlib.PurePosixPath(urlsplit(url).path).name
            if not f or pathlib.PurePosixPath(f).is_absolute() or ".." in pathlib.PurePosixPath(f).parts:
                raise X.Refus(f"nom de fichier non prévu : {f!r}")
            r.append(X.entree("generic", pathlib.PurePosixPath(f).name, None, "url", url=url, hashes=h))
        else:
            raise X.Refus(f"artefact de type non prévu : {a.get('type')!r}")
    return r
