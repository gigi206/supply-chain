"""Contenu de vendor/ (Go) face aux archives contrôlées par go.sum (réserve 8 du bilan), puis altérations face à go build -mod=vendor.

Depuis les corrections de l'outil, la comparaison mesurée est celle de fermer.py (vendor_go), lancée par fermer() comme pour un vrai
projet. Les archives des modules sont gardées dans un cache du banc (rien de plus n'est cru : l'outil contrôle chaque h1).

Usage : vendor_go.py [motif]
        vendor_go.py reference   face à go mod vendor (réseau, copie jetable)
"""
import hashlib
import json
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


PROXY = T / "proxy"
_get = F.get


def get_cache(u, accept=None):
    """Archives du proxy Go gardées par le banc entre deux passages de l'outil ; l'outil contrôle chaque h1."""
    p = PROXY / hashlib.sha256(u.encode()).hexdigest()
    if not p.exists():
        PROXY.mkdir(parents=True, exist_ok=True)
        p.write_bytes(_get(u, accept))
    return p.read_bytes()


def outil(src, t):
    """(résumé de vendor/ de fermeture.json, refus) de l'outil sur ces sources."""
    F.get = get_cache
    try:
        G.vider(t / "nous")
        f, _, _ = F.fermer(src, t / "nous", [{"type": "gomod"}])
    finally:
        F.get = _get
    v = json.loads((t / "nous/fermeture.json").read_text()).get("vendor", {}).get(".", {})
    return v, f.refus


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
        G.vider(base / "o")
        (base / "o").mkdir(parents=True)
        v0, refus0 = outil(src0, base / "o")
        print(f"{nom}|{depot}@{commit[:12]}|outil : {v0}|{len(refus0)} refus|{[x['raison'][:160] for x in refus0[:5]]}", flush=True)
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
            v, refus = outil(src, t)
            code, h, mot = construire(src, t)
            if genre == "saine":
                h0 = h
            vu = v.get("écarts", 0) - v0.get("écarts", 0)
            print(f"{nom}|{genre}|outil : identiques {v.get('identiques')}, écarts {v.get('écarts')} ({vu:+d} face au dépôt sain), {len(refus)} refus|go build -mod=vendor : code {code}, binaires {'inchangés' if h == h0 else 'CHANGÉS' if h else '-'}|{mot}", flush=True)
            G.vider(t)
