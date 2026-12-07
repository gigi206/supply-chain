"""Dispositif du banc : sources des témoins NB-T (cadrage-npm-binaire.md, code du chapitre npm), écrites sous <W>/src-<nom>.
  fecha      : copie de npm-fecha (registre et git) ;
  yarnpkg    : la même, les resolved du registre sur registry.yarnpkg.com ;
  canaris    : la même, scripts canaris à la racine et .npmrc canari (registre mort, scripts permis), sortie prévue dedans ;
  http       : la même, un resolved du registre en http:// ;
  bundle     : canari-bundle 1.0.0 (registre de banc) qui inclut inner 1.0.0 (inBundle) ; archive écrite en <W>/reg ;
  https      : une seule entrée https hors registre, https://127.0.0.1/externe/fecha-4.2.3.tgz, sans integrity ; archive en <W>/ext ;
  desaccord  : react-dom 18.2.0, verrou fourni (<W>/m-C2), son entrée scheduler retirée (verrou désaccordé hors pairs) ;
  origine    : une entrée https des sources sur l'origine du mandataire (https://127.0.0.1/autre/…), avec integrity ;
  bin        : fecha 4.2.3 du registre et un espace de travail ws dont le bin cli.js est absent de la copie.
Usage : python3 -I npm_temoins_projets.py <W> <cas npm-fecha> <archive fecha-4.2.3.tgz>
"""
import base64, hashlib, io, json, pathlib, shutil, sys, tarfile

W, fecha, tgz423 = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
pj = lambda d: json.dumps(d, indent=2) + "\n"
sri = lambda b: "sha512-" + base64.b64encode(hashlib.sha512(b).digest()).decode()


def copie(nom):
    d = W / f"src-{nom}"
    d.mkdir(parents=True)
    for f in ("package.json", "package-lock.json"):
        shutil.copyfile(fecha / "src" / f, d / f)
    return d


copie("fecha")
d = copie("yarnpkg")
t = (d / "package-lock.json").read_text()
(d / "package-lock.json").write_text(t.replace('"https://registry.npmjs.org/', '"https://registry.yarnpkg.com/'))
d = copie("canaris")
p = json.loads((d / "package.json").read_text())
c = W / "canaris"
c.mkdir()
p["scripts"] = {"preinstall": f"touch {c}/preinstall", "prepare": f"touch {c}/prepare", "postinstall": f"touch {c}/postinstall"}
(d / "package.json").write_text(pj(p))
(d / ".npmrc").write_text("registry=https://127.0.0.1:9/\nignore-scripts=false\n//127.0.0.1:9/:_auth=Y2FuYXJpOnJj\n")
d = copie("http")
t = (d / "package-lock.json").read_text()
(d / "package-lock.json").write_text(t.replace('"https://registry.npmjs.org/fecha/-/fecha-4.2.3.tgz', '"http://registry.npmjs.org/fecha/-/fecha-4.2.3.tgz', 1))

# bundle : canari-bundle inclut inner dans son archive
b = io.BytesIO()
with tarfile.open(fileobj=b, mode="w:gz") as tf:
    for n, s in {"package/package.json": pj({"name": "canari-bundle", "version": "1.0.0", "dependencies": {"inner": "1.0.0"},
                                             "bundleDependencies": ["inner"]}),
                 "package/node_modules/inner/package.json": pj({"name": "inner", "version": "1.0.0"})}.items():
        x = s.encode(); i = tarfile.TarInfo(n); i.size = len(x); i.mtime = 0; i.mode = 0o644; tf.addfile(i, io.BytesIO(x))
a = W / "reg" / "canari-bundle" / "-" / "canari-bundle-1.0.0.tgz"
a.parent.mkdir(parents=True, exist_ok=True)
a.write_bytes(b.getvalue())
d = W / "src-bundle"; d.mkdir()
(d / "package.json").write_text(pj({"name": "t-bundle", "version": "1.0.0", "dependencies": {"canari-bundle": "1.0.0"}}))
(d / "package-lock.json").write_text(pj({"name": "t-bundle", "version": "1.0.0", "lockfileVersion": 3, "requires": True, "packages": {
    "": {"name": "t-bundle", "version": "1.0.0", "dependencies": {"canari-bundle": "1.0.0"}},
    "node_modules/canari-bundle": {"version": "1.0.0", "resolved": "https://registry.npmjs.org/canari-bundle/-/canari-bundle-1.0.0.tgz",
                                   "integrity": sri(b.getvalue()), "bundleDependencies": ["inner"], "dependencies": {"inner": "1.0.0"}},
    "node_modules/canari-bundle/node_modules/inner": {"version": "1.0.0", "inBundle": True}}}))

# https sans integrity, servie sur 127.0.0.1:443 (sous unshare -rn)
e = W / "ext" / "externe"; e.mkdir(parents=True)
shutil.copyfile(tgz423, e / "fecha-4.2.3.tgz")
u = "https://127.0.0.1/externe/fecha-4.2.3.tgz"
d = W / "src-https"; d.mkdir()
(d / "package.json").write_text(pj({"name": "t-https", "version": "1.0.0", "dependencies": {"fecha": u}}))
(d / "package-lock.json").write_text(pj({"name": "t-https", "version": "1.0.0", "lockfileVersion": 3, "requires": True, "packages": {
    "": {"name": "t-https", "version": "1.0.0", "dependencies": {"fecha": u}},
    "node_modules/fecha": {"version": "4.2.3", "resolved": u}}}))
(W / "complement-https.json").write_text(json.dumps({u: {"sha256": hashlib.sha256(tgz423.read_bytes()).hexdigest()}}))
(W / "complement-https-faux.json").write_text(json.dumps({u: {"sha256": hashlib.sha256(b"autre").hexdigest()}}))

# désaccord hors pairs : le verrou normal de react-dom (m-C2), sans son entrée scheduler
m = W / "m-C2"
d = W / "src-desaccord"; d.mkdir()
shutil.copyfile(m / "package.json", d / "package.json")
v = json.loads((m / "package-lock.json").read_text())
del v["packages"]["node_modules/scheduler"]
(d / "package-lock.json").write_text(pj(v))
# origine du mandataire : https://127.0.0.1/autre/fecha-4.2.3.tgz, servie aussi par le registre de banc (pour voir si npm la demande)
b423 = tgz423.read_bytes()
(W / "reg" / "autre").mkdir(parents=True, exist_ok=True)
shutil.copyfile(tgz423, W / "reg" / "autre" / "fecha-4.2.3.tgz")
u2 = "https://127.0.0.1/autre/fecha-4.2.3.tgz"
d = W / "src-origine"; d.mkdir()
(d / "package.json").write_text(pj({"name": "t-origine", "version": "1.0.0", "dependencies": {"fecha": u2}}))
(d / "package-lock.json").write_text(pj({"name": "t-origine", "version": "1.0.0", "lockfileVersion": 3, "requires": True, "packages": {
    "": {"name": "t-origine", "version": "1.0.0", "dependencies": {"fecha": u2}},
    "node_modules/fecha": {"version": "4.2.3", "resolved": u2, "integrity": sri(b423)}}}))
# espace de travail à bin absent de la copie
d = W / "src-bin"; (d / "ws").mkdir(parents=True)
(d / "package.json").write_text(pj({"name": "t-bin", "version": "1.0.0", "workspaces": ["ws"], "dependencies": {"fecha": "4.2.3"}}))
(d / "ws" / "package.json").write_text(pj({"name": "ws", "version": "1.0.0", "bin": {"wsbin": "cli.js"}}))
(d / "ws" / "cli.js").write_text("#!/usr/bin/env node\n")
(d / "package-lock.json").write_text(pj({"name": "t-bin", "version": "1.0.0", "lockfileVersion": 3, "requires": True, "packages": {
    "": {"name": "t-bin", "version": "1.0.0", "workspaces": ["ws"], "dependencies": {"fecha": "4.2.3"}},
    "ws": {"name": "ws", "version": "1.0.0", "bin": {"wsbin": "cli.js"}},
    "node_modules/fecha": {"version": "4.2.3", "resolved": "https://registry.npmjs.org/fecha/-/fecha-4.2.3.tgz", "integrity": sri(b423)},
    "node_modules/ws": {"resolved": "ws", "link": True}}}))
print("sources des témoins écrites")
