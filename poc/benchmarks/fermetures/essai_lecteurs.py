"""Un cas par refus des lecteurs : un projet minimal juste, puis une faute, et le message attendu. Le projet juste doit passer.

Usage : essai_lecteurs.py
"""
import json
import pathlib
import shutil
import tempfile
import unittest

import fermer as F
import syft_source as S
import verrous
from verrous import au_dela
from verrous import commun as X
from verrous import yaml_strict

REFUS = (X.Refus, yaml_strict.Illisible)
SRI = "sha512-" + "A" * 86 + "=="
H64, H40 = "a" * 64, "b" * 40
J = json.dumps


def npm(p=None, pj=None, v=3, **k):
    d = {"name": "p", "version": "1.0.0", "lockfileVersion": v, "packages": {"": {"name": "p", "version": "1.0.0"}, **(p or {})}, **k}
    return {"package.json": J(pj or {"name": "p", "version": "1.0.0"}), "package-lock.json": J(d)}


def n(**k):
    return {"node_modules/x": {"version": "1.0.0", "resolved": "https://registry.npmjs.org/x/-/x-1.0.0.tgz", "integrity": SRI, **k}}


Y1 = '# yarn lockfile v1\n\n\nx@^1.0.0:\n  version "1.0.0"\n  resolved "https://registry.yarnpkg.com/x/-/x-1.0.0.tgz#' + H40 + f'"\n  integrity {SRI}\n  dependencies:\n    y "^1.0.0"\n\ny@^1.0.0:\n  version "1.0.0"\n  resolved "https://registry.yarnpkg.com/y/-/y-1.0.0.tgz#{H40}"\n'
PJ1 = J({"name": "p", "version": "1.0.0", "dependencies": {"x": "^1.0.0"}})


def y1(t=Y1, pj=PJ1):
    return {"package.json": pj, "yarn.lock": t}


Y2 = ('__metadata:\n  version: 8\n  cacheKey: 10\n\n"p@workspace:.":\n  version: 0.0.0-use.local\n  resolution: "p@workspace:."\n  dependencies:\n    x: "npm:^1.0.0"\n  languageName: unknown\n  linkType: soft\n\n'
      '"x@npm:^1.0.0":\n  version: 1.0.0\n  resolution: "x@npm:1.0.0"\n  checksum: 10/' + "c" * 128 + '\n  languageName: node\n  linkType: hard\n')


def y2(t=Y2, pj=PJ1, rc=None):
    return {"package.json": pj, "yarn.lock": t, **({".yarnrc.yml": rc} if rc else {})}


P9 = ("lockfileVersion: '9.0'\n\nimporters:\n\n  .:\n    dependencies:\n      x:\n        specifier: ^1.0.0\n        version: 1.0.0\n\npackages:\n\n  x@1.0.0:\n    resolution: {integrity: " + SRI + "}\n\nsnapshots:\n\n  x@1.0.0: {}\n")


def p9(t=P9, pj=PJ1):
    return {"package.json": pj, "pnpm-lock.yaml": t}


UV = f'version = 1\n[[package]]\nname = "x"\nversion = "1.0"\nsource = {{ registry = "https://pypi.org/simple" }}\nsdist = {{ url = "https://files.pythonhosted.org/x-1.0.tar.gz", hash = "sha256:{H64}" }}\n'
GEM = "GEM\n  remote: https://rubygems.org/\n  specs:\n    x (1.0.0)\n      y (>= 1)\n    y (1.0.0)\n\nPLATFORMS\n  ruby\n\nDEPENDENCIES\n  x\n\nCHECKSUMS\n  x (1.0.0) sha256=" + H64 + "\n  y (1.0.0)\n\nBUNDLED WITH\n   2.6.0\n"
CARGO = f'version = 4\n[[package]]\nname = "x"\nversion = "1.0.0"\nsource = "registry+https://github.com/rust-lang/crates.io-index"\nchecksum = "{H64}"\n'
GOMOD, GOSUM = "module m\n\ngo 1.24\n\nrequire (\n\ta.b/c v1.0.0\n)\n", f"a.b/c v1.0.0 h1:{'A' * 43}=\na.b/c v1.0.0/go.mod h1:{'B' * 43}=\n"


def mvn(dep=None, **k):
    d = {"groupId": "g", "artifactId": "a", "version": "1", "resolved": "https://repo1.maven.org/maven2/g/a/1/a-1.jar", "checksumAlgorithm": "SHA-256", "checksum": H64}
    return {"lockfile.json": J({"lockFileVersion": 1, "dependencies": [{**d, **(dep or {})}], **k})}


def art(**k):
    d = {"download_url": "https://github.com/x/y.tgz", "checksum": f"sha256:{H64}", **k}
    return {"artifacts.lock.yaml": 'metadata:\n  version: "1.0"\nartifacts:\n  - ' + "\n    ".join(f'{a}: "{b}"' for a, b in d.items()) + "\n"}


def comp(p=None, **k):
    d = {"name": "a/b", "version": "1.0", "source": {"type": "git", "url": "https://github.com/a/b.git", "reference": H40}, "dist": {"type": "zip", "url": "https://api.github.com/x", "shasum": ""}}
    return {"composer.lock": J({"packages": [{**d, **(p or {})}], "packages-dev": [], **k})}


CONAN = {"version": "0.5", "requires": ["zlib/1.3.1#" + "a" * 32 + "%1708593606.497"], "build_requires": [], "python_requires": []}
POETRY = f'[[package]]\nname = "x"\nversion = "1.0"\nfiles = [{{file = "x.tar.gz", hash = "sha256:{H64}"}}]\n[metadata]\nlock-version = "2.1"\n'
GRADLE = f'<?xml version="1.0"?>\n<verification-metadata xmlns="https://schema.gradle.org/dependency-verification"><components><component group="g" name="n" version="1"><artifact name="n-1.jar"><sha256 value="{H64}"/></artifact></component></components></verification-metadata>\n'
NUGET = {"version": 1, "dependencies": {"net8.0": {"X": {"type": "Direct", "resolved": "1.0.0", "contentHash": "A" * 86 + "=="}}}}

JUSTES = [("npm", npm(n())), ("yarn", y1()), ("yarn", y2()), ("pnpm", p9()), ("pnpm", {**p9(P9.replace("importers:", "catalogs:\n  default:\n    x:\n      specifier: ^1.0.0\n      version: 1.0.0\n\nimporters:", 1)), "pnpm-workspace.yaml": "catalog:\n  x: ^1.0.0 # suivi\n"}), ("pip", {"requirements.txt": f"x==1.0 --hash=sha256:{H64}\n"}), ("uv", {"uv.lock": UV}), ("bundler", {"Gemfile": "", "Gemfile.lock": GEM}),
          ("cargo", {"Cargo.lock": CARGO}), ("gomod", {"go.mod": GOMOD, "go.sum": GOSUM}), ("maven", mvn()), ("generic", art()), ("composer", comp()), ("conan", {"conan.lock": J(CONAN)}),
          ("meson", {"subprojects/x.wrap": f"[wrap-file]\nsource_url = https://github.com/x.tar.gz\nsource_filename = x.tar.gz\nsource_hash = {H64}\n"}), ("poetry", {"poetry.lock": POETRY}),
          ("pipfile", {"Pipfile.lock": J({"_meta": {"pipfile-spec": 6}, "default": {"x": {"version": "==1.0", "hashes": [f"sha256:{H64}"]}}})}), ("gradle", {"gradle/verification-metadata.xml": GRADLE}),
          ("nuget", {"packages.lock.json": J(NUGET)})]

# (type, fichiers, options, message attendu)
FAUTES = [
    # commun
    ("npm", npm(n(version=1)), {}, "version illisible"),
    ("npm", npm(n(integrity="sha512-" + "A" * 85 + "é")), {}, "SRI illisible"),
    ("npm", npm(n(integrity="sha512-" + "A" * 85)), {}, "SRI illisible"),
    ("npm", npm(n(integrity=SRI + " sha512-" + "B" * 86 + "==")), {}, "deux empreintes|empreinte illisible"),
    ("npm", {**npm(), "package-lock.json": b"\xff\xfe"}, {}, "non UTF-8"),
    ("npm", {**npm(), "package-lock.json": "{"}, {}, "JSON illisible"),
    ("npm", {**npm(), "package-lock.json": "[]"}, {}, "dictionnaire attendu"),
    ("npm", npm({"node_modules/x": "pas un dict"}), {}, "dictionnaire attendu"),
    # npm
    ("npm", npm(n(resolved=3)), {}, "resolved illisible"),
    ("npm", npm({"node_modules/a b": n()["node_modules/x"]}), {}, "nom npm illisible"),
    ("npm", npm({"interne": {"version": "1.0.0"}}), {}, "sans package.json"),
    ("npm", npm({"node_modules/x": {"version": "1.0.0", "integrity": SRI}}), {}, "sans adresse"),
    # yarn 1
    ("yarn", y1(Y1.replace("# yarn lockfile v1", "# autre")), {}, "en-tête v1"),
    ("yarn", y1(Y1.replace('version "1.0.0"', 'version 1 0', 1)), {}, "yarn.lock : '1 0'"),
    ("yarn", y1(Y1.replace("x@^1.0.0:", "x@^1.0.0", 1)), {}, "yarn.lock ligne"),
    ("yarn", y1(Y1.replace("\n\n\nx@^1.0.0:", "\n\n  version \"1\"\nx@^1.0.0:", 1)), {}, "yarn.lock ligne"),
    ("yarn", y1(Y1.replace("  dependencies:\n", "  dependencies\n", 1)), {}, "yarn.lock ligne"),
    ("yarn", y1(Y1.replace('  version "1.0.0"\n', '  version "1.0.0"\n  version "2.0.0"\n', 1)), {}, "champ en double"),
    ("yarn", y1(Y1.replace("  dependencies:\n    y", "    y", 1)), {}, "yarn.lock ligne"),
    ("yarn", y1(pj=J({"name": "p", "workspaces": ["../x"], "dependencies": {"x": "^1.0.0"}})), {}, "espace de travail non prévu"),
    ("yarn", y1(Y1.replace("y@^1.0.0:", "y@^1.0.0, x@^1.0.0:")), {}, "descripteur en double"),
    ("yarn", y1(Y1.replace('y@^1.0.0:\n  version "1.0.0"\n', "y@^1.0.0:\n")), {}, "entrée non prévue"),
    ("yarn", y1(Y1.replace("y@^1.0.0:", "y@^1.0.0, z@^1.0.0:")), {}, "entrée non prévue"),
    ("yarn", y1(pj=J({"name": "p", "dependencies": {"x": "^2.0.0"}})), {}, "ne suit pas"),
    # yarn 2
    ("yarn", y2(Y2.replace("version: 8", "version: 3")), {}, "non prévue"),
    ("yarn", y2(Y2.replace('"x@npm:^1.0.0":', '"x@npm:^1.0.0, x@npm:^1.0.0":')), {}, "descripteur en double"),
    ("yarn", y2(pj=J({"name": "p", "dependencies": {"x": "^1.0.0", "z": "^1.0.0"}})), {}, "ne suit pas"),
    ("yarn", y2(pj=J({"name": "p", "dependencies": {"x": "^2.0.0"}})), {}, "ne suit pas"),
    ("yarn", y2(), {"workspaces": ["inconnu"]}, "espace de travail inconnu"),
    ("yarn", y2(Y2.replace('  version: 1.0.0\n  resolution: "x@npm', '  resolution: "x@npm')), {}, "entrée non prévue"),
    ("yarn", y2(Y2.replace('"x@npm:1.0.0"', '"x@npm:2.0.0"')), {}, "résolution non prévue"),
    ("yarn", y2(Y2.replace('"x@npm:1.0.0"', '"x@exec:./x.js"')), {}, "protocole non prévu"),
    ("yarn", y2(Y2.replace("10/" + "c" * 128, "10/abc")), {}, "checksum illisible"),
    ("yarn", y2(rc="lockfileFilename: autre.lock\n"), {}, "autre verrou"),
    # pnpm
    ("pnpm", p9(P9.replace("  x@1.0.0:\n    res", "  x:\n    res")), {}, "clé"),
    ("pnpm", p9(P9.replace("'9.0'", "'6.0'")), {}, "non prévue"),
    ("pnpm", p9(pj=J({"name": "p", "dependencies": {"x": "^2.0.0"}})), {}, "ne suit pas"),
    ("pnpm", p9(P9.replace("{integrity:", "{inconnu: x, integrity:")), {}, "résolution non prévue"),
    ("pnpm", p9(P9.replace("{integrity:", "{type: binary, integrity:")), {}, "résolution non prévue"),
    ("pnpm", p9(P9.replace("  x@1.0.0:\n    res", "  x@latest:\n    res")), {}, "version 'latest'"),
    ("pnpm", {**p9(P9.replace("importers:", "catalogs:\n  default:\n    x:\n      specifier: ^1.0.0\n      version: 1.0.0\n\nimporters:", 1)), "pnpm-workspace.yaml": "catalog:\n  x: ^2.0.0\n"}, {}, "catalogue default, x"),
    # Python
    ("pip", {"requirements.txt": "x==1.0 \\"}, {}, "continuation"),
    ("pip", {"requirements.txt": f"git+https://github.com/a/b@{H40}\n"}, {}, "git sans nom"),
    ("pip", {"requirements.txt": "https://github.com/a/b.zip\n"}, {}, "URL sans nom"),
    ("pip", {"requirements.txt": f"x @ https://github.com/a/b.zip --hash=sha256:{H64} --hash=sha256:{'c' * 64}\n"}, {}, "plusieurs empreintes"),
    ("uv", {"uv.lock": UV.replace("version = 1\n", "version = 2\n", 1)}, {}, "non prévue"),
    ("uv", {"uv.lock": "version = \n"}, {}, "TOML illisible"),
    ("uv", {"uv.lock": UV.replace("registry =", "autre =")}, {}, "source non prévue"),
    ("uv", {"uv.lock": UV.replace("registry =", 'git = "x", registry =')}, {}, "source non prévue"),
    ("uv", {"uv.lock": UV[:UV.index("sdist")]}, {}, "sans fichier"),
    ("uv", {"uv.lock": UV.replace('registry = "https://pypi.org/simple"', 'git = "https://github.com/a/b?tag=1"')}, {}, "git sans commit"),
    # Ruby
    ("bundler", {"Gemfile": "", "Gemfile.lock": "  remote: x\n"}, {}, "Gemfile.lock ligne"),
    ("bundler", {"Gemfile": "", "Gemfile.lock": GEM.replace("  y (1.0.0)\n\nBUNDLED", "  y 1.0.0\n\nBUNDLED")}, {}, "somme illisible"),
    ("bundler", {"Gemfile": "", "Gemfile.lock": GEM.replace("PLATFORMS", "PLUGIN SOURCE")}, {}, "section non prévue"),
    ("bundler", {"Gemfile": "", "Gemfile.lock": GEM.replace("    y (1.0.0)\n\nPLAT", "    y\n\nPLAT")}, {}, "Gemfile.lock : "),
    ("bundler", {"Gemfile": "", "Gemfile.lock": GEM.replace("    y (1.0.0)\n\nPLAT", "   y (1.0.0)\n\nPLAT")}, {}, "Gemfile.lock : "),
    ("bundler", {"Gemfile": "", "Gemfile.lock": GEM.replace("sha256=" + H64, "sha256=zz")}, {}, "empreinte illisible"),
    # Rust
    ("cargo", {"Cargo.lock": CARGO.replace("version = 4", "version = 9")}, {}, "non prévue"),
    ("cargo", {"Cargo.lock": CARGO.replace("crates.io-index", "autre-index")}, {}, "source non prévue"),
    ("cargo", {"Cargo.lock": CARGO.replace("registry+https://github.com/rust-lang/crates.io-index", "git+https://github.com/a/b?tag=1")}, {}, "git sans commit"),
    # Go
    ("gomod", {"go.mod": GOMOD, "go.sum": GOSUM + "faux\n"}, {}, "go.sum ligne"),
    ("gomod", {"go.mod": GOMOD + "replace a.b/c => ./x y z\n", "go.sum": GOSUM}, {}, "go.mod ligne"),
    ("gomod", {"go.mod": GOMOD + "inconnu x\n", "go.sum": GOSUM}, {}, "go.mod ligne"),
    ("gomod", {"go.mod": GOMOD + "replace a.b/c => ./x\n", "go.sum": GOSUM}, {}, "sans go.mod"),
    ("gomod", {"go.mod": GOMOD + "replace a.b/c => ../x\n", "go.sum": GOSUM}, {}, "hors des sources"),
    ("gomod", {"go.mod": GOMOD, "go.sum": GOSUM, "vendor/x": ""}, {}, "sans modules.txt"),
    ("gomod", {"go.mod": GOMOD, "go.sum": GOSUM, "vendor/modules.txt": "# a.b/c v2.0.0\n## explicit\n"}, {}, "ne suit pas go.mod"),
    # Java
    ("maven", mvn(lockFileVersion=9), {}, "non prévue"),
    ("maven", mvn({"version": None}), {}, "illisible"),
    ("maven", mvn({"resolved": "http://repo1.maven.org/x.jar"}), {}, "sans adresse https"),
    ("maven", mvn({"children": [{"groupId": "g", "artifactId": "a", "version": "1", "resolved": "https://repo1.maven.org/maven2/g/a/1/a-1.jar", "checksumAlgorithm": "SHA-256", "checksum": "f" * 64}]}), {}, "deux empreintes"),
    # fichiers divers
    ("generic", {"artifacts.lock.yaml": 'metadata:\n  version: "9"\n'}, {}, "version non prévue"),
    ("generic", art(download_url="file:///etc/passwd"), {}, "adresse non prévue"),
    ("generic", art(filename="../x"), {}, "nom de fichier non prévu"),
    ("generic", art(type="inconnu"), {}, "type non prévu"),
    ("generic", art(checksum="md5:" + "a" * 31), {}, "empreinte illisible"),
    # PHP
    ("composer", {"composer.lock": "{}"}, {}, "forme non prévue"),
    ("composer", comp({"name": "A B"}), {}, "composer.lock : paquet"),
    ("composer", comp({"source": None, "dist": None}), {}, "sans source"),
    ("composer", comp({"source": {"type": "git", "url": "x", "reference": "main"}}), {}, "commit illisible"),
    # C, C++
    ("conan", {"conan.lock": J({**CONAN, "version": "0.4"})}, {}, "non prévue"),
    ("conan", {"conan.lock": J({**CONAN, "inconnu": 1})}, {}, "champs non prévus"),
    ("conan", {"conan.lock": J({**CONAN, "requires": ["zlib"]})}, {}, "conan.lock : 'zlib'"),
    ("meson", {"subprojects/x.wrap": "[wrap-file]\nsource_url=a\nsource_url=b\n"}, {}, "x.wrap"),
    ("meson", {"subprojects/x.wrap": "[wrap-hg]\nurl=a\n"}, {}, "wrap non prévu"),
    # autres
    ("poetry", {"poetry.lock": POETRY.replace('"2.1"', '"3.0"')}, {}, "non prévue"),
    ("poetry", {"poetry.lock": POETRY.replace("[metadata]", '[package.source]\ntype = "inconnu"\n[metadata]')}, {}, "source non prévue"),
    ("pipfile", {"Pipfile.lock": "{}"}, {}, "forme non prévue"),
    ("pipfile", {"Pipfile.lock": J({"_meta": {"pipfile-spec": 6}, "default": {"x": {"version": ">=1.0"}}})}, {}, "Pipfile.lock : x"),
    ("gradle", {"gradle/verification-metadata.xml": '<!DOCTYPE x [<!ENTITY a "b">]>' + GRADLE}, {}, "DTD refusée"),
    ("gradle", {"gradle/verification-metadata.xml": GRADLE[:-30]}, {}, "verification-metadata.xml : "),
    ("nuget", {"packages.lock.json": J({**NUGET, "version": 9})}, {}, "non prévue"),
]
LECTEURS = {**verrous.LECTEURS, **au_dela.LECTEURS}


class Cas(unittest.TestCase):
    def setUp(self):
        S.CACHE.mkdir(parents=True, exist_ok=True)
        self.d = pathlib.Path(tempfile.mkdtemp(dir=S.CACHE))
        self.addCleanup(shutil.rmtree, self.d)

    def lire(self, genre, fichiers, options):
        src = self.d / "src"
        shutil.rmtree(src, ignore_errors=True)
        src.mkdir()
        for f, t in fichiers.items():
            p = src / f
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_bytes(t if isinstance(t, bytes) else t.encode())
        return LECTEURS[genre](src, ".", options)

    def test_justes(self):
        for genre, fichiers in JUSTES:
            with self.subTest(genre):
                self.assertTrue(self.lire(genre, fichiers, {}))

    def test_fautes(self):
        for genre, fichiers, options, message in FAUTES:
            with self.subTest(f"{genre} : {message}"):
                with self.assertRaisesRegex(REFUS, message):
                    self.lire(genre, fichiers, options)

    def test_sortie_non_vide(self):
        (self.d / "src").mkdir()
        (self.d / "sortie").mkdir()
        (self.d / "sortie/x").write_text("")
        with self.assertRaisesRegex(X.Refus, "sortie non vide"):
            F.fermer(self.d / "src", self.d / "sortie", [])

    def test_archives_cachees(self):
        p = self.d / "x-1.0.tar.gz"
        p.write_bytes(b"pas une archive")
        with self.assertRaisesRegex(X.Refus, "x-1.0.tar.gz"):
            F.locks_dans(p)

    def test_index_pypi(self):
        e = X.entree("pypi", "x", "1.0", "registre", url="https://index.example/simple", hashes={"sha256": H64})
        with self.assertRaisesRegex(X.Refus, "index non prévu"):
            F.fichiers_pypi([e], False)
        vrai = F.get
        F.get = lambda u, a=None: J({"files": [{"filename": "x-1.0.tar.gz", "url": "https://files.pythonhosted.org/x-1.0.tar.gz", "hashes": {"sha256": "c" * 64}}]}).encode()
        self.addCleanup(setattr, F, "get", vrai)
        with self.assertRaisesRegex(X.Refus, "aucun fichier de l'index"):
            F.fichiers_pypi([{**e, "url": None}], False)

    def test_go_mod(self):
        src = self.d / "src"
        src.mkdir()
        (src / "go.mod").write_text(GOMOD)
        (src / "go.sum").write_text(GOSUM)
        vrai = F.get
        F.get = lambda u, a=None: b"module a.b/c\n"
        self.addCleanup(setattr, F, "get", vrai)
        f = F.Fermeture(self.d / "s", {}, False)
        with self.assertRaisesRegex(X.Refus, "empreinte fausse"):
            F.mods_go(f, src, [{"type": "gomod", "path": "."}])

    def test_taille_et_erreurs(self):
        import urllib.error
        import urllib.request

        class O:
            def __init__(self, r):
                self.r = r

            def open(self, req, timeout=None):
                if isinstance(self.r, Exception):
                    raise self.r
                import io
                x = io.BytesIO(self.r)
                return x
        vrai, taille = urllib.request.build_opener, F.TAILLE
        self.addCleanup(setattr, urllib.request, "build_opener", vrai)
        self.addCleanup(setattr, F, "TAILLE", taille)
        u = "https://github.com/x"
        for r, m in ((urllib.error.HTTPError(u, 404, "", {}, None), "404"), (urllib.error.URLError("panne"), "panne")):
            urllib.request.build_opener = lambda *h, r=r: O(r)
            with self.assertRaisesRegex(X.Refus, m):
                F.get(u)
        F.TAILLE = 3
        urllib.request.build_opener = lambda *h: O(b"1234")
        with self.assertRaisesRegex(X.Refus, "trop gros"):
            F.get(u)

    def test_yarn2(self):
        # le .tgz est contrôlé par l'empreinte du registre ; celle du verrou (zip de yarn) n'est pas prise pour celle du .tgz
        import base64
        import hashlib
        src = self.d / "src"
        src.mkdir()
        b = b"archive"
        bonne = "sha512-" + base64.b64encode(hashlib.sha512(b).digest()).decode()
        vrai = F.get
        self.addCleanup(setattr, F, "get", vrai)
        for k, (t, integrity, refus) in enumerate(((Y2, bonne, None), (Y2, SRI, "fausse"), (Y2.replace("  checksum: 10/" + "c" * 128 + "\n", "  conditions: os=linux\n"), bonne, "conditions"),
                                                  (Y2.replace('"x@npm:^1.0.0"', '"x@https://github.com/x.tgz"').replace('"x@npm:1.0.0"', '"x@https://github.com/x.tgz"').replace('x: "npm:^1.0.0"', 'x: "https://github.com/x.tgz"'), bonne, "par URL"))):
            pj = J({"name": "p", "dependencies": {"x": "https://github.com/x.tgz" if k == 3 else "^1.0.0"}})
            for f, c in y2(t, pj).items():
                (src / f).write_text(c)
            F.get = lambda u, a=None, i=integrity: b if u.endswith(".tgz") else J({"dist": {"integrity": i}}).encode()
            f, faits, bom = F.fermer(src, self.d / f"s{k}", [{"type": "yarn", "path": "."}])
            bom["components"] = [c for c in bom["components"] if c["name"] != "p"]
            if refus:
                self.assertIn(refus, f.refus[0]["raison"])
                # SBOM complet : le refusé y est, sans hashes ; la valeur du verrou (zip de yarn) dite comme telle
                c, = bom["components"]
                self.assertNotIn("hashes", c)
                self.assertIn(refus, {x["name"]: x["value"] for x in c["properties"]}["supply-chain:non-ferme"])
            else:
                self.assertFalse(f.refus)
                self.assertEqual(bom["components"][0]["hashes"], [{"alg": "SHA-256", "content": hashlib.sha256(b).hexdigest()}])

    def test_pypi_sans_adresse(self):
        f = F.Fermeture(self.d / "s", {}, False)
        with self.assertRaisesRegex(X.Refus, "sans adresse"):
            f.pypi(X.entree("pypi", "x", "1.0", "registre", hashes={"sha256": H64}))

    def test_git_absent(self):
        # dépôt local à la place d'un hôte : commit inattendu ou absent
        import subprocess
        d = self.d / "depot"
        d.mkdir()
        env = {"PATH": "/usr/bin:/bin", "HOME": str(self.d), "GIT_CONFIG_GLOBAL": "/dev/null", **{f"GIT_{q}_{k}": "x@x.invalid" for q in ("AUTHOR", "COMMITTER") for k in ("NAME", "EMAIL")}}
        for a in (["init", "-q"], ["commit", "-q", "--allow-empty", "-m", "x"], ["config", "uploadpack.allowAnySHA1InWant", "true"]):
            subprocess.run(["/usr/bin/git", "-C", str(d), *a], env=env, check=True)
        h = subprocess.run(["/usr/bin/git", "-C", str(d), "rev-parse", "HEAD"], env=env, check=True, capture_output=True, text=True).stdout.strip()
        f = F.Fermeture(self.d / "s", {}, False)
        e = X.entree("npm", "x", "1.0.0", "git", commit=H40, depot="https://github.com/a/b.git")
        vrai = subprocess.run

        def local(cmd, **k):
            # GIT_ALLOW_PROTOCOL=https interdit file:// : levé pour ce seul essai
            if "env" in k:
                k["env"] = {**k["env"], "GIT_ALLOW_PROTOCOL": "file"}
            return vrai([d.as_uri() if x == "https://github.com/a/b.git" else x for x in cmd], **k)
        F.subprocess.run = local
        self.addCleanup(setattr, F.subprocess, "run", vrai)
        with self.assertRaisesRegex(X.Refus, "git fetch"):
            f._git(e, "https://github.com/a/b.git")
        bon = {**e, "commit": h}
        self.assertTrue(f._git(bon, "https://github.com/a/b.git")["sha256"])

        def autre(cmd, **k):
            r = local(cmd, **k)
            if "rev-parse" in cmd:
                r.stdout = b"0" * 40 + b"\n"
            return r
        F.subprocess.run = autre
        f = F.Fermeture(self.d / "s2", {}, False)
        with self.assertRaisesRegex(X.Refus, "commit inattendu"):
            f._git(bon, "https://github.com/a/b.git")

    def test_sbom_un_composant_par_fichier(self):
        # un gem par plateforme, une archive Python par fichier, un paquet interne au nom d'un paquet public : jamais confondus
        es = [X.entree("gem", "x", "1.0", "registre", url="https://rubygems.org/downloads/x-1.0.gem", hashes={"sha256": H64}),
              X.entree("gem", "x", "1.0", "registre", url="https://rubygems.org/downloads/x-1.0-x86_64-linux.gem", hashes={"sha256": "c" * 64}),
              X.entree("pypi", "y", "1.0", "registre", url="https://files.pythonhosted.org/y-1.0.tar.gz", hashes={"sha256": H64}),
              X.entree("pypi", "y", "1.0", "registre", url="https://files.pythonhosted.org/y-1.0-py3-none-any.whl", hashes={"sha256": "c" * 64}),
              X.entree("npm", "z", "1.0.0", "registre", url="https://registry.npmjs.org/z/-/z-1.0.0.tgz", hashes={"sha512": "d" * 128}),
              X.entree("npm", "z", "1.0.0", "local", url="packages/z")]
        b = F.sbom(es, "p")
        self.assertEqual(len(b["components"]), 6)
        self.assertEqual(len({c["purl"] for c in b["components"]}), 6)
        for c in b["components"]:
            self.assertLessEqual(len(c.get("hashes", [])), 1)
        self.assertEqual([c["purl"] for c in b["components"] if {"name": "supply-chain:interne", "value": "true"} in c.get("properties", [])], ["pkg:npm/z@1.0.0?file_name=z"])
        self.assertIn("pkg:gem/x@1.0?platform=x86_64-linux", [c["purl"] for c in b["components"]])

    def test_proposer_sans_registre(self):
        src = self.d / "src"
        src.mkdir()
        (src / "go.mod").write_text(GOMOD)
        (src / "Cargo.lock").write_text(CARGO.replace(f'checksum = "{H64}"\n', ""))
        c, refus = F.proposer(src, [{"type": "cargo", "path": "."}])
        self.assertEqual(c, {})
        self.assertIn("pas de registre", refus[0]["raison"])

    def test_marqueurs_de_document(self):
        """« --- » ou « ... » en colonne 0, suivi d'un blanc ou de la fin : marqueur de document, refusé (sauf « --- » nu en ligne 1)."""
        for t in ("--- :\n", "--- {a: b}\n", "--- a: b\n", "---\t:\n", "... :\n", "... {a: b}\n", "--- :\r\n", "a: 1\n--- :\n", "a: 1\n... x: y\n",
                  "a: |\n  x\n--- : y\n"):
            with self.assertRaisesRegex(yaml_strict.Illisible, "marqueur de document", msg=repr(t)):
                yaml_strict.lire(t)
        for t, v in (("---\na: 1\n", {"a": "1"}), ("--- \r\na: 1\n", {"a": "1"}), ("---: x\n", {"---": "x"}), ("...: x\n", {"...": "x"}),
                     ("a:\n  --- : x\n", {"a": {"---": "x"}})):
            self.assertEqual(yaml_strict.lire(t), v, repr(t))


if __name__ == "__main__":
    unittest.main(verbosity=1)
