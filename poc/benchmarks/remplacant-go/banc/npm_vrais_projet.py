"""Dispositif du banc : copie « Archives locales » d'un vrai cas npm (cadrage-npm-binaire.md, NB-V0, NB-V, NB-VW).

Chaque entrée git du verrou est empaquetée depuis l'archive de closure (nous/deps/git/*.git.tar, dépôt nu) par la recette
fixée : git archive --format=tar --prefix=package/ <commit> | gzip -n -9, deux fois (octets comparés). La copie reçoit :
package.json sans scripts (racine et espaces de travail), le verrou avec chaque entrée git en file://<archive>, sans
integrity, et la spec de ces entrées vidée ("") dans les package.json et les dépendances du verrou.
Option --https-sans <url> [--sri <integrity>] : la première entrée git devient une entrée https à cette URL (NB-VW), sans
integrity ou avec celle donnée ; son archive est aussi copiée en <W>/externe.tgz pour le serveur de banc.
Usage : python3 -I npm_vrais_projet.py <cas> <W> [--https-sans <url> [--sri <integrity>]]
"""
import gzip, hashlib, io, json, pathlib, shutil, subprocess, sys, tarfile

cas, W = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
https_url = sys.argv[sys.argv.index("--https-sans") + 1] if "--https-sans" in sys.argv else None
sri = sys.argv[sys.argv.index("--sri") + 1] if "--sri" in sys.argv else None
copie, loc, jet = W / "copie", W / "locales", W / "jetable"
for d in (copie, loc, jet):
    d.mkdir(parents=True)
GIT = ["/usr/bin/git", "-c", "core.hooksPath=/dev/null"]
ENV = {"PATH": "/usr/bin:/bin", "HOME": str(jet / "maison"), "GIT_CONFIG_NOSYSTEM": "1"}


def sans_scripts(src, dst):
    d = json.loads(src.read_text())
    d.pop("scripts", None)
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text(json.dumps(d, indent=2) + "\n")
    return d


verrou = json.loads((cas / "src" / "package-lock.json").read_text())
pk = verrou["packages"]
espaces = [k for k, v in pk.items() if k and not k.startswith("node_modules/") and "/node_modules/" not in k and "resolved" not in v]
pjs = {"": sans_scripts(cas / "src" / "package.json", copie / "package.json")}
for e in espaces:
    pjs[e] = sans_scripts(cas / "src" / e / "package.json", copie / e / "package.json")

tars = {p.name.rsplit("-", 1)[1].removesuffix(".git.tar"): p for p in (cas / "nous" / "deps" / "git").glob("*.git.tar")}
git_noms = {}  # nom dans le parent -> True
premier = True
for k, v in sorted(pk.items()):
    r = v.get("resolved", "")
    if not k or not r.startswith(("git+", "git:", "github:")):
        continue
    commit = r.rsplit("#", 1)[1]
    nu = jet / ("nu-" + commit)
    if not nu.exists():
        nu.mkdir()
        with tarfile.open(tars[commit]) as t:
            t.extractall(nu, filter="data")
    octets = []
    for _ in range(2):
        a = subprocess.run(GIT + ["--git-dir", str(nu), "archive", "--format=tar", "--prefix=package/", commit],
                           env=ENV, check=True, capture_output=True).stdout
        b = io.BytesIO()
        with gzip.GzipFile(fileobj=b, mode="wb", compresslevel=9, mtime=0, filename="") as g:
            g.write(a)
        octets.append(b.getvalue())
    noms = tarfile.open(fileobj=io.BytesIO(octets[0])).getnames()
    attr = [n for n in noms if n.endswith(".gitattributes")]
    pj = json.load(tarfile.open(fileobj=io.BytesIO(octets[0])).extractfile("package/package.json"))
    attendu = v.get("name") or k.split("node_modules/")[-1]
    f = loc / f"{k.replace('/', '+')}-{commit[:12]}.tgz"
    f.write_bytes(octets[0])
    print(f"V0 {k} : 2 empaquetages égaux {octets[0] == octets[1]} ; sha256 {hashlib.sha256(octets[0]).hexdigest()[:16]} ; "
          f"{len(noms)} entrées ; package.json {pj.get('name')}@{pj.get('version')} (verrou {attendu}@{v.get('version')}) ; "
          f".gitattributes {len(attr)} ; .git dedans {any('/.git/' in n or n.endswith('/.git') for n in noms)}")
    git_noms[k.split("node_modules/")[-1]] = True
    if https_url and premier:
        shutil.copyfile(f, W / "externe.tgz")
        v["resolved"] = https_url
        v.pop("integrity", None)
        if sri:
            v["integrity"] = sri
        premier = False
        continue
    v["resolved"] = "file://" + str(f)
    v.pop("integrity", None)

# spec vidée pour les entrées git (et l'entrée devenue https) : package.json et dépendances du verrou
champs = ("dependencies", "devDependencies", "optionalDependencies", "peerDependencies")
vides = 0
for cle, pj in pjs.items():
    for c in champs:
        for n, s in (pj.get(c) or {}).items():
            if n in git_noms and isinstance(s, str) and s.startswith(("git+", "git:", "github:")):
                pj[c][n] = ""
                vides += 1
                if c in pk[cle] and n in pk[cle][c]:
                    pk[cle][c][n] = ""
    (copie / cle / "package.json").write_text(json.dumps(pj, indent=2) + "\n")
(copie / "package-lock.json").write_text(json.dumps(verrou, indent=2) + "\n")
print(f"copie écrite : espaces {espaces} ; specs vidées {vides}")
