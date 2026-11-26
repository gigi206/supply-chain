"""Télécharge la fermeture d'un projet d'après ses verrous, vérifie chaque fichier, écrit le SBOM (CycloneDX 1.6, avec empreintes).

Usage : fermer.py <sources> <sortie> '<[{"type": …, "path": …, …}]>' [--complement f.json] [--reglage f.json] [--roues]
        fermer.py --proposer <sources> '<[…]>'   (complément à relire, sur la sortie standard)
        fermer.py --deballer <sortie> <dossier>   (à la construction : dépôts git nus et réglage git ; écrit le chemin du réglage)

Règles : https seulement ; hôtes de HOTES et du réglage relu seulement, redirections comprises ; rien n'est écrit avant d'avoir été vérifié ; une
entrée sans empreinte est refusée, sauf si le complément relu (f.json : {adresse ou purl: {"sha256": hex}}) en donne une. Aucun code du projet
ni d'une dépendance n'est exécuté ; aucun gestionnaire de paquets n'est lancé. git sert aux dépendances git, sans configuration
du poste, sans crochet, sans sous-module, en https, à un commit entier ; chaque objet atteint est relu et son nom recalculé.

Réglage relu (f.json, hors des sources du projet) : {"hotes": [nom d'hôte], "depots_maven": [adresse https], "roues": {"python": "3.13",
"machine": "x86_64"}}. Il est recopié dans fermeture.json.

Sortie : deps/<format>/… (Go : deps/gomod/pkg/mod/cache/download/…, et archives npm du registre d'un package-lock à plat, deps/npm/<nom>-<version>.tgz,
comme Hermeto 0.64.0 ; correction 15), bom.json, fermeture.json (adresse, taille, sha256 et preuve de chaque fichier ; noms de références git ; vendor/ de Go ;
réglage), maven-sommes/checksums.sha256 (sommes de confiance de Maven, recalculées de fermeture.json).
Dépendance git : deps/git/<dépôt>-<commit>.git.tar, dépôt nu superficiel écrit par l'outil (objets libres, deflate « stocké », tar trié,
dates et propriétaires à 0) ; PHP : deps/git/<dépôt>-<commit>.tar (git archive : contenu de la distribution).
"""
import base64
import collections
import concurrent.futures
import hashlib
import io
import json
import os
import pathlib
import posixpath
import re
import shutil
import struct
import subprocess
import sys
import tarfile
import threading
import urllib.error
import urllib.parse
import urllib.request
import zipfile
import zlib

import verrous
from verrous import commun as X
from verrous import yaml_strict
from verrous.autres import echappe

HOTES = {"proxy.golang.org", "storage.googleapis.com", "registry.npmjs.org", "registry.yarnpkg.com", "npm.jsr.io", "pypi.org",
         "files.pythonhosted.org", "static.crates.io", "rubygems.org", "repo.maven.apache.org", "repo1.maven.org",
         "maven-central.storage-download.googleapis.com", "github.com", "codeload.github.com", "objects.githubusercontent.com",
         "release-assets.githubusercontent.com", "api.github.com", "center2.conan.io", "gitlab.com", "api.nuget.org"}
TAILLE = 1 << 30
FORTES = {"sha224", "sha256", "sha384", "sha512", "sha3_224", "sha3_256", "sha3_384", "sha3_512", "h1"}
OPT = ("requirements_files", "requirements_build_files", "workspaces", "arbre")
REGLAGE = {}  # réglage relu du passage en cours (posé et retiré par fermer)
POM_DERIVE = ".pom absent du verrou (dérivé de l'artefact)"
# Correction 15 : arborescence de Hermeto 0.64.0 (lue dans son code) pour ce que le service consomme. Go : le cache de téléchargement de
# GOMODCACHE ; npm : archives du registre (ses deux hôtes, pas npm.jsr.io) d'un package-lock, à plat.
GO = "gomod/pkg/mod/cache/download"
REGISTRES_HERMETO = ("registry.npmjs.org", "registry.yarnpkg.com")
# git : /usr/bin/git, ou FERMER_GIT (chemin absolu) ; jamais une recherche dans le PATH (correction 15)
GIT = os.environ.get("FERMER_GIT") or "/usr/bin/git"
TRANSPORT = re.compile(r"could not resolve host|failed to connect|connection (?:reset|refused|timed out)|timed out|early eof|rpc failed|"
                       r"unexpected disconnect|remote end hung up|gnutls|ssl|tls|transfer closed|recv failure|empty reply|http/2 stream|"
                       r"returned error: (?:5\d\d|429)", re.I)


class HorsListe(X.Refus):
    """Redirection vers une adresse hors de la liste revue : levée par _Redir, reprise par get avec l'adresse demandée (correction 14)."""


class _Redir(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        try:
            controler_url(newurl)
        except X.Refus as x:
            raise HorsListe(f"{x}") from None
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def controler_url(u):
    p = urllib.parse.urlsplit(u)
    if p.scheme != "https" or p.username or p.port not in (None, 443) or p.hostname not in HOTES | set(REGLAGE.get("hotes", ())):
        raise X.Refus(f"adresse hors de la liste revue : {u[:160]}")


def get(u, accept=None):
    """Une redirection hors de la liste est refusée sous l'adresse demandée, sans la cible : un miroir tiré au hasard et ses paramètres de
    session rendraient la raison différente à chaque passage (correction 14). Un refus HTTP garde l'erreur reçue en cause (__cause__.code)."""
    controler_url(u)
    req = urllib.request.Request(u, headers={"User-Agent": "fermeture", **({"Accept": accept} if accept else {})})
    for essai in range(3):
        try:
            with urllib.request.build_opener(_Redir()).open(req, timeout=60) as r:
                b = r.read(TAILLE + 1)
            break
        except HorsListe:
            raise X.Refus(f"redirection hors de la liste revue depuis {u[:160]}") from None
        except urllib.error.HTTPError as e:
            if e.code < 500 and e.code != 429 or essai == 2:
                e.close()
                raise X.Refus(f"{u[:160]} : {e.code}") from e
        except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
            if isinstance(getattr(e, "reason", None), X.Refus):
                raise e.reason
            if essai == 2:
                raise X.Refus(f"{u[:160]} : {e}")
    if len(b) > TAILLE:
        raise X.Refus(f"{u[:160]} : trop gros")
    return b


# --- réglage relu ---

def valider_reglage(d):
    X.est_dict(d, "réglage")
    if set(d) - {"hotes", "depots_maven", "roues"}:
        raise X.Refus(f"réglage : clés non prévues {sorted(set(d) - {'hotes', 'depots_maven', 'roues'})}")
    r, hotes = {}, d.get("hotes") or []
    if not isinstance(hotes, list) or not all(isinstance(h, str) and re.fullmatch(r"(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}", h) for h in hotes):
        raise X.Refus(f"réglage : hôte illisible {hotes!r}"[:200])
    if hotes:
        r["hotes"] = sorted(set(hotes))
    depots = d.get("depots_maven") or []
    if not isinstance(depots, list):
        raise X.Refus("réglage : depots_maven doit être une liste")
    for u in depots:
        p = urllib.parse.urlsplit(u) if isinstance(u, str) else None
        if not p or p.scheme != "https" or p.username or p.port not in (None, 443) or p.query or p.fragment or p.hostname not in HOTES | set(hotes):
            raise X.Refus(f"réglage : dépôt Maven non prévu {u!r}"[:200])
    if depots:
        r["depots_maven"] = [u.rstrip("/") for u in depots]
    c = d.get("roues")
    if c is not None:
        X.est_dict(c, "réglage, roues")
        if set(c) != {"python", "machine"} or not re.fullmatch(r"3\.\d{1,2}", str(c["python"])) or c["machine"] not in ("x86_64", "aarch64"):
            raise X.Refus(f"réglage : cible des roues illisible {c!r}"[:200])
        r["roues"] = {"python": c["python"], "machine": c["machine"]}
    return r


def lire_reglage(f, src):
    """Le réglage est relu à part : un fichier posé dans les sources du projet est refusé."""
    p, src = pathlib.Path(f).resolve(), pathlib.Path(src).resolve()
    if p == src or src in p.parents:
        raise X.Refus("réglage posé dans les sources du projet")
    return valider_reglage(X.lire_json(X.texte(p)))


# --- empreintes ---

def h1_zip(b):
    """dirhash « h1 » de Go d'une archive de module."""
    with zipfile.ZipFile(io.BytesIO(b)) as z:
        noms = [i.filename for i in z.infolist() if not i.filename.endswith("/")]
        if len(set(noms)) != len(noms):
            raise X.Refus("archive Go à noms en double")
        s = hashlib.sha256()
        for n in sorted(noms):
            s.update(f"{hashlib.sha256(z.read(n)).hexdigest()}  {n}\n".encode())
    return base64.b64encode(s.digest()).decode()


def h1_mod(b):
    return base64.b64encode(hashlib.sha256(f"{hashlib.sha256(b).hexdigest()}  go.mod\n".encode()).digest()).decode()


def verifier(b, hashes):
    """Toutes les empreintes données doivent être justes ; une au moins doit être forte. Renvoie les noms vérifiés."""
    ok = []
    for alg, v in hashes.items():
        calc = h1_zip(b) if alg == "h1" else hashlib.new(alg, b).hexdigest()
        if calc != v:
            raise X.Refus(f"empreinte {alg} fausse : attendu {v[:24]}…, reçu {calc[:24]}…")
        ok.append(alg)
    if not set(ok) & FORTES:
        raise X.Refus(f"aucune empreinte forte vérifiée ({ok or 'aucune'})")
    return ok


def verifier_parmi(b, valeurs):
    """Gradle : pour chaque algorithme, la valeur calculée doit être l'une des admises (also-trust). Renvoie {alg: valeur}."""
    ok = {}
    for alg, vs in sorted(valeurs.items()):
        calc = hashlib.new(alg, b).hexdigest()
        if calc not in vs:
            raise X.Refus(f"empreinte {alg} fausse : reçu {calc[:24]}…, aucune des {len(vs)} admises")
        ok[alg] = calc
    if not set(ok) & FORTES:
        raise X.Refus("aucune empreinte forte vérifiée")
    return ok


def nuget_sans_signature(b):
    """Le .nupkg sans son entrée .signature.p7s (la dernière), en-têtes recalés : c'est ce que mesure contentHash. Sans signature : inchangé."""
    try:
        return _nuget_sans_signature(b)
    except struct.error:
        raise X.Refus("nupkg : zip tronqué")


def _nuget_sans_signature(b):
    e = b.rfind(b"PK\x05\x06")
    if e < 0 or len(b) - e < 22:
        raise X.Refus("nupkg : fin de répertoire absente")
    _, disque, disque_cd, n_ici, n, taille_cd, debut_cd, lcom = struct.unpack("<IHHHHIIH", b[e:e + 22])
    if n == 0xFFFF or debut_cd == 0xFFFFFFFF or disque or disque_cd or n_ici != n or debut_cd + taille_cd != e:
        raise X.Refus("nupkg : forme non prévue (zip64, multidisque ou répertoire décalé)")
    recs, i = [], debut_cd
    for _ in range(n):
        if b[i:i + 4] != b"PK\x01\x02":
            raise X.Refus("nupkg : répertoire illisible")
        ln, lx, lc = struct.unpack("<HHH", b[i + 28:i + 34])
        recs.append((i, 46 + ln + lx + lc, b[i + 46:i + 46 + ln], struct.unpack("<I", b[i + 42:i + 46])[0]))
        i += 46 + ln + lx + lc
    sig = [r for r in recs if r[2] == b".signature.p7s"]
    if not sig:
        return b
    if len(sig) > 1:
        raise X.Refus("nupkg : deux signatures")
    _, lr, _, off = sig[0]
    if b[off:off + 4] != b"PK\x03\x04":
        raise X.Refus("nupkg : en-tête local de la signature illisible")
    taille_c = struct.unpack("<I", b[off + 18:off + 22])[0]
    ln, lx = struct.unpack("<HH", b[off + 26:off + 30])
    if off + 30 + ln + lx + taille_c != debut_cd:
        raise X.Refus("nupkg : la signature n'est pas la dernière entrée")
    lg = debut_cd - off
    r = bytearray(b[:off])
    for i, l, nom, o in recs:
        if nom != b".signature.p7s":
            x = bytearray(b[i:i + l])
            if o > off:
                raise X.Refus("nupkg : entrée après la signature")
            r += x
    return bytes(r + struct.pack("<IHHHHIIH", 0x06054b50, 0, 0, n - 1, n - 1, taille_cd - lr, debut_cd - lg, lcom) + b[e + 22:])


def sur(nom):
    if not re.fullmatch(r"[A-Za-z0-9@!+._~][A-Za-z0-9@!+._~/-]*", nom) or ".." in pathlib.PurePosixPath(nom).parts:
        raise X.Refus(f"nom de fichier non prévu : {nom!r}")
    return nom


def cle_complement(e):
    """Un complément porte sur un fichier : son adresse quand le verrou la donne (un gem a un fichier par plateforme), sinon la PURL."""
    return e["url"] or X.purl(e)


# --- git : dépôt superficiel écrit par l'outil ---

def https_de(depot):
    return re.sub(r"^ssh://git@|^git@([^:]+):", lambda m: "https://" + (m.group(1) + "/" if m.group(1) else ""), depot)


def objets_git(git, commit):
    """({nom: (type, contenu)}, sous-modules) des objets atteints depuis le commit. Chaque nom est recalculé (sha1 de « type taille\\0contenu ») ;
    la fermeture (commit, arbres, blobs) est parcourue par l'outil, sans croire rev-list. Refus si un objet manque ou ne suit pas son nom."""
    noms = [l.split()[0] for l in git("rev-list", "--objects", "--no-walk", commit).decode(errors="replace").splitlines() if l.strip()]
    s, lu, i = git("cat-file", "--batch", input="".join(n + "\n" for n in noms).encode()), {}, 0
    while i < len(s):
        j = s.index(b"\n", i)
        t = s[i:j].decode(errors="replace").split()
        if len(t) != 3:
            raise X.Refus(f"git : objet absent {t[0][:12] if t else '?'}")
        nom, genre, taille = t[0], t[1], int(t[2])
        c = s[j + 1:j + 1 + taille]
        i = j + 2 + taille
        if hashlib.sha1(f"{genre} {taille}\0".encode() + c).hexdigest() != nom:
            raise X.Refus(f"git : objet {nom[:12]} ne suit pas son nom")
        lu[nom] = (genre, c)
    if lu.get(commit, ("",))[0] != "commit":
        raise X.Refus("git : commit absent")
    m = re.match(rb"tree ([0-9a-f]{40})\n", lu[commit][1])
    if not m:
        raise X.Refus("git : commit illisible")
    pile, vus, liens = [m.group(1).decode()], {commit}, 0
    while pile:
        a = pile.pop()
        if a in vus:
            continue
        if lu.get(a, ("",))[0] != "tree":
            raise X.Refus(f"git : arbre absent {a[:12]}")
        vus.add(a)
        x, k = lu[a][1], 0
        while k < len(x):
            sp, nul = x.index(b" ", k), x.index(b"\0", k)
            mode, nom, k = x[k:sp], x[nul + 1:nul + 21].hex(), nul + 21
            if mode == b"160000":
                liens += 1
            elif mode == b"40000":
                pile.append(nom)
            elif lu.get(nom, ("",))[0] == "blob":
                vus.add(nom)
            else:
                raise X.Refus(f"git : blob absent {nom[:12]}")
    return {n: lu[n] for n in vus}, liens


def deflate_stocke(x):
    """zlib sans compression (blocs « stockés »), écrit ici : le même octet pour octet, quelle que soit la bibliothèque zlib."""
    r = bytearray(b"\x78\x01")
    blocs = [x[i:i + 0xFFFF] for i in range(0, len(x), 0xFFFF)] or [b""]
    for k, b in enumerate(blocs):
        r += bytes([k == len(blocs) - 1]) + struct.pack("<HH", len(b), len(b) ^ 0xFFFF) + b
    return bytes(r + struct.pack(">I", zlib.adler32(x)))


CONFIG_DEPOT = "[core]\n\trepositoryformatversion = 0\n\tbare = true\n"


def depot_tar(objets, commit):
    """Dépôt nu superficiel : objets libres, shallow, HEAD détaché sur le commit, aucune référence ni configuration du poste."""
    f = {"HEAD": f"{commit}\n".encode(), "config": CONFIG_DEPOT.encode(), "shallow": f"{commit}\n".encode()}
    for n, (genre, c) in objets.items():
        f[f"objects/{n[:2]}/{n[2:]}"] = deflate_stocke(f"{genre} {len(c)}\0".encode() + c)
    dossiers = {"objects", "refs", "refs/heads", "refs/tags"} | {f"objects/{n[:2]}" for n in objets}
    b = io.BytesIO()
    with tarfile.open(fileobj=b, mode="w", format=tarfile.USTAR_FORMAT) as t:
        for nom in sorted(dossiers | set(f)):
            i = tarfile.TarInfo(nom)
            i.mtime, i.uid, i.gid, i.uname, i.gname = 0, 0, 0, "", ""
            if nom in dossiers:
                i.type, i.mode = tarfile.DIRTYPE, 0o755
                t.addfile(i)
            else:
                i.mode, i.size = 0o644, len(f[nom])
                t.addfile(i, io.BytesIO(f[nom]))
    return b.getvalue()


def lire_depot_tar(b):
    """{nom: (type, contenu)} d'un .git.tar de l'outil, chaque nom recalculé ; refus de tout membre non prévu."""
    r = {}
    with tarfile.open(fileobj=io.BytesIO(b)) as t:
        for m in t:
            if m.isdir() and m.name in ("objects", "refs", "refs/heads", "refs/tags") or m.isdir() and re.fullmatch(r"objects/[0-9a-f]{2}", m.name):
                continue
            if not m.isreg() or not re.fullmatch(r"objects/[0-9a-f]{2}/[0-9a-f]{38}|HEAD|config|shallow", m.name):
                raise X.Refus(f".git.tar : membre non prévu {m.name!r}")
            if m.name.startswith("objects/"):
                x = zlib.decompress(t.extractfile(m).read())
                tete, _, c = x.partition(b"\0")
                genre, taille = tete.decode().split()
                n = m.name[8:10] + m.name[11:]
                if int(taille) != len(c) or hashlib.sha1(x).hexdigest() != n:
                    raise X.Refus(f".git.tar : objet {n[:12]} ne suit pas son nom")
                r[n] = (genre, c)
    return r


def fichiers_du_commit(objets, commit):
    """{chemin: contenu} des fichiers ordinaires du commit (ni liens symboliques ni sous-modules), lus dans les objets."""
    r, pile = {}, [("", re.match(rb"tree ([0-9a-f]{40})", objets[commit][1]).group(1).decode())]
    while pile:
        pre, a = pile.pop()
        x, k = objets[a][1], 0
        while k < len(x):
            sp, nul = x.index(b" ", k), x.index(b"\0", k)
            mode, nom, h, k = x[k:sp], x[sp + 1:nul].decode(errors="surrogateescape"), x[nul + 1:nul + 21].hex(), nul + 21
            if mode == b"40000":
                pile.append((pre + nom + "/", h))
            elif mode in (b"100644", b"100755"):
                r[pre + nom] = objets[h][1]
    return r


def norm_depot(d):
    """Forme comparable d'une adresse de dépôt : hôte/chemin, en minuscules, sans .git (formes courtes de npm comprises)."""
    d = d.strip().lower()
    d = re.sub(r"^git\+", "", d)
    d = re.sub(r"^github:", "github.com/", d)
    d = re.sub(r"^(?:https?|ssh|git)://(?:[^@/]+@)?", "", d)
    d = re.sub(r"^[^@/:]+@([^:]+):", r"\1/", d)
    if re.fullmatch(r"[a-z0-9_.-]+/[a-z0-9_.-]+", d):
        d = "github.com/" + d
    return d.rstrip("/").removesuffix(".git")


NOM_REF = re.compile(r"[A-Za-z0-9._][A-Za-z0-9._/-]{0,200}")


def references(src, faits):
    """{adresse https: {nom: commit}} : noms de branche ou d'étiquette donnés pour un commit rapatrié par Cargo.lock (?branch=, ?tag=, ?rev=),
    Gemfile.lock (branch:, tag:, ref:) et package.json (#ref). Rien n'est deviné : un nom absent de ces fichiers n'est pas posé."""
    voulus = {}
    for e in faits:
        if e["source"] == "git" and e["commit"] and e["type"] != "composer" and isinstance(e["depot"], str):
            voulus.setdefault(norm_depot(e["depot"]), {})[e["commit"]] = https_de(e["depot"])
    r = {}

    def ajouter(depot, nom, commit):
        u = voulus.get(norm_depot(depot), {}).get(commit)
        if not u or not NOM_REF.fullmatch(nom) or ".." in nom or nom.endswith((".lock", "/")) or re.fullmatch(r"[0-9a-f]{40}", nom):
            return
        if r.setdefault(u, {}).setdefault(nom, commit) != commit:
            raise X.Refus(f"référence {nom} de {u} vers deux commits")

    if not voulus:
        return r
    for f in sorted(src.rglob("Cargo.lock")):
        for m in re.finditer(r'"git\+([^"?#]+)\?([^"#]*)#([0-9a-f]{40})"', X.texte(f)):
            for k, v in urllib.parse.parse_qsl(m.group(2)):
                if k in ("branch", "tag", "rev"):
                    ajouter(m.group(1), v, m.group(3))
    for f in sorted(src.rglob("Gemfile.lock")):
        for bloc in re.split(r"\n(?=\S)", X.texte(f)):
            if bloc.startswith("GIT\n"):
                c = dict(re.findall(r"^  (remote|revision|branch|tag|ref): (\S+)$", bloc, re.M))
                for k in ("branch", "tag", "ref"):
                    if k in c and "remote" in c and "revision" in c:
                        ajouter(c["remote"], c[k], c["revision"])
    for f in sorted(src.rglob("package.json")):
        if "node_modules" in f.parts:
            continue
        try:
            d = X.lire_json(X.texte(f))
        except X.Refus:
            continue
        for k in ("dependencies", "devDependencies", "optionalDependencies", "peerDependencies"):
            for v in (d.get(k) or {}).values() if isinstance(d, dict) and isinstance(d.get(k), dict) else ():
                if isinstance(v, str) and "#" in v:
                    depot, _, nom = v.partition("#")
                    commits = voulus.get(norm_depot(depot), {})
                    if len(commits) == 1 and not nom.startswith("semver:"):
                        ajouter(depot, nom, next(iter(commits)))
    return r


CONFIG_SERVI = CONFIG_DEPOT + "[gc]\n\tauto = 0\n[uploadpack]\n\tallowAnySHA1InWant = true\n\tallowFilter = true\n"


def deballer(sortie, dest):
    """À la construction : un dépôt nu par adresse depuis les .git.tar de la fermeture (sha256 et objets recontrôlés), plusieurs commits
    d'un même dépôt réunis, références de fermeture.json posées, plus refs/commits/<sha> pour chaque commit livré (npm le cherche par
    ls-remote ; ce nom n'entre dans aucune règle de nom court de git) ; puis le réglage git (insteadOf, file seulement). Renvoie le réglage."""
    sortie, dest = pathlib.Path(sortie), pathlib.Path(dest)
    f = json.loads((sortie / "fermeture.json").read_text())
    depots = {}
    for x in sorted(f["fichiers"], key=lambda x: x["chemin"]):
        m = re.fullmatch(r"git/(.+)-([0-9a-f]{40})\.git\.tar", x["chemin"])
        if not m:
            continue
        b = (sortie / "deps" / x["chemin"]).read_bytes()
        if hashlib.sha256(b).hexdigest() != x["sha256"]:
            raise X.Refus(f"{x['chemin']} : sha256 différent de fermeture.json")
        g, commits = depots.setdefault(x["url"], (dest / (m.group(1) + ".git"), []))
        commits.append(m.group(2))
        for n, (genre, c) in lire_depot_tar(b).items():
            p = g / "objects" / n[:2] / n[2:]
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_bytes(deflate_stocke(f"{genre} {len(c)}\0".encode() + c))
    t = "[safe]\n\tdirectory = *\n[protocol]\n\tallow = never\n[protocol \"file\"]\n\tallow = always\n"
    for u, (g, commits) in sorted(depots.items()):
        for d in ("refs/heads", "refs/tags"):
            (g / d).mkdir(parents=True, exist_ok=True)
        (g / "HEAD").write_text(commits[0] + "\n")
        (g / "shallow").write_text("".join(c + "\n" for c in sorted(set(commits))))
        (g / "config").write_text(CONFIG_SERVI)
        (g / "refs/commits").mkdir(parents=True, exist_ok=True)
        for c in sorted(set(commits)):
            (g / "refs/commits" / c).write_text(c + "\n")
        for nom, c in sorted((f.get("references") or {}).get(u, {}).items()):
            for d in ("refs/heads", "refs/tags"):
                (g / d / nom).parent.mkdir(parents=True, exist_ok=True)
                (g / d / nom).write_text(c + "\n")
        base = u.removesuffix(".git")
        ssh = re.sub(r"^https://([^/]+)/", r"git@\1:", base)
        formes = [base, base + ".git", re.sub(r"^https://", "ssh://git@", base), re.sub(r"^https://", "ssh://git@", base) + ".git", ssh, ssh + ".git"]
        t += f'[url "{g.resolve().as_uri()}"]\n' + "".join(f"\tinsteadOf = {x}\n" for x in formes)
    (dest / "gitconfig").write_text(t)
    return dest / "gitconfig"


# --- conan : recettes de ConanCenter et sources de conandata.yml ---

CONAN = "https://center2.conan.io/v2/conans"
CONAN_FICHIERS = ("conanmanifest.txt", "conanfile.py", "conan_export.tgz", "conan_sources.tgz")


def membres_tgz(b):
    """{nom: md5} des fichiers ordinaires d'un .tgz de recette ; tout autre membre (lien, périphérique) refusé."""
    r = {}
    try:
        with tarfile.open(fileobj=io.BytesIO(b), mode="r:gz") as t:
            for m in t:
                if m.isdir():
                    continue
                if not m.isreg():
                    raise X.Refus(f"conan : membre non ordinaire {m.name[:80]!r}")
                if m.name in r:
                    raise X.Refus(f"conan : membre en double {m.name[:80]!r}")
                r[m.name] = hashlib.md5(t.extractfile(m).read()).hexdigest()
    except (tarfile.TarError, OSError, EOFError, zlib.error) as x:
        raise X.Refus(f"conan : archive illisible : {x}")
    return r


def recette_conan(e):
    """Recette conan à la révision du verrou, depuis ConanCenter, contrôlée en entier : {fichier: (adresse, octets)}. Relevé du 26/11 sur
    112 recettes : la révision est le md5 du manifeste sans sa première ligne (heure) ; chaque fichier et chaque membre des archives a le
    md5 du manifeste (ceux de conan_sources.tgz sous export_source/) ; aucun membre en plus, aucune entrée du manifeste sans fichier. md5
    est faible : ces contrôles disent que les fichiers vont ensemble, le sha256 relu dit que ce sont les bons."""
    q = e.get("qualif") or {}
    if "user" in q or "channel" in q:
        raise X.Refus("conan : user/channel, recette hors de ConanCenter")
    if "rrev" not in q:
        raise X.Refus("conan : entrée sans révision de recette")
    base = f"{CONAN}/{urllib.parse.quote(e['nom'], safe='')}/{urllib.parse.quote(e['version'], safe='')}/_/_/revisions/{q['rrev']}/files"
    d = X.lire_json(get(base).decode("utf-8", "replace"))
    if not isinstance(d, dict) or not isinstance(d.get("files"), dict):
        raise X.Refus("conan : liste des fichiers illisible")
    noms = sorted(f for f in d["files"] if not f.startswith("metadata/"))
    if set(noms) - set(CONAN_FICHIERS) or not set(CONAN_FICHIERS[:3]) <= set(noms):
        raise X.Refus(f"conan : fichiers de recette non prévus {noms[:6]}")
    bs = {f: (f"{base}/{f}", get(f"{base}/{f}")) for f in noms}
    tete, sep, corps = bs["conanmanifest.txt"][1].partition(b"\n")
    if not sep or not re.fullmatch(rb"[0-9]+", tete) or hashlib.md5(corps).hexdigest() != q["rrev"]:
        raise X.Refus("conan : la révision n'est pas le md5 du manifeste")
    attendu = {}
    for l in corps.decode("utf-8", "replace").split("\n")[:-1] if corps.endswith(b"\n") else [None]:
        m = re.fullmatch(r"(\S+): ([0-9a-f]{32})", l or "")
        if not m or m.group(1) in attendu:
            raise X.Refus("conan : manifeste illisible")
        attendu[m.group(1)] = m.group(2)
    vus = {"conanfile.py": hashlib.md5(bs["conanfile.py"][1]).hexdigest()}
    for f, pre in (("conan_export.tgz", ""), ("conan_sources.tgz", "export_source/")):
        for n, h in (membres_tgz(bs[f][1]) if f in bs else {}).items():
            if pre + n in vus:
                raise X.Refus(f"conan : {pre + n} en double")
            vus[pre + n] = h
    if vus != attendu:
        diff = sorted(k for k in set(vus) | set(attendu) if vus.get(k) != attendu.get(k))
        raise X.Refus(f"conan : fichiers et manifeste en désaccord ({len(diff)} : {diff[:3]})")
    return bs


def admise(u):
    try:
        controler_url(u)
        return True
    except X.Refus:
        return False


def sources_conan(ferm, faits):
    """Sources de conandata.yml des recettes fermées (décision du propriétaire, 26/11/2026) : une entrée par bloc url/sha256 de la version
    du verrou (tous les blocs, toutes plateformes) ; adresse = la première https dont l'hôte est revu, sinon la première (elle sera refusée) ;
    bloc sans sha256 : entrée sans empreinte (refusée). conandata.yml illisible, version absente : manque connu, dit dans le SBOM."""
    r, vus = [], set()
    for e in faits:
        if e["type"] != "conan" or not (e["url"] or "").endswith("/conan_export.tgz"):
            continue
        quoi = f"conan {e['nom']}/{e['version']}#{e['qualif']['rrev'][:8]}"
        b = next((ferm.sortie / "deps" / x["chemin"]).read_bytes() for x in ferm.fichiers if x["sha256"] == e["sha256"])
        with tarfile.open(fileobj=io.BytesIO(b), mode="r:gz") as t:
            if "conandata.yml" not in t.getnames():
                # une recette est du code : sans l'exécuter, rien ne dit qu'elle ne télécharge rien
                ferm.manques.append(f"{quoi} : pas de conandata.yml, sources inconnues sans exécuter la recette")
                continue
            texte = t.extractfile("conandata.yml").read().decode("utf-8", "replace")
        try:
            d = yaml_strict.lire(texte)
        except yaml_strict.Illisible as x:
            ferm.manques.append(f"{quoi} : conandata.yml illisible ({x}), sources non fermées")
            continue
        s = d.get("sources") if isinstance(d, dict) else None
        if s is None:
            ferm.manques.append(f"{quoi} : conandata.yml sans sources, sources inconnues sans exécuter la recette")
            continue
        if not isinstance(s, dict) or e["version"] not in s:
            ferm.manques.append(f"{quoi} : version absente des sources de conandata.yml, sources non fermées")
            continue
        blocs, pile = [], [s[e["version"]]]
        while pile:
            x = pile.pop()
            if isinstance(x, dict) and "url" in x:
                blocs.append(x)
            elif isinstance(x, dict):
                pile += [x[k] for k in sorted(x, reverse=True)]
            elif isinstance(x, list):
                pile += reversed(x)
        if not blocs:
            ferm.manques.append(f"{quoi} : aucune adresse de source lisible dans conandata.yml")
        for x in blocs:
            us = x["url"] if isinstance(x["url"], list) else [x["url"]]
            if not us or not all(isinstance(u, str) and u for u in us):
                ferm.manques.append(f"{quoi} : adresse de source illisible")
                continue
            u = next((u for u in us if admise(u)), us[0])
            h, motif = {}, None
            if isinstance(x.get("sha256"), str):
                try:
                    h = X.hexa("sha256", x["sha256"].lower())  # la casse de l'hexadécimal ne change pas la valeur (conan l'ignore)
                except X.Refus:
                    motif = f"sha256 illisible dans conandata.yml : {x['sha256'][:24]!r}"
            elif x.get("sha256") is not None:
                motif = "sha256 illisible dans conandata.yml"
            elif "commit" in x:
                motif = "source git (commit) dans conandata.yml : non prévue"
            k = (u, tuple(h.items()), motif)
            if k not in vus:
                vus.add(k)
                r.append(X.entree("generic", e["nom"], e["version"], "url", url=u, hashes=h, motif=motif, props=["conan"] + [p for p in e["props"] if p == "build"]))
    return r


class Fermeture:
    def __init__(self, sortie, complement, roues):
        self.sortie, self.complement, self.roues = pathlib.Path(sortie), complement, roues
        self.fichiers, self.refus, self.vus, self.git_faits, self.verrou = [], [], {}, {}, threading.Lock()
        self.git_notes, self.refusees, self.manques = {}, [], []
        self.modules = {}  # Gradle : (nom, version) -> entrée du .module du composant (modules_gradle)
        self.collisions = {}  # npm à plat : chemin partagé -> raison (collisions_npm, avant tout téléchargement)

    def ecrire(self, rel, b, url, preuve, purls=()):
        p = self.sortie / "deps" / sur(rel)
        s = hashlib.sha256(b).hexdigest()
        with self.verrou:
            if rel in self.vus:
                if self.vus[rel] != s:
                    raise X.Refus(f"deux contenus pour {rel}")
                for f in self.fichiers:
                    if f["chemin"] == rel:
                        f["purls"] = sorted(set(f["purls"]) | set(purls))
                return s
            self.vus[rel] = s
        p.parent.mkdir(parents=True, exist_ok=True)
        t = p.with_name(p.name + ".partiel")
        t.write_bytes(b)
        os.replace(t, p)
        with self.verrou:
            self.fichiers.append({"chemin": rel, "url": url, "taille": len(b), "sha256": s, "preuve": preuve, "purls": sorted(purls)})
        return s

    # une méthode par source : renvoie l'entrée complétée (sha256 du fichier, nom réel…), ou lève Refus

    def npm(self, e):
        base = e["nom"].rsplit("/", 1)[-1]
        url = e["url"] or f"https://registry.npmjs.org/{e['nom']}/-/{base}-{e['version']}.tgz"
        plat = npm_plat(e)
        if plat in self.collisions:
            raise X.Refus(self.collisions[plat])
        b = get(url)
        ok = verifier(b, e["hashes"])
        f = urllib.parse.unquote(pathlib.PurePosixPath(urllib.parse.urlsplit(url).path).name)
        if plat:
            sur(f"npm/{e['nom']}/-/{f}")  # le nom passe le même contrôle qu'avant la mise à plat (« .. » reste refusé)
            rel = plat
        elif e["source"] == "registre":
            rel = f"npm/{e['nom']}/-/{f}"
        else:
            rel = f"npm-url/{hashlib.sha256(url.encode()).hexdigest()[:16]}/{f}"
            n, v = nom_npm(b)
            e = {**e, "nom": n or e["nom"], "version": v or e["version"]}
        return {**e, "sha256": self.ecrire(rel, b, url, ok, [X.purl(e)])}

    def yarn(self, e):
        """yarn 2+ : le verrou donne l'empreinte de l'archive zip que yarn fabrique. Le .tgz est contrôlé ici par l'empreinte que publie le
        registre (confiance au relevé), et à la construction par yarn lui-même (preuve « différée »). Sans checksum dans le verrou
        (paquets à conditions), rien ne le contrôlerait ensuite : il faut un complément."""
        if e["source"] != "registre" or e["url"]:
            raise X.Refus("yarn 2+ : archive par URL, l'empreinte du verrou est celle du zip de yarn")
        d = X.lire_json(get(f"https://registry.npmjs.org/{e['nom']}/{e['version']}").decode("utf-8"))
        base = e["nom"].rsplit("/", 1)[-1]
        url = f"https://registry.npmjs.org/{e['nom']}/-/{base}-{e['version']}.tgz"
        b = get(url)
        ok = verifier(b, X.sri(d["dist"]["integrity"]))
        return {**e, "hashes": {}, "sha256": self.ecrire(f"npm/{e['nom']}/-/{base}-{e['version']}.tgz", b, url, ok + ["registre", "différée : checksum de yarn.lock"], [X.purl(e)])}

    def pypi(self, e):
        if e["source"] in ("url",) or (e["url"] or "").startswith("https://files.pythonhosted.org/"):
            b = get(e["url"])
            ok = verifier(b, e["hashes"])
            return {**e, "sha256": self.ecrire("pip/" + urllib.parse.unquote(pathlib.PurePosixPath(urllib.parse.urlsplit(e["url"]).path).name), b, e["url"], ok, [X.purl(e)])}
        raise X.Refus("pypi : sans adresse")

    def cargo(self, e):
        b = get(e["url"])
        return {**e, "sha256": self.ecrire(f"cargo/{e['nom']}-{e['version']}.crate", b, e["url"], verifier(b, e["hashes"]), [X.purl(e)])}

    def golang(self, e):
        b = get(e["url"])
        return {**e, "sha256": self.ecrire(f"{GO}/{echappe(e['nom'])}/@v/{echappe(e['version'])}.zip", b, e["url"], verifier(b, e["hashes"]), [X.purl(e)])}

    def gem(self, e):
        url = (e["url"] or "").replace("http://rubygems.org/", "https://rubygems.org/")
        b = get(url)
        return {**e, "sha256": self.ecrire("gem/" + pathlib.PurePosixPath(url).name, b, url, verifier(b, e["hashes"]), [X.purl(e)])}

    def maven(self, e):
        if "://" not in (e["url"] or ""):
            return self.gradle(e)
        b = get(e["url"])
        g, a = e["nom"].split("/")
        rel = f"maven/{g.replace('.', '/')}/{a}/{e['version']}/{pathlib.PurePosixPath(urllib.parse.urlsplit(e['url']).path).name}"
        return {**e, "sha256": self.ecrire(rel, b, e["url"], verifier(b, e["hashes"]), [X.purl(e)])}

    def gradle(self, e):
        """verification-metadata.xml donne le nom du fichier, pas le dépôt : seuls les dépôts Maven du réglage relu sont essayés, dans l'ordre."""
        depots = REGLAGE.get("depots_maven") or []
        if not depots:
            raise X.Refus("Gradle : le verrou ne dit pas le dépôt, et le réglage relu n'en donne aucun")
        if "valeurs" not in e:
            raise X.Refus("Gradle : entrée sans empreinte")
        g, a = e["nom"].split("/")
        dossier = f"{g.replace('.', '/')}/{a}/{e['version']}"
        rel = sur(f"maven/{dossier}/{e['url']}")
        echecs = []
        for d in depots:
            u = f"{d}/{dossier}/{e['url']}"
            try:
                b = get(u)
            except X.Refus as x:
                echecs.append(x)
                continue
            ok = verifier_parmi(b, e["valeurs"])
            r = {k: v for k, v in e.items() if k != "valeurs"}
            return {**r, "url": u, "hashes": ok, "sha256": self.ecrire(rel, b, u, sorted(ok), [X.purl(e)])}
        if any(getattr(x.__cause__, "code", None) != 404 for x in echecs):
            # pas seulement « absent » : la raison dit ce que chaque dépôt a répondu (correction 14)
            vu = collections.Counter(f"{x.__cause__.code}" if getattr(x.__cause__, "code", None) else f"{x}" for x in echecs)
            raise X.Refus(f"Gradle : {e['url']} non servi par les {len(depots)} dépôts du réglage ({' ; '.join(f'{k} : {n}' for k, n in sorted(vu.items()))})"[:400])
        m = self.modules.get((e["nom"], e["version"]))
        if m and m["url"] != e["url"]:
            return self.gradle_module(e, m, depots, dossier)
        raise X.Refus(f"Gradle : {e['url']} absent des {len(depots)} dépôts du réglage")

    def gradle_module(self, e, m, depots, dossier):
        """Correction 14 : le verrou de Gradle nomme parfois un fichier comme le fait le module Gradle (<artefact>-<version>.module) de son
        composant, et non comme le dépôt (artefacts multiplateformes : « animation.aar », « annotation-metadata-1.10.0.jar »). L'adresse est
        alors dans files[] de ce .module, qui est lui-même dans le verrou : il est lu seulement après vérification de son empreinte, sur le
        premier dépôt qui le sert, et le fichier est pris sur ce même dépôt. Son empreinte à lui reste celle du verrou."""
        for d in depots:
            try:
                bm = get(f"{d}/{dossier}/{m['url']}")
            except X.Refus:
                continue
            verifier_parmi(bm, m["valeurs"])
            cible = adresse_module(bm, e["url"])
            chemin = posixpath.normpath(f"{dossier}/{cible}")
            rel = sur(f"maven/{chemin}")
            u = f"{d}/{chemin}"
            b = get(u)
            ok = verifier_parmi(b, e["valeurs"])
            r = {k: v for k, v in e.items() if k != "valeurs"}
            return {**r, "url": u, "hashes": ok, "note": f"adresse lue dans {m['url']} vérifié : {e['url']} -> {cible}",
                    "sha256": self.ecrire(rel, b, u, sorted(ok) + ["adresse du .module"], [X.purl(e)])}
        raise X.Refus(f"Gradle : {e['url']} absent des {len(depots)} dépôts du réglage, et {m['url']} aussi")

    def nuget(self, e):
        i, v = e["nom"].lower(), e["version"].lower()
        url = f"https://api.nuget.org/v3-flatcontainer/{i}/{v}/{i}.{v}.nupkg"
        b = get(url)
        if e["forme"] == X.NUGET_SANS_SIGNATURE:
            ok = verifier(nuget_sans_signature(b), e["hashes"])
            # l'empreinte du verrou n'est pas celle du fichier : elle n'entre pas dans le SBOM (comme le zip de yarn)
            return {**e, "hashes": {}, "note": "contentHash du verrou vérifié (sha512 du paquet sans sa signature de dépôt)",
                    "sha256": self.ecrire(sur(f"nuget/{i}/{v}/{i}.{v}.nupkg"), b, url, ok + ["sans signature de dépôt"], [X.purl(e)])}
        return {**e, "sha256": self.ecrire(sur(f"nuget/{i}/{v}/{i}.{v}.nupkg"), b, url, verifier(b, e["hashes"]), [X.purl(e)])}

    def composer(self, e):
        """Distribution par adresse (zip ou tar) : ces verrous n'ont au mieux qu'un sha1 ; il faut un complément relu (refus avant sinon)."""
        b = get(e["url"])
        f = urllib.parse.unquote(pathlib.PurePosixPath(urllib.parse.urlsplit(e["url"]).path).name) or "dist"
        return {**e, "sha256": self.ecrire(f"composer/{e['nom']}/{e['version']}/{f}", b, e["url"], verifier(b, e["hashes"]), [X.purl(e)])}

    def conan(self, e):
        """Recette conan (décision du propriétaire, 26/11/2026) : contrôlée en entier (recette_conan), puis, md5 étant faible, un sha256 relu
        (complément, clé = adresse du fichier) exigé pour chaque fichier, avant la première écriture. Un composant par fichier."""
        bs = recette_conan(e)
        sans = [u for u, _ in bs.values() if u not in self.complement]
        if sans:
            raise X.Refus(f"conan : sha256 relu absent du complément pour {len(sans)} fichiers de la recette")
        hs = {f: {k: v for a, x in self.complement[u].items() for k, v in X.hexa(a, x).items()} for f, (u, _) in bs.items()}
        ok = {f: verifier(b, hs[f]) for f, (_, b) in bs.items()}
        r = []
        for f, (u, b) in sorted(bs.items()):
            fait = {**e, "url": u, "hashes": hs[f], "motif": None}
            s = self.ecrire(f"conan/{e['nom']}/{e['version']}/{e['qualif']['rrev']}/{f}", b, u, ok[f] + ["révision et manifeste (md5)"], [X.purl(fait)])
            r.append({**fait, "sha256": s})
        return r

    def generic(self, e):
        b = get(e["url"])
        if "conan" in e["props"]:
            rel = f"conan-sources/{e['nom']}/{e['version']}/{urllib.parse.unquote(pathlib.PurePosixPath(urllib.parse.urlsplit(e['url']).path).name) or 'archive'}"
        elif "cmake" in e["props"]:
            rel = f"cmake/{e['nom']}/{urllib.parse.unquote(pathlib.PurePosixPath(urllib.parse.urlsplit(e['url']).path).name) or 'archive'}"
        elif "meson" in e["props"]:
            rel = "meson/" + e["nom"]
        else:
            rel = "fichiers/" + e["nom"]
        return {**e, "sha256": self.ecrire(rel, b, e["url"], verifier(b, e["hashes"]), [X.purl(e)])}

    def git(self, e):
        if not isinstance(e["depot"], str):
            raise X.Refus("dépendance git sans adresse")
        depot = https_de(e["depot"])
        controler_url(depot)
        # plusieurs paquets d'un même dépôt et d'un même commit : un seul rapatriement
        with self.verrou:
            v = self.git_faits.setdefault((depot, e["commit"], e["type"] == "composer"), threading.Lock())
        with v:
            return self._git(e, depot)

    def _git(self, e, depot):
        nom = re.sub(r"[^A-Za-z0-9._-]", "-", urllib.parse.urlsplit(depot).path.strip("/").removesuffix(".git"))
        archive = e["type"] == "composer"
        rel = f"git/{nom}-{e['commit']}" + (".tar" if archive else ".git.tar")
        r = {**e, "hashes": {}} if archive else e  # composer : le sha1 du verrou est celui du zip de la distribution, non vérifié ici
        if rel in self.vus:
            for f in self.fichiers:
                if f["chemin"] == rel:
                    f["purls"] = sorted(set(f["purls"]) | {X.purl(e)})
            return {**r, "sha256": self.vus[rel], **({"note": self.git_notes[rel]} if rel in self.git_notes else {})}
        env = {"PATH": "/usr/bin:/bin", "HOME": str(self.sortie), "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
               "GIT_TERMINAL_PROMPT": "0", "GIT_ALLOW_PROTOCOL": "https", "LC_ALL": "C"}
        d = self.sortie / "tmp-git" / hashlib.sha256((depot + e["commit"] + str(archive)).encode()).hexdigest()[:16]

        def lancer(*a, **k):
            if not GIT.startswith("/"):
                raise X.Refus(f"git : chemin non absolu : {GIT}")
            try:
                return subprocess.run([GIT, "-c", "core.hooksPath=/dev/null", "-C", str(d), *a], env=env, capture_output=True, timeout=600, **k)
            except FileNotFoundError:
                raise X.Refus(f"git absent : {GIT}") from None

        def git(*a, **k):
            p = lancer(*a, **k)
            if p.returncode:
                raise X.Refus(f"git {a[0]} : {p.stderr.decode(errors='replace')[-160:].strip()}")
            return p.stdout

        d.mkdir(parents=True, exist_ok=True)
        git("init", "-q", "--bare")
        # reprise sur erreur de transport seulement ; jamais sur une référence refusée ou un commit inattendu
        for essai in range(3):
            p = lancer("fetch", "-q", "--depth", "1", depot, e["commit"])
            if p.returncode == 0:
                break
            err = p.stderr.decode(errors="replace")
            if essai == 2 or not TRANSPORT.search(err):
                raise X.Refus(f"git fetch : {err[-160:].strip()}")
        if git("rev-parse", "FETCH_HEAD").decode().strip() != e["commit"]:
            raise X.Refus(f"git : commit inattendu pour {depot}")
        objets, liens = objets_git(git, e["commit"])
        b = git("archive", "--format=tar", "--prefix=source/", e["commit"]) if archive else depot_tar(objets, e["commit"])
        s = self.ecrire(rel, b, depot, ["commit", "objets recalculés"], [X.purl(e)])
        note = {}
        if liens:
            self.git_notes[rel] = note["note"] = f"{liens} sous-modules non rapatriés"
        shutil.rmtree(d)
        return {**r, "sha256": s, **note}

    def une(self, e):
        if e["source"] == "local" or "vendor" in e["props"] or e["motif"] == X.EMBARQUE:
            return {**e, "sha256": None}
        if e["source"] == "fichier":
            return {**e, "sha256": None}
        if e["type"] == "conan":
            return self.conan(e)
        faible = not set(e["hashes"]) & FORTES or e["forme"] == X.YARN_ZIP
        if faible and not e["commit"]:
            # complément relu, hors du dépôt du projet : il donne l'empreinte forte que le verrou n'a pas (il s'ajoute à une faible)
            c = self.complement.get(cle_complement(e))
            if c:
                h = {k: v for a, x in c.items() for k, v in X.hexa(a, x).items()}
                if e["forme"] != X.YARN_ZIP and any(e["hashes"].get(a, v) != v for a, v in h.items()):
                    raise X.Refus("le complément contredit le verrou")
                e = {**e, "hashes": h if e["forme"] == X.YARN_ZIP else {**e["hashes"], **h}, "motif": None, "forme": None}
            elif not e["hashes"]:
                raise X.Refus(e["motif"] or X.SANS_EMPREINTE)
        if e["source"] == "git":
            return self.git(e)
        if e["forme"] == X.YARN_ZIP:
            return self.yarn(e)
        return getattr(self, e["type"])(e)

    def lancer(self, es):
        with concurrent.futures.ThreadPoolExecutor(8) as pool:
            def un(e):
                try:
                    return self.une(e)
                except (X.Refus, yaml_strict.Illisible, zipfile.BadZipFile, KeyError, ValueError) as x:
                    with self.verrou:
                        self.refus.append({"purl": X.purl(e), "raison": f"{x}"})
                        self.refusees.append((e, f"{x}"))
                    return None
            r = []
            for x in pool.map(un, es):
                r += x if isinstance(x, list) else [x] if x else []
            return r


def nom_npm(b):
    with tarfile.open(fileobj=io.BytesIO(b), mode="r:gz") as t:
        for n in t:
            if n.isreg() and n.name.count("/") == 1 and n.name.endswith("/package.json") and n.size < 1 << 20:
                d = X.est_dict(X.lire_json(t.extractfile(n).read().decode("utf-8")), "package.json")
                return d.get("name"), d.get("version")
    return None, None


# --- lecture des verrous ---

def poms_derives(es):
    """Maven lit le .pom de chaque artefact qu'il résout ; le verrou de maven-lockfile ne l'a pas pour les jars et les plugins. Une entrée
    dérivée par .pom manquant, sans empreinte : refusée sans complément relu."""
    urls, r = {e["url"] for e in es if e["type"] == "maven"}, []
    for e in es:
        if e["type"] != "maven" or e["source"] != "registre" or not (e["url"] or "").startswith("https://") or e["url"].endswith(".pom"):
            continue
        a = e["nom"].split("/")[1]
        u = e["url"].rsplit("/", 1)[0] + f"/{a}-{e['version']}.pom"
        if u not in urls:
            urls.add(u)
            r.append(X.entree("maven", e["nom"], e["version"], "registre", url=u, motif=POM_DERIVE))
    return r


def cle_fusion(e):
    return (e["type"], e["nom"], e["version"], e["commit"], tuple((e.get("qualif") or {}).items()), e["source"], e["url"], tuple(sorted(e["hashes"].items())))


def lire(src, paquets):
    es, plats = [], set()
    for pk in paquets:
        l = verrous.LECTEURS[pk["type"]](src, pk.get("path", "."), {k: pk[k] for k in OPT if k in pk})
        if pk["type"] in ("maven", "x-maven"):
            l += poms_derives(l)
        if pk["type"] == "npm":
            # correction 15 : seules les archives d'un package-lock prennent le nom à plat de Hermeto (pas yarn ni pnpm)
            plats |= {cle_fusion(e) for e in l}
        es += l
    return [{**e, "plat": True} if cle_fusion(e) in plats else e for e in X.fusion(es)]


def npm_plat(e):
    """Chemin à plat d'une archive npm du registre lue dans un package-lock, comme Hermeto (npm/resolver.py) : « <nom>-<version>.tgz »,
    @ ôté en tête, / changé en - ; None sinon."""
    if not e.get("plat") or e["type"] != "npm" or e["source"] != "registre" or urllib.parse.urlsplit(e["url"] or "").hostname not in REGISTRES_HERMETO:
        return None
    return "npm/" + f"{e['nom']}-{e['version']}.tgz".removeprefix("@").replace("/", "-")


def collisions_npm(es):
    """Chemins à plat partagés par plusieurs archives : toutes refusées, avec une raison qui ne dépend pas de l'ordre."""
    r = collections.defaultdict(set)
    for e in es:
        p = npm_plat(e)
        if p:
            r[p].add((e["nom"], e["version"], e["url"], tuple(sorted(e["hashes"].items()))))
    return {p: f"nom à plat de Hermeto partagé : {p} ({', '.join(sorted(f'{n} {v}' for n, v, _, _ in s))})" for p, s in r.items() if len(s) > 1}


def gradle_groupes(es):
    """verification-metadata.xml : une entrée par valeur (also-trust compris) ; ici une seule par fichier, avec les valeurs admises."""
    r, g = [], {}
    for e in es:
        if e["type"] == "maven" and e["url"] and "://" not in e["url"] and e["hashes"]:
            k = (e["nom"], e["version"], e["url"])
            if k not in g:
                g[k] = {**e, "valeurs": {}}
                r.append(g[k])
            for a, v in e["hashes"].items():
                g[k]["valeurs"].setdefault(a, set()).add(v)
        else:
            r.append(e)
    for x in g.values():
        x["hashes"] = {a: min(v) for a, v in x["valeurs"].items()}
    return r


def modules_gradle(es):
    """Correction 14 : pour chaque composant Gradle, l'entrée de son module (<artefact>-<version>.module, nom exact) si le verrou la donne
    une seule fois, avec des valeurs admises."""
    r = collections.defaultdict(list)
    for e in es:
        if e["type"] == "maven" and "valeurs" in e:
            a = e["nom"].split("/")[1]
            if e["url"] == f"{a}-{e['version']}.module":
                r[(e["nom"], e["version"])].append(e)
    return {k: v[0] for k, v in r.items() if len(v) == 1}


FORME_MODULE = re.compile(r"(?:\.\./([A-Za-z0-9+._~-]+)/)?([A-Za-z0-9@!+._~-]+)")


def adresse_module(b, nom):
    """files[] d'un module Gradle (JSON) : l'adresse du fichier nommé, une seule. Deux formes seulement, celles mesurées sur Signal-Android
    (26/11/2026) : nom nu (même dossier) ou ../<version>/<fichier> (autre version du même artefact). Tout le reste est refusé."""
    j = X.est_dict(X.lire_json(b), "module Gradle")
    vs = j.get("variants")
    if not isinstance(vs, list) or not all(isinstance(v, dict) and isinstance(v.get("files", []), list) for v in vs) or \
            not all(isinstance(f, dict) and isinstance(f.get("name"), str) and isinstance(f.get("url"), str) for v in vs for f in v.get("files", [])):
        raise X.Refus("module Gradle : forme non prévue (variants, files, name, url)")
    urls = {f["url"] for v in vs for f in v.get("files", []) if f["name"] == nom}
    if len(urls) != 1:
        raise X.Refus(f"module Gradle : {len(urls)} adresses pour {nom}")
    u = urls.pop()
    m = FORME_MODULE.fullmatch(u)
    if not m or {m.group(1), m.group(2)} & {".", ".."}:
        raise X.Refus(f"module Gradle : adresse non prévue {u!r}"[:200])
    return u


def roue_compatible(nom, cible):
    """Sur-ensemble : balise Python py3, py3X, cp3X de la cible, ou cp3Y ≤ cible avec abi3 ; plateforme any, ou manylinux/linux de la machine."""
    t = nom[:-4].split("-")
    if len(t) < 5:
        return True
    py, abi, plat = (x.split(".") for x in t[-3:])
    maj, mineur = cible["python"].split(".")
    ok_py = any(p in (f"py{maj}", f"py{maj}{mineur}", f"cp{maj}{mineur}") or (re.fullmatch(rf"cp{maj}\d+", p) and "abi3" in abi and int(p[2 + len(maj):]) <= int(mineur)) for p in py)
    ok_plat = any(x == "any" or (x.startswith(("manylinux", "linux")) and x.endswith("_" + cible["machine"])) for x in plat)
    return bool(ok_py and ok_plat)


def garder(nom, roues, cible):
    return not nom.endswith(".whl") or (roues and (cible is None or roue_compatible(nom, cible)))


def fichiers_pypi(es, roues, cible=None):
    """requirements.txt ne donne que des empreintes : l'index dit quel fichier les porte. L'index n'est pas cru, l'empreinte si.
    Avec une cible (réglage relu), seules les roues qui peuvent servir sur elle sont gardées ; un paquet sans aucun fichier gardé est refusé."""
    r, par, direct = [], {}, {}
    for e in es:
        if e["type"] == "pypi" and e["source"] == "registre" and not (e["url"] or "").startswith("https://files.pythonhosted.org/"):
            par.setdefault((e["nom"], e["version"]), []).append(e)
        elif e["type"] == "pypi" and e["source"] == "registre":
            pris = garder(urllib.parse.unquote(e["url"].rsplit("/", 1)[-1]), roues, cible)
            direct.setdefault((e["nom"], e["version"]), [e, False])[1] |= pris
            if pris:
                r.append(e)
        else:
            r.append(e)
    if cible:
        r += [{**e, "url": None, "hashes": {}, "motif": f"aucun fichier pour la cible {cible['python']} {cible['machine']}"} for e, pris in direct.values() if not pris]
    for (nom, ver), l in sorted(par.items()):
        index = l[0]["url"]
        if index not in (None, "https://pypi.org/simple", "https://pypi.org/simple/"):
            raise X.Refus(f"index non prévu : {index}")
        voulues = {e["hashes"].get("sha256") for e in l} - {None}
        if not voulues:
            r += l
            continue
        d = X.lire_json(get(f"https://pypi.org/simple/{nom}/", "application/vnd.pypi.simple.v1+json").decode("utf-8"))
        avec = [f for f in d["files"] if f.get("hashes", {}).get("sha256") in voulues]
        pris = [f for f in avec if garder(f["filename"], roues, cible)]
        if not pris and cible and avec:
            r.append({**l[0], "url": None, "hashes": {}, "motif": f"aucun fichier pour la cible {cible['python']} {cible['machine']}"})
            continue
        if not pris:
            raise X.Refus(f"{nom} {ver} : aucun fichier de l'index n'a une empreinte du verrou" + ("" if roues else " (archives source seulement)"))
        for f in pris:
            r.append({**l[0], "url": f["url"], "hashes": {"sha256": f["hashes"]["sha256"]}})
    return r


def crates_cachees(ferm, es):
    """Cargo.lock des archives source Python (extensions en Rust) : leurs crates sont des dépendances de construction."""
    r = []
    for e in es:
        if e["type"] != "pypi" or not e.get("sha256"):
            continue
        for f in [x for x in ferm.fichiers if x["sha256"] == e["sha256"]]:
            p = ferm.sortie / "deps" / f["chemin"]
            for lock in locks_dans(p):
                # les crates internes sont dans l'archive elle-même : dans le SBOM, sans téléchargement
                note = {"note": f"crate du Cargo.lock de {p.name}"}
                r += [{**c, "source": "registre", "motif": X.EMBARQUE, **note} if c["source"] == "local" else {**c, **note} for c in verrous.autres.cargo_texte(lock)]
    return X.fusion(r)


def locks_dans(p):
    n = p.name
    try:
        if n.endswith((".tar.gz", ".tgz", ".tar.bz2", ".tar.xz")):
            with tarfile.open(p) as t:
                return [t.extractfile(m).read().decode("utf-8") for m in t if m.isreg() and pathlib.PurePosixPath(m.name).name == "Cargo.lock" and m.size < 1 << 24]
        if n.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                return [z.read(i).decode("utf-8") for i in z.infolist() if pathlib.PurePosixPath(i.filename).name == "Cargo.lock" and i.file_size < 1 << 24]
    except (tarfile.TarError, zipfile.BadZipFile, UnicodeDecodeError, OSError) as x:
        raise X.Refus(f"{n} : {x}")
    return []


REGISTRE_DIT = {
    "gem": lambda e: ("https://rubygems.org/api/v2/rubygems/{nom}/versions/{version}.json?platform=".format(**e) + (plateforme_gem(e) or "ruby"), lambda d: {"sha256": d["sha"]}),
    "npm": lambda e: ("https://registry.npmjs.org/{nom}/{version}".format(**e), lambda d: X.sri(d["dist"]["integrity"])),
    "pypi": lambda e: ("https://pypi.org/pypi/{nom}/{version}/json".format(**e), lambda d: {"sha256": next(u["digests"]["sha256"] for u in d["urls"] if u["packagetype"] == "sdist")}),
}


def plateforme_gem(e):
    return (e["url"] or "").rsplit("/", 1)[-1].removesuffix(".gem").removeprefix(f"{e['nom']}-{e['version']}").removeprefix("-")


def proposer(src, paquets):
    """Complément à relire : pour chaque entrée sans empreinte, celle que le registre publie. Confiance au premier relevé, dite comme telle.
    .pom de Maven : aucun registre ne publie de sha256 sûr ; le fichier est relevé et haché (premier relevé, de même)."""
    src, r, refus = pathlib.Path(src).resolve(), {}, []
    es = lire(src, paquets)

    def une(e):
        try:
            if e["type"] == "conan":
                return [(u, {"sha256": hashlib.sha256(b).hexdigest()}) for u, b in recette_conan(e).values()]
            if e["motif"] == POM_DERIVE:
                return cle_complement(e), {"sha256": hashlib.sha256(get(e["url"])).hexdigest()}
            if e["type"] not in REGISTRE_DIT or e["source"] != "registre" or (e["type"] == "npm" and e["url"]):
                raise X.Refus("pas de registre connu pour cette entrée")
            u, lire_ = REGISTRE_DIT[e["type"]](e)
            return cle_complement(e), lire_(X.lire_json(get(u).decode("utf-8")))
        except (X.Refus, KeyError, StopIteration) as x:
            refus.append({"purl": X.purl(e), "raison": str(x)})
            return None

    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        for x in pool.map(une, [e for e in es if e["source"] in ("registre", "url") and not e["hashes"] and e["motif"] not in (None, X.EMBARQUE)]):
            for k, v in x if isinstance(x, list) else [x] if x else []:
                r[k] = v
    return r, refus


def mods_go(ferm, src, paquets):
    """Les go.mod du graphe (lignes « /go.mod h1: » de go.sum) : Go les lit avant de construire."""
    n = 0
    for pk in paquets:
        if pk["type"] != "gomod":
            continue
        base = X.dans(src, pk.get("path", "."))
        dossiers = [base]
        w = verrous.autres._gowork(base, src)
        if w:
            dossiers = [X.dans(w[0], u) for u in w[1]]
        sommes = [d / "go.sum" for d in dossiers if (d / "go.sum").is_file()] + ([w[0] / "go.work.sum"] if w and (w[0] / "go.work.sum").is_file() else [])
        if (base / "vendor/modules.txt").is_file():
            continue
        mods = {}
        for f in sommes:
            mods |= verrous.autres._gosum(X.texte(f))[1]

        def un(k):
            (m, v), h = k
            u = f"https://proxy.golang.org/{echappe(m)}/@v/{echappe(v)}.mod"
            b = get(u)
            if h1_mod(b) != h:
                raise X.Refus(f"go.mod de {m} {v} : empreinte fausse")
            ferm.ecrire(f"{GO}/{echappe(m)}/@v/{echappe(v)}.mod", b, u, ["h1", "métadonnées du graphe"])
        with concurrent.futures.ThreadPoolExecutor(8) as pool:
            list(pool.map(un, sorted(mods.items())))
        n += len(mods)
    return n


# --- vendor/ de Go ---

def paquets_vendor(t):
    """[(chemin, version, remplaçant ou None, version ou None, [paquets])] de vendor/modules.txt."""
    r = []
    for l in t.split("\n"):
        m = re.fullmatch(r"# (\S+)(?: (v\S+))?(?: => (\S+)(?: (v\S+))?)?", l.rstrip())
        if m:
            r.append((*m.groups(), []))
        elif l and not l.startswith("#") and r:
            r[-1][4].append(l.strip())
    return r


IGNORE = re.compile(rb"^//(go:build|\s*\+build).*\bignore\b", re.M)


def vendor_go(ferm, src, paquets):
    """vendor/ face aux archives que go.sum contrôle. Règle (celle de go mod vendor, mesurée sur deux projets) : tout fichier de vendor/ est
    identique à celui de l'archive de son module ; tout fichier du dossier d'un paquet de modules.txt est présent, sauf les essais, go.mod,
    go.sum et les .go à contrainte « ignore ». Un écart refuse le module ; rien n'est écrit. Renvoie {dossier: résumé}."""
    r = {}
    for pk in paquets:
        if pk["type"] != "gomod":
            continue
        base = X.dans(src, pk.get("path", "."))
        w = verrous.autres._gowork(base, src)
        racine = w[0] if w else base
        vend = racine / "vendor"
        cle = racine.relative_to(src).as_posix()
        if not (vend / "modules.txt").is_file() or cle in r:
            continue
        dossiers = [X.dans(w[0], u) for u in w[1]] if w else [base]
        z = {}
        for f in [d / "go.sum" for d in dossiers if (d / "go.sum").is_file()] + ([w[0] / "go.work.sum"] if w and (w[0] / "go.work.sum").is_file() else []):
            z |= verrous.autres._gosum(X.texte(f))[0]
        mods = [m for m in paquets_vendor(X.texte(vend / "modules.txt")) if m[4]]

        def un(m):
            chemin, v, rc, rv, pqs = m
            if rc and rv is None:
                d = (racine / rc).resolve()
                if d != src and src not in d.parents:
                    raise X.Refus(f"vendor/ : remplacement local hors des sources {rc}")
                return {p.relative_to(d).as_posix(): p.read_bytes() for p in d.rglob("*") if p.is_file() and not p.is_symlink()}
            nom, ver = (rc, rv) if rc else (chemin, v)
            if (nom, ver) not in z:
                raise X.Refus("sans empreinte d'archive dans go.sum")
            b = get(f"https://proxy.golang.org/{echappe(nom)}/@v/{echappe(ver)}.zip")
            if h1_zip(b) != z[(nom, ver)]:
                raise X.Refus("archive : empreinte h1 fausse")
            with zipfile.ZipFile(io.BytesIO(b)) as a:
                return {i.filename.removeprefix(f"{nom}@{ver}/"): a.read(i) for i in a.infolist() if not i.is_dir()}

        def resume(m):
            try:
                fs = un(m)
                return m, {c: (hashlib.sha256(x).hexdigest(), c.endswith(".go") and bool(IGNORE.search(x))) for c, x in fs.items()}, None
            except (X.Refus, zipfile.BadZipFile, OSError) as x:
                return m, None, str(x)

        arc, refuses = {}, set()
        purl = {}
        with concurrent.futures.ThreadPoolExecutor(8) as pool:
            for m, fs, err in pool.map(resume, mods):
                nom, ver = (m[2], m[3]) if m[2] and m[3] else (m[0], m[1])
                purl[m[0]] = X.purl(X.entree("golang", nom, ver, "fichier", hashes={"h1": "x"}))
                if err:
                    refuses.add(m[0])
                    ferm.refus.append({"purl": purl[m[0]], "raison": f"vendor/ : {err}"})
                else:
                    arc[m[0]] = (fs, m[4])
        noms = sorted(set(arc) | refuses, key=len, reverse=True)
        ecarts, ident = {}, 0
        for f in sorted(vend.rglob("*")):
            if not f.is_file() and not f.is_symlink():
                continue
            c = f.relative_to(vend).as_posix()
            if c == "modules.txt":
                continue
            m = next((n for n in noms if c.startswith(n + "/")), None)
            if m in refuses:
                continue
            x = arc[m][0].get(c[len(m) + 1:]) if m else None
            if x is None or f.is_symlink():
                ecarts.setdefault(m, []).append("en trop : " + c)
            elif hashlib.sha256(f.read_bytes()).hexdigest() == x[0]:
                ident += 1
            else:
                ecarts.setdefault(m, []).append("changé : " + c)
        for m, (fs, pqs) in arc.items():
            for p in pqs:
                sous = p.removeprefix(m).lstrip("/")
                for c, (_, ign) in sorted(fs.items()):
                    d, _, n = c.rpartition("/")
                    if d != sous or n.endswith("_test.go") or n in ("go.mod", "go.sum") or ign:
                        continue
                    if not (vend / m / c).exists():
                        ecarts.setdefault(m, []).append(f"absent : {m}/{c}")
        for m, l in sorted(ecarts.items(), key=lambda x: x[0] or ""):
            ferm.refus.append({"purl": purl.get(m, f"vendor/ de {cle}"), "raison": f"vendor/ ne suit pas l'archive contrôlée par go.sum : {len(l)} écarts ({' ; '.join(l[:3])})"})
        r[cle] = {"modules": len(mods), "comparés": len(arc), "identiques": ident, "écarts": sum(len(l) for l in ecarts.values()), "refusés": len(ecarts) + len(refuses)}
    return r


def sommes_maven(fichiers):
    """Sommes de confiance de Maven (fichier checksums.sha256 d'un summaryFile) : « sha256  chemin » par fichier Maven de la fermeture."""
    return "".join(f"{x['sha256']}  {x['chemin'].removeprefix('maven/')}\n" for x in sorted(fichiers, key=lambda x: x["chemin"]) if x["chemin"].startswith("maven/"))


ALG = {"md5": "MD5", "sha1": "SHA-1", "sha256": "SHA-256", "sha384": "SHA-384", "sha512": "SHA-512", "sha3_256": "SHA3-256", "sha3_384": "SHA3-384", "sha3_512": "SHA3-512"}
CDX = {"dev": "cdx:npm:package:development", "bundled": "cdx:npm:package:bundled"}


def purls(es):
    """PURL de chaque entrée, distincte par fichier : un gem par plateforme, une archive Python par fichier ; le .pom d'un artefact Maven
    prend type=pom."""
    base = [X.purl(e) for e in es]
    autres_fichiers = {p for e, p in zip(es, base) if e["type"] == "maven" and not (e["url"] or "").endswith(".pom")}
    base = [p + "?type=pom" if e["type"] == "maven" and (e["url"] or "").endswith(".pom") and p in autres_fichiers else p for e, p in zip(es, base)]
    par = {}
    for e, p in zip(es, base):
        par.setdefault(p, set()).add((e["url"], e.get("sha256"), tuple(sorted(e["hashes"].items()))))
    r = []
    for e, p in zip(es, base):
        if len(par[p]) > 1:
            pf = plateforme_gem(e) if e["type"] == "gem" else None
            f = urllib.parse.unquote((e["url"] or "").rsplit("/", 1)[-1])
            q = f"platform={pf}" if pf else (f"file_name={urllib.parse.quote(f, safe='')}" if f and e["type"] != "gem" else "")
            p += (("&" if "?" in p else "?") + q) if q else ""
        r.append(p)
    return r


def sbom(es, nom, refusees=(), autres=(), manques=()):
    """CycloneDX 1.6 : une entrée par composant, empreintes du verrou et sha256 calculé du fichier reçu. Les paquets internes du projet y
    sont, comme chez Hermeto, marqués « interne » : sans empreinte, ils viennent du commit et leur nom peut être celui d'un paquet public.
    SBOM complet (décision du propriétaire, 26/11/2026) : une entrée refusée y est aussi, marquée supply-chain:non-ferme (sa raison), sans
    hashes : les valeurs du verrou y sont en propriétés supply-chain:verrou:<alg>, jamais données pour l'empreinte d'un fichier reçu. Un
    refus sans entrée (vendor/ de Go) marque le composant de même PURL (supply-chain:vendor-refuse), sinon la tête. La tête dit toujours si
    la fermeture est complète : oui seulement sans refus ni manque connu (sous-modules non rapatriés, sources absentes)."""
    alg = ALG
    tous = list(es) + [e for e, _ in refusees]
    raisons = [None] * len(es) + [r for _, r in refusees]
    fermes = {p for p, r in zip(purls(tous), raisons) if r is None}
    comps = {}
    for e, p, raison in zip(tous, purls(tous), raisons):
        ref = p if raison is None or p not in fermes else p + "#non-ferme"
        c = comps.setdefault(ref, {"type": "library", "bom-ref": ref, "name": e["nom"], "purl": p, "hashes": set(), "props": set()})
        if e["version"]:
            c["version"] = e["version"]
        if raison is None:
            c["hashes"] |= {(alg[a], h) for a, h in e["hashes"].items() if a in alg and e["type"] != "golang"}
            if e.get("sha256"):
                c["hashes"].add(("SHA-256", e["sha256"]))
            if e["hashes"].get("h1"):
                c["props"].add(("supply-chain:go:h1", e["hashes"]["h1"]))
        else:
            c["props"].add(("supply-chain:non-ferme", raison))
            c["props"] |= {("supply-chain:verrou:" + a, h) for a, h in e["hashes"].items()}
            c["props"] |= {("supply-chain:verrou:" + a, v) for a, vs in (e.get("valeurs") or {}).items() for v in vs}
            if e["forme"]:
                c["props"].add(("supply-chain:verrou-forme", e["forme"]))
        c["props"] |= {(CDX[x] if x in CDX and e["type"] == "npm" else "supply-chain:" + x, "true") for x in e["props"]}
        if e["source"] == "local":
            c["props"].add(("supply-chain:interne", "true"))
        if e.get("note"):
            c["props"].add(("supply-chain:note", e["note"]))
        if e["commit"]:
            c["props"].add(("supply-chain:commit", e["commit"]))
        if e["motif"]:
            c["props"].add(("supply-chain:a-completer", e["motif"]))
    tete = []
    for p, raison in autres:
        if p in comps and raison.startswith("vendor/"):
            comps[p]["props"].add(("supply-chain:vendor-refuse", raison))
        else:
            tete.append(("supply-chain:refus-hors-composant", f"{p} : {raison}"))
    r = []
    for k in sorted(comps):
        c = comps[k]
        if c["hashes"] and any(n == "supply-chain:non-ferme" for n, _ in c["props"]):
            raise X.Refus(f"SBOM : {k} à la fois fermé et refusé")
        c["hashes"] = [{"alg": a, "content": h} for a, h in sorted(c["hashes"])]
        c["properties"] = [{"name": n, "value": v} for n, v in sorted(c.pop("props"))]
        r.append({k2: v for k2, v in c.items() if v})
    complet = not refusees and not autres and not manques
    tete = [("supply-chain:fermeture-complete", "oui" if complet else "non"), ("supply-chain:refus", str(len(refusees) + len(autres)))] + \
        [("supply-chain:manque", m) for m in sorted(manques)] + sorted(tete)
    return {"bomFormat": "CycloneDX", "specVersion": "1.6", "version": 1,
            "metadata": {"component": {"type": "application", "name": nom, "bom-ref": "racine"},
                         "tools": {"components": [{"type": "application", "name": "fermeture"}]},
                         "properties": [{"name": n, "value": v} for n, v in tete]}, "components": r}


def fermer(src, sortie, paquets, complement=None, roues=False, reglage=None):
    global REGLAGE
    src, sortie = pathlib.Path(src).resolve(), pathlib.Path(sortie)
    if sortie.exists() and any(sortie.iterdir()):
        raise X.Refus("sortie non vide")
    REGLAGE = valider_reglage(reglage or {})
    try:
        sortie.mkdir(parents=True, exist_ok=True)
        es = gradle_groupes(fichiers_pypi(lire(src, paquets), roues, REGLAGE.get("roues")))
        f = Fermeture(sortie, complement or {}, roues)
        f.modules = modules_gradle(es)
        f.collisions = collisions_npm(es)
        faits = f.lancer(es)
        for _ in range(3):
            cachees = [c for c in crates_cachees(f, faits) if X.purl(c) not in {X.purl(x) for x in faits}]
            if not cachees:
                break
            faits += f.lancer(cachees)
        srcs = sources_conan(f, faits)
        if srcs:
            faits += f.lancer(srcs)
        n_mods = mods_go(f, src, paquets)
        vend = vendor_go(f, src, paquets)
        refs = references(src, faits)
        shutil.rmtree(sortie / "tmp-git", ignore_errors=True)
        # SBOM complet : les refus de lancer avec leur entrée, les autres (vendor/) par PURL, les manques connus
        restants = collections.Counter((X.purl(e), r) for e, r in f.refusees)
        autres = []
        for x in f.refus:
            k = (x["purl"], x["raison"])
            if restants[k]:
                restants[k] -= 1
            else:
                autres.append(k)
        manques = [f"{rel} : {n}" for rel, n in sorted(f.git_notes.items())] + f.manques
        b = sbom(faits, src.name, sorted(f.refusees, key=lambda x: (X.purl(x[0]), x[1], str(x[0]))), autres, manques)
        (sortie / "bom.json").write_text(json.dumps(b, indent=1, ensure_ascii=False) + "\n")
        plus = {"references": refs, "git": f.git_notes, "vendor": vend, "reglage": REGLAGE}
        (sortie / "fermeture.json").write_text(json.dumps({"fichiers": sorted(f.fichiers, key=lambda x: x["chemin"]), "refus": sorted(f.refus, key=str), "go.mod": n_mods,
                                                           **{k: v for k, v in plus.items() if v}}, indent=1, ensure_ascii=False) + "\n")
        m = sommes_maven(f.fichiers)
        if m:
            (sortie / "maven-sommes").mkdir()
            (sortie / "maven-sommes/checksums.sha256").write_text(m)
        return f, faits, b
    finally:
        REGLAGE = {}


if __name__ == "__main__":
    a = sys.argv[1:]
    roues = "--roues" in a
    a = [x for x in a if x != "--roues"]
    comp, regl = {}, None
    if "--deballer" in a:
        a.remove("--deballer")
        print(deballer(a[0], a[1]))
        sys.exit(0)
    if "--complement" in a:
        i = a.index("--complement")
        comp = json.loads(pathlib.Path(a[i + 1]).read_text())
        a = a[:i] + a[i + 2:]
    if "--reglage" in a:
        i = a.index("--reglage")
        regl = a[i + 1]
        a = a[:i] + a[i + 2:]
    if "--proposer" in a:
        a.remove("--proposer")
        c, refus = proposer(a[0], json.loads(a[1]))
        print(json.dumps(c, indent=1, sort_keys=True))
        print(f"{len(c)} proposées, {len(refus)} sans registre", *[f"{x['purl']} : {x['raison']}" for x in refus[:10]], sep="\n", file=sys.stderr)
        sys.exit(0)
    try:
        f, faits, b = fermer(a[0], a[1], json.loads(a[2]), comp, roues, lire_reglage(regl, a[0]) if regl else None)
    except (X.Refus, yaml_strict.Illisible) as e:
        print(f"REFUS : {e}", file=sys.stderr)
        sys.exit(1)
    print(f"{len(f.fichiers)} fichiers, {sum(x['taille'] for x in f.fichiers)} octets, {len(b['components'])} composants, {len(f.refus)} refusés")
    for x in sorted(f.refus, key=str)[:20]:
        print("REFUS", x["purl"], x["raison"])
    sys.exit(2 if f.refus else 0)
