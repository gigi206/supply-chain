"""Banc différentiel de la pièce R : « fermeture fermer » (Go) face à fermer.py (gelé), sur les vrais projets de reel.py, avec le même cache.

Cache : construit depuis la fermeture que fermer.py a déjà écrite pour chaque projet (reel/<cas>/nous/fermeture.json : adresse vers
fichier, liens symboliques ; dépôts git exclus) ; ce qui manque (index de PyPI, métadonnées du registre npm) vient du réseau, pour les
deux côtés. Le complément figé de reel.py est donné aux deux quand il existe.
Comparé : code de sortie ; deps/ (chemin et sha256 de chaque fichier) ; fermeture.json octet pour octet ; bom.json octet pour octet
une fois ôtés les ajouts de la pièce S (scope et licenses des composants, dependencies). Les ajouts sont comptés à part.

Usage : python3 -I diff_fermetures.py <binaire fermeture> <dossier de travail> <journal> [cas …]
"""
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time

ICI = pathlib.Path(__file__).resolve().parent
REEL = pathlib.Path.home() / ".cache/supply-chain-argo-l3/fermetures/reel"
# Recopié de reel.py (gelé) : (nom, dépôt, commit, paquets)
CAS = [
    ("npm-setup-node", [{"type": "npm"}]), ("npm-cache", [{"type": "npm"}]), ("pnpm-ni", [{"type": "pnpm"}]),
    ("pnpm-defu", [{"type": "pnpm"}]), ("pip-sigstore", [{"type": "pip", "path": "install"}]),
    ("pip-certbot", [{"type": "pip", "path": "tools"}]), ("uv-sigstore", [{"type": "x-uv"}]), ("uv-docker", [{"type": "x-uv"}]),
    ("cargo-ripgrep", [{"type": "cargo"}]), ("cargo-fd", [{"type": "cargo"}]), ("go-oras", [{"type": "gomod"}]),
    ("go-yq", [{"type": "gomod"}]), ("yarn-traefik", [{"type": "yarn", "path": "webui"}]),
]


def cache(nom, travail):
    d = travail / f"cache-{nom}"
    if d.exists():
        return d
    fj = json.loads((REEL / nom / "nous/fermeture.json").read_text())
    for x in fj["fichiers"]:
        if x["chemin"].startswith("git/"):
            continue
        from urllib.parse import urlsplit
        p = urlsplit(x["url"])
        if p.query or p.fragment or ".." in p.path.split("/"):
            continue
        f = d / p.hostname / p.path.lstrip("/")
        f.parent.mkdir(parents=True, exist_ok=True)
        if not f.exists():
            os.symlink(REEL / nom / "nous/deps" / x["chemin"], f)
    d.mkdir(parents=True, exist_ok=True)
    return d


def deps(d):
    r = {}
    for f in sorted((d / "deps").rglob("*")) if (d / "deps").exists() else []:
        if f.is_file():
            r[f.relative_to(d).as_posix()] = hashlib.sha256(f.read_bytes()).hexdigest()
    return r


def sans_ajouts(bom):
    b = json.loads(bom)
    a = {"dependencies": len(b.pop("dependencies", []))}
    for c in b["components"]:
        for k in ("scope", "licenses"):
            if k in c:
                a[k] = a.get(k, 0) + 1
                c.pop(k)
    return json.dumps(b, indent=1, ensure_ascii=False) + "\n", a


if __name__ == "__main__":
    binaire, travail, journal = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
    choisis = set(sys.argv[4:])
    travail.mkdir(parents=True, exist_ok=True)
    lignes, bilan = [], []
    for nom, paquets in CAS:
        if choisis and nom not in choisis:
            continue
        paquets = [{"path": ".", **p} for p in paquets]
        src, c = REEL / nom / "src", cache(nom, travail)
        comp = REEL / nom / "complement.json"
        o, g = travail / f"oracle-{nom}", travail / f"go-{nom}"
        shutil.rmtree(o, ignore_errors=True)
        shutil.rmtree(g, ignore_errors=True)
        t = time.time()
        po = subprocess.run([sys.executable, "-I", str(ICI / "oracle_cache.py"), str(c), str(src), str(o), json.dumps(paquets)] +
                            ([str(comp)] if comp.exists() else []), capture_output=True, text=True)
        to = time.time() - t
        t = time.time()
        pg = subprocess.run([str(binaire), "fermer", str(src), str(g), json.dumps(paquets), "--cache", str(c)] +
                            (["--complement", str(comp)] if comp.exists() else []), capture_output=True, text=True)
        tg = time.time() - t
        r = [f"== {nom} : oracle code {po.returncode} en {to:.1f} s ({po.stdout.strip() or po.stderr.strip()[-200:]}) ; "
             f"go code {pg.returncode} en {tg:.1f} s ({pg.stdout.strip().splitlines()[0] if pg.stdout.strip() else pg.stderr.strip()[-200:]})"]
        ok = po.returncode == pg.returncode
        if not ok:
            r.append("  ÉCART code de sortie")
        do, dg = deps(o), deps(g)
        if do != dg:
            ok = False
            r.append(f"  ÉCART deps/ : {len(do)} oracle, {len(dg)} go ; en moins {sorted(set(do) - set(dg))[:3]} ; en plus {sorted(set(dg) - set(do))[:3]} ; "
                     f"différents {[k for k in do if k in dg and do[k] != dg[k]][:3]}")
        else:
            r.append(f"  deps/ égaux : {len(do)} fichiers")
        for f in ("fermeture.json",):
            a, b = (o / f), (g / f)
            if a.exists() != b.exists() or a.exists() and a.read_bytes() != b.read_bytes():
                ok = False
                r.append(f"  ÉCART {f}")
            elif a.exists():
                r.append(f"  {f} égal octet pour octet")
        if (o / "bom.json").exists() and (g / "bom.json").exists():
            sg, aj = sans_ajouts((g / "bom.json").read_text())
            if sg != (o / "bom.json").read_text():
                ok = False
                r.append("  ÉCART bom.json (hors ajouts)")
            else:
                r.append(f"  bom.json égal hors ajouts ; ajouts : {aj}")
        bilan.append((nom, ok))
        lignes += r
        print("\n".join(r), flush=True)
    lignes.append(f"bilan : {sum(ok for _, ok in bilan)} cas égaux sur {len(bilan)} ; écarts : {[n for n, ok in bilan if not ok]}")
    print(lignes[-1])
    journal.write_text("\n".join(lignes) + "\n")
