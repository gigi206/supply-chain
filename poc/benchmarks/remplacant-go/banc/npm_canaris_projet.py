"""Dispositif du banc : paquets et projets à canaris pour npm_canaris.sh (cadrage-npm-binaire.md, NB-S, NB-S2, NB-S3, NB-S4).
Écrit <W>/reg (registre : canari-dep, canari-gyp), <W>/git/canari-git.git (dépôt nu, un commit) et <W>/modeles/{scripts,gyp,git}
(package.json et package-lock.json v3 écrits à la main). Chaque canari est « touch <W>/canaris/<nom> ».
Usage : python3 -I npm_canaris_projet.py <W>
"""
import base64, hashlib, io, json, pathlib, subprocess, sys, tarfile

W = pathlib.Path(sys.argv[1]).resolve()
C = W / "canaris"


def touch(nom):
    return f"touch {C / nom}"


def tgz(nom, fichiers):
    b = io.BytesIO()
    with tarfile.open(fileobj=b, mode="w:gz") as t:
        for n, contenu in fichiers.items():
            d = contenu.encode()
            i = tarfile.TarInfo("package/" + n); i.size = len(d); i.mode = 0o644; i.mtime = 0
            t.addfile(i, io.BytesIO(d))
    data = b.getvalue()
    f = W / "reg" / nom / "-" / f"{nom}-1.0.0.tgz"
    f.parent.mkdir(parents=True, exist_ok=True); f.write_bytes(data)
    return "sha512-" + base64.b64encode(hashlib.sha512(data).digest()).decode()


def pj(d):
    return json.dumps(d, indent=2) + "\n"


ev = ["preinstall", "install", "postinstall"]
i_dep = tgz("canari-dep", {"package.json": pj({"name": "canari-dep", "version": "1.0.0", "scripts": {e: touch("dep-" + e) for e in ev}})})
i_gyp = tgz("canari-gyp", {"package.json": pj({"name": "canari-gyp", "version": "1.0.0"}),
                           "binding.gyp": "{'targets': [{'target_name': 'canari', 'sources': ['canari.c']}]}\n", "canari.c": "int x;\n"})
reg = lambda n: f"https://registry.npmjs.org/{n}/-/{n}-1.0.0.tgz"

# dépôt git de banc à prepare
g = W / "git" / "travail"; g.mkdir(parents=True)
(g / "package.json").write_text(pj({"name": "canari-git", "version": "1.0.0", "scripts": {"prepare": touch("git-prepare")}}))
env = {"PATH": "/usr/bin:/bin", "HOME": str(W), "GIT_CONFIG_NOSYSTEM": "1", "GIT_AUTHOR_NAME": "banc", "GIT_AUTHOR_EMAIL": "banc@banc",
       "GIT_COMMITTER_NAME": "banc", "GIT_COMMITTER_EMAIL": "banc@banc"}
for a in (["init", "-q", "-b", "main"], ["add", "package.json"], ["commit", "-q", "-m", "canari"]):
    subprocess.run(["git", "-c", "core.hooksPath=/dev/null", *a], cwd=g, env=env, check=True)
sha = subprocess.run(["git", "rev-parse", "HEAD"], cwd=g, env=env, check=True, capture_output=True, text=True).stdout.strip()
subprocess.run(["git", "clone", "-q", "--bare", str(g), str(W / "git" / "canari-git.git")], env=env, check=True)
url_git = f"git+file://{W / 'git' / 'canari-git.git'}"


def modele(nom, racine, deps, paquets, ws=None):
    m = W / "modeles" / nom; m.mkdir(parents=True)
    p = {"name": "projet-" + nom, "version": "1.0.0", "private": True, "dependencies": deps}
    if racine:
        p["scripts"] = racine
    if ws:
        p["workspaces"] = ["pkgs/ws"]
        (m / "pkgs" / "ws").mkdir(parents=True)
        (m / "pkgs" / "ws" / "package.json").write_text(pj({"name": "ws", "version": "1.0.0", "scripts": ws}))
    (m / "package.json").write_text(pj(p))
    racine_lock = {"name": p["name"], "version": "1.0.0", "dependencies": deps}
    if ws:
        racine_lock["workspaces"] = ["pkgs/ws"]
        paquets = {**paquets, "node_modules/ws": {"resolved": "pkgs/ws", "link": True}, "pkgs/ws": {"name": "ws", "version": "1.0.0", "hasInstallScript": True}}
    (m / "package-lock.json").write_text(pj({"name": p["name"], "version": "1.0.0", "lockfileVersion": 3, "requires": True,
                                             "packages": {"": racine_lock, **paquets}}))


ev4 = ev + ["prepare"]
modele("scripts", {e: touch("racine-" + e) for e in ev4}, {"canari-dep": "1.0.0"},
       {"node_modules/canari-dep": {"version": "1.0.0", "resolved": reg("canari-dep"), "integrity": i_dep, "hasInstallScript": True}},
       ws={e: touch("ws-" + e) for e in ev4})
modele("gyp", None, {"canari-gyp": "1.0.0"},
       {"node_modules/canari-gyp": {"version": "1.0.0", "resolved": reg("canari-gyp"), "integrity": i_gyp, "hasInstallScript": True}})
modele("git", None, {"canari-git": url_git},
       {"node_modules/canari-git": {"version": "1.0.0", "resolved": f"{url_git}#{sha}", "hasInstallScript": True}})
print("paquets et projets à canaris écrits ; commit git", sha[:12])
