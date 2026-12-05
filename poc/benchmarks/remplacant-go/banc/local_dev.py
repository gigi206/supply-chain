"""Entrées local de développement (cadrage-local-dev.md) : pour chaque gestionnaire, un verrou avec une entrée local déclarée de
développement (« lib ») et un témoin de registre déclaré de développement (« r »), puis closure read : propriétés de chacune.
Gestionnaires : pipfile (develop), composer (packages-dev), poetry-directory et poetry-file (groups = ["dev"]), npm
(« dev »: true), pnpm (devDependencies de l'importeur), yarn1 (devDependencies de package.json).
Puis le SBOM : pour pipfile, composer (chemin et metapackage), poetry-directory et poetry-file, un verrou qui ne porte que
l'entrée local de développement, closure fetch sous unshare -rn ; propriétés et portée du composant lib dans bom.json,
commentaire du paquet dans bom.spdx.json. Avec un dossier de référence (même script joué avec le binaire d'avant) :
closure.json identique (cmp), et bom.json et bom.spdx.json identiques une fois retirés supply-chain:dev et la portée du
composant lib, quelle qu'elle soit (seules différences admises).
Usage : python3 -I local_dev.py <binaire closure> <dossier de travail neuf> [dossier de référence]"""
import json
import os
import subprocess
import sys

B, W = sys.argv[1], sys.argv[2]
REF = sys.argv[3] if len(sys.argv) > 3 else None
if os.path.exists(W):
    sys.exit(f"ARRÊT : {W} existe déjà")
H64 = "a" * 64
SHA512 = "sha512-" + "A" * 86 + "=="


def projet(g, fichiers):
    d = os.path.join(W, g)
    for rel, texte in fichiers.items():
        f = os.path.join(d, rel)
        os.makedirs(os.path.dirname(f), exist_ok=True)
        with open(f, "w") as h:
            h.write(texte)
    os.makedirs(os.path.join(d, "lib"), exist_ok=True)
    return d


J = lambda x: json.dumps(x, indent=1) + "\n"  # noqa: E731
PJ_LIB = J({"name": "lib", "version": "1.0.0"})
CAS = {
    "pipfile": ("pipfile", {"Pipfile.lock": J({"_meta": {"pipfile-spec": 6}, "default": {}, "develop": {
        "lib": {"editable": True, "path": "lib"}, "r": {"version": "==1.0", "hashes": ["sha256:" + H64]}}})}),
    "composer": ("composer", {"composer.json": J({"name": "t/p"}), "composer.lock": J({"packages": [], "packages-dev": [
        {"name": "t/lib", "version": "1.0", "dist": {"type": "path", "url": "lib"}},
        {"name": "t/r", "version": "1.0", "dist": {"type": "zip", "url": "https://example.org/r.zip", "shasum": "b" * 40},
         "source": {"type": "git", "url": "https://example.org/r.git", "reference": "c" * 40}}]})}),
    "poetry-directory": ("poetry", {"pyproject.toml": '[tool.poetry]\nname = "p"\nversion = "1.0"\n', "poetry.lock":
        '[[package]]\nname = "lib"\nversion = "1.0"\ngroups = ["dev"]\nfiles = []\n\n[package.source]\ntype = "directory"\nurl = "lib"\n\n'
        '[[package]]\nname = "r"\nversion = "1.0"\ngroups = ["dev"]\nfiles = [{file = "r-1.0.tar.gz", hash = "sha256:' + H64 + '"}]\n\n'
        '[metadata]\nlock-version = "2.1"\n'}),
    "poetry-file": ("poetry", {"pyproject.toml": '[tool.poetry]\nname = "p"\nversion = "1.0"\n', "lib-1.0.tar.gz": "x\n", "poetry.lock":
        '[[package]]\nname = "lib"\nversion = "1.0"\ngroups = ["dev"]\nfiles = []\n\n[package.source]\ntype = "file"\nurl = "lib-1.0.tar.gz"\n\n'
        '[[package]]\nname = "r"\nversion = "1.0"\ngroups = ["dev"]\nfiles = [{file = "r-1.0.tar.gz", hash = "sha256:' + H64 + '"}]\n\n'
        '[metadata]\nlock-version = "2.1"\n'}),
    "npm": ("npm", {"package.json": J({"name": "p", "version": "1.0.0", "devDependencies": {"lib": "file:lib", "r": "1.0.0"}}),
                    "lib/package.json": PJ_LIB, "package-lock.json": J({
        "name": "p", "version": "1.0.0", "lockfileVersion": 3, "requires": True, "packages": {
            "": {"name": "p", "version": "1.0.0", "devDependencies": {"lib": "file:lib", "r": "1.0.0"}},
            "lib": {"name": "lib", "version": "1.0.0", "dev": True},
            "node_modules/lib": {"resolved": "lib", "link": True, "dev": True},
            "node_modules/r": {"version": "1.0.0", "resolved": "https://registry.npmjs.org/r/-/r-1.0.0.tgz", "integrity": SHA512, "dev": True}}})}),
    "pnpm": ("pnpm", {"package.json": J({"name": "p", "version": "1.0.0", "devDependencies": {"lib": "file:lib", "r": "1.0.0"}}),
                      "lib/package.json": PJ_LIB, "pnpm-lock.yaml":
        "lockfileVersion: '9.0'\n\nsettings:\n  autoInstallPeers: true\n  excludeLinksFromLockfile: false\n\n"
        "importers:\n\n  .:\n    devDependencies:\n      lib:\n        specifier: file:lib\n        version: file:lib\n"
        "      r:\n        specifier: 1.0.0\n        version: 1.0.0\n\n"
        "packages:\n\n  lib@file:lib:\n    resolution: {directory: lib, type: directory}\n\n"
        "  r@1.0.0:\n    resolution: {integrity: " + SHA512 + "}\n\n"
        "snapshots:\n\n  lib@file:lib: {}\n\n  r@1.0.0: {}\n"}),
    "yarn1": ("yarn", {"package.json": J({"name": "p", "version": "1.0.0", "devDependencies": {"lib": "link:lib", "r": "1.0.0"}}),
                       "lib/package.json": PJ_LIB, "yarn.lock":
        "# THIS IS AN AUTOGENERATED FILE. DO NOT EDIT THIS FILE DIRECTLY.\n# yarn lockfile v1\n\n\n"
        '"lib@link:lib":\n  version "0.0.0"\n  uid ""\n\n'
        'r@1.0.0:\n  version "1.0.0"\n  resolved "https://registry.yarnpkg.com/r/-/r-1.0.0.tgz#' + "d" * 40 + '"\n'
        '  integrity ' + SHA512 + '\n'}),
}
for g, (t, fichiers) in CAS.items():
    d = projet(g, fichiers)
    p = subprocess.run([B, "read", d, json.dumps([{"type": t}])], capture_output=True, text=True)
    try:
        sortie = json.loads(p.stdout)
    except ValueError:
        print(f"{g} : code {p.returncode}, sortie illisible ; {p.stderr.strip()[:200]}")
        continue
    for pk in sortie:
        if pk.get("kind") == "refusal":
            print(f"{g} : refus du lecteur : {pk['refusal']}")
        for e in pk.get("entries", []):
            print(f"{g} : {e['name']} source {e['source']} url {e.get('url')!r} props {e.get('props')}")


SEUL = {
    "pipfile": ("pipfile", {"Pipfile.lock": J({"_meta": {"pipfile-spec": 6}, "default": {}, "develop": {"lib": {"editable": True, "path": "lib"}}})}),
    "composer": ("composer", {"composer.json": J({"name": "t/p"}), "composer.lock": J({"packages": [], "packages-dev": [
        {"name": "t/lib", "version": "1.0", "dist": {"type": "path", "url": "lib"}}]})}),
    "composer-meta": ("composer", {"composer.json": J({"name": "t/p"}), "composer.lock": J({"packages": [], "packages-dev": [
        {"name": "t/lib", "version": "1.0", "type": "metapackage"}]})}),
    "poetry-directory": ("poetry", {"pyproject.toml": '[tool.poetry]\nname = "p"\nversion = "1.0"\n', "poetry.lock":
        '[[package]]\nname = "lib"\nversion = "1.0"\ngroups = ["dev"]\nfiles = []\n\n[package.source]\ntype = "directory"\nurl = "lib"\n\n'
        '[metadata]\nlock-version = "2.1"\n'}),
    "poetry-file": ("poetry", {"pyproject.toml": '[tool.poetry]\nname = "p"\nversion = "1.0"\n', "lib-1.0.tar.gz": "x\n", "poetry.lock":
        '[[package]]\nname = "lib"\nversion = "1.0"\ngroups = ["dev"]\nfiles = []\n\n[package.source]\ntype = "file"\nurl = "lib-1.0.tar.gz"\n\n'
        '[metadata]\nlock-version = "2.1"\n'}),
}
ENV = dict(os.environ, SOURCE_DATE_EPOCH="1764547200", GIT_AUTHOR_DATE="2026-12-01T00:00:00Z", GIT_COMMITTER_DATE="2026-12-01T00:00:00Z")


def sans_dev(nom, texte, lib):
    """Le document sans supply-chain:dev ni portée sur le composant (CycloneDX) ou le paquet (SPDX) de lib."""
    d = json.loads(texte)
    for c in d.get("components", []):
        if c.get("name") == lib:
            c["properties"] = [p for p in c.get("properties", []) if p["name"] != "supply-chain:dev"]
            c.pop("scope", None)
    for c in d.get("packages", []):
        if c.get("name") == lib and "comment" in c:
            n = [x for x in c["comment"].split("\n") if x != "supply-chain:dev=true" and not x.startswith("scope=")]
            if n:
                c["comment"] = "\n".join(n)
            else:
                c.pop("comment")
    return json.dumps(d, sort_keys=True)


for g, (t, fichiers) in SEUL.items():
    d = projet("seul-" + g, fichiers)
    src = os.path.join(d, "source")
    os.makedirs(src)
    for x in os.listdir(d):
        if x != "source":
            os.rename(os.path.join(d, x), os.path.join(src, x))
    for c in (["git", "init", "-q"], ["git", "add", "-A"], ["git", "-c", "user.name=banc", "-c", "user.email=banc@example.org", "commit", "-q", "-m", "p"],
              ["git", "remote", "add", "origin", "https://example.org/p.git"]):
        subprocess.run(c, cwd=src, env=ENV, check=True)
    out = os.path.join(d, "closure")
    p = subprocess.run(["unshare", "-rn", B, "fetch", src, out, json.dumps([{"type": t}])], capture_output=True, text=True, env=ENV)
    lib = "t/lib" if t == "composer" else "lib"
    try:
        bom = json.load(open(os.path.join(out, "bom.json")))
        spdx = json.load(open(os.path.join(out, "bom.spdx.json")))
    except OSError:
        print(f"seul {g} : fetch code {p.returncode}, pas de SBOM ; {p.stderr.strip()[:200]}")
        continue
    cs = [c for c in bom.get("components", []) if c.get("name") in (lib, "lib")]
    ps = [c for c in spdx.get("packages", []) if c.get("name") in (lib, "lib")]
    for c in cs:
        print(f"seul {g} : fetch code {p.returncode} ; CycloneDX {c['purl']} propriétés {[x['name'] for x in c.get('properties', [])]} portée {c.get('scope')!r}")
    for c in ps:
        print(f"seul {g} : SPDX {c['name']} commentaire {c.get('comment', '')!r}")
    if REF:
        r = os.path.join(REF, "seul-" + g, "closure")
        egal = open(os.path.join(out, "closure.json"), "rb").read() == open(os.path.join(r, "closure.json"), "rb").read()
        print(f"seul {g} : closure.json {'identique' if egal else 'DIFFÉRENT'} à la référence")
        for f in ("bom.json", "bom.spdx.json"):
            a = sans_dev(f, open(os.path.join(out, f)).read(), cs[0]["name"] if cs else lib)
            b = sans_dev(f, open(os.path.join(r, f)).read(), cs[0]["name"] if cs else lib)
            print(f"seul {g} : {f} {'identique' if a == b else 'DIFFÉRENT'} à la référence, supply-chain:dev et portée de lib retirés")
