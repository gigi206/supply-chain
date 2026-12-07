"""Lecture seule du cache de npm (_cacache) face à un package-lock.json (cadrage-npm-binaire.md, NB-C, NB-G, NB-R).

Chaque fichier de content-v2 est haché (sha512, sha384, sha256, sha1), puis chaque couple nom et version du registre du verrou
est cherché par son integrity. Les octets trouvés sont comparés à la forme à plat de hermeto/deps/npm et de nous/deps/npm.
Usage : python3 -I npm_cache_lire.py <cache npm> <package-lock.json> <hermeto/deps/npm> <nous/deps/npm>
"""
import base64
import hashlib
import json
import pathlib
import sys

cache, verrou, herm, nous = (pathlib.Path(x) for x in sys.argv[1:5])
contenu = {}
fichiers = [f for f in (cache / "content-v2").rglob("*") if f.is_file()] if (cache / "content-v2").is_dir() else []
for f in fichiers:
    b = f.read_bytes()
    for algo in ("sha512", "sha384", "sha256", "sha1"):
        contenu[algo + "-" + base64.b64encode(hashlib.new(algo, b).digest()).decode()] = f
couples = {}
plateforme = set()
for cle, v in json.loads(verrou.read_text())["packages"].items():
    r = v.get("resolved", "")
    if not cle or not r.startswith("https://registry.npmjs.org/"):
        continue
    nom = v.get("name") or cle.split("node_modules/")[-1]
    couples[(nom, v["version"])] = (v.get("integrity", ""), r)
    if v.get("os") or v.get("cpu") or v.get("libc"):
        plateforme.add((nom, v["version"]))
trouves, egaux_h, egaux_n, absents, sans_herm = 0, 0, 0, [], 0
utilises = set()
for (nom, ver), (integ, r) in sorted(couples.items()):
    f = None
    for i in integ.split():
        f = f or contenu.get(i)
    if f is None:
        absents.append(f"{nom}@{ver}" + (" (plateforme)" if (nom, ver) in plateforme else ""))
        continue
    trouves += 1
    utilises.add(f)
    plat = (nom.lstrip("@").replace("/", "-")) + "-" + ver + ".tgz"
    b = f.read_bytes()
    if (herm / plat).is_file():
        egaux_h += (herm / plat).read_bytes() == b
    else:
        sans_herm += 1
    if (nous / plat).is_file():
        egaux_n += (nous / plat).read_bytes() == b
print(f"couples du registre : {len(couples)} (dont {len(plateforme)} à os/cpu/libc) ; fichiers de content-v2 : {len(fichiers)}")
print(f"trouvés par integrity : {trouves} ; égaux à hermeto : {egaux_h} ; égaux à nous : {egaux_n} ; sans fichier hermeto : {sans_herm}")
print(f"absents : {len(absents)} dont plateforme {sum(a.endswith('(plateforme)') for a in absents)}")
for a in absents[:30]:
    print("  absent", a)
print(f"fichiers de content-v2 hors verrou : {len([f for f in fichiers if f not in utilises])}")
print(f"_logs dans le cache : {'oui' if (cache / '_logs').is_dir() else 'non'}")
