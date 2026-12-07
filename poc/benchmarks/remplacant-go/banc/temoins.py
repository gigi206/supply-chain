"""Témoins négatifs de la pièce R sur sample-app : une altération à la fois, servie par le cache (qui passe avant le réseau) ou posée dans
les sources ; fermer.py (oracle_cache.py) et « closure fetch --cache » doivent refuser pareil, et aucun fichier altéré ne doit
être écrit sous deps/.

Comparé, pour chaque témoin : code de sortie ; PURL refusées (fermeture.json de l'oracle, closure.json de l'outil) ; présence sous deps/ d'un fichier au sha256 altéré.

Chapitre gomod par le vrai go (cadrage-gomod-binaire.md, B4 ; décision « B » du 07/12/2026 : le cache n'est plus lu pour gomod) :
les trois témoins gomod servis par le cache ne visent plus closure. Attendu pour eux : l'oracle refuse, closure ne refuse rien (go
télécharge les vrais fichiers), aucun fichier altéré sous deps/. Témoin « go.sum modifié dans les sources » : les deux refusent, et
le refus de closure nomme le module (nom@version) refusé par l'oracle. Les témoins propres à closure sont dans gomod_temoins.sh.

Chapitre npm par le vrai npm (cadrage-npm-binaire.md, 07/12/2026 : le cache n'est plus lu pour les package-locks, et un refus vaut
pour tout le paquet) : « archive npm modifiée » servie par le cache ne vise plus closure (l'oracle refuse, closure ne refuse rien,
aucun fichier altéré sous deps/) ; « integrity npm modifiée dans le verrou » : les deux refusent, et les PURL refusées par l'oracle
sont parmi celles de closure (le paquet entier). Les témoins propres à closure sont dans npm_temoins.sh.

Usage : python3 -I temoins.py <binaire closure> <sources de sample-app> <fermeture saine> <dossier de travail> <journal>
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


def lire_journal(sortie):
    """(fichiers [(chemin, url)], PURL refusées) du journal d'une fermeture, de l'oracle (français) ou de l'outil (anglais)."""
    for nom, fichiers, chemin, refus in (("fermeture.json", "fichiers", "chemin", "refus"), ("closure.json", "files", "path", "refused")):
        if (sortie / nom).exists():
            j = json.loads((sortie / nom).read_text())
            return [(x[chemin], x["url"]) for x in j[fichiers]], sorted(x["purl"] for x in j[refus])
    return None, []


def cache_sain(fermeture, d):
    fichiers, _ = lire_journal(fermeture)
    for chemin, url in fichiers:
        p = urllib.parse.urlsplit(url)
        f = d / p.hostname / p.path.lstrip("/")
        f.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(fermeture / "deps" / chemin, f)
    return fichiers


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
        cmd = [str(binaire), "fetch", str(src), str(sortie), json.dumps(PAQUETS), "--cache", str(cache)]
    p = subprocess.run(cmd, capture_output=True, text=True)
    refus = lire_journal(sortie)[1]
    raisons = [x["reason"] for x in json.loads((sortie / "closure.json").read_text())["refused"]] if (sortie / "closure.json").exists() else []
    shas = {sha(f.read_bytes()) for f in (sortie / "deps").rglob("*") if f.is_file()} if (sortie / "deps").exists() else set()
    return p.returncode, refus, shas, (p.stderr.strip() or p.stdout.strip()).splitlines()[-1:] if (p.stderr.strip() or p.stdout.strip()) else [], raisons


if __name__ == "__main__":
    binaire, src0, saine, travail, journal = (pathlib.Path(x) for x in sys.argv[1:6])
    shutil.rmtree(travail, ignore_errors=True)
    travail.mkdir(parents=True)
    base = travail / "cache-sain"
    fichiers = cache_sain(saine, base)
    par_chemin = {c: urllib.parse.urlsplit(u) for c, u in fichiers}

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

    CACHE_GO = {"zip-go-octet-change", "zip-go-valide-mais-modifie", "go-mod-modifie", "archive-npm-modifiee"}
    lignes, ok_tous = [], True
    for nom, cache, src, alteres in temoins:
        ro = lancer(binaire, cache, src, travail / f"oracle-{nom}", "oracle")
        rg = lancer(binaire, cache, src, travail / f"go-{nom}", "go")
        propre = not (alteres & ro[2]) and not (alteres & rg[2])
        if nom in CACHE_GO:  # gomod et les package-locks ne lisent plus le cache : seul l'oracle refuse
            ok = ro[0] != 0 and rg[0] == 0 and rg[1] == [] and propre
        elif nom == "go-sum-modifie-dans-les-sources":  # go refuse ; le refus de closure nomme le module de l'oracle
            noms = [urllib.parse.unquote(x.split("?")[0].removeprefix("pkg:golang/")) for x in ro[1]]
            ok = ro[0] != 0 and rg[0] != 0 and bool(noms) and all(any(n in r for r in rg[4]) for n in noms) and propre
        elif nom == "integrite-npm-modifiee-dans-le-verrou":  # npm refuse tout le paquet : les refus de l'oracle en font partie
            ok = ro[0] != 0 and rg[0] != 0 and bool(ro[1]) and set(ro[1]) <= set(rg[1]) and propre
        else:
            ok = ro[0] == rg[0] and ro[1] == rg[1] and propre and ro[0] != 0 and rg[0] != 0
        ok_tous &= ok
        lignes.append(f"{'OK' if ok else 'KO'} {nom} : oracle code {ro[0]} refus {ro[1]} {ro[3]} ; go code {rg[0]} refus {rg[1]} {[r[:150] for r in rg[4]]} ; "
                      f"fichier altéré sous deps/ : oracle {bool(alteres & ro[2])}, go {bool(alteres & rg[2])}")
        print(lignes[-1], flush=True)
    lignes.append(f"bilan : {'tous tenus' if ok_tous else 'au moins un témoin non tenu'}")
    print(lignes[-1])
    journal.write_text("\n".join(lignes) + "\n")
