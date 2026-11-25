"""Contenu de vendor/ (Go) face aux archives contrôlées par go.sum (réserve 8 du bilan), puis trois altérations face à go build -mod=vendor.

Règle : tout fichier de vendor/ est identique à celui de l'archive de son module ; tout fichier du dossier d'un paquet listé dans
modules.txt est présent, sauf les essais, go.mod, go.sum et les fichiers .go à contrainte « ignore » (ce que copie go mod vendor).

Usage : vendor_go.py [motif]
        vendor_go.py reference   face à go mod vendor (réseau, copie jetable)
"""
import pathlib
import hashlib
import pathlib
import re
import shutil
import subprocess
import sys
import zipfile

import fermer as F
import hors_reseau as H
import hors_reseau_git as G
import reel as R
from verrous import autres, commun as X

T = R.W / "vendor"
CAS = [("ggcr", ("google/go-containerregistry", "bc0638f2d1730249dfef1f0230f3143150dc433a")), ("chains", ("tektoncd/chains", "12d15b602dd57ca72e55ce6d477f0b8943bbdfa0"))]
GO = H.TC / "toolchain@v0.0.1-go1.27.3.linux-amd64/bin/go"


def modules(t):
    """[(chemin, version, remplaçant ou None, version ou None, [paquets])] de modules.txt."""
    r = []
    for l in t.split("\n"):
        m = re.fullmatch(r"# (\S+)(?: (v\S+))?(?: => (\S+)(?: (v\S+))?)?", l.rstrip())
        if m:
            r.append((*m.groups(), []))
        elif l and not l.startswith("#"):
            r[-1][4].append(l.strip())
    return r


def archives(src, sortie):
    """{chemin du module dans vendor/: {fichier: contenu}} depuis les archives dont le h1 est celui de go.sum, ou le dossier local."""
    z, _ = autres._gosum((src / "go.sum").read_text())
    f = F.Fermeture(sortie, {}, False)
    r, sans = {}, []
    for chemin, v, rc, rv, paquets in modules((src / "vendor/modules.txt").read_text()):
        if not paquets:
            continue
        if rc and rv is None:
            d = X.dans(src, rc)
            r[chemin] = ({p.relative_to(d).as_posix(): p.read_bytes() for p in d.rglob("*") if p.is_file()}, paquets)
            continue
        nom, ver = (rc, rv) if rc else (chemin, v)
        if (nom, ver) not in z:
            sans.append(f"{nom}@{ver}")
            continue
        e = X.entree("golang", nom, ver, "registre", url=f"https://proxy.golang.org/{F.echappe(nom)}/@v/{F.echappe(ver)}.zip", hashes={"h1": z[(nom, ver)]})
        f.lancer([e])
        p = sortie / "deps/go" / F.echappe(nom) / "@v" / f"{F.echappe(ver)}.zip"
        if not p.exists():
            sans.append(f"{nom}@{ver}")
            continue
        with zipfile.ZipFile(p) as a:
            tete = f"{nom}@{ver}/"
            r[chemin] = ({i.filename.removeprefix(tete): a.read(i) for i in a.infolist() if not i.is_dir()}, paquets)
    return r, sans, f.refus


def comparer(src, arc):
    """(identiques, changés, ajoutés, retirés)"""
    ident, change, ajout, retire = 0, [], [], []
    noms = sorted(arc, key=len, reverse=True)
    for f in sorted((src / "vendor").rglob("*")):
        if not f.is_file() and not f.is_symlink():
            continue
        c = f.relative_to(src / "vendor").as_posix()
        if c == "modules.txt":
            continue
        m = next((n for n in noms if c.startswith(n + "/")), None)
        x = arc[m][0].get(c.removeprefix(m + "/")) if m else None
        if x is None or f.is_symlink():
            ajout.append(c)
        elif x == f.read_bytes():
            ident += 1
        else:
            change.append(c)
    for m, (fichiers, paquets) in arc.items():
        for p in paquets:
            sous = p.removeprefix(m).lstrip("/")
            for c, x in fichiers.items():
                d, _, n = c.rpartition("/")
                if d != sous or n.endswith("_test.go") or n in ("go.mod", "go.sum") or (n.endswith(".go") and re.search(rb"^//(go:build|\s*\+build).*\bignore\b", x, re.M)):
                    continue
                if not (src / "vendor" / m / c).exists():
                    retire.append(f"{m}/{c}")
    return ident, change, ajout, retire


def env_go(t):
    return {"PATH": "/usr/bin:/bin", "HOME": str(t / "maison"), "GOPATH": str(t / "gopath"), "GOMODCACHE": str(t / "mod"), "GOCACHE": str(T / "cache"), "GOPROXY": "off", "GOSUMDB": "off",
            "GOTOOLCHAIN": "local", "CGO_ENABLED": "0"}


def construire(src, t, cible="./cmd/..."):
    """(code, empreinte des binaires, première et dernière ligne de la sortie)"""
    code, s = H.lancer(src, f"{GO} build -mod=vendor -trimpath -buildvcs=false -o {t}/sortie/ {cible}", env_go(t), delai=1500)
    h = hashlib.sha256(b"".join(f.read_bytes() for f in sorted((t / "sortie").glob("*")))).hexdigest()[:12] if code == 0 else None
    l = [x.strip() for x in s.splitlines() if x.strip()]
    return code, h, " … ".join([l[0][:110], l[-1][:80]]) if l else ""


def compiles(src, t):
    """Fichiers .go de vendor/ que la construction sous Linux compile vraiment."""
    code, s = H.lancer(src, f"{GO} list -mod=vendor -deps -f '{{{{$d := .Dir}}}}{{{{range .GoFiles}}}}{{{{$d}}}}/{{{{.}}}}{{{{println}}}}{{{{end}}}}' ./cmd/...", env_go(t))
    return [pathlib.Path(x) for x in s.split() if "/vendor/" in x and x.endswith(".go") and pathlib.Path(x).exists() and src in pathlib.Path(x).parents]


def reference():
    for nom, (depot, commit) in CAS:
        base = T / nom
        src = R.sources("vendor/" + nom, depot, commit)
        t = base / "ref"
        G.vider(t)
        (t / "maison").mkdir(parents=True)
        shutil.copytree(src, t / "src", symlinks=True)
        p = subprocess.run([str(GO), "mod", "vendor", "-o", str(t / "vendor")], cwd=t / "src", capture_output=True, text=True,
                           env={"PATH": "/usr/bin:/bin", "HOME": str(t / "maison"), "GOPATH": str(t / "gopath"), "GOFLAGS": "-mod=mod", "GOTOOLCHAIN": "local"})
        a, b = ({x.relative_to(d).as_posix(): hashlib.sha256(x.read_bytes()).hexdigest() for x in d.rglob("*") if x.is_file()} for d in (t / "src/vendor", t / "vendor"))
        print(f"{nom}|go mod vendor code {p.returncode}|dépôt {len(a)} fichiers, référence {len(b)}|en trop {sorted(set(a) - set(b))}|absents {sorted(set(b) - set(a))}|différents {[k for k in a if k in b and a[k] != b[k]]}", flush=True)
        G.vider(t)


if __name__ == "__main__":
    print(subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip())
    motif = sys.argv[1] if len(sys.argv) > 1 else ""
    if motif == "reference":
        reference()
        sys.exit(0)
    for nom, (depot, commit) in CAS:
        if motif not in nom:
            continue
        commit = commit or subprocess.run(["gh", "api", f"repos/{depot}/commits/HEAD", "--jq", ".sha"], capture_output=True, text=True, check=True).stdout.strip()
        base = T / nom
        src0 = R.sources("vendor/" + nom, depot, commit)
        G.vider(base / "nous")
        (base / "nous").mkdir(parents=True)
        arc, sans, refus = archives(src0, base / "nous")
        i, c, a, d = comparer(src0, arc)
        print(f"{nom}|{depot}@{commit[:12]}|{len(arc)} modules|sans empreinte d'archive {len(sans)} {sans[:3]}|refus {len(refus)}|identiques {i}|changés {len(c)} {c[:3]}|ajoutés {len(a)} {a[:3]}|retirés {len(d)} {d[:5]}", flush=True)
        t = base / "t"
        G.vider(t)
        (t / "maison").mkdir(parents=True)
        src = t / "src"
        shutil.copytree(src0, src, symlinks=True)
        fichiers = compiles(src, t)
        # cible : dans un paquet compilé sous Linux et lié à tous les binaires du projet ou presque
        cible = min((x for x in fichiers if "/golang.org/x/sys/unix/" in str(x)), key=lambda x: x.stat().st_size).relative_to(src)
        petits = [x.relative_to(src) for x in sorted(fichiers, key=lambda x: (x.stat().st_size, str(x)))[:12]]
        print(f"{nom}|{len(fichiers)} fichiers de vendor/ compilés sous Linux|cible {cible}", flush=True)
        for genre in ("saine", "fichier changé", "fichier ajouté", *(f"fichier retiré {x.relative_to('vendor')}" for x in petits)):
            t = base / "t"
            G.vider(t)
            (t / "maison").mkdir(parents=True)
            src = t / "src"
            shutil.copytree(src0, src, symlinks=True)
            if genre == "fichier changé":
                (src / cible).write_bytes((src / cible).read_bytes() + b"\nfunc init() { println(\"altere\") }\n")
            elif genre == "fichier ajouté":
                paquet = re.search(rb"^package (\w+)", (src / cible).read_bytes(), re.M).group(1)
                (src / cible).with_name("zz_altere.go").write_bytes(b"package " + paquet + b"\n\nfunc init() { println(\"altere\") }\n")
            elif genre.startswith("fichier retiré"):
                (src / "vendor" / genre.split(" ", 2)[2]).unlink()
            i, c, a, d = comparer(src, arc)
            code, h, mot = construire(src, t)
            if genre == "saine":
                h0 = h
            print(f"{nom}|{genre}|comparaison : identiques {i}, changés {len(c)} {c[:1]}, ajoutés {len(a)}, retirés {len(d)}|go build -mod=vendor : code {code}, binaires {'inchangés' if h == h0 else 'CHANGÉS' if h else '-'}|{mot}", flush=True)
            G.vider(t)
