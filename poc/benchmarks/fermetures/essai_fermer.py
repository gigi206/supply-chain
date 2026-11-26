"""Essais du téléchargeur sans réseau : adresses, redirections, empreintes, noms de fichiers, et verrous hostiles.

Un serveur factice remplace l'ouverture d'URL (aucun accès au réseau). Usage : essai_fermer.py
"""
import contextlib
import gzip
import hashlib
import io
import json
import pathlib
import shutil
import tarfile
import tempfile
import unittest
import urllib.request
import zipfile

import fermer as F
import syft_source as S
from verrous import commun as X
from verrous import yaml_strict

import verrous

REFUS = (X.Refus, yaml_strict.Illisible)


class Reponse(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


@contextlib.contextmanager
def reseau(pages):
    """pages : {url: octets | ("redir", url) | ("code", n)}. Les redirections passent par le vrai gestionnaire de fermer."""
    vus = []

    class Ouvreur:
        def __init__(self, *h):
            self.h = h

        def open(self, req, timeout=None):
            u = req.full_url
            for _ in range(5):
                vus.append(u)
                p = pages.get(u)
                if p is None:
                    raise urllib.error.HTTPError(u, 404, "absent", {}, None)
                if isinstance(p, tuple) and p[0] == "code":
                    raise urllib.error.HTTPError(u, p[1], "erreur", {}, None)
                if isinstance(p, tuple):
                    r = self.h[0].redirect_request(urllib.request.Request(u), None, 302, "", {}, p[1])
                    u = r.full_url
                    continue
                return Reponse(p)
            raise urllib.error.HTTPError(u, 310, "boucle", {}, None)

    import urllib.error
    vrai = urllib.request.build_opener
    urllib.request.build_opener = lambda *h: Ouvreur(*h)
    try:
        yield vus
    finally:
        urllib.request.build_opener = vrai


def tgz(nom="x", version="1.0.0"):
    b = io.BytesIO()
    with tarfile.open(fileobj=b, mode="w:gz") as t:
        c = json.dumps({"name": nom, "version": version}).encode()
        i = tarfile.TarInfo("package/package.json")
        i.size = len(c)
        t.addfile(i, io.BytesIO(c))
    return b.getvalue()


def sri(b):
    import base64
    return "sha512-" + base64.b64encode(hashlib.sha512(b).digest()).decode()


class Base(unittest.TestCase):
    def setUp(self):
        S.CACHE.mkdir(parents=True, exist_ok=True)
        self.d = pathlib.Path(tempfile.mkdtemp(dir=S.CACHE))
        self.addCleanup(shutil.rmtree, self.d)

    def projet_npm(self, entrees, deps=None):
        src = self.d / "src"
        shutil.rmtree(src, ignore_errors=True)
        src.mkdir()
        deps = deps or {}
        (src / "package.json").write_text(json.dumps({"name": "p", "version": "1.0.0", "dependencies": deps}))
        (src / "package-lock.json").write_text(json.dumps({"name": "p", "version": "1.0.0", "lockfileVersion": 3,
                                                           "packages": {"": {"name": "p", "version": "1.0.0", "dependencies": deps}, **entrees}}))
        return src

    def fermer(self, src, pages, paquets=None, **k):
        out = self.d / "sortie"
        shutil.rmtree(out, ignore_errors=True)
        with reseau(pages) as vus:
            f, faits, b = F.fermer(src, out, paquets or [{"type": "npm", "path": "."}], **k)
        # le projet lui-même est dans le SBOM, marqué « interne », sans empreinte
        internes = [c for c in b["components"] if {"name": "supply-chain:interne", "value": "true"} in c.get("properties", [])]
        self.assertTrue((internes or paquets) and all("hashes" not in c for c in internes))
        b["components"] = [c for c in b["components"] if c not in internes]
        return f, faits, b, vus, out


class Adresses(Base):
    def test_adresses(self):
        for u in ("http://registry.npmjs.org/x", "https://evil.example/x", "https://registry.npmjs.org@evil.example/x", "https://u:p@registry.npmjs.org/x",
                  "https://registry.npmjs.org:8443/x", "file:///etc/passwd", "ftp://registry.npmjs.org/x", "https://registry.npmjs.org.evil.example/x", "https:///x"):
            with self.assertRaises(X.Refus, msg=u):
                F.controler_url(u)
        F.controler_url("https://registry.npmjs.org/x/-/x-1.0.0.tgz")

    def test_redirection(self):
        b = tgz()
        e = {"node_modules/x": {"version": "1.0.0", "resolved": "https://registry.npmjs.org/x/-/x-1.0.0.tgz", "integrity": sri(b)}}
        u = e["node_modules/x"]["resolved"]
        f, _, _, _, _ = self.fermer(self.projet_npm(e), {u: ("redir", "https://github.com/x.tgz"), "https://github.com/x.tgz": b})
        self.assertFalse(f.refus)
        f, _, _, vus, out = self.fermer(self.projet_npm(e), {u: ("redir", "https://evil.example/x.tgz?st=jeton"), "https://evil.example/x.tgz?st=jeton": b})
        # correction 14 : la raison cite l'adresse demandée, jamais la cible (miroir tiré au hasard, paramètres de session)
        self.assertEqual([x["raison"] for x in f.refus], [f"redirection hors de la liste revue depuis {u}"])
        self.assertNotIn("https://evil.example/x.tgz?st=jeton", vus)
        self.assertEqual(list(out.rglob("*.tgz")), [])
        f, _, _, vus, _ = self.fermer(self.projet_npm(e), {u: ("redir", "http://registry.npmjs.org/x.tgz"), "http://registry.npmjs.org/x.tgz": b})
        self.assertEqual([x["raison"] for x in f.refus], [f"redirection hors de la liste revue depuis {u}"])
        self.assertEqual(len(vus), 1)


class Empreintes(Base):
    def un(self, integrity, contenu, **k):
        e = {"node_modules/x": {"version": "1.0.0", "resolved": "https://registry.npmjs.org/x/-/x-1.0.0.tgz", **({"integrity": integrity} if integrity else {})}}
        return self.fermer(self.projet_npm(e), {"https://registry.npmjs.org/x/-/x-1.0.0.tgz": contenu}, **k)

    def test_juste(self):
        b = tgz()
        f, faits, bom, _, out = self.un(sri(b), b)
        self.assertFalse(f.refus)
        s = hashlib.sha256(b).hexdigest()
        self.assertEqual([x["sha256"] for x in f.fichiers], [s])
        c = bom["components"][0]
        self.assertIn({"alg": "SHA-256", "content": s}, c["hashes"])
        self.assertIn({"alg": "SHA-512", "content": hashlib.sha512(b).hexdigest()}, c["hashes"])
        self.assertEqual((out / "deps" / f.fichiers[0]["chemin"]).read_bytes(), b)
        t = {x["name"]: x["value"] for x in bom["metadata"]["properties"]}
        self.assertEqual((t["supply-chain:fermeture-complete"], t["supply-chain:refus"]), ("oui", "0"))

    def test_fausse(self):
        f, _, bom, _, out = self.un(sri(tgz()), tgz("x", "6.6.6"))
        self.assertEqual(len(f.refus), 1)
        self.assertIn("fausse", f.refus[0]["raison"])
        self.assertEqual(list(out.rglob("*.tgz*")), [])
        # SBOM complet : le refusé y est, marqué, sans hashes ; la valeur du verrou en propriété ; la tête dit « non »
        c, = bom["components"]
        p = {x["name"]: x["value"] for x in c["properties"]}
        self.assertNotIn("hashes", c)
        self.assertIn("fausse", p["supply-chain:non-ferme"])
        self.assertEqual(p["supply-chain:verrou:sha512"], hashlib.sha512(tgz()).hexdigest())
        t = {x["name"]: x["value"] for x in bom["metadata"]["properties"]}
        self.assertEqual((t["supply-chain:fermeture-complete"], t["supply-chain:refus"]), ("non", "1"))

    def test_sha1_seul(self):
        b = tgz()
        import base64
        f, _, _, _, out = self.un("sha1-" + base64.b64encode(hashlib.sha1(b).digest()).decode(), b)
        self.assertIn("forte", f.refus[0]["raison"])
        self.assertEqual(list(out.rglob("*.tgz")), [])

    def test_absente_et_complement(self):
        b = tgz()
        f, _, _, vus, _ = self.un(None, b)
        self.assertEqual(f.refus[0]["raison"], X.SANS_EMPREINTE)
        self.assertEqual(vus, [])
        u = "https://registry.npmjs.org/x/-/x-1.0.0.tgz"
        bon = {u: {"sha256": hashlib.sha256(b).hexdigest()}}
        f, _, _, _, _ = self.un(None, b, complement={"pkg:npm/x@1.0.0": bon[u]})
        self.assertEqual(len(f.refus), 1)  # l'adresse est connue : c'est elle la clé
        f, _, _, _, _ = self.un(None, b, complement=bon)
        self.assertFalse(f.refus)
        f, _, _, _, _ = self.un(None, b, complement={u: {"sha256": "0" * 64}})
        self.assertIn("fausse", f.refus[0]["raison"])
        f, _, _, _, _ = self.un(None, b, complement={u: {"sha1": hashlib.sha1(b).hexdigest()}})
        self.assertIn("forte", f.refus[0]["raison"])
        # le complément ne remplace pas une empreinte du verrou
        f, _, _, _, _ = self.un(sri(tgz("autre")), b, complement=bon)
        self.assertIn("fausse", f.refus[0]["raison"])

    def test_complement_sur_empreinte_faible(self):
        import base64
        b = tgz("vrai-nom", "8.0.0")
        faible = "sha1-" + base64.b64encode(hashlib.sha1(b).digest()).decode()
        u = "https://registry.npmjs.org/x/-/x-1.0.0.tgz"
        f, _, _, _, _ = self.un(faible, b, complement={u: {"sha256": hashlib.sha256(b).hexdigest()}})
        self.assertFalse(f.refus)
        f, _, _, _, _ = self.un(faible, b, complement={u: {"sha1": "0" * 40, "sha256": hashlib.sha256(b).hexdigest()}})
        self.assertIn("contredit", f.refus[0]["raison"])
        # une archive par URL prend le nom écrit dans son package.json
        v = "https://github.com/x/y/archive/z.tar.gz"
        e = {"node_modules/alias": {"version": "1.0.0", "resolved": v, "integrity": sri(b)}}
        f, _, bom, _, _ = self.fermer(self.projet_npm(e), {v: b})
        self.assertEqual((bom["components"][0]["name"], bom["components"][0]["version"]), ("vrai-nom", "8.0.0"))

    def test_deux_empreintes(self):
        b = tgz()
        f, _, _, _, _ = self.un(sri(b) + " sha256-" + "A" * 43 + "=", b)
        self.assertIn("fausse", f.refus[0]["raison"])

    def test_sri_illisible(self):
        for s in ("sha512-@@@", "md5-AAAA", "sha512", "sha512-AAAA"):
            with self.assertRaises(X.Refus, msg=s):
                self.un(s, tgz())

    def test_go(self):
        z = io.BytesIO()
        with zipfile.ZipFile(z, "w") as t:
            t.writestr("example.com/m@v1.0.0/go.mod", "module example.com/m\n")
        b = z.getvalue()
        F.verifier(b, {"h1": F.h1_zip(b)})
        with self.assertRaises(X.Refus):
            F.verifier(b, {"h1": F.h1_zip(b)[:-2] + "A="})
        z = io.BytesIO()
        import warnings
        with warnings.catch_warnings(), zipfile.ZipFile(z, "w") as t:
            warnings.simplefilter("ignore")
            t.writestr("a", "1")
            t.writestr("a", "2")
        with self.assertRaises(X.Refus):
            F.h1_zip(z.getvalue())


class Noms(Base):
    def test_noms(self):
        for n in ("../x", "a/../../x", "/etc/x", "a b", "a\\b", "a\x00b", "", "-x"):
            with self.assertRaises(X.Refus, msg=repr(n)):
                F.sur(n)
        F.sur("npm/@scope/x/-/x-1.0.0.tgz")

    def test_nom_npm_hostile(self):
        b = tgz()
        for n in ("node_modules/../../x", "node_modules/@a/../../x", "node_modules/x y", "node_modules/..", "node_modules/x/../../../y"):
            e = {n: {"version": "1.0.0", "resolved": "https://registry.npmjs.org/x/-/x-1.0.0.tgz", "integrity": sri(b)}}
            try:
                f, _, _, _, out = self.fermer(self.projet_npm(e), {"https://registry.npmjs.org/x/-/x-1.0.0.tgz": b})
            except X.Refus:
                continue
            self.assertTrue(f.refus, n)
            self.assertEqual([p for p in self.d.rglob("*.tgz") if out not in p.parents], [])

    def test_fichier_du_verrou_hostile(self):
        src = self.d / "src"
        src.mkdir()
        for f in ("../x", "/etc/x", "a/../../x"):
            (src / "artifacts.lock.yaml").write_text(f'metadata:\n  version: "1.0"\nartifacts:\n  - download_url: https://github.com/x\n    checksum: "sha256:{"0" * 64}"\n    filename: {f}\n')
            with self.assertRaises(REFUS, msg=f):
                verrous.LECTEURS["generic"](src)

    def test_url_a_deux_contenus(self):
        # même chemin de sortie, deux contenus : refusé, pas écrasé
        f = F.Fermeture(self.d / "s", {}, False)
        f.ecrire("npm/x/-/x.tgz", b"1", "u", [])
        with self.assertRaises(X.Refus):
            f.ecrire("npm/x/-/x.tgz", b"2", "u", [])


class Verrous(Base):
    def test_chemins(self):
        src = self.d / "src"
        (src / "a").mkdir(parents=True)
        (self.d / "dehors").mkdir()
        for c in ("..", "../dehors", "/etc", "a/../../dehors"):
            with self.assertRaises(X.Refus, msg=c):
                X.dans(src, c)
        (src / "lien").symlink_to(self.d / "dehors")
        with self.assertRaises(X.Refus):
            X.dans(src, "lien")
        self.assertEqual(X.dans(src, "a/../a"), src / "a")

    def test_json_double(self):
        with self.assertRaises(X.Refus):
            X.lire_json('{"a": 1, "a": 2}')

    def test_npm_lien_sans_cible(self):
        with self.assertRaises(X.Refus):
            verrous.LECTEURS["npm"](self.projet_npm({"node_modules/x": {"resolved": "x", "link": True}}))

    def test_npm_pas_a_jour(self):
        src = self.projet_npm({}, {"a": "^1"})
        d = json.loads((src / "package.json").read_text())
        d["dependencies"]["b"] = "^2"
        (src / "package.json").write_text(json.dumps(d))
        with self.assertRaises(X.Refus):
            verrous.LECTEURS["npm"](src)

    def test_npm_version(self):
        src = self.projet_npm({})
        d = json.loads((src / "package-lock.json").read_text())
        for v in (1, 4, None, "3"):
            d["lockfileVersion"] = v
            (src / "package-lock.json").write_text(json.dumps(d))
            with self.assertRaises(X.Refus, msg=str(v)):
                verrous.LECTEURS["npm"](src)

    def test_npm_http(self):
        with self.assertRaises(X.Refus):
            verrous.LECTEURS["npm"](self.projet_npm({"node_modules/x": {"version": "1.0.0", "resolved": "ext::sh -c id"}}))
        f, _, _, _, _ = self.fermer(self.projet_npm({"node_modules/x": {"version": "1.0.0", "resolved": "http://registry.npmjs.org/x/-/x.tgz", "integrity": sri(b"x")}}), {})
        self.assertEqual(len(f.refus), 1)

    def test_git_sans_commit(self):
        for u in ("git+https://github.com/a/b.git", "git+https://github.com/a/b.git#main", "git+https://github.com/a/b.git#0123456"):
            try:
                es = verrous.LECTEURS["npm"](self.projet_npm({"node_modules/b": {"version": "1.0.0", "resolved": u}}))
            except X.Refus:
                continue
            self.assertTrue(any(e["motif"] for e in es), u)

    def test_git_hote(self):
        f, _, _, _, _ = self.fermer(self.projet_npm({"node_modules/b": {"version": "1.0.0", "resolved": "git+https://evil.example/a/b.git#" + "0" * 40}}), {})
        self.assertIn("hors de la liste", f.refus[0]["raison"])
        f, _, _, _, _ = self.fermer(self.projet_npm({"node_modules/b": {"version": "1.0.0", "resolved": "git+ext::sh -c touch% /tmp/x#" + "0" * 40}}), {})
        self.assertIn("hors de la liste", f.refus[0]["raison"])

    def test_pip(self):
        src = self.d / "src"
        src.mkdir()
        for l in ("requests", "requests>=2", "requests~=2.0", "-e .", "./x", "file:///x.zip", "--find-links http://x", "git+https://github.com/a/b@main#egg=b", "x @ git+https://github.com/a/b",
                  "x==1.*", "x==1.0 --hash=md5:abc", "x==1.0 --hash=sha256:zz"):
            (src / "requirements.txt").write_text(l + "\n")
            with self.assertRaises(X.Refus, msg=l):
                verrous.LECTEURS["pip"](src)

    def test_pip_boucle(self):
        src = self.d / "src"
        src.mkdir()
        (src / "requirements.txt").write_text("-r requirements.txt\n")
        with self.assertRaises(X.Refus):
            verrous.LECTEURS["pip"](src)

    def test_cargo(self):
        src = self.d / "src"
        src.mkdir()
        for s in ("registry+https://evil.example/index", "git+https://github.com/a/b", "git+https://github.com/a/b#main", "path+file:///x"):
            (src / "Cargo.lock").write_text(f'version = 4\n[[package]]\nname = "x"\nversion = "1.0.0"\nsource = "{s}"\n')
            with self.assertRaises(X.Refus, msg=s):
                verrous.LECTEURS["cargo"](src)

    def test_gosum_contradictoire(self):
        src = self.d / "src"
        src.mkdir()
        (src / "go.mod").write_text("module m\n\ngo 1.24\n")
        (src / "go.sum").write_text(f"a v1.0.0 h1:{'A' * 43}=\n")
        (src / "go.work").write_text("go 1.24\n\nuse .\n")
        (src / "go.work.sum").write_text(f"a v1.0.0 h1:{'B' * 43}=\n")
        with self.assertRaises(X.Refus):
            verrous.LECTEURS["gomod"](src)

    def test_bombe_tar(self):
        # une archive locale illisible est refusée, pas ignorée
        p = self.d / "x.tgz"
        p.write_bytes(gzip.compress(b"pas un tar" * 100))
        with self.assertRaises(X.Refus):
            X.nom_archive(p)


# --- corrections de l'outil (après le jalon 61d86e3b) ---

import base64
import re
import struct
import subprocess
from unittest import mock

H64 = "a" * 64


def git_env(d):
    return {"PATH": "/usr/bin:/bin", "HOME": str(d), "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "LC_ALL": "C",
            "GIT_AUTHOR_NAME": "a", "GIT_AUTHOR_EMAIL": "a@a", "GIT_COMMITTER_NAME": "a", "GIT_COMMITTER_EMAIL": "a@a",
            "GIT_AUTHOR_DATE": "2000-01-01T00:00:00Z", "GIT_COMMITTER_DATE": "2000-01-01T00:00:00Z", "GIT_ALLOW_PROTOCOL": "file"}


def g(d, *a, **k):
    return subprocess.run([F.GIT, "-C", str(d), *a], env=git_env(d), check=True, capture_output=True, **k).stdout


def git_de(d):
    """La fonction git que objets_git attend, sur un dépôt local."""
    def git(*a, **k):
        p = subprocess.run([F.GIT, "-C", str(d), *a], env=git_env(d), capture_output=True, **k)
        if p.returncode:
            raise X.Refus(f"git {a[0]} : {p.stderr.decode()[-100:]}")
        return p.stdout
    return git


def faux_git(objets, liste):
    """git factice : rev-list rend la liste donnée, cat-file les objets donnés (ou « missing »)."""
    def git(*a, input=None):
        if a[0] == "rev-list":
            return "".join(n + "\n" for n in liste).encode()
        r = b""
        for n in input.decode().split():
            r += f"{n} {objets[n][0]} {len(objets[n][1])}\n".encode() + objets[n][1] + b"\n" if n in objets else f"{n} missing\n".encode()
        return r
    return git


def obj(genre, c):
    return hashlib.sha1(f"{genre} {len(c)}\0".encode() + c).hexdigest(), (genre, c)


class SbomComplet(unittest.TestCase):
    def test_refusees_autres_manques(self):
        H = "a" * 64
        ferme = {**X.entree("golang", "m", "v1.0.0", "registre", hashes={"h1": "h1:x"}), "sha256": H}
        gem = {**X.entree("gem", "g", "1.0", "registre", hashes={"sha256": H}), "sha256": H}
        refusees = [(X.entree("gem", "g", "1.0", "registre", hashes={"sha256": "b" * 64}), "empreinte sha256 fausse"),
                    (X.entree("nuget", "n", "1.0", "registre", hashes={"sha512": "c" * 128}, forme=X.NUGET_SANS_SIGNATURE), "404"),
                    (X.entree("golang", "r", "v2.0.0", "registre", hashes={"h1": "h1:y"}), "absent")]
        autres = [("pkg:golang/m@v1.0.0", "vendor/ ne suit pas l'archive"), ("vendor/ de .", "vendor/ ne suit pas l'archive")]
        b = F.sbom([ferme, gem], "p", refusees, autres, ["git/a.git.tar : 1 sous-modules non rapatriés"])
        cs = {c["bom-ref"]: c for c in b["components"]}
        # même PURL, fermé et refusé : deux composants, jamais un composant à la fois fermé et refusé
        self.assertEqual(sorted(cs), ["pkg:gem/g@1.0", "pkg:gem/g@1.0#non-ferme", "pkg:golang/m@v1.0.0", "pkg:golang/r@v2.0.0", "pkg:nuget/n@1.0"])
        for c in b["components"]:
            n = {x["name"] for x in c.get("properties", [])}
            self.assertFalse("hashes" in c and "supply-chain:non-ferme" in n, c["bom-ref"])
            self.assertEqual("hashes" in c, "supply-chain:non-ferme" not in n, c["bom-ref"])
        g = {**X.entree("maven", "a/b", "1.0", "registre", url="b-1.0.jar", hashes={"sha256": "1" * 64}), "valeurs": {"sha256": {"1" * 64, "2" * 64}}}
        v = [x["value"] for x in F.sbom([], "p", [(g, "ne dit pas le dépôt")])["components"][0]["properties"] if x["name"] == "supply-chain:verrou:sha256"]
        self.assertEqual(sorted(v), ["1" * 64, "2" * 64])
        p = {x["name"]: x["value"] for x in cs["pkg:nuget/n@1.0"]["properties"]}
        self.assertEqual((p["supply-chain:verrou-forme"], p["supply-chain:verrou:sha512"]), (X.NUGET_SANS_SIGNATURE, "c" * 128))
        self.assertEqual({x["name"]: x["value"] for x in cs["pkg:golang/m@v1.0.0"]["properties"]}["supply-chain:vendor-refuse"], "vendor/ ne suit pas l'archive")
        self.assertNotIn("supply-chain:go:h1", {x["name"] for x in cs["pkg:golang/r@v2.0.0"]["properties"]})
        t = [(x["name"], x["value"]) for x in b["metadata"]["properties"]]
        self.assertEqual(t[:3], [("supply-chain:fermeture-complete", "non"), ("supply-chain:refus", "5"), ("supply-chain:manque", "git/a.git.tar : 1 sous-modules non rapatriés")])
        self.assertIn(("supply-chain:refus-hors-composant", "vendor/ de . : vendor/ ne suit pas l'archive"), t)
        # un manque seul suffit à dire « non »
        t = {x["name"]: x["value"] for x in F.sbom([ferme], "p", (), (), ["x"])["metadata"]["properties"]}
        self.assertEqual(t["supply-chain:fermeture-complete"], "non")
        t = {x["name"]: x["value"] for x in F.sbom([ferme], "p")["metadata"]["properties"]}
        self.assertEqual(t["supply-chain:fermeture-complete"], "oui")

    def test_garde_fermé_et_refusé(self):
        # le garde-fou de sbom : si un même bom-ref recevait un sha256 et la marque de refus, refus
        H = "a" * 64
        e = {**X.entree("gem", "g", "1.0", "registre", hashes={"sha256": H}), "sha256": H}
        vrai = F.purls
        self.addCleanup(setattr, F, "purls", vrai)
        F.purls = lambda es: ["pkg:gem/g@1.0", "pkg:gem/g@1.0#non-ferme", "pkg:gem/g@1.0"][:len(es)]
        with self.assertRaisesRegex(X.Refus, "à la fois fermé et refusé"):
            F.sbom([e, e], "p", [(X.entree("gem", "g", "1.0", "registre"), "x")])


class Git(Base):
    def setUp(self):
        super().setUp()
        w = self.d / "w"
        w.mkdir()
        g(w, "init", "-q", "-b", "main")
        (w / "a.txt").write_text("a\n")
        g(w, "add", ".")
        g(w, "commit", "-q", "-m", "1")
        (w / "dir").mkdir()
        (w / "dir/b.txt").write_text("b\n")
        (w / "x.sh").write_text("#!/bin/sh\n")
        (w / "x.sh").chmod(0o755)
        (w / "lien").symlink_to("a.txt")
        (w / ".gitattributes").write_text("a.txt export-ignore\n")
        g(w, "add", ".")
        g(w, "commit", "-q", "-m", "2")
        self.commit = g(w, "rev-parse", "HEAD").decode().strip()
        self.servi = self.d / "servi.git"
        g(self.d, "clone", "-q", "--bare", str(w), str(self.servi))
        g(self.servi, "config", "uploadpack.allowAnySHA1InWant", "true")
        self.w = w

    def objets(self):
        return F.objets_git(git_de(self.servi), self.commit)

    def test_objets_et_tar(self):
        o, liens = self.objets()
        self.assertEqual(liens, 0)
        self.assertEqual(len(o), 8)  # commit, 2 arbres, 5 blobs (a.txt, dir/b.txt, x.sh, .gitattributes, le lien)
        t = F.depot_tar(o, self.commit)
        self.assertEqual(t, F.depot_tar(dict(reversed(list(o.items()))), self.commit))
        self.assertEqual(F.lire_depot_tar(t), o)
        fs = F.fichiers_du_commit(o, self.commit)
        self.assertEqual(sorted(fs), [".gitattributes", "a.txt", "dir/b.txt", "x.sh"])
        with tarfile.open(fileobj=io.BytesIO(t)) as a:
            self.assertTrue(all(m.mtime == 0 and m.uid == 0 and m.gid == 0 for m in a))
            self.assertEqual(a.extractfile("shallow").read(), f"{self.commit}\n".encode())

    def test_objets_refus(self):
        o, _ = self.objets()
        liste = list(o)
        arbre = re.match(rb"tree ([0-9a-f]{40})", o[self.commit][1]).group(1).decode()
        blob = next(n for n, (t, _) in o.items() if t == "blob")
        sous = next(n for n, (t, _) in o.items() if t == "tree" and n != arbre)
        cas = {"ne suit pas son nom": faux_git({**o, blob: ("blob", b"autre\n")}, liste),
               "objet absent": faux_git({k: v for k, v in o.items() if k != blob}, liste),
               "blob absent": faux_git(o, [n for n in liste if n != blob]),
               "arbre absent": faux_git(o, [n for n in liste if n != sous]),
               "commit absent": faux_git(o, [n for n in liste if n != self.commit])}
        for motif, git in cas.items():
            with self.assertRaisesRegex(X.Refus, motif):
                F.objets_git(git, self.commit)
        n, x = obj("commit", b"pas d'arbre\n")
        with self.assertRaisesRegex(X.Refus, "illisible"):
            F.objets_git(faux_git({n: x}, [n]), n)

    def test_sous_module(self):
        o, _ = self.objets()
        arbre = re.match(rb"tree ([0-9a-f]{40})", o[self.commit][1]).group(1).decode()
        n, t = obj("tree", o[arbre][1] + b"160000 sub\0" + bytes.fromhex("1" * 40))
        c, cx = obj("commit", f"tree {n}\n\nx\n".encode())
        o2 = {**o, n: t, c: cx}
        _, liens = F.objets_git(faux_git(o2, [c, n] + [k for k in o if k not in (self.commit, arbre)]), c)
        self.assertEqual(liens, 1)

    def test_lire_depot_tar_refus(self):
        o, _ = self.objets()
        t = F.depot_tar(o, self.commit)
        b = io.BytesIO()
        with tarfile.open(fileobj=io.BytesIO(t)) as a, tarfile.open(fileobj=b, mode="w") as n:
            for m in a:
                n.addfile(m, a.extractfile(m) if m.isreg() else None)
            i = tarfile.TarInfo("hooks/post-checkout")
            i.size = 2
            n.addfile(i, io.BytesIO(b"x\n"))
        with self.assertRaisesRegex(X.Refus, "non prévu"):
            F.lire_depot_tar(b.getvalue())
        b = io.BytesIO()
        with tarfile.open(fileobj=io.BytesIO(t)) as a, tarfile.open(fileobj=b, mode="w") as n:
            fait = False
            for m in a:
                x = a.extractfile(m).read() if m.isreg() else None
                if m.name.startswith("objects/") and m.isreg() and not fait:
                    genre, c = o[m.name[8:10] + m.name[11:]]
                    x, fait = F.deflate_stocke(f"{genre} {len(c) + 1}\0".encode() + c + b"!"), True
                    m.size = len(x)
                n.addfile(m, io.BytesIO(x) if x is not None else None)
        with self.assertRaisesRegex(X.Refus, "ne suit pas"):
            F.lire_depot_tar(b.getvalue())

    def rapatrier(self, e, echecs=(), fausse_tete=False, casse=None):
        """Fermeture.une avec git fetch détourné vers le dépôt local ; echecs : erreurs rendues aux premiers fetch ; casse : commande git
        qui échoue."""
        vrai, appels = subprocess.run, []

        def faux(cmd, **k):
            if casse and casse in cmd:
                return subprocess.CompletedProcess(cmd, 128, b"", b"fatal: bad object")
            if "fetch" in cmd:
                appels.append(cmd)
                if len(appels) <= len(echecs):
                    return subprocess.CompletedProcess(cmd, 128, b"", echecs[len(appels) - 1].encode())
                cmd = [self.servi.as_uri() if x.startswith("https://github.com/a/b") else x for x in cmd]
                k["env"] = {**k["env"], "GIT_ALLOW_PROTOCOL": "file"}
            if fausse_tete and "rev-parse" in cmd:
                return subprocess.CompletedProcess(cmd, 0, b"0" * 40 + b"\n", b"")
            return vrai(cmd, **k)
        f = F.Fermeture(self.d / "s", {}, False)
        with mock.patch.object(F.subprocess, "run", faux):
            faits = f.lancer(e if isinstance(e, list) else [e])
        return f, faits, appels

    def test_rapatriement_et_reprise(self):
        e = X.entree("cargo", "b", "1.0", "git", commit=self.commit, depot="https://github.com/a/b")
        f, faits, appels = self.rapatrier(e, ["fatal: unable to access 'https://github.com/a/b/': Could not resolve host: github.com"])
        self.assertEqual((len(appels), f.refus), (2, []))
        self.assertEqual(f.fichiers[0]["chemin"], f"git/a-b-{self.commit}.git.tar")
        self.assertEqual(F.lire_depot_tar((self.d / "s/deps" / f.fichiers[0]["chemin"]).read_bytes()), self.objets()[0])
        f, _, appels = self.rapatrier(e, ["fatal: remote error: upload-pack: not our ref " + self.commit])
        self.assertEqual(len(appels), 1)
        self.assertIn("git fetch", f.refus[0]["raison"])
        f, _, appels = self.rapatrier(e, ["fatal: unable to access: Connection reset by peer"] * 3)
        self.assertEqual(len(appels), 3)
        self.assertIn("git fetch", f.refus[0]["raison"])
        f, _, _ = self.rapatrier(e, fausse_tete=True)
        self.assertIn("inattendu", f.refus[0]["raison"])
        f, _, _ = self.rapatrier(e, casse="rev-list")
        self.assertIn("git rev-list : fatal: bad object", f.refus[0]["raison"])
        f, _, _ = self.rapatrier(X.entree("generic", "s", self.commit, "git", commit=self.commit, depot=None))
        self.assertIn("sans adresse", f.refus[0]["raison"])

    def test_binaire_git(self):
        # correction 15 : FERMER_GIT ou /usr/bin/git, jamais une recherche dans le PATH ; chemin relatif ou absent : un refus, pas un plantage
        e = X.entree("cargo", "b", "1.0", "git", commit=self.commit, depot="https://github.com/a/b")
        vrai = F.GIT
        self.addCleanup(setattr, F, "GIT", vrai)
        absent = str(self.d / "absent/git")
        for chemin, raison in (("git", "git : chemin non absolu : git"), (absent, f"git absent : {absent}")):
            F.GIT = chemin
            f, _, _ = self.rapatrier(e)
            self.assertEqual(([x["raison"] for x in f.refus], f.fichiers), ([raison], []))
        F.GIT = vrai
        f, _, _ = self.rapatrier(e)
        self.assertEqual(f.refus, [])
        import os
        import sys
        for env, attendu in (({}, "/usr/bin/git"), ({"FERMER_GIT": "/opt/x/git"}, "/opt/x/git")):
            p = subprocess.run([sys.executable, "-B", "-c", "import fermer; print(fermer.GIT)"], cwd=pathlib.Path(F.__file__).parent,
                               env={"PATH": "/usr/bin:/bin", "HOME": os.environ["HOME"], **env}, capture_output=True, text=True)
            self.assertEqual(p.stdout.strip(), attendu, p.stderr)

    def test_composer_archive(self):
        e = X.entree("composer", "a/b", "1.0", "git", commit=self.commit, depot="https://github.com/a/b.git", hashes={"sha1": "0" * 40})
        f, faits, _ = self.rapatrier(e)
        self.assertEqual(f.fichiers[0]["chemin"], f"git/a-b-{self.commit}.tar")
        self.assertEqual(faits[0]["hashes"], {})
        with tarfile.open(self.d / "s/deps" / f.fichiers[0]["chemin"]) as t:
            noms = sorted(m.name for m in t if m.isreg())
        self.assertEqual(noms, ["source/.gitattributes", "source/dir/b.txt", "source/x.sh"])  # export-ignore suivi : contenu de la distribution

    def test_deballer(self):
        e = X.entree("cargo", "b", "1.0", "git", commit=self.commit, depot="https://github.com/a/b")
        f, faits, _ = self.rapatrier(e)
        s = self.d / "s"
        (s / "fermeture.json").write_text(json.dumps({"fichiers": f.fichiers, "references": {"https://github.com/a/b": {"dev": self.commit}}}))
        cfg = F.deballer(s, self.d / "dep")
        env = {**git_env(self.d), "GIT_CONFIG_GLOBAL": str(cfg), "GIT_ALLOW_PROTOCOL": ""}
        env.pop("GIT_ALLOW_PROTOCOL")
        p = subprocess.run([F.GIT, "clone", "-q", "--branch", "dev", "https://github.com/a/b", str(self.d / "c")], env=env, capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual((self.d / "c/dir/b.txt").read_text(), "b\n")
        g(self.d / "dep/a-b.git", "fsck", "--full", "--strict")
        p = s / "deps" / f.fichiers[0]["chemin"]
        p.write_bytes(p.read_bytes() + b"\0" * 512)
        with self.assertRaisesRegex(X.Refus, "sha256"):
            F.deballer(s, self.d / "dep2")

    def test_deballer_deux_commits(self):
        """Deux commits d'un même dépôt : chacun a sa référence (npm le cherche par ls-remote), et fsck ne dit rien."""
        premier = g(self.w, "rev-parse", "HEAD~1").decode().strip()
        es = [X.entree("cargo", n, "1.0", "git", commit=c, depot="https://github.com/a/b") for n, c in (("b", self.commit), ("c", premier))]
        f, _, _ = self.rapatrier(es)
        self.assertEqual((f.refus, len(f.fichiers)), ([], 2))
        s = self.d / "s"
        (s / "fermeture.json").write_text(json.dumps({"fichiers": f.fichiers}))
        cfg = F.deballer(s, self.d / "dep")
        env = {**git_env(self.d), "GIT_CONFIG_GLOBAL": str(cfg)}
        env.pop("GIT_ALLOW_PROTOCOL")
        p = subprocess.run([F.GIT, "ls-remote", "https://github.com/a/b"], env=env, capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stderr)
        vus = dict(reversed(l.split("\t")) for l in p.stdout.splitlines())
        for c in (self.commit, premier):
            self.assertEqual(vus.get(f"refs/commits/{c}"), c)
        p = subprocess.run([F.GIT, "-C", str(self.d / "dep/a-b.git"), "fsck", "--full", "--strict"], env=git_env(self.d), capture_output=True, text=True)
        self.assertEqual((p.returncode, p.stdout + p.stderr), (0, ""))


class References(Base):
    def test_noms(self):
        src = self.d / "src"
        src.mkdir()
        c1, c2, c3 = "1" * 40, "2" * 40, "3" * 40
        (src / "Cargo.lock").write_text(f'[[package]]\nsource = "git+https://github.com/a/b?branch=dev#{c1}"\n[[package]]\nsource = "git+https://github.com/x/y?tag=v9#{c3}"\n')
        (src / "Gemfile.lock").write_text(f"GIT\n  remote: https://github.com/a/c.git\n  revision: {c2}\n  tag: v1.0\n  specs:\n    c (1.0)\n\nGEM\n  remote: https://rubygems.org/\n")
        (src / "package.json").write_text(json.dumps({"dependencies": {"d": "github:a/d#main", "e": "a/e#../x"}}))
        faits = [X.entree("cargo", "b", "1", "git", commit=c1, depot="https://github.com/a/b"), X.entree("gem", "c", "1.0", "git", commit=c2, depot="https://github.com/a/c.git"),
                 X.entree("npm", "d", "1", "git", commit=c3, depot="ssh://git@github.com/a/d.git"), X.entree("npm", "e", "1", "git", commit=c3, depot="https://github.com/a/e")]
        r = F.references(src, faits)
        self.assertEqual(r, {"https://github.com/a/b": {"dev": c1}, "https://github.com/a/c.git": {"v1.0": c2}, "https://github.com/a/d.git": {"main": c3}})
        (src / "Cargo.lock").write_text(f'source = "git+https://github.com/a/b?branch=dev#{c1}"\nsource = "git+https://github.com/a/b?branch=dev#{c2}"\n')
        faits.append(X.entree("cargo", "b2", "1", "git", commit=c2, depot="https://github.com/a/b"))
        with self.assertRaisesRegex(X.Refus, "deux commits"):
            F.references(src, faits)


class Reglage(Base):
    def test_valider(self):
        for d in ({"x": 1}, {"hotes": ["Evil.Example"]}, {"hotes": "a.b"}, {"depots_maven": "https://repo.maven.apache.org/maven2"},
                  {"depots_maven": ["http://repo.maven.apache.org/maven2"]}, {"depots_maven": ["https://evil.example/m2"]},
                  {"roues": {"python": "2.7", "machine": "x86_64"}}, {"roues": {"python": "3.13"}}, []):
            with self.assertRaises(X.Refus, msg=repr(d)):
                F.valider_reglage(d)
        with self.assertRaisesRegex(X.Refus, "liste"):
            F.valider_reglage({"depots_maven": "https://repo.maven.apache.org/maven2"})
        self.assertEqual(F.valider_reglage({"hotes": ["dl.google.com"], "depots_maven": ["https://dl.google.com/dl/android/maven2/"], "roues": {"python": "3.13", "machine": "x86_64"}}),
                         {"hotes": ["dl.google.com"], "depots_maven": ["https://dl.google.com/dl/android/maven2"], "roues": {"python": "3.13", "machine": "x86_64"}})

    def test_lire_hors_des_sources(self):
        src = self.d / "src"
        src.mkdir()
        for p in (src / "r.json", self.d / "r.json"):
            p.write_text('{"hotes": ["zlib.net"]}')
        with self.assertRaisesRegex(X.Refus, "sources"):
            F.lire_reglage(src / "r.json", src)
        self.assertEqual(F.lire_reglage(self.d / "r.json", src), {"hotes": ["zlib.net"]})

    def test_hote_en_plus(self):
        b = tgz()
        u = "https://zlib.net/x-1.0.0.tgz"
        e = {"node_modules/x": {"version": "1.0.0", "resolved": u, "integrity": sri(b)}}
        f, _, _, _, out = self.fermer(self.projet_npm(e), {u: b})
        self.assertIn("hors de la liste", f.refus[0]["raison"])
        f, _, _, _, out = self.fermer(self.projet_npm(e), {u: b}, reglage={"hotes": ["zlib.net"]})
        self.assertFalse(f.refus)
        self.assertEqual(json.loads((out / "fermeture.json").read_text())["reglage"], {"hotes": ["zlib.net"]})
        self.assertEqual(F.REGLAGE, {})
        with self.assertRaises(X.Refus):
            F.controler_url(u)


class Roues(Base):
    CIBLE = {"python": "3.13", "machine": "x86_64"}

    def test_compatible(self):
        oui = ["x-1.0-py3-none-any.whl", "x-1.0-py2.py3-none-any.whl", "x-1.0-cp313-cp313-manylinux_2_17_x86_64.manylinux2014_x86_64.whl",
               "x-1.0-cp39-abi3-manylinux2014_x86_64.whl", "x-1.0-1-cp313-cp313-linux_x86_64.whl", "x-1.0.whl"]
        non = ["x-1.0-cp312-cp312-manylinux_2_17_x86_64.whl", "x-1.0-cp313-cp313-win_amd64.whl", "x-1.0-cp313-cp313-musllinux_1_2_x86_64.whl",
               "x-1.0-cp313-cp313-manylinux_2_17_aarch64.whl", "x-1.0-cp314-abi3-manylinux_2_17_x86_64.whl", "x-1.0-pp310-pypy310_pp73-manylinux_2_17_x86_64.whl"]
        for n in oui:
            self.assertTrue(F.roue_compatible(n, self.CIBLE), n)
        for n in non:
            self.assertFalse(F.roue_compatible(n, self.CIBLE), n)

    def test_filtre(self):
        P = "https://files.pythonhosted.org/"
        es = [X.entree("pypi", "a", "1", "registre", url=P + "a-1.tar.gz", hashes={"sha256": H64}),
              X.entree("pypi", "a", "1", "registre", url=P + "a-1-cp313-cp313-manylinux_2_17_x86_64.whl", hashes={"sha256": H64}),
              X.entree("pypi", "a", "1", "registre", url=P + "a-1-cp313-cp313-win_amd64.whl", hashes={"sha256": H64}),
              X.entree("pypi", "w", "1", "registre", url=P + "w-1-cp313-cp313-win_amd64.whl", hashes={"sha256": H64})]
        r = F.fichiers_pypi(es, True, self.CIBLE)
        self.assertEqual(sorted(x["url"] or x["motif"] for x in r), sorted([P + "a-1.tar.gz", P + "a-1-cp313-cp313-manylinux_2_17_x86_64.whl", "aucun fichier pour la cible 3.13 x86_64"]))
        self.assertEqual(len(F.fichiers_pypi(es, True)), 4)
        self.assertEqual(len(F.fichiers_pypi(es, False)), 1)
        # index : requirements.txt
        idx = {"files": [{"filename": "w-1-cp313-cp313-win_amd64.whl", "url": P + "w.whl", "hashes": {"sha256": H64}}]}
        e = X.entree("pypi", "w", "1", "registre", hashes={"sha256": H64})
        with reseau({"https://pypi.org/simple/w/": json.dumps(idx).encode()}):
            r = F.fichiers_pypi([e], True, self.CIBLE)
            self.assertEqual([x["motif"] for x in r], ["aucun fichier pour la cible 3.13 x86_64"])
            with self.assertRaises(X.Refus):
                F.fichiers_pypi([e], False)


def zip_de(entrees):
    b = io.BytesIO()
    with zipfile.ZipFile(b, "w") as z:
        for n, c in entrees:
            z.writestr(zipfile.ZipInfo(n, (2000, 1, 1, 0, 0, 0)), c)
    return b.getvalue()


def avec_signature(u, sig=b"signature"):
    b = io.BytesIO(u)
    with zipfile.ZipFile(b, "a") as z:
        z.writestr(zipfile.ZipInfo(".signature.p7s", (2000, 1, 1, 0, 0, 0)), sig)
    return b.getvalue()


class NuGet(Base):
    def setUp(self):
        super().setUp()
        self.u = zip_de([("x.nuspec", b"<package/>"), ("lib/x.dll", b"MZ" * 100)])
        self.s = avec_signature(self.u)

    def test_sans_signature(self):
        self.assertEqual(F.nuget_sans_signature(self.s), self.u)
        self.assertEqual(F.nuget_sans_signature(self.u), self.u)
        self.assertEqual(F.nuget_sans_signature(avec_signature(self.u, b"autre signature")), self.u)

    def test_formes_refusees(self):
        s, e = self.s, self.s.rfind(b"PK\x05\x06")
        debut = struct.unpack("<I", s[e + 16:e + 20])[0]
        off_sig = s.rfind(b"PK\x03\x04", 0, debut)
        import warnings
        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            cas = {"fin de répertoire": b"PK" * 20,
                   "forme non prévue": s[:e + 4] + struct.pack("<H", 1) + s[e + 6:],
                   "répertoire illisible": s[:debut] + b"XX" + s[debut + 2:],
                   "deux signatures": avec_signature(self.s),
                   "en-tête local": s[:off_sig] + b"XX" + s[off_sig + 2:],
                   "pas la dernière": zip_de([(".signature.p7s", b"s"), ("a", b"1")]),
                   "après la signature": s[:debut + 42] + struct.pack("<I", off_sig + 1) + s[debut + 46:],
                   "tronqué": b"PK\x01\x02" + struct.pack("<IHHHHIIH", 0x06054b50, 0, 0, 1, 1, 4, 0, 0)}
            for motif, b in cas.items():
                with self.assertRaisesRegex(X.Refus, motif):
                    F.nuget_sans_signature(b)

    def projet(self, h):
        src = self.d / "src"
        shutil.rmtree(src, ignore_errors=True)
        src.mkdir()
        (src / "packages.lock.json").write_text(json.dumps({"version": 1, "dependencies": {"net8.0": {"X.Y": {"type": "Direct", "resolved": "1.0.0", "contentHash": h}}}}))
        return src

    def test_fermeture(self):
        u = "https://api.nuget.org/v3-flatcontainer/x.y/1.0.0/x.y.1.0.0.nupkg"
        bon = base64.b64encode(hashlib.sha512(self.u).digest()).decode()
        f, faits, bom, _, out = self.fermer(self.projet(bon), {u: self.s}, [{"type": "nuget"}])
        self.assertFalse(f.refus)
        self.assertEqual(f.fichiers[0]["chemin"], "nuget/x.y/1.0.0/x.y.1.0.0.nupkg")
        self.assertEqual(bom["components"][0]["hashes"], [{"alg": "SHA-256", "content": hashlib.sha256(self.s).hexdigest()}])
        alt = avec_signature(zip_de([("x.nuspec", b"<package/>"), ("lib/x.dll", b"MZ" * 99)]))
        f, _, _, _, _ = self.fermer(self.projet(bon), {u: alt}, [{"type": "nuget"}])
        self.assertIn("fausse", f.refus[0]["raison"])
        # sans contentHash : complément relu, qui porte sur le fichier téléchargé
        src = self.projet(bon)
        (src / "packages.lock.json").write_text((src / "packages.lock.json").read_text().replace(f', "contentHash": "{bon}"', ""))
        f, _, _, _, _ = self.fermer(src, {u: self.s}, [{"type": "nuget"}], complement={"pkg:nuget/X.Y@1.0.0": {"sha256": hashlib.sha256(self.s).hexdigest()}})
        self.assertFalse(f.refus)


def md5(b):
    return hashlib.md5(b).hexdigest()


def tgz_de(membres, lien=None):
    b = io.BytesIO()
    with tarfile.open(fileobj=b, mode="w:gz") as a:
        for n, c in membres:
            i = tarfile.TarInfo(n)
            i.size = len(c)
            a.addfile(i, io.BytesIO(c))
        if lien:
            i = tarfile.TarInfo(lien)
            i.type, i.linkname = tarfile.SYMTYPE, "conanfile.py"
            a.addfile(i)
    return b.getvalue()


SOURCE = b"source de zlib\n"
CD = 'sources:\n  "1.3.1":\n    url: "https://github.com/z/z/z-1.3.1.tar.gz"\n    sha256: "' + hashlib.sha256(SOURCE).hexdigest() + '"\n'


def recette(conandata=CD, exp=None, srcs=None, man=None, conanfile=b"from conan import ConanFile\n", noms=None, tete=b"1777558775"):
    """(révision, {adresse: octets}) d'une recette servie par le faux ConanCenter, plus la source de conandata."""
    exp = [("conandata.yml", conandata.encode())] if exp is None else exp
    srcs = [("patches/0001.patch", b"p\n")] if srcs is None else srcs
    if man is None:
        lignes = sorted([(n, md5(c)) for n, c in exp] + [("conanfile.py", md5(conanfile))] + [("export_source/" + n, md5(c)) for n, c in srcs])
        man = "".join(f"{n}: {h}\n" for n, h in lignes).encode()
    rev = md5(man)
    fs = {"conanmanifest.txt": tete + b"\n" + man, "conanfile.py": conanfile, "conan_export.tgz": tgz_de(exp), "conan_sources.tgz": tgz_de(srcs)}
    base = f"https://center2.conan.io/v2/conans/zlib/1.3.1/_/_/revisions/{rev}/files"
    pages = {base: json.dumps({"files": {n: {} for n in (noms or fs)}}).encode(), **{f"{base}/{n}": c for n, c in fs.items()},
             "https://github.com/z/z/z-1.3.1.tar.gz": SOURCE}
    return rev, pages


class Conan(Base):
    def projet(self, ref):
        src = self.d / "src"
        shutil.rmtree(src, ignore_errors=True)
        src.mkdir()
        (src / "conan.lock").write_text(json.dumps({"version": "0.5", "requires": [ref]}))
        return src

    def complement(self, src, pages):
        with reseau(pages):
            c, refus = F.proposer(src, [{"type": "conan"}])
        self.assertEqual(refus, [])
        return c

    def test_recette_et_sources(self):
        rev, pages = recette()
        src = self.projet(f"zlib/1.3.1#{rev}%1782392402.12")
        c = self.complement(src, pages)
        self.assertEqual(len(c), 4)
        f, faits, bom, _, out = self.fermer(src, pages, [{"type": "conan"}], complement=c)
        self.assertEqual(f.refus, [])
        self.assertEqual(sorted(x["chemin"] for x in f.fichiers), sorted([f"conan/zlib/1.3.1/{rev}/{n}" for n in F.CONAN_FICHIERS] + ["conan-sources/zlib/1.3.1/z-1.3.1.tar.gz"]))
        self.assertEqual((out / "deps/conan-sources/zlib/1.3.1/z-1.3.1.tar.gz").read_bytes(), SOURCE)
        purls = sorted(x["purl"] for x in bom["components"])
        self.assertEqual(len(purls), 5)
        self.assertTrue(all(f"rrev={rev}" in p for p in purls if p.startswith("pkg:conan/")))
        self.assertIn("pkg:generic/zlib@1.3.1?download_url=https://github.com/z/z/z-1.3.1.tar.gz", purls)
        t = {x["name"]: x["value"] for x in bom["metadata"]["properties"]}
        self.assertEqual(t["supply-chain:fermeture-complete"], "oui")
        # sans complément : refus de la recette entière, rien d'écrit, la recette reste dans le SBOM
        f, _, bom, _, out = self.fermer(src, pages, [{"type": "conan"}])
        self.assertIn("sha256 relu absent", f.refus[0]["raison"])
        self.assertEqual(list((out / "deps").rglob("*")) if (out / "deps").exists() else [], [])
        self.assertIn("supply-chain:non-ferme", {x["name"] for x in bom["components"][0]["properties"]})
        # complément faux
        u = next(iter(c))
        f, _, _, _, _ = self.fermer(src, pages, [{"type": "conan"}], complement={**c, u: {"sha256": "0" * 64}})
        self.assertIn("fausse", f.refus[0]["raison"])

    def test_deux_revisions(self):
        r1, p1 = recette()
        r2, p2 = recette(conanfile=b"# autre\n")
        src = self.projet(f"zlib/1.3.1#{r1}")
        (src / "conan.lock").write_text(json.dumps({"version": "0.5", "requires": [f"zlib/1.3.1#{r1}", f"zlib/1.3.1#{r2}"]}))
        es = X.fusion(verrous.LECTEURS["conan"](src, ".", {}))
        self.assertEqual(sorted(X.purl(e) for e in es), sorted(f"pkg:conan/zlib@1.3.1?rrev={r}" for r in (r1, r2)))

    def test_refus_recette(self):
        rev, pages = recette()
        bon = pages[f"https://center2.conan.io/v2/conans/zlib/1.3.1/_/_/revisions/{rev}/files/conanmanifest.txt"]
        cas = [("md5 du manifeste", recette(tete=b"x")),
               ("désaccord", recette(exp=[("conandata.yml", CD.encode()), ("en-plus.py", b"x")], man=bon.split(b"\n", 1)[1])),
               ("désaccord", recette(exp=[("conandata.yml", CD.encode() + b"#")], man=bon.split(b"\n", 1)[1])),
               ("désaccord", recette(conanfile=b"autre\n", man=bon.split(b"\n", 1)[1])),
               ("manifeste illisible", recette(man=b"conanfile.py sans deux-points\n")),
               ("non prévus", recette(noms=["conanmanifest.txt", "conanfile.py", "conan_export.tgz", "autre.txt"])),
               ("non prévus", recette(noms=["conanmanifest.txt", "conan_export.tgz"]))]
        for motif, (r, p) in cas:
            with self.subTest(motif=motif):
                f, _, _, _, out = self.fermer(self.projet(f"zlib/1.3.1#{r}"), p, [{"type": "conan"}])
                self.assertIn(motif, f.refus[0]["raison"])
                self.assertFalse((out / "deps").exists() and any((out / "deps").rglob("*.*")))
        r, p = recette()
        base = f"https://center2.conan.io/v2/conans/zlib/1.3.1/_/_/revisions/{r}/files"
        for motif, alt in (("liste des fichiers", {base: b'{"files": []}'}), ("non ordinaire", {f"{base}/conan_export.tgz": tgz_de([("conandata.yml", CD.encode())], lien="l")}),
                           ("en double", {f"{base}/conan_export.tgz": tgz_de([("conandata.yml", CD.encode())] * 2)}),
                           ("illisible : ", {f"{base}/conan_sources.tgz": b"pas un tgz"})):
            with self.subTest(motif=motif):
                f, _, _, _, _ = self.fermer(self.projet(f"zlib/1.3.1#{r}"), {**p, **alt}, [{"type": "conan"}])
                self.assertIn(motif, f.refus[0]["raison"])
        # export_source/x dans l'archive de la recette et x dans celle des sources : le même nom deux fois
        r, p = recette(exp=[("conandata.yml", CD.encode()), ("export_source/patches/0001.patch", b"p\n")], man=b"x: " + b"0" * 32 + b"\n")
        f, _, _, _, _ = self.fermer(self.projet(f"zlib/1.3.1#{r}"), p, [{"type": "conan"}])
        self.assertIn("en double", f.refus[0]["raison"])
        # manifeste : clé en double, ou sans fin de ligne
        for man in (b"conanfile.py: " + b"0" * 32 + b"\nconanfile.py: " + b"0" * 32 + b"\n", b"conanfile.py: " + b"0" * 32):
            r, p = recette(man=man)
            f, _, _, _, _ = self.fermer(self.projet(f"zlib/1.3.1#{r}"), p, [{"type": "conan"}])
            self.assertIn("manifeste illisible", f.refus[0]["raison"])
        for ref, motif in ((f"zlib/1.3.1@u/c#{r}", "hors de ConanCenter"), ("zlib/1.3.1", "sans révision")):
            with reseau({}):
                e, = verrous.LECTEURS["conan"](self.projet(ref), ".", {})
            with self.assertRaisesRegex(X.Refus, motif):
                F.recette_conan(e)

    def test_sources(self):
        rev, pages = recette(exp=[("autre.txt", b"x")])
        src = self.projet(f"zlib/1.3.1#{rev}")
        c = self.complement(src, pages)
        f, _, bom, _, _ = self.fermer(src, pages, [{"type": "conan"}], complement=c)
        self.assertTrue(any(x["name"] == "supply-chain:manque" and "pas de conandata.yml" in x["value"] for x in bom["metadata"]["properties"]))

        def fermer(conandata, autres=None):
            rev, pages = recette(conandata=conandata)
            pages.update(autres or {})
            src = self.projet(f"zlib/1.3.1#{rev}")
            c = self.complement(src, pages)
            f, faits, bom, _, out = self.fermer(src, pages, [{"type": "conan"}], complement=c)
            t = [(x["name"], x["value"]) for x in bom["metadata"]["properties"]]
            return f, bom, t
        h = hashlib.sha256(SOURCE).hexdigest()
        for cd, motif in (("sources:\n\t- x\n", "conandata.yml illisible"), ('sources:\n  "9.9": {}\n', "version absente"),
                          ('sources:\n  "1.3.1": {}\n', "aucune adresse"), ('sources:\n  "1.3.1":\n    url: []\n    sha256: "' + h + '"\n', "adresse de source illisible")):
            with self.subTest(motif=motif):
                f, bom, t = fermer(cd)
                self.assertEqual(f.refus, [])
                self.assertIn(("supply-chain:fermeture-complete", "non"), t)
                self.assertTrue(any(n == "supply-chain:manque" and motif in v for n, v in t), t)
        # sans sha256 : entrée refusée, dans le SBOM
        f, bom, t = fermer('sources:\n  "1.3.1":\n    url: "https://github.com/z/z/z-1.3.1.tar.gz"\n')
        self.assertEqual(f.refus[0]["raison"], X.SANS_EMPREINTE)
        # miroirs : la première adresse dont l'hôte est revu ; aucune : la première, refusée ; plateformes : tous les blocs
        cd = ('sources:\n  "1.3.1":\n    Linux:\n      url:\n        - "http://ftp.example/z.tar.gz"\n        - "https://evil.example/z.tar.gz"\n'
              '        - "https://github.com/z/z/z-1.3.1.tar.gz"\n      sha256: "' + h + '"\n    Windows:\n      url: "https://evil.example/w.zip"\n      sha256: "' + h + '"\n')
        f, bom, t = fermer(cd)
        self.assertEqual([x["raison"] for x in f.refus], ["adresse hors de la liste revue : https://evil.example/w.zip"])
        self.assertIn("conan-sources/zlib/1.3.1/z-1.3.1.tar.gz", [x["chemin"] for x in f.fichiers])
        # conandata sans sources : la recette (du code) peut télécharger sans le dire : manque connu, fermeture non complète
        f, bom, t = fermer("patches: {}\n")
        self.assertEqual((f.refus, ("supply-chain:fermeture-complete", "non") in t), ([], True))
        self.assertTrue(any(n == "supply-chain:manque" and "sans sources" in v for n, v in t))
        # sha256 en majuscules : même valeur, accepté ; illisible ou source git : refusés avec leur raison
        f, bom, t = fermer('sources:\n  "1.3.1":\n    url: "https://github.com/z/z/z-1.3.1.tar.gz"\n    sha256: "' + h.upper() + '"\n')
        self.assertEqual((f.refus, ("supply-chain:fermeture-complete", "oui") in t), ([], True))
        for cd, motif in (('sources:\n  "1.3.1":\n    url: "https://github.com/z/z/z-1.3.1.tar.gz"\n    sha256: "zz"\n', "sha256 illisible"),
                          ('sources:\n  "1.3.1":\n    url: "https://github.com/z/z/z-1.3.1.tar.gz"\n    sha256: []\n', "sha256 illisible"),
                          ('sources:\n  "1.3.1":\n    url: "https://github.com/z/z.git"\n    commit: "abc"\n', "source git")):
            f, bom, t = fermer(cd)
            self.assertIn(motif, f.refus[0]["raison"])


class PartieB(Base):
    def test_composer_url(self):
        src = self.d / "src"
        src.mkdir()
        u = "https://api.github.com/repos/a/b/zipball/" + "c" * 40
        (src / "composer.lock").write_text(json.dumps({"packages": [{"name": "a/b", "version": "1.0.0", "dist": {"type": "zip", "url": u}}]}))
        b = zip_de([("a/b.php", b"<?php")])
        f, _, _, _, _ = self.fermer(src, {u: b}, [{"type": "composer"}])
        self.assertIn(X.SANS_EMPREINTE, f.refus[0]["raison"])
        f, _, _, _, _ = self.fermer(src, {u: b}, [{"type": "composer"}], complement={u: {"sha256": hashlib.sha256(b).hexdigest()}})
        self.assertEqual([x["chemin"] for x in f.fichiers], ["composer/a/b/1.0.0/" + "c" * 40])

    def test_meson_et_cmake_sha3(self):
        src = self.d / "src"
        (src / "subprojects").mkdir(parents=True)
        a, c = b"archive meson", b"archive cmake"
        (src / "subprojects/z.wrap").write_text(f"[wrap-file]\nsource_url = https://github.com/z/z-1.tar.gz\nsource_filename = z-1.tar.gz\nsource_hash = {hashlib.sha256(a).hexdigest()}\n")
        (src / "CMakeLists.txt").write_text(f"FetchContent_Declare(gt URL https://github.com/g/t/v1.zip URL_HASH SHA3_256={hashlib.sha3_256(c).hexdigest().upper()})\n")
        f, _, bom, _, _ = self.fermer(src, {"https://github.com/z/z-1.tar.gz": a, "https://github.com/g/t/v1.zip": c}, [{"type": "meson"}, {"type": "cmake"}])
        self.assertFalse(f.refus)
        self.assertEqual(sorted(x["chemin"] for x in f.fichiers), ["cmake/gt/v1.zip", "meson/z-1.tar.gz"])
        self.assertIn({"alg": "SHA3-256", "content": hashlib.sha3_256(c).hexdigest()}, next(x for x in bom["components"] if x["name"] == "gt")["hashes"])
        f, _, _, _, _ = self.fermer(src, {"https://github.com/z/z-1.tar.gz": a, "https://github.com/g/t/v1.zip": c + b"!"}, [{"type": "cmake"}])
        self.assertIn("sha3_256 fausse", f.refus[0]["raison"])
        self.assertEqual(X.hexa("SHA3-512", "b" * 128), {"sha3_512": "b" * 128})
        F.verifier(c, {"sha224": hashlib.sha224(c).hexdigest()})

    def gradle(self, valeurs):
        src = self.d / "src"
        shutil.rmtree(src, ignore_errors=True)
        (src / "gradle").mkdir(parents=True)
        N = "https://schema.gradle.org/dependency-verification"
        x = "".join(f'<{a} value="{v[0]}">' + "".join(f'<also-trust value="{w}"/>' for w in v[1:]) + f"</{a}>" for a, v in valeurs.items())
        (src / "gradle/verification-metadata.xml").write_text(f'<verification-metadata xmlns="{N}"><components><component group="org.x" name="a" version="1.0">'
                                                               f'<artifact name="a-1.0.jar">{x}</artifact></component></components></verification-metadata>')
        return src

    def test_gradle(self):
        b = b"jar"
        D1, D2 = "https://repo.maven.apache.org/maven2", "https://dl.google.com/dl/android/maven2"
        src = self.gradle({"sha256": ["0" * 64, hashlib.sha256(b).hexdigest()], "sha512": [hashlib.sha512(b).hexdigest()]})
        f, _, _, _, _ = self.fermer(src, {}, [{"type": "gradle"}])
        self.assertIn("ne dit pas le dépôt", f.refus[0]["raison"])
        r = {"hotes": ["dl.google.com"], "depots_maven": [D1, D2]}
        f, faits, _, vus, _ = self.fermer(src, {D2 + "/org/x/a/1.0/a-1.0.jar": b}, [{"type": "gradle"}], reglage=r)
        self.assertEqual((f.refus, [x["chemin"] for x in f.fichiers]), ([], ["maven/org/x/a/1.0/a-1.0.jar"]))
        self.assertEqual(vus, [D1 + "/org/x/a/1.0/a-1.0.jar", D2 + "/org/x/a/1.0/a-1.0.jar"])
        f, _, _, _, _ = self.fermer(src, {D1 + "/org/x/a/1.0/a-1.0.jar": b + b"!"}, [{"type": "gradle"}], reglage=r)
        self.assertIn("aucune des", f.refus[0]["raison"])
        f, _, _, _, _ = self.fermer(src, {}, [{"type": "gradle"}], reglage=r)
        self.assertIn("absent des 2 dépôts", f.refus[0]["raison"])
        with self.assertRaisesRegex(X.Refus, "forte"):
            F.verifier_parmi(b, {"sha1": {hashlib.sha1(b).hexdigest()}})
        src = self.gradle({})
        (src / "gradle/verification-metadata.xml").write_text((src / "gradle/verification-metadata.xml").read_text().replace("</artifact>", "<pgp value='x'/></artifact>"))
        f, _, _, _, _ = self.fermer(src, {D1 + "/org/x/a/1.0/a-1.0.jar": b}, [{"type": "gradle"}], reglage=r, complement={"a-1.0.jar": {"sha256": hashlib.sha256(b).hexdigest()}})
        self.assertIn("sans empreinte", f.refus[0]["raison"])

    def gradle_verrou(self, composants):
        """composants : [(groupe, nom, version, [(fichier, sha256)])]"""
        src = self.d / "src"
        shutil.rmtree(src, ignore_errors=True)
        (src / "gradle").mkdir(parents=True)
        N = "https://schema.gradle.org/dependency-verification"
        c = "".join(f'<component group="{g}" name="{n}" version="{v}">' + "".join(f'<artifact name="{f}"><sha256 value="{h}"/></artifact>' for f, h in fs) +
                    "</component>" for g, n, v, fs in composants)
        (src / "gradle/verification-metadata.xml").write_text(f'<verification-metadata xmlns="{N}"><components>{c}</components></verification-metadata>')
        return src

    def test_gradle_module(self):
        """Correction 14 : nom de fichier du module Gradle, adresse lue dans le .module vérifié du composant."""
        D1, D2 = "https://repo.maven.apache.org/maven2", "https://dl.google.com/dl/android/maven2"
        r = {"hotes": ["dl.google.com"], "depots_maven": [D1, D2]}
        jar = b"jar multiplateforme"

        def h(b):
            return hashlib.sha256(b).hexdigest()

        def module(fichiers):
            return json.dumps({"formatVersion": "1.1", "variants": [{"name": "v", "files": fichiers}]}).encode()

        def cas(mod, pages, h_mod=None):
            src = self.gradle_verrou([("org.x", "a", "1.0", [("a-1.0.module", h_mod or h(mod)), ("a-metadata-1.0.jar", h(jar))])])
            return self.fermer(src, {D2 + "/org/x/a/1.0/a-1.0.module": mod, **pages}, [{"type": "gradle"}], reglage=r)

        bon = module([{"name": "a-metadata-1.0.jar", "url": "a-1.0.jar"}])
        # nom nu : pris sur le dépôt qui sert le .module, à son nom réel, empreinte du verrou
        f, _, bom, vus, _ = cas(bon, {D2 + "/org/x/a/1.0/a-1.0.jar": jar, D1 + "/org/x/a/1.0/a-1.0.jar": b"autre"})
        self.assertEqual(f.refus, [])
        self.assertEqual(sorted(x["chemin"] for x in f.fichiers), ["maven/org/x/a/1.0/a-1.0.jar", "maven/org/x/a/1.0/a-1.0.module"])
        x = next(x for x in f.fichiers if x["chemin"].endswith(".jar"))
        self.assertEqual((x["url"], x["preuve"]), (D2 + "/org/x/a/1.0/a-1.0.jar", ["sha256", "adresse du .module"]))
        self.assertNotIn(D1 + "/org/x/a/1.0/a-1.0.jar", vus)
        self.assertIn({"name": "supply-chain:fermeture-complete", "value": "oui"}, bom["metadata"]["properties"])
        self.assertIn("a-metadata-1.0.jar -> a-1.0.jar", json.dumps(bom))
        # ../<version>/<fichier> : autre version du même artefact
        f, _, _, _, _ = cas(module([{"name": "a-metadata-1.0.jar", "url": "../1.1/a-1.1.jar"}]), {D2 + "/org/x/a/1.1/a-1.1.jar": jar})
        self.assertEqual((f.refus, sorted(x["chemin"] for x in f.fichiers)), ([], ["maven/org/x/a/1.0/a-1.0.module", "maven/org/x/a/1.1/a-1.1.jar"]))
        # empreinte fausse au nom réel : refusé
        f, _, _, _, _ = cas(bon, {D2 + "/org/x/a/1.0/a-1.0.jar": jar + b"!"})
        self.assertIn("aucune des", f.refus[0]["raison"])
        # toute autre forme d'adresse est refusée
        for u in ("https://evil.example/a.jar", "../../b/1.0/b.jar", "/a.jar", "..", "../../a.jar", "a.jar?x=1", "a%2F.jar", "../1.1/../a.jar", "./a.jar", ""):
            f, _, _, vus, _ = cas(module([{"name": "a-metadata-1.0.jar", "url": u}]), {})
            self.assertEqual(len(f.refus), 1, u)
            self.assertIn("adresse non prévue", f.refus[0]["raison"], u)
        # forme du .module
        for m in (b'{"variants": {}}', b'{"variants": [1]}', b'{"variants": [{"files": {}}]}', b'{"variants": [{"files": [1]}]}',
                  b'{"variants": [{"files": [{"name": "a-metadata-1.0.jar", "url": 1}]}]}', b'{"variants": [{"files": [{"url": "a.jar"}]}]}'):
            f, _, _, _, _ = cas(m, {})
            self.assertIn("forme non prévue", f.refus[0]["raison"], m)
        # aucune adresse, ou deux, pour ce nom
        f, _, _, _, _ = cas(module([{"name": "b.jar", "url": "b.jar"}]), {})
        self.assertIn("0 adresses pour a-metadata-1.0.jar", f.refus[0]["raison"])
        f, _, _, _, _ = cas(module([{"name": "a-metadata-1.0.jar", "url": "a-1.0.jar"}, {"name": "a-metadata-1.0.jar", "url": "a-1.0-x.jar"}]), {})
        self.assertIn("2 adresses pour a-metadata-1.0.jar", f.refus[0]["raison"])
        # .module à l'empreinte fausse : jamais lu, et le fichier n'est pas cherché
        f, _, _, vus, _ = cas(bon, {D2 + "/org/x/a/1.0/a-1.0.jar": jar}, h_mod=h(bon + b" "))
        self.assertEqual(len(f.refus), 2)
        self.assertTrue(all("aucune des" in x["raison"] for x in f.refus))
        self.assertNotIn(D2 + "/org/x/a/1.0/a-1.0.jar", vus)
        # .module absent des dépôts : deux refus, celui du fichier le dit
        src = self.gradle_verrou([("org.x", "a", "1.0", [("a-1.0.module", h(bon)), ("a-metadata-1.0.jar", h(jar))])])
        f, _, _, _, _ = self.fermer(src, {D2 + "/org/x/a/1.0/a-1.0.jar": jar}, [{"type": "gradle"}], reglage=r)
        self.assertEqual(sorted(x["raison"] for x in f.refus), ["Gradle : a-1.0.module absent des 2 dépôts du réglage",
                                                               "Gradle : a-metadata-1.0.jar absent des 2 dépôts du réglage, et a-1.0.module aussi"])
        # pas de repli sur le .module après une empreinte fausse au nom du verrou
        f, _, _, vus, _ = cas(bon, {D1 + "/org/x/a/1.0/a-metadata-1.0.jar": b"faux", D2 + "/org/x/a/1.0/a-1.0.jar": jar})
        self.assertIn("aucune des", f.refus[0]["raison"])
        self.assertNotIn(D2 + "/org/x/a/1.0/a-1.0.jar", vus)
        # ni quand un dépôt répond autre chose que 404 : la raison dit ce que chacun a répondu
        f, _, _, vus, _ = cas(bon, {D1 + "/org/x/a/1.0/a-metadata-1.0.jar": ("code", 503), D2 + "/org/x/a/1.0/a-1.0.jar": jar})
        self.assertEqual([x["raison"] for x in f.refus], ["Gradle : a-metadata-1.0.jar non servi par les 2 dépôts du réglage (404 : 1 ; 503 : 1)"])
        self.assertNotIn(D2 + "/org/x/a/1.0/a-1.0.jar", vus)
        f, _, _, _, _ = cas(bon, {D1 + "/org/x/a/1.0/a-metadata-1.0.jar": ("redir", "https://evil.example/a.jar"), D2 + "/org/x/a/1.0/a-1.0.jar": jar})
        self.assertEqual([x["raison"] for x in f.refus], ["Gradle : a-metadata-1.0.jar non servi par les 2 dépôts du réglage (404 : 1 ; redirection hors de la liste "
                                                          f"revue depuis {D1}/org/x/a/1.0/a-metadata-1.0.jar : 1)"])


class Maven(Base):
    def projet(self, jar):
        src = self.d / "src"
        shutil.rmtree(src, ignore_errors=True)
        src.mkdir()
        (src / "lockfile.json").write_text(json.dumps({"lockFileVersion": 1, "pom": {"groupId": "p", "artifactId": "p", "version": "1"}, "dependencies": [
            {"groupId": "org.x", "artifactId": "a", "version": "1.0", "resolved": "https://repo.maven.apache.org/maven2/org/x/a/1.0/a-1.0.jar",
             "checksumAlgorithm": "SHA-256", "checksum": hashlib.sha256(jar).hexdigest()}]}))
        return src

    def test_poms(self):
        jar, pom = b"jar", b"<project/>"
        J, P = "https://repo.maven.apache.org/maven2/org/x/a/1.0/a-1.0.jar", "https://repo.maven.apache.org/maven2/org/x/a/1.0/a-1.0.pom"
        src = self.projet(jar)
        f, _, _, _, out = self.fermer(src, {J: jar, P: pom}, [{"type": "maven"}])
        self.assertEqual([x["raison"] for x in f.refus], [F.POM_DERIVE])
        with reseau({P: pom}):
            c, refus = F.proposer(src, [{"type": "maven"}])
        self.assertEqual((c, refus), ({P: {"sha256": hashlib.sha256(pom).hexdigest()}}, []))
        f, _, bom, _, out = self.fermer(src, {J: jar, P: pom}, [{"type": "maven"}], complement=c)
        self.assertFalse(f.refus)
        self.assertEqual(sorted(x["purl"] for x in bom["components"]), ["pkg:maven/org.x/a@1.0", "pkg:maven/org.x/a@1.0?type=pom"])  # le projet, interne, est retiré par Base
        self.assertEqual((out / "maven-sommes/checksums.sha256").read_text(), F.sommes_maven(json.loads((out / "fermeture.json").read_text())["fichiers"]))
        self.assertEqual(sorted((out / "maven-sommes/checksums.sha256").read_text().splitlines()),
                         sorted([f"{hashlib.sha256(jar).hexdigest()}  org/x/a/1.0/a-1.0.jar", f"{hashlib.sha256(pom).hexdigest()}  org/x/a/1.0/a-1.0.pom"]))


def zip_go(nom, ver, fichiers):
    return zip_de([(f"{nom}@{ver}/{c}", x) for c, x in fichiers.items()])


class Arborescence(Base):
    """Correction 15 : ce que le service consomme suit l'arborescence de Hermeto 0.64.0 (lue dans son code) : Go sous
    gomod/pkg/mod/cache/download ; archives npm du registre (registry.npmjs.org, registry.yarnpkg.com) d'un package-lock à plat,
    « <nom>-<version>.tgz », @ ôté et / changé en -. Le reste (JSR, yarn, pnpm) garde npm/<nom>/-/<fichier>."""
    M = "example.com/Mod"   # majuscule : chemin échappé « !mod »

    def test_go(self):
        src = self.d / "src"
        src.mkdir()
        fs = {"go.mod": b"module example.com/Mod\n", "a.go": b"package mod\n"}
        z = zip_go(self.M, "v1.0.0", fs)
        (src / "go.mod").write_text(f"module p\n\ngo 1.24\n\nrequire {self.M} v1.0.0\n")
        (src / "go.sum").write_text(f"{self.M} v1.0.0 h1:{F.h1_zip(z)}\n{self.M} v1.0.0/go.mod h1:{F.h1_mod(fs['go.mod'])}\n")
        e = "example.com/!mod/@v/v1.0.0"
        f, _, _, _, out = self.fermer(src, {f"https://proxy.golang.org/{e}.zip": z, f"https://proxy.golang.org/{e}.mod": fs["go.mod"]}, [{"type": "gomod"}])
        attendu = [f"gomod/pkg/mod/cache/download/{e}.mod", f"gomod/pkg/mod/cache/download/{e}.zip"]
        self.assertEqual((f.refus, sorted(x["chemin"] for x in f.fichiers)), ([], attendu))
        self.assertEqual(sorted(p.relative_to(out / "deps").as_posix() for p in (out / "deps").rglob("*") if p.is_file()), attendu)

    def test_npm(self):
        x, y, a, j = tgz("x"), tgz("@s/y", "2.0.0"), tgz("vrai"), tgz("@jsr/j")
        U = {"x": "https://registry.npmjs.org/x/-/x-1.0.0.tgz", "y": "https://registry.npmjs.org/@s/y/-/y-2.0.0.tgz",
             "a": "https://registry.yarnpkg.com/vrai/-/vrai-1.0.0.tgz", "j": "https://npm.jsr.io/~/11/@jsr/j/1.0.0.tgz"}
        e = {"node_modules/x": {"version": "1.0.0", "resolved": U["x"], "integrity": sri(x)},
             "node_modules/@s/y": {"version": "2.0.0", "resolved": U["y"], "integrity": sri(y)},
             "node_modules/alias": {"name": "vrai", "version": "1.0.0", "resolved": U["a"], "integrity": sri(a)},
             "node_modules/@jsr/j": {"version": "1.0.0", "resolved": U["j"], "integrity": sri(j)}}
        f, _, _, _, out = self.fermer(self.projet_npm(e), {U["x"]: x, U["y"]: y, U["a"]: a, U["j"]: j})
        attendu = ["npm/@jsr/j/-/1.0.0.tgz", "npm/s-y-2.0.0.tgz", "npm/vrai-1.0.0.tgz", "npm/x-1.0.0.tgz"]
        self.assertEqual((f.refus, sorted(c["chemin"] for c in f.fichiers)), ([], attendu))
        self.assertEqual((out / "deps/npm/s-y-2.0.0.tgz").read_bytes(), y)

    def test_yarn_inchange(self):
        import hashlib as h
        x = tgz("x")
        u = "https://registry.yarnpkg.com/x/-/x-1.0.0.tgz"
        src = self.d / "src"
        src.mkdir()
        (src / "package.json").write_text(json.dumps({"name": "p", "version": "1.0.0", "dependencies": {"x": "^1.0.0"}}))
        (src / "yarn.lock").write_text(f'# yarn lockfile v1\n\n\nx@^1.0.0:\n  version "1.0.0"\n  resolved "{u}#{h.sha1(x).hexdigest()}"\n  integrity {sri(x)}\n')
        f, _, _, _, _ = self.fermer(src, {u: x}, [{"type": "yarn"}])
        self.assertEqual((f.refus, [c["chemin"] for c in f.fichiers]), ([], ["npm/x/-/x-1.0.0.tgz"]))

    def test_collision(self):
        # deux paquets, un même nom à plat : tous deux refusés avant tout téléchargement, quel que soit l'ordre (pas de premier arrivé)
        ab, s = tgz("a-b"), tgz("@a/b")
        U = {"ab": "https://registry.npmjs.org/a-b/-/a-b-1.0.0.tgz", "s": "https://registry.npmjs.org/@a/b/-/b-1.0.0.tgz"}
        e = {"node_modules/a-b": {"version": "1.0.0", "resolved": U["ab"], "integrity": sri(ab)},
             "node_modules/@a/b": {"version": "1.0.0", "resolved": U["s"], "integrity": sri(s)}}
        raison = "nom à plat de Hermeto partagé : npm/a-b-1.0.0.tgz (@a/b 1.0.0, a-b 1.0.0)"
        for ordre in (e, dict(reversed(list(e.items())))):
            f, _, _, vus, out = self.fermer(self.projet_npm(ordre), {U["ab"]: ab, U["s"]: s})
            self.assertEqual(([x["raison"] for x in f.refus], f.fichiers, vus), ([raison, raison], [], []))


class Vendor(Base):
    M = "example.com/m"
    FS = {"a.go": b"package m\n", "b_test.go": b"package m\n", "go.mod": b"module example.com/m\n", "ign.go": b"//go:build ignore\n\npackage m\n",
          "LICENSE": b"MIT\n", "sub/c.go": b"package sub\n", "autre/d.go": b"package autre\n"}

    def projet(self, gosum=True):
        src = self.d / "src"
        shutil.rmtree(src, ignore_errors=True)
        (src / "vendor" / self.M / "sub").mkdir(parents=True)
        (src / "go.mod").write_text(f"module p\n\ngo 1.24\n\nrequire {self.M} v1.0.0\n")
        z = zip_go(self.M, "v1.0.0", self.FS)
        (src / "go.sum").write_text((f"{self.M} v1.0.0 h1:{F.h1_zip(z)}\n" if gosum else "") + f"{self.M} v1.0.0/go.mod h1:{F.h1_mod(self.FS['go.mod'])}\n")
        (src / "vendor/modules.txt").write_text(f"# {self.M} v1.0.0\n## explicit; go 1.24\n{self.M}\n{self.M}/sub\n")
        for c in ("a.go", "LICENSE", "sub/c.go"):
            (src / "vendor" / self.M / c).write_bytes(self.FS[c])
        return src, {f"https://proxy.golang.org/{self.M}/@v/v1.0.0.zip": z}

    def test_vendor(self):
        src, pages = self.projet()
        f, _, _, vus, out = self.fermer(src, pages, [{"type": "gomod"}])
        self.assertEqual((f.refus, f.fichiers), ([], []))
        self.assertEqual(json.loads((out / "fermeture.json").read_text())["vendor"], {".": {"modules": 1, "comparés": 1, "identiques": 3, "écarts": 0, "refusés": 0}})
        for faire, motif in ((lambda s: (s / "vendor" / self.M / "a.go").write_text("package m // changé\n"), "changé"),
                             (lambda s: (s / "vendor" / self.M / "z.go").write_text("package m\n"), "en trop"),
                             (lambda s: (s / "vendor" / self.M / "sub/c.go").unlink(), "absent"),
                             (lambda s: ((s / "vendor/evil.com").mkdir(), (s / "vendor/evil.com/x.go").write_text("package x\n")), "vendor/ de ."),
                             (lambda s: (s / "vendor/modules.txt").write_text(f"# {self.M} v1.0.0\n{self.M}\n# example.com/l => ../../dehors\nexample.com/l\n"), "hors des sources")):
            src, pages = self.projet()
            faire(src)
            f, _, _, _, _ = self.fermer(src, pages, [{"type": "gomod"}])
            self.assertTrue(f.refus, motif)
            self.assertIn(motif, f.refus[0]["raison"] + f.refus[0]["purl"], motif)
        src, pages = self.projet(gosum=False)
        f, _, _, _, _ = self.fermer(src, pages, [{"type": "gomod"}])
        self.assertIn("sans empreinte d'archive", f.refus[0]["raison"])
        src, pages = self.projet()
        pages = {k: zip_go(self.M, "v1.0.0", {**self.FS, "a.go": b"package m // autre\n"}) for k in pages}
        f, _, _, _, _ = self.fermer(src, pages, [{"type": "gomod"}])
        self.assertIn("h1 fausse", f.refus[0]["raison"])


if __name__ == "__main__":
    unittest.main(verbosity=1)
