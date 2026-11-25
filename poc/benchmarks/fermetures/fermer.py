"""Télécharge la fermeture d'un projet d'après ses verrous, vérifie chaque fichier, écrit le SBOM (CycloneDX 1.6, avec empreintes).

Usage : fermer.py <sources> <sortie> '<[{"type": …, "path": …, …}]>' [--complement f.json] [--roues]
        fermer.py --proposer <sources> '<[…]>'   (complément à relire, sur la sortie standard)

Règles : https seulement ; hôtes de HOTES seulement, redirections comprises ; rien n'est écrit avant d'avoir été vérifié ; une
entrée sans empreinte est refusée, sauf si le complément relu (f.json : {adresse ou purl: {"sha256": hex}}) en donne une. Aucun code du projet
ni d'une dépendance n'est exécuté ; aucun gestionnaire de paquets n'est lancé. git sert aux dépendances git, sans configuration
du poste, sans crochet, sans sous-module, en https, à un commit entier vérifié.

Sortie : deps/<format>/…, bom.json, fermeture.json (adresse, taille, sha256 et preuve de chaque fichier).
"""
import base64
import concurrent.futures
import hashlib
import io
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tarfile
import threading
import urllib.error
import urllib.parse
import urllib.request
import zipfile

import verrous
from verrous import commun as X
from verrous import yaml_strict
from verrous.autres import echappe

HOTES = {"proxy.golang.org", "storage.googleapis.com", "registry.npmjs.org", "registry.yarnpkg.com", "npm.jsr.io", "pypi.org",
         "files.pythonhosted.org", "static.crates.io", "rubygems.org", "repo.maven.apache.org", "repo1.maven.org",
         "maven-central.storage-download.googleapis.com", "github.com", "codeload.github.com", "objects.githubusercontent.com",
         "release-assets.githubusercontent.com", "api.github.com", "center2.conan.io", "gitlab.com"}
TAILLE = 1 << 30
FORTES = {"sha256", "sha384", "sha512", "h1"}
OPT = ("requirements_files", "requirements_build_files", "workspaces")


class _Redir(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        controler_url(newurl)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def controler_url(u):
    p = urllib.parse.urlsplit(u)
    if p.scheme != "https" or p.username or p.port not in (None, 443) or p.hostname not in HOTES:
        raise X.Refus(f"adresse hors de la liste revue : {u[:160]}")


def get(u, accept=None):
    controler_url(u)
    req = urllib.request.Request(u, headers={"User-Agent": "fermeture", **({"Accept": accept} if accept else {})})
    for essai in range(3):
        try:
            with urllib.request.build_opener(_Redir()).open(req, timeout=60) as r:
                b = r.read(TAILLE + 1)
            break
        except urllib.error.HTTPError as e:
            if e.code < 500 and e.code != 429 or essai == 2:
                raise X.Refus(f"{u[:160]} : {e.code}")
        except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
            if isinstance(getattr(e, "reason", None), X.Refus):
                raise e.reason
            if essai == 2:
                raise X.Refus(f"{u[:160]} : {e}")
    if len(b) > TAILLE:
        raise X.Refus(f"{u[:160]} : trop gros")
    return b


def h1_zip(b):
    """dirhash « h1 » de Go d'une archive de module."""
    with zipfile.ZipFile(io.BytesIO(b)) as z:
        noms = [i.filename for i in z.infolist() if not i.filename.endswith("/")]
        if len(set(noms)) != len(noms):
            raise X.Refus("archive Go à noms en double")
        s = hashlib.sha256()
        for n in sorted(noms):
            s.update(f"{hashlib.sha256(z.read(n)).hexdigest()}  {n}\n".encode())
    return base64.b64encode(s.digest()).decode()


def h1_mod(b):
    return base64.b64encode(hashlib.sha256(f"{hashlib.sha256(b).hexdigest()}  go.mod\n".encode()).digest()).decode()


def verifier(b, hashes):
    """Toutes les empreintes données doivent être justes ; une au moins doit être forte. Renvoie les noms vérifiés."""
    ok = []
    for alg, v in hashes.items():
        calc = h1_zip(b) if alg == "h1" else hashlib.new(alg, b).hexdigest()
        if calc != v:
            raise X.Refus(f"empreinte {alg} fausse : attendu {v[:24]}…, reçu {calc[:24]}…")
        ok.append(alg)
    if not set(ok) & FORTES:
        raise X.Refus(f"aucune empreinte forte vérifiée ({ok or 'aucune'})")
    return ok


def sur(nom):
    if not re.fullmatch(r"[A-Za-z0-9@!+._~][A-Za-z0-9@!+._~/-]*", nom) or ".." in pathlib.PurePosixPath(nom).parts:
        raise X.Refus(f"nom de fichier non prévu : {nom!r}")
    return nom


def cle_complement(e):
    """Un complément porte sur un fichier : son adresse quand le verrou la donne (un gem a un fichier par plateforme), sinon la PURL."""
    return e["url"] or X.purl(e)


class Fermeture:
    def __init__(self, sortie, complement, roues):
        self.sortie, self.complement, self.roues = pathlib.Path(sortie), complement, roues
        self.fichiers, self.refus, self.vus, self.git_faits, self.verrou = [], [], {}, {}, threading.Lock()

    def ecrire(self, rel, b, url, preuve, purls=()):
        p = self.sortie / "deps" / sur(rel)
        s = hashlib.sha256(b).hexdigest()
        with self.verrou:
            if rel in self.vus:
                if self.vus[rel] != s:
                    raise X.Refus(f"deux contenus pour {rel}")
                for f in self.fichiers:
                    if f["chemin"] == rel:
                        f["purls"] = sorted(set(f["purls"]) | set(purls))
                return s
            self.vus[rel] = s
        p.parent.mkdir(parents=True, exist_ok=True)
        t = p.with_name(p.name + ".partiel")
        t.write_bytes(b)
        os.replace(t, p)
        with self.verrou:
            self.fichiers.append({"chemin": rel, "url": url, "taille": len(b), "sha256": s, "preuve": preuve, "purls": sorted(purls)})
        return s

    # une méthode par source : renvoie l'entrée complétée (sha256 du fichier, nom réel…), ou lève Refus

    def npm(self, e):
        base = e["nom"].rsplit("/", 1)[-1]
        url = e["url"] or f"https://registry.npmjs.org/{e['nom']}/-/{base}-{e['version']}.tgz"
        b = get(url)
        ok = verifier(b, e["hashes"])
        f = urllib.parse.unquote(pathlib.PurePosixPath(urllib.parse.urlsplit(url).path).name)
        if e["source"] == "registre":
            rel = f"npm/{e['nom']}/-/{f}"
        else:
            rel = f"npm-url/{hashlib.sha256(url.encode()).hexdigest()[:16]}/{f}"
            n, v = nom_npm(b)
            e = {**e, "nom": n or e["nom"], "version": v or e["version"]}
        return {**e, "sha256": self.ecrire(rel, b, url, ok, [X.purl(e)])}

    def yarn(self, e):
        """yarn 2+ : le verrou donne l'empreinte de l'archive zip que yarn fabrique. Le .tgz est contrôlé ici par l'empreinte que publie le
        registre (confiance au relevé), et à la construction par yarn lui-même (preuve « différée »). Sans checksum dans le verrou
        (paquets à conditions), rien ne le contrôlerait ensuite : il faut un complément."""
        if e["source"] != "registre" or e["url"]:
            raise X.Refus("yarn 2+ : archive par URL, l'empreinte du verrou est celle du zip de yarn")
        d = X.lire_json(get(f"https://registry.npmjs.org/{e['nom']}/{e['version']}").decode("utf-8"))
        base = e["nom"].rsplit("/", 1)[-1]
        url = f"https://registry.npmjs.org/{e['nom']}/-/{base}-{e['version']}.tgz"
        b = get(url)
        ok = verifier(b, X.sri(d["dist"]["integrity"]))
        return {**e, "hashes": {}, "sha256": self.ecrire(f"npm/{e['nom']}/-/{base}-{e['version']}.tgz", b, url, ok + ["registre", "différée : checksum de yarn.lock"], [X.purl(e)])}

    def pypi(self, e):
        if e["source"] in ("url",) or (e["url"] or "").startswith("https://files.pythonhosted.org/"):
            b = get(e["url"])
            ok = verifier(b, e["hashes"])
            return {**e, "sha256": self.ecrire("pip/" + urllib.parse.unquote(pathlib.PurePosixPath(urllib.parse.urlsplit(e["url"]).path).name), b, e["url"], ok, [X.purl(e)])}
        raise X.Refus("pypi : sans adresse")

    def cargo(self, e):
        b = get(e["url"])
        return {**e, "sha256": self.ecrire(f"cargo/{e['nom']}-{e['version']}.crate", b, e["url"], verifier(b, e["hashes"]), [X.purl(e)])}

    def golang(self, e):
        b = get(e["url"])
        return {**e, "sha256": self.ecrire(f"go/{echappe(e['nom'])}/@v/{echappe(e['version'])}.zip", b, e["url"], verifier(b, e["hashes"]), [X.purl(e)])}

    def gem(self, e):
        url = (e["url"] or "").replace("http://rubygems.org/", "https://rubygems.org/")
        b = get(url)
        return {**e, "sha256": self.ecrire("gem/" + pathlib.PurePosixPath(url).name, b, url, verifier(b, e["hashes"]), [X.purl(e)])}

    def maven(self, e):
        b = get(e["url"])
        g, a = e["nom"].split("/")
        rel = f"maven/{g.replace('.', '/')}/{a}/{e['version']}/{pathlib.PurePosixPath(urllib.parse.urlsplit(e['url']).path).name}"
        return {**e, "sha256": self.ecrire(rel, b, e["url"], verifier(b, e["hashes"]), [X.purl(e)])}

    def generic(self, e):
        b = get(e["url"])
        return {**e, "sha256": self.ecrire("fichiers/" + e["nom"], b, e["url"], verifier(b, e["hashes"]), [X.purl(e)])}

    composer = conan = generic

    def git(self, e):
        depot = re.sub(r"^ssh://git@|^git@([^:]+):", lambda m: "https://" + (m.group(1) + "/" if m.group(1) else ""), e["depot"])
        controler_url(depot)
        # plusieurs paquets d'un même dépôt et d'un même commit : un seul rapatriement
        with self.verrou:
            v = self.git_faits.setdefault((depot, e["commit"]), threading.Lock())
        with v:
            return self._git(e, depot)

    def _git(self, e, depot):
        nom = re.sub(r"[^A-Za-z0-9._-]", "-", urllib.parse.urlsplit(depot).path.strip("/").removesuffix(".git"))
        rel = f"git/{nom}-{e['commit']}.tar"
        if rel in self.vus:
            for f in self.fichiers:
                if f["chemin"] == rel:
                    f["purls"] = sorted(set(f["purls"]) | {X.purl(e)})
            return {**e, "sha256": self.vus[rel]}
        env = {"PATH": "/usr/bin:/bin", "HOME": str(self.sortie), "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
               "GIT_TERMINAL_PROMPT": "0", "GIT_ALLOW_PROTOCOL": "https", "LC_ALL": "C"}
        d = self.sortie / "tmp-git" / hashlib.sha256((depot + e["commit"]).encode()).hexdigest()[:16]

        def git(*a, **k):
            p = subprocess.run(["/usr/bin/git", "-c", "core.hooksPath=/dev/null", "-C", str(d), *a], env=env, capture_output=True, timeout=600, **k)
            if p.returncode:
                raise X.Refus(f"git {a[0]} : {p.stderr.decode(errors='replace')[-160:].strip()}")
            return p.stdout

        d.mkdir(parents=True, exist_ok=True)
        git("init", "-q", "--bare")
        git("fetch", "-q", "--depth", "1", depot, e["commit"])
        if git("rev-parse", "FETCH_HEAD").decode().strip() != e["commit"]:
            raise X.Refus(f"git : commit inattendu pour {depot}")
        b = git("archive", "--format=tar", "--prefix=source/", e["commit"])
        s = self.ecrire(rel, b, depot, ["commit"], [X.purl(e)])
        shutil.rmtree(d)
        return {**e, "sha256": s}

    def une(self, e):
        if e["source"] == "local" or "vendor" in e["props"] or e["motif"] == X.EMBARQUE:
            return {**e, "sha256": None}
        if e["source"] == "fichier":
            return {**e, "sha256": None}
        faible = not set(e["hashes"]) & FORTES or e["forme"] == X.YARN_ZIP
        if faible and not e["commit"]:
            # complément relu, hors du dépôt du projet : il donne l'empreinte forte que le verrou n'a pas (il s'ajoute à une faible)
            c = self.complement.get(cle_complement(e))
            if c:
                h = {k: v for a, x in c.items() for k, v in X.hexa(a, x).items()}
                if e["forme"] != X.YARN_ZIP and any(e["hashes"].get(a, v) != v for a, v in h.items()):
                    raise X.Refus("le complément contredit le verrou")
                e = {**e, "hashes": h if e["forme"] == X.YARN_ZIP else {**e["hashes"], **h}, "motif": None, "forme": None}
            elif not e["hashes"]:
                raise X.Refus(e["motif"] or X.SANS_EMPREINTE)
        if e["source"] == "git":
            return self.git(e)
        if e["forme"] == X.YARN_ZIP:
            return self.yarn(e)
        return getattr(self, e["type"])(e)

    def lancer(self, es):
        with concurrent.futures.ThreadPoolExecutor(8) as pool:
            def un(e):
                try:
                    return self.une(e)
                except (X.Refus, yaml_strict.Illisible, zipfile.BadZipFile, KeyError, ValueError) as x:
                    self.refus.append({"purl": X.purl(e), "raison": f"{x}"})
                    return None
            return [x for x in pool.map(un, es) if x]


def nom_npm(b):
    with tarfile.open(fileobj=io.BytesIO(b), mode="r:gz") as t:
        for n in t:
            if n.isreg() and n.name.count("/") == 1 and n.name.endswith("/package.json") and n.size < 1 << 20:
                d = X.est_dict(X.lire_json(t.extractfile(n).read().decode("utf-8")), "package.json")
                return d.get("name"), d.get("version")
    return None, None


def fichiers_pypi(es, roues):
    """requirements.txt ne donne que des empreintes : l'index dit quel fichier les porte. L'index n'est pas cru, l'empreinte si."""
    r, par = [], {}
    for e in es:
        if e["type"] == "pypi" and e["source"] == "registre" and not (e["url"] or "").startswith("https://files.pythonhosted.org/"):
            par.setdefault((e["nom"], e["version"]), []).append(e)
        elif e["type"] == "pypi" and e["source"] == "registre":
            if roues or not e["url"].endswith(".whl"):
                r.append(e)
        else:
            r.append(e)
    for (nom, ver), l in sorted(par.items()):
        index = l[0]["url"]
        if index not in (None, "https://pypi.org/simple", "https://pypi.org/simple/"):
            raise X.Refus(f"index non prévu : {index}")
        voulues = {e["hashes"].get("sha256") for e in l} - {None}
        if not voulues:
            r += l
            continue
        d = X.lire_json(get(f"https://pypi.org/simple/{nom}/", "application/vnd.pypi.simple.v1+json").decode("utf-8"))
        pris = [f for f in d["files"] if f.get("hashes", {}).get("sha256") in voulues and (roues or not f["filename"].endswith(".whl"))]
        if not pris:
            raise X.Refus(f"{nom} {ver} : aucun fichier de l'index n'a une empreinte du verrou" + ("" if roues else " (archives source seulement)"))
        for f in pris:
            r.append({**l[0], "url": f["url"], "hashes": {"sha256": f["hashes"]["sha256"]}})
    return r


def crates_cachees(ferm, es):
    """Cargo.lock des archives source Python (extensions en Rust) : leurs crates sont des dépendances de construction."""
    r = []
    for e in es:
        if e["type"] != "pypi" or not e.get("sha256"):
            continue
        for f in [x for x in ferm.fichiers if x["sha256"] == e["sha256"]]:
            p = ferm.sortie / "deps" / f["chemin"]
            for lock in locks_dans(p):
                # les crates internes sont dans l'archive elle-même : dans le SBOM, sans téléchargement
                note = {"note": f"crate du Cargo.lock de {p.name}"}
                r += [{**c, "source": "registre", "motif": X.EMBARQUE, **note} if c["source"] == "local" else {**c, **note} for c in verrous.autres.cargo_texte(lock)]
    return X.fusion(r)


def locks_dans(p):
    n = p.name
    try:
        if n.endswith((".tar.gz", ".tgz", ".tar.bz2", ".tar.xz")):
            with tarfile.open(p) as t:
                return [t.extractfile(m).read().decode("utf-8") for m in t if m.isreg() and pathlib.PurePosixPath(m.name).name == "Cargo.lock" and m.size < 1 << 24]
        if n.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                return [z.read(i).decode("utf-8") for i in z.infolist() if pathlib.PurePosixPath(i.filename).name == "Cargo.lock" and i.file_size < 1 << 24]
    except (tarfile.TarError, zipfile.BadZipFile, UnicodeDecodeError, OSError) as x:
        raise X.Refus(f"{n} : {x}")
    return []


REGISTRE_DIT = {
    "gem": lambda e: ("https://rubygems.org/api/v2/rubygems/{nom}/versions/{version}.json?platform=".format(**e) + (plateforme_gem(e) or "ruby"), lambda d: {"sha256": d["sha"]}),
    "npm": lambda e: ("https://registry.npmjs.org/{nom}/{version}".format(**e), lambda d: X.sri(d["dist"]["integrity"])),
    "pypi": lambda e: ("https://pypi.org/pypi/{nom}/{version}/json".format(**e), lambda d: {"sha256": next(u["digests"]["sha256"] for u in d["urls"] if u["packagetype"] == "sdist")}),
}


def plateforme_gem(e):
    return (e["url"] or "").rsplit("/", 1)[-1].removesuffix(".gem").removeprefix(f"{e['nom']}-{e['version']}").removeprefix("-")


def proposer(src, paquets):
    """Complément à relire : pour chaque entrée sans empreinte, celle que le registre publie. Confiance au premier relevé, dite comme telle."""
    src, r, refus = pathlib.Path(src).resolve(), {}, []
    es = []
    for pk in paquets:
        es += verrous.LECTEURS[pk["type"]](src, pk.get("path", "."), {k: pk[k] for k in OPT if k in pk})

    def une(e):
        try:
            if e["type"] not in REGISTRE_DIT or e["source"] != "registre" or (e["type"] == "npm" and e["url"]):
                raise X.Refus("pas de registre connu pour cette entrée")
            u, lire = REGISTRE_DIT[e["type"]](e)
            return cle_complement(e), lire(X.lire_json(get(u).decode("utf-8")))
        except (X.Refus, KeyError, StopIteration) as x:
            refus.append({"purl": X.purl(e), "raison": str(x)})
            return None

    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        for x in pool.map(une, [e for e in X.fusion(es) if e["source"] in ("registre", "url") and not e["hashes"] and e["motif"] not in (None, X.EMBARQUE)]):
            if x:
                r[x[0]] = x[1]
    return r, refus


def mods_go(ferm, src, paquets):
    """Les go.mod du graphe (lignes « /go.mod h1: » de go.sum) : Go les lit avant de construire."""
    n = 0
    for pk in paquets:
        if pk["type"] != "gomod":
            continue
        base = X.dans(src, pk.get("path", "."))
        dossiers = [base]
        w = verrous.autres._gowork(base, src)
        if w:
            dossiers = [X.dans(w[0], u) for u in w[1]]
        sommes = [d / "go.sum" for d in dossiers if (d / "go.sum").is_file()] + ([w[0] / "go.work.sum"] if w and (w[0] / "go.work.sum").is_file() else [])
        if (base / "vendor/modules.txt").is_file():
            continue
        mods = {}
        for f in sommes:
            mods |= verrous.autres._gosum(X.texte(f))[1]

        def un(k):
            (m, v), h = k
            u = f"https://proxy.golang.org/{echappe(m)}/@v/{echappe(v)}.mod"
            b = get(u)
            if h1_mod(b) != h:
                raise X.Refus(f"go.mod de {m} {v} : empreinte fausse")
            ferm.ecrire(f"go/{echappe(m)}/@v/{echappe(v)}.mod", b, u, ["h1", "métadonnées du graphe"])
        with concurrent.futures.ThreadPoolExecutor(8) as pool:
            list(pool.map(un, sorted(mods.items())))
        n += len(mods)
    return n


ALG = {"md5": "MD5", "sha1": "SHA-1", "sha256": "SHA-256", "sha384": "SHA-384", "sha512": "SHA-512"}
CDX = {"dev": "cdx:npm:package:development", "bundled": "cdx:npm:package:bundled"}


def purls(es):
    """PURL de chaque entrée, distincte par fichier : un gem par plateforme, une archive Python par fichier."""
    par = {}
    for e in es:
        par.setdefault(X.purl(e), set()).add((e["url"], e.get("sha256"), tuple(sorted(e["hashes"].items()))))
    r = []
    for e in es:
        p = X.purl(e)
        if len(par[p]) > 1:
            pf = plateforme_gem(e) if e["type"] == "gem" else None
            f = urllib.parse.unquote((e["url"] or "").rsplit("/", 1)[-1])
            q = f"platform={pf}" if pf else (f"file_name={urllib.parse.quote(f, safe='')}" if f and e["type"] != "gem" else "")
            p += (("&" if "?" in p else "?") + q) if q else ""
        r.append(p)
    return r


def sbom(es, nom):
    """CycloneDX 1.6 : une entrée par composant, empreintes du verrou et sha256 calculé du fichier reçu. Les paquets internes du projet y
    sont, comme chez Hermeto, marqués « interne » : sans empreinte, ils viennent du commit et leur nom peut être celui d'un paquet public."""
    alg = ALG
    comps = {}
    for e, p in zip(es, purls(es)):
        c = comps.setdefault(p, {"type": "library", "bom-ref": p, "name": e["nom"], "purl": p, "hashes": set(), "props": set()})
        if e["version"]:
            c["version"] = e["version"]
        c["hashes"] |= {(alg[a], h) for a, h in e["hashes"].items() if a in alg and e["type"] != "golang"}
        if e.get("sha256"):
            c["hashes"].add(("SHA-256", e["sha256"]))
        c["props"] |= {(CDX[x] if x in CDX and e["type"] == "npm" else "supply-chain:" + x, "true") for x in e["props"]}
        if e["source"] == "local":
            c["props"].add(("supply-chain:interne", "true"))
        if e.get("note"):
            c["props"].add(("supply-chain:note", e["note"]))
        if e["hashes"].get("h1"):
            c["props"].add(("supply-chain:go:h1", e["hashes"]["h1"]))
        if e["commit"]:
            c["props"].add(("supply-chain:commit", e["commit"]))
        if e["motif"]:
            c["props"].add(("supply-chain:a-completer", e["motif"]))
    r = []
    for p in sorted(comps):
        c = comps[p]
        c["hashes"] = [{"alg": a, "content": h} for a, h in sorted(c["hashes"])]
        c["properties"] = [{"name": n, "value": v} for n, v in sorted(c.pop("props"))]
        r.append({k: v for k, v in c.items() if v})
    return {"bomFormat": "CycloneDX", "specVersion": "1.6", "version": 1,
            "metadata": {"component": {"type": "application", "name": nom, "bom-ref": "racine"},
                         "tools": {"components": [{"type": "application", "name": "fermeture"}]}}, "components": r}


def fermer(src, sortie, paquets, complement=None, roues=False):
    src, sortie = pathlib.Path(src).resolve(), pathlib.Path(sortie)
    if sortie.exists() and any(sortie.iterdir()):
        raise X.Refus("sortie non vide")
    sortie.mkdir(parents=True, exist_ok=True)
    es = []
    for pk in paquets:
        es += verrous.LECTEURS[pk["type"]](src, pk.get("path", "."), {k: pk[k] for k in OPT if k in pk})
    es = fichiers_pypi(X.fusion(es), roues)
    f = Fermeture(sortie, complement or {}, roues)
    faits = f.lancer(es)
    for _ in range(3):
        cachees = [c for c in crates_cachees(f, faits) if X.purl(c) not in {X.purl(x) for x in faits}]
        if not cachees:
            break
        faits += f.lancer(cachees)
    n_mods = mods_go(f, src, paquets)
    shutil.rmtree(sortie / "tmp-git", ignore_errors=True)
    b = sbom(faits, src.name)
    (sortie / "bom.json").write_text(json.dumps(b, indent=1, ensure_ascii=False) + "\n")
    (sortie / "fermeture.json").write_text(json.dumps({"fichiers": sorted(f.fichiers, key=lambda x: x["chemin"]), "refus": sorted(f.refus, key=str), "go.mod": n_mods}, indent=1, ensure_ascii=False) + "\n")
    return f, faits, b


if __name__ == "__main__":
    a = sys.argv[1:]
    roues = "--roues" in a
    a = [x for x in a if x != "--roues"]
    comp = {}
    if "--complement" in a:
        i = a.index("--complement")
        comp = json.loads(pathlib.Path(a[i + 1]).read_text())
        a = a[:i] + a[i + 2:]
    if "--proposer" in a:
        a.remove("--proposer")
        c, refus = proposer(a[0], json.loads(a[1]))
        print(json.dumps(c, indent=1, sort_keys=True))
        print(f"{len(c)} proposées, {len(refus)} sans registre", *[f"{x['purl']} : {x['raison']}" for x in refus[:10]], sep="\n", file=sys.stderr)
        sys.exit(0)
    try:
        f, faits, b = fermer(a[0], a[1], json.loads(a[2]), comp, roues)
    except (X.Refus, yaml_strict.Illisible) as e:
        print(f"REFUS : {e}", file=sys.stderr)
        sys.exit(1)
    print(f"{len(f.fichiers)} fichiers, {sum(x['taille'] for x in f.fichiers)} octets, {len(b['components'])} composants, {len(f.refus)} refusés")
    for x in sorted(f.refus, key=str)[:20]:
        print("REFUS", x["purl"], x["raison"])
    sys.exit(2 if f.refus else 0)
