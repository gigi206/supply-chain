"""Témoins négatifs de la pièce R sur sample-app : une altération à la fois, servie par le cache (qui passe avant le réseau) ou posée dans
les sources ; fermer.py (oracle_cache.py) et « fermeture fermer --cache » doivent refuser pareil, et aucun fichier altéré ne doit
être écrit sous deps/.

Comparé, pour chaque témoin : code de sortie ; PURL refusées (fermeture.json) ; présence sous deps/ d'un fichier au sha256 altéré.

Usage : python3 -I temoins.py <binaire fermeture> <sources de sample-app> <fermeture saine> <dossier de travail> <journal>
"""
import hashlib
import io
import json
import pathlib
import shutil
import subprocess
import sys
import urllib.parse
import zipfile

ICI = pathlib.Path(__file__).resolve().parent
PAQUETS = [{"type": "gomod", "path": "."}, {"type": "npm", "path": "web"}]


def cache_sain(fermeture, d):
    fj = json.loads((fermeture / "fermeture.json").read_text())
    for x in fj["fichiers"]:
        p = urllib.parse.urlsplit(x["url"])
        f = d / p.hostname / p.path.lstrip("/")
        f.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(fermeture / "deps" / x["chemin"], f)
    return fj


def octet(b):
    i = len(b) // 2
    return b[:i] + bytes([b[i] ^ 0x01]) + b[i + 1:]


def zip_modifie(b):
    """Zip valide, un fichier changé (le premier .go) : h1 faux, sha256 du zip faux."""
    src, out = zipfile.ZipFile(io.BytesIO(b)), io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        fait = False
        for i in src.infolist():
            c = src.read(i)
            if not fait and i.filename.endswith(".go"):
                c, fait = c + "\n// altéré\n".encode(), True
            z.writestr(i, c)
    return out.getvalue()


def sha(b):
    return hashlib.sha256(b).hexdigest()


def lancer(binaire, cache, src, sortie, cote):
    shutil.rmtree(sortie, ignore_errors=True)
    if cote == "oracle":
        cmd = [sys.executable, "-I", str(ICI / "oracle_cache.py"), str(cache), str(src), str(sortie), json.dumps(PAQUETS)]
    else:
        cmd = [str(binaire), "fermer", str(src), str(sortie), json.dumps(PAQUETS), "--cache", str(cache)]
    p = subprocess.run(cmd, capture_output=True, text=True)
    refus = []
    if (sortie / "fermeture.json").exists():
        refus = sorted(x["purl"] for x in json.loads((sortie / "fermeture.json").read_text())["refus"])
    shas = {sha(f.read_bytes()) for f in (sortie / "deps").rglob("*") if f.is_file()} if (sortie / "deps").exists() else set()
    return p.returncode, refus, shas, (p.stderr.strip() or p.stdout.strip()).splitlines()[-1:] if (p.stderr.strip() or p.stdout.strip()) else []


if __name__ == "__main__":
    binaire, src0, saine, travail, journal = (pathlib.Path(x) for x in sys.argv[1:6])
    shutil.rmtree(travail, ignore_errors=True)
    travail.mkdir(parents=True)
    base = travail / "cache-sain"
    fj = cache_sain(saine, base)
    par_chemin = {x["chemin"]: urllib.parse.urlsplit(x["url"]) for x in fj["fichiers"]}

    def dans_cache(cache, motif):
        k = next(c for c in par_chemin if c.endswith(motif))
        p = par_chemin[k]
        return cache / p.hostname / p.path.lstrip("/")

    temoins = []

    def temoin(nom, alterer_cache=None, alterer_src=None):
        cache, src = travail / f"cache-{nom}", travail / f"src-{nom}"
        shutil.copytree(base, cache)
        shutil.copytree(src0, src, ignore=shutil.ignore_patterns("node_modules", "dist", "sample-app"))
        alteres = set()
        if alterer_cache:
            f = dans_cache(cache, alterer_cache[0])
            b = alterer_cache[1](f.read_bytes())
            f.write_bytes(b)
            alteres.add(sha(b))
        if alterer_src:
            alterer_src(src)
        temoins.append((nom, cache, src, alteres))

    temoin("archive-npm-modifiee", (".tgz", octet))
    temoin("zip-go-octet-change", (".zip", octet))
    temoin("zip-go-valide-mais-modifie", (".zip", zip_modifie))
    temoin("go-mod-modifie", (".mod", lambda b: b + "\n// altéré\n".encode()))

    def go_sum(src):
        f = src / "go.sum"
        t = f.read_text().splitlines()
        i = next(k for k, l in enumerate(t) if "/go.mod" not in l)
        l = t[i]
        t[i] = l[:-5] + ("A" if l[-5] != "A" else "B") + l[-4:]
        f.write_text("\n".join(t) + "\n")

    def integrite(src):
        f = src / "web/package-lock.json"
        d = json.loads(f.read_text())
        for k, p in d["packages"].items():
            if "integrity" in p:
                v = p["integrity"]
                p["integrity"] = v[:20] + ("A" if v[20] != "A" else "B") + v[21:]
                break
        f.write_text(json.dumps(d, indent=2) + "\n")

    temoin("go-sum-modifie-dans-les-sources", alterer_src=go_sum)
    temoin("integrite-npm-modifiee-dans-le-verrou", alterer_src=integrite)

    lignes, ok_tous = [], True
    for nom, cache, src, alteres in temoins:
        ro = lancer(binaire, cache, src, travail / f"oracle-{nom}", "oracle")
        rg = lancer(binaire, cache, src, travail / f"go-{nom}", "go")
        meme = ro[0] == rg[0] and ro[1] == rg[1]
        propre = not (alteres & ro[2]) and not (alteres & rg[2])
        refuse = ro[0] != 0 and rg[0] != 0
        ok = meme and propre and refuse
        ok_tous &= ok
        lignes.append(f"{'OK' if ok else 'KO'} {nom} : oracle code {ro[0]} refus {ro[1]} {ro[3]} ; go code {rg[0]} refus {rg[1]} {rg[3]} ; "
                      f"fichier altéré sous deps/ : oracle {bool(alteres & ro[2])}, go {bool(alteres & rg[2])}")
        print(lignes[-1], flush=True)
    lignes.append(f"bilan : {'tous tenus' if ok_tous else 'au moins un témoin non tenu'}")
    print(lignes[-1])
    journal.write_text("\n".join(lignes) + "\n")
