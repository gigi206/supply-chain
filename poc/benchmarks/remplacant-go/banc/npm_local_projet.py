"""Dispositif du banc : modèle « local » de npm_local.sh (cadrage-npm-binaire.md, NB-LOC), à partir de npm_canaris_projet.py.
Écrit <W>/locales/{canari-git-1.0.0.tgz,canari-https-1.0.0.tgz} et <W>/modeles/local : entrées git et https en file://, spec
vidée (""), integrity retirée pour git, comme la réécriture de Hermeto pour la construction (resolver.py:163-226).
Usage : python3 -I npm_local_projet.py <W>
"""
import base64, hashlib, io, json, pathlib, sys, tarfile

W = pathlib.Path(sys.argv[1]).resolve()
C = W / "canaris"
L = W / "locales"; L.mkdir(parents=True)


def tgz(f, fichiers):
    b = io.BytesIO()
    with tarfile.open(fileobj=b, mode="w:gz") as t:
        for n, contenu in fichiers.items():
            d = contenu.encode()
            i = tarfile.TarInfo("package/" + n); i.size = len(d); i.mode = 0o644; i.mtime = 0
            t.addfile(i, io.BytesIO(d))
    f.write_bytes(b.getvalue())
    return "sha512-" + base64.b64encode(hashlib.sha512(b.getvalue()).digest()).decode()


pj = lambda d: json.dumps(d, indent=2) + "\n"
tgz(L / "canari-git-1.0.0.tgz", {"package.json": (W / "git" / "travail" / "package.json").read_text()})
i_https = tgz(L / "canari-https-1.0.0.tgz", {"package.json": pj({"name": "canari-https", "version": "1.0.0",
                                                                   "scripts": {"preinstall": f"touch {C / 'https-preinstall'}"}})})
dep = json.loads((W / "modeles" / "scripts" / "package-lock.json").read_text())["packages"]["node_modules/canari-dep"]
deps = {"canari-dep": "1.0.0", "canari-git": "", "canari-https": ""}
m = W / "modeles" / "local"; m.mkdir(parents=True)
(m / "package.json").write_text(pj({"name": "projet-local", "version": "1.0.0", "private": True, "dependencies": deps}))
(m / "package-lock.json").write_text(pj({"name": "projet-local", "version": "1.0.0", "lockfileVersion": 3, "requires": True, "packages": {
    "": {"name": "projet-local", "version": "1.0.0", "dependencies": deps},
    "node_modules/canari-dep": dep,
    "node_modules/canari-git": {"version": "1.0.0", "resolved": f"file://{L / 'canari-git-1.0.0.tgz'}", "hasInstallScript": True},
    "node_modules/canari-https": {"version": "1.0.0", "resolved": f"file://{L / 'canari-https-1.0.0.tgz'}", "integrity": i_https,
                                  "hasInstallScript": True}}}))
print("modèle local écrit")
