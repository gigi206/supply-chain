"""Vrais projets jamais vus par les lecteurs, à un commit fixé : vrai Hermeto 0.64.0 face à fermer.py (SBOM et fichiers).

Le SBOM est comparé par comparer.py. Les fichiers sont comparés par leur contenu (sha256), hors chemins : chaque archive de
Hermeto doit être chez nous. cargo : Hermeto livre des dossiers extraits, comparés fichier à fichier au contenu de nos .crate.

Usage : reel.py [motif]    Travail : ~/.cache/supply-chain-argo-l3/fermetures/reel
"""
import collections
import datetime
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tarfile
import time
import tomllib

import comparer as C
import fermer as F
import motifs as M
import syft_source as S
from verrous import commun as X
from verrous import yaml_strict

W = S.CACHE / "reel"
HERMETO = pathlib.Path.home() / ".cache/supply-chain-poc/outils/hermeto/bin/hermeto"
GO = pathlib.Path.home() / ".local/share/mise/installs/go/1.24.7/bin"
CARGO = pathlib.Path.home() / ".rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin"
CAS = [
    ("npm-setup-node", "actions/setup-node", "436c65619b12c9e37ff20a4700145cc387898a7d", [{"type": "npm"}]),
    ("npm-cache", "actions/cache", "3edfce9056124e459a23f683a21433670d47daca", [{"type": "npm"}]),
    ("pnpm-ni", "antfu/ni", "40124c2053a6d9c5cf1543803ae774b033bb099a", [{"type": "pnpm"}]),
    ("pnpm-defu", "unjs/defu", "82632b66f5914e9946edce300e10633a3d5c0cb7", [{"type": "pnpm"}]),
    ("pip-sigstore", "sigstore/sigstore-python", "defa55900061bfb156fd7c00f8cffbe65fb0f577", [{"type": "pip", "path": "install"}]),
    ("pip-certbot", "certbot/certbot", "097e840975bb609cfc6db92455fe11f2b0afad9b", [{"type": "pip", "path": "tools"}]),
    ("uv-sigstore", "sigstore/sigstore-python", "cee376355556d4624da1e426598e174f305141a7", [{"type": "x-uv"}]),
    ("uv-docker", "astral-sh/uv-docker-example", "694c26ad90e4cee1d42f4575dc850a4ae056828b", [{"type": "x-uv"}]),
    ("cargo-ripgrep", "BurntSushi/ripgrep", "669cb4c755db20b26c3af3d923c042ae224c7496", [{"type": "cargo"}]),
    ("cargo-fd", "sharkdp/fd", "817a5befa6ec449ca8bcc326604187295d2004fa", [{"type": "cargo"}]),
    ("go-oras", "oras-project/oras", "2b62263133476bf102d6d3437a2e657421852834", [{"type": "gomod"}]),
    ("go-yq", "mikefarah/yq", "c6afd2face8b63d3c194feb626e1963a6ae1ce76", [{"type": "gomod"}]),
    ("yarn-traefik", "traefik/traefik", "1267c74a119e2117c8a950b360503983ec8fed8a", [{"type": "yarn", "path": "webui"}]),
]
NODE = pathlib.Path.home() / ".local/share/mise/installs/node/22.22.0/bin"
YARN = pathlib.Path.home() / ".cache/supply-chain-poc/outils/corepack/v1/yarn/4.18.0/yarn.js"  # lu dans le cache de la brique 03, jamais modifié


def heure():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%H:%M:%SZ")


def sources(nom, depot, commit):
    d = W / nom / "src"
    if d.exists():
        return d
    d.mkdir(parents=True)
    tgz = W / nom / "src.tgz"
    with open(tgz, "wb") as f:
        subprocess.run(["gh", "api", f"repos/{depot}/tarball/{commit}"], stdout=f, check=True)
    with tarfile.open(tgz) as t:
        for m in t:
            m.name = m.name.partition("/")[2]
            if m.name:
                t.extract(m, d, filter="data")
    tgz.unlink()
    return d


def depot_hermeto(nom, src):
    """Copie en dépôt git, origine canonique servie par un clone local (comme les essais de Hermeto)."""
    r, o = W / nom / "depot", W / nom / "origine.git"
    if r.exists():
        return r
    shutil.copytree(src, r, symlinks=True)
    env = {"PATH": "/usr/bin:/bin", "HOME": str(W), "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
           **{f"GIT_{q}_{k}": v for q in ("AUTHOR", "COMMITTER") for k, v in (("NAME", "banc"), ("EMAIL", "banc@example.invalid"), ("DATE", "1970-01-01T00:00:00+00:00"))}}
    u = "https://git.example.invalid/hermeto-tests/scenario.git"

    def git(*a):
        subprocess.run(["/usr/bin/git", "-C", str(r), *a], env=env, check=True, capture_output=True)

    git("init", "-q")
    git("config", "gc.auto", "0")
    git("add", "-A", "-f")
    git("commit", "-q", "-m", "banc")
    subprocess.run(["/usr/bin/git", "clone", "-q", "--bare", str(r), str(o)], env=env, check=True, capture_output=True)
    git("remote", "add", "origin", u)
    git("config", f"url.{o.as_uri()}.insteadOf", u)
    git("config", "protocol.file.allow", "always")
    return r


def hermeto(nom, depot, paquets):
    out = W / nom / "hermeto"
    if out.exists():
        shutil.rmtree(out, onexc=lambda f, p, e: (os.chmod(pathlib.Path(p).parent, 0o700), os.chmod(p, 0o700), f(p)))
    tmp = W / "tmp"
    tmp.mkdir(exist_ok=True)
    t = time.time()
    # yarn : un script qui lance la version exacte demandée par le projet (packageManager), sans installation
    (W / "outils").mkdir(exist_ok=True)
    (W / "outils/yarn").write_text(f'#!/bin/sh\nexec {NODE}/node {YARN} "$@"\n')
    (W / "outils/yarn").chmod(0o755)
    p = subprocess.run([str(HERMETO), "--log-level", "warning", "fetch-deps", "--source", str(depot), "--output", str(out), json.dumps(paquets)],
                       env={"PATH": f"{W}/outils:{GO}:{CARGO}:{NODE}:/usr/bin:/bin", "HOME": str(W / "maison"), "TMPDIR": str(tmp), "PYTHONDONTWRITEBYTECODE": "1", "LC_ALL": "C.UTF-8"},
                       capture_output=True, text=True, timeout=1500)
    return out, p.returncode, (p.stderr or p.stdout)[-600:], time.time() - t


def contenus(d):
    """{sha256: [chemins]} des fichiers d'un arbre."""
    r = collections.defaultdict(list)
    for f in sorted(d.rglob("*")):
        if f.is_file() and not f.is_symlink():
            r[hashlib.sha256(f.read_bytes()).hexdigest()].append(f.relative_to(d).as_posix())
    return r


def crates(d):
    """{(dossier nom-version, chemin): sha256} du contenu de nos .crate."""
    r = {}
    for f in sorted((d / "deps/cargo").glob("*.crate")):
        with tarfile.open(f) as t:
            for m in t:
                if m.isreg():
                    tete, _, reste = m.name.partition("/")
                    r[(tete, reste)] = hashlib.sha256(t.extractfile(m).read()).hexdigest()
    return r


def contenus_git(d):
    """{nom du paquet de Cargo.toml: {chemin dans le paquet: sha256}} de nos dépendances git : fichiers du commit, lus dans le dépôt
    livré (.git.tar, depuis les corrections de l'outil), ou dans le tar de git archive (PHP)."""
    r = {}
    for f in sorted((d / "deps/git").glob("*.tar")):
        if f.name.endswith(".git.tar"):
            commit = f.name[-48:-8]
            fs = {"source/" + c: x for c, x in F.fichiers_du_commit(F.lire_depot_tar(f.read_bytes()), commit).items()}
        else:
            with tarfile.open(f) as t:
                fs = {m.name: t.extractfile(m).read() for m in t if m.isreg()}
        for n, b in fs.items():
            if n.endswith("/Cargo.toml"):
                try:
                    paquet = tomllib.loads(b.decode()).get("package") or {}
                except (tomllib.TOMLDecodeError, UnicodeDecodeError):
                    continue
                if paquet.get("name"):
                    pre = n[:-len("Cargo.toml")]
                    r[paquet["name"]] = {x[len(pre):]: hashlib.sha256(c).hexdigest() for x, c in fs.items() if x.startswith(pre)}
    return r


def fichiers(nom, h, nous, paquets):
    """Archives de Hermeto absentes chez nous, par nature ; nombre de retrouvées ; chez nous seuls."""
    la = {f["sha256"] for f in json.loads((nous / "fermeture.json").read_text())["fichiers"]}
    abs_, trouve, ignore = [], 0, collections.Counter()
    genres = {p["type"] for p in paquets}
    if (h / "deps/cargo").is_dir():
        c, g = crates(nous), contenus_git(nous)
        for f in sorted((h / "deps/cargo").rglob("*")):
            if not f.is_file():
                continue
            rel = f.relative_to(h / "deps/cargo")
            if f.name == ".cargo-checksum.json":
                ignore["cargo-checksum.json"] += 1
                continue
            k = (rel.parts[0], "/".join(rel.parts[1:]))
            s = hashlib.sha256(f.read_bytes()).hexdigest()
            paquet = next((x for x in g if rel.parts[0].startswith(x + "-") and rel.parts[0][len(x) + 1:len(x) + 2].isdigit()), None)
            if c.get(k) == s or (paquet and g[paquet].get(k[1]) == s):
                trouve += 1
            elif paquet and k[1] == "Cargo.toml":
                ignore["Cargo.toml d'un paquet git, réécrit par cargo vendor"] += 1
            else:
                abs_.append("/".join(k))
    for s, chemins in contenus(h / "deps").items():
        if chemins[0].startswith("cargo/"):
            continue
        ext = chemins[0].rsplit("/", 1)[-1]
        if "gomod" in genres and (not ext.endswith((".zip", ".mod"))):
            ignore[".".join(ext.rsplit(".", 1)[-1:]) if "sumdb" not in chemins[0] else "sumdb"] += 1
            continue
        if s in la:
            trouve += 1
        else:
            abs_.append(chemins[0])
    return abs_, trouve, dict(ignore)


def sans_composant(nous, bom):
    """Classe éliminatoire 2 : fichier de la fermeture dont aucun composant ne porte le sha256, hors go.mod du graphe (métadonnées)."""
    la = {h["content"] for c in bom["components"] for h in c.get("hashes", []) if h["alg"] == "SHA-256"}
    return [f["chemin"] for f in json.loads((nous / "fermeture.json").read_text())["fichiers"]
            if f["sha256"] not in la and "métadonnées du graphe" not in f["preuve"]]


if __name__ == "__main__":
    motif = sys.argv[1] if len(sys.argv) > 1 else ""
    W.mkdir(parents=True, exist_ok=True)
    (W / "maison").mkdir(exist_ok=True)
    tot = collections.Counter()
    for nom, depot, commit, paquets in CAS:
        if motif not in nom:
            continue
        paquets = [{"path": ".", **p} for p in paquets]
        src = sources(nom, depot, commit)
        out, code, err, dh = hermeto(nom, depot_hermeto(nom, src), paquets)
        nous = W / nom / "nous"
        if nous.exists():
            shutil.rmtree(nous)
        t = time.time()
        try:
            comp = {}
            if "yarn" in {p["type"] for p in paquets}:
                # paquets à conditions, sans checksum dans le verrou : complément relevé une fois (confiance au relevé), puis figé
                fc = W / nom / "complement.json"
                if not fc.exists():
                    fc.write_text(json.dumps(F.proposer(src, paquets)[0]))
                comp = json.loads(fc.read_text())
                print(f"  complément : {len(comp)} entrées")
            f, faits, b = F.fermer(src, nous, paquets, complement=comp)
            refus = [f"{x['purl']} : {x['raison']}" for x in f.refus]
        except (X.Refus, yaml_strict.Illisible) as e:
            refus, faits = [f"REFUS : {e}"], None
        dn = time.time() - t
        print(f"== {nom} {depot}@{commit[:8]} {heure()} ; Hermeto code {code} en {dh:.0f} s ; nous en {dn:.0f} s")
        if refus:
            print(f"  nos refus : {len(refus)}", *refus[:6], sep="\n    ")
        if code:
            print("  Hermeto : " + err.strip().replace("\n", " ")[-400:])
            tot["Hermeto refuse"] += 1
        if code or faits is None:
            tot["cas non comparés"] += 1
            continue
        bom = json.loads((out / "bom.json").read_text())
        # le SBOM comparé est celui qui est écrit, relu du disque
        ecrit = json.loads((nous / "bom.json").read_text())
        r = C.comparer(bom, C.candidat_bom(ecrit))
        orphelins = sans_composant(nous, ecrit)
        sans = [(k, x) for k in C.ELIMINATOIRES for x in r[k] if not M.motif(nom, k, x)]
        print("  " + S.ligne("sbom", nom, r) + f"|sans motif {len(sans)}")
        for k in C.ELIMINATOIRES + ("EN_PLUS", "PROPRIETE"):
            for x in r[k][:8]:
                print(f"    {k}|{'|'.join(str(y) for y in x)}")
        # yarn : Hermeto garde les zips convertis par yarn, nous les .tgz du registre ; pas comparables par contenu
        abs_, trouve, ign = ([], 0, {"zips de yarn": len(list((out / "deps").rglob("*.zip")))}) if "yarn" in {p["type"] for p in paquets} else fichiers(nom, out, nous, paquets)
        n = len(json.loads((nous / "fermeture.json").read_text())["fichiers"])
        print(f"  fichiers : {trouve} de Hermeto retrouvés, {len(abs_)} absents, {n} chez nous ; hors comparaison {ign}")
        for x in abs_[:8]:
            print(f"    FICHIER_ABSENT|{x}")
        print(f"  fichiers de notre fermeture sans composant : {len(orphelins)} {orphelins[:3]}")
        tot["cas"] += 1
        tot["cas KO"] += bool(sans or abs_ or orphelins)
        tot["fichiers sans composant"] += len(orphelins)
        tot["fichiers retrouvés"] += trouve
        tot["fichiers absents"] += len(abs_)
        tot["refus"] += len(refus)
        for k in r:
            tot[k] += len(r[k])
        sys.stdout.flush()
    print("BILAN|" + json.dumps(tot, ensure_ascii=False))
