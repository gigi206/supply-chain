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
    """pages : {url: octets | ("redir", url)}. Les redirections passent par le vrai gestionnaire de fermer."""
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
        self.assertTrue(internes and all("hashes" not in c for c in internes))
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
        f, _, _, vus, out = self.fermer(self.projet_npm(e), {u: ("redir", "https://evil.example/x.tgz"), "https://evil.example/x.tgz": b})
        self.assertEqual(len(f.refus), 1)
        self.assertNotIn("https://evil.example/x.tgz", vus)
        self.assertEqual(list(out.rglob("*.tgz")), [])
        f, _, _, vus, _ = self.fermer(self.projet_npm(e), {u: ("redir", "http://registry.npmjs.org/x.tgz"), "http://registry.npmjs.org/x.tgz": b})
        self.assertEqual(len(f.refus), 1)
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

    def test_fausse(self):
        f, _, bom, _, out = self.un(sri(tgz()), tgz("x", "6.6.6"))
        self.assertEqual(len(f.refus), 1)
        self.assertIn("fausse", f.refus[0]["raison"])
        self.assertEqual(list(out.rglob("*.tgz*")), [])
        self.assertEqual(bom["components"], [])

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


if __name__ == "__main__":
    unittest.main(verbosity=1)
