"""Dépendances git et par URL, consommées hors réseau, verrou et manifestes inchangés (réserve 1 du bilan).

Trois formes d'une dépendance git : A le tar de la fermeture, B un dépôt superficiel au commit du verrou, C un dépôt avec tout
l'historique. B et C sont servis par insteadOf (réglage git de l'environnement). Deux altérations de B et C : un autre commit sous les
mêmes noms de références, un objet au contenu changé sous son ancien nom. Pour A, un fichier du tar changé.

Usage : hors_reseau_git.py [motif]
"""
import hashlib
import io
import json
import pathlib
import re
import shutil
import subprocess
import sys
import tarfile
import tomllib
import zlib

import corpus
import fermer as F
import hors_reseau as H
import reel as R
import verrous
from verrous import commun as X

T = R.W / "git"
SANS_PREPARATION = False  # npm : ne pas préparer les dépendances git (variable interne de npm)
ENV = {"PATH": "/usr/bin:/bin", "HOME": str(T), "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_TERMINAL_PROMPT": "0", "LC_ALL": "C",
       **{f"GIT_{q}_{k}": v for q in ("AUTHOR", "COMMITTER") for k, v in (("NAME", "banc"), ("EMAIL", "banc@example.invalid"), ("DATE", "1970-01-01T00:00:00+00:00"))}}
CAS = [("cargo-uuid", ("cargo", "cargo_mixed_git_crate_dependency"), "cargo"), ("cargo-rand", ("cargo", "cargo_e2e"), "cargo"),
       ("cargo-randr", ("pop-os/cosmic-randr", "51d8089a5d3c32470a54621ede580e499cd1e93e"), "cargo"),
       ("cargo-yazi", ("sxyazi/yazi", "af6850648e34bb9276d08965e1886fe8497c0734"), "cargo"),
       ("npm-positif", ("npm", "npm_multiple_dep_versions"), "npm"), ("npm-fecha", ("npm", "npm_aliased_deps"), "npm"),
       ("npm-chalk", ("npm", "npm_dev_optional_peer_deps"), "npm")]

# dépôts qui ont un .gitattributes à export-ignore ou export-subst (relevé avant l'essai)
TEMOINS = [("symfony/console", "ea1860277087a43c75a02591d71a5a217682f494"), ("python-versioneer/python-versioneer", "2299b295dadfb5f5c875b4d501471f179358c5e1")]
SERVEUR = r"""
import http.server, json, os, ssl, sys, urllib.parse
racine, port, carte, cert = sys.argv[1], int(sys.argv[2]), json.load(open(sys.argv[3])), sys.argv[4]
hotes = {urllib.parse.urlsplit(u).hostname for u in carte}
ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); ctx.load_cert_chain(cert)
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    hote = None
    def do_CONNECT(self):
        h = self.path.split(":")[0]
        if h not in hotes:
            self.send_response(404); self.send_header("Content-Length", "0"); self.end_headers(); return
        self.send_response(200); self.end_headers()
        self.hote = h
        self.connection = ctx.wrap_socket(self.connection, server_side=True)
        self.rfile, self.wfile = self.connection.makefile("rb"), self.connection.makefile("wb", 0)
        self.close_connection = False
    def do_GET(self):
        c = urllib.parse.unquote(urllib.parse.urlsplit(self.path).path)
        if self.hote:
            p = carte.get("https://" + self.hote + c, "/absent")
            ok = os.path.isfile(p)
        else:
            p = os.path.realpath(os.path.join(racine, "npm", c.lstrip("/")))
            ok = p.startswith(os.path.realpath(racine) + os.sep) and os.path.isfile(p)
        b = open(p, "rb").read() if ok else b""
        self.send_response(200 if ok else 404); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, f, *a):
        sys.stderr.write("SERVEUR " + str(self.hote) + " " + f % a + chr(10))
http.server.ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
"""


def certificat(d, hotes):
    """Autorité et certificat jetables, propres à l'essai (openssl déjà sur le poste)."""
    o = "/home/linuxbrew/.linuxbrew/bin/openssl"
    (d / "ext").write_text("subjectAltName=" + ",".join("DNS:" + h for h in sorted(hotes)))
    ec = ["-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:P-256", "-nodes"]
    for a in (["req", "-x509", *ec, "-days", "1", "-subj", "/CN=banc", "-keyout", d / "ac.key", "-out", d / "ac.pem"],
              ["req", *ec, "-subj", "/CN=boucle locale", "-keyout", d / "s.key", "-out", d / "s.csr"],
              ["x509", "-req", "-days", "1", "-in", d / "s.csr", "-CA", d / "ac.pem", "-CAkey", d / "ac.key", "-CAcreateserial", "-extfile", d / "ext", "-out", d / "s.pem"]):
        subprocess.run([o, *map(str, a)], check=True, capture_output=True)
    (d / "s.pem").write_text((d / "s.pem").read_text() + (d / "s.key").read_text())
    return d / "s.pem", d / "ac.pem"


def git(d, *a, **k):
    p = subprocess.run(["/usr/bin/git", "-c", "core.hooksPath=/dev/null", "-C", str(d), *a], env=ENV, capture_output=True, timeout=1200, **k)
    if p.returncode:
        raise RuntimeError(f"git {a[0]} : {p.stderr.decode(errors='replace')[-300:]}")
    return p.stdout


def vider(d):
    if d.exists():
        subprocess.run(["chmod", "-R", "u+w", str(d)])
        shutil.rmtree(d)


def https(depot):
    return re.sub(r"^ssh://git@|^git@([^:]+):", lambda m: "https://" + (m.group(1) + "/" if m.group(1) else ""), depot)


def nom_depot(depot):
    return re.sub(r"[^A-Za-z0-9._-]", "-", https(depot).split("://", 1)[1].removesuffix(".git"))


def references(src, e):
    """Noms de références que le verrou ou le manifeste emploie (cargo : ?branch= et ?tag= ; npm : partie après # du manifeste)."""
    r = {"main", "master"}
    for f in src.rglob("Cargo.lock"):
        for u in re.findall(r"git\+([^\"#]+)#" + e["commit"], f.read_text()):
            for k, v in re.findall(r"[?&](branch|tag)=([^&]+)", u):
                r.add(v.replace("%2F", "/"))
    for f in src.rglob("package.json"):
        r |= {x for x in re.findall(re.escape(nom_depot(e["depot"]).split("-", 1)[1].split("-")[-1]) + r"(?:\.git)?#([A-Za-z0-9._/-]+)", f.read_text())}
    return sorted(x for x in r if x != e["commit"])


def depots(src, es, d, complet):
    """{adresse https: dépôt nu}. B : --depth 1 par commit. C : tout l'historique. Les références portent le dernier commit demandé."""
    r = {}
    for e in es:
        u = https(e["depot"])
        g = d / (nom_depot(u) + ".git")
        if not g.exists():
            g.mkdir(parents=True)
            git(g, "init", "-q", "--bare", "-b", "main")
            git(g, "config", "gc.auto", "0")
            for c in ("allowAnySHA1InWant", "allowFilter"):
                git(g, "config", "uploadpack." + c, "true")
            if complet:
                git(g, "fetch", "-q", "--no-tags", u, "+refs/heads/*:refs/toutes/*")
        if not complet or subprocess.run(["/usr/bin/git", "-C", str(g), "cat-file", "-e", e["commit"]], env=ENV, capture_output=True).returncode:
            git(g, "fetch", "-q", *(["--depth", "1"] if not complet else []), u, e["commit"])
        for n in references(src, e):
            git(g, "update-ref", "refs/heads/" + n, e["commit"])
        git(g, "update-ref", "refs/commits/" + e["commit"], e["commit"])
        r[u] = g
    if complet:
        for g in set(r.values()):
            for x in git(g, "for-each-ref", "--format=%(refname)", "refs/toutes").decode().split():
                git(g, "update-ref", "-d", x)
    return r


def fichier_utile(g, commit):
    """Le plus gros fichier source du commit : (chemin, blob)."""
    l = [x.split(None, 4) for x in git(g, "ls-tree", "-r", "-l", commit).decode(errors="replace").splitlines()]
    l = [(int(t), c, b) for m, g_, b, t, c in l if g_ == "blob" and c.endswith((".rs", ".js", ".mjs", ".rb", ".json", ".c"))]
    return max(l)[1:]


def autre_commit(ds, es, d):
    """Copie des dépôts où chaque référence vise un autre commit (un fichier changé, sans parent) et où l'ancien commit n'existe plus."""
    r = {}
    for u, g in ds.items():
        commits = {e["commit"] for e in es if https(e["depot"]) == u}
        n = d / g.name
        t = d / ("t-" + g.name)
        shutil.copytree(g, t)
        carte = {}
        for c in commits:
            f, b = fichier_utile(t, c)
            x = git(t, "cat-file", "blob", b) + b"\n"
            h = git(t, "hash-object", "-w", "--stdin", input=x).decode().strip()
            idx = {**ENV, "GIT_INDEX_FILE": str(t / "idx")}
            (t / "idx").unlink(missing_ok=True)
            for a in (["read-tree", c], ["update-index", "--add", "--cacheinfo", f"100644,{h},{f}"]):
                subprocess.run(["/usr/bin/git", "-C", str(t), *a], env=idx, check=True, capture_output=True)
            arbre = subprocess.run(["/usr/bin/git", "-C", str(t), "write-tree"], env=idx, check=True, capture_output=True, text=True).stdout.strip()
            carte[c] = git(t, "commit-tree", arbre, "-m", "altéré").decode().strip()
        n.mkdir()
        git(n, "init", "-q", "--bare", "-b", "main")
        for c in ("allowAnySHA1InWant", "allowFilter"):
            git(n, "config", "uploadpack." + c, "true")
        for l in git(t, "for-each-ref", "--format=%(objectname) %(refname)").decode().splitlines():
            c, ref = l.split()
            git(n, "fetch", "-q", "--depth", "1", t.as_uri(), f"{carte[c]}:{ref}") if c in carte and not ref.startswith("refs/commits/") else None
        shutil.rmtree(t)
        r[u] = n
    return r


def objet_fausse(ds, es, d):
    """Copie des dépôts où un blob garde son nom et change de contenu (objet libre, hors des packs)."""
    r = {}
    for u, g in ds.items():
        n = d / g.name
        shutil.copytree(g, n)
        for p in sorted((n / "objects/pack").glob("*.pack")):
            b = p.read_bytes()
            for x in (n / "objects/pack").glob(p.stem + ".*"):
                x.chmod(0o644)
                x.unlink()
            git(n, "unpack-objects", "-q", input=b)
        for c in {e["commit"] for e in es if https(e["depot"]) == u}:
            f, b = fichier_utile(n, c)
            p = n / "objects" / b[:2] / b[2:]
            x = zlib.decompress(p.read_bytes()).split(b"\0", 1)[1] + b"\n"
            p.chmod(0o644)
            p.write_bytes(zlib.compress(b"blob %d\0" % len(x) + x))
        r[u] = n
    return r


def reglage(tmp, ds):
    t = "[safe]\n\tdirectory = *\n[protocol]\n\tallow = never\n[protocol \"file\"]\n\tallow = always\n"
    for u, g in ds.items():
        base = u.removesuffix(".git")
        ssh = re.sub(r"^https://([^/]+)/", r"git@\1:", base)
        formes = [base, base + ".git", re.sub(r"^https://", "ssh://git@", base), re.sub(r"^https://", "ssh://git@", base) + ".git", ssh, ssh + ".git"]
        t += f'[url "{g.as_uri()}"]\n' + "".join(f"\tinsteadOf = {x}\n" for x in formes)
    (tmp / "gitconfig").write_text(t)
    return {"GIT_CONFIG_GLOBAL": str(tmp / "gitconfig"), "GIT_CONFIG_NOSYSTEM": "1", "GIT_TERMINAL_PROMPT": "0"}


def tars(deps):
    """{commit: {chemin: contenu}} des tars de la fermeture."""
    r = {}
    for f in sorted((deps / "git").glob("*.tar")):
        with tarfile.open(f) as t:
            r[f.stem.rsplit("-", 1)[1]] = {m.name.removeprefix("source/"): t.extractfile(m).read() for m in t if m.isreg()}
    return r


def ecarts_archive(ds, es, deps):
    """D5 : le tar de la fermeture face à l'arbre du commit."""
    r = {}
    ts = tars(deps)
    for e in es:
        g = ds[https(e["depot"])]
        arbre = {}
        for l in git(g, "ls-tree", "-r", "-z", e["commit"]).decode(errors="replace").split("\0"):
            if l:
                m, genre, b, chemin = re.fullmatch(r"(\d+) (\w+) (\w+)\t(.*)", l, re.S).groups()
                if genre == "blob" and m != "120000":
                    arbre[chemin] = b
        tar = {c: hashlib.sha1(b"blob %d\0" % len(x) + x).hexdigest() for c, x in ts[e["commit"]].items()}
        r[e["commit"][:8]] = (len(arbre), sorted(set(arbre) - set(tar)), sorted(c for c in tar if tar[c] != arbre.get(c)))
    return r


def raison(ds, es, d):
    """Ce que git répond à la copie en miroir (ce que fait npm), puis au seul rapatriement du commit du verrou. Vide : accepté."""
    r = set()
    for k, e in enumerate(es):
        u = ds[https(e["depot"])].as_uri()
        c = d / f"raison-{k}"
        p = subprocess.run(["/usr/bin/git", "clone", "-q", "--mirror", u, str(c)], env=ENV, capture_output=True, text=True)
        x = "miroir : " + (p.stderr.strip().splitlines()[-1] if p.returncode else "copié")
        if p.returncode == 0:
            q = subprocess.run(["/usr/bin/git", "-C", str(c), "cat-file", "-e", e["commit"]], env=ENV, capture_output=True, text=True)
            x += ", commit du verrou " + ("ABSENT" if q.returncode else "présent")
        G = d / f"raison-f-{k}"
        G.mkdir()
        git(G, "init", "-q", "--bare")
        p = subprocess.run(["/usr/bin/git", "-C", str(G), "fetch", "-q", u, e["commit"]], env=ENV, capture_output=True, text=True)
        x += " ; rapatriement : " + (p.stderr.strip().splitlines()[-1] if p.returncode else "accepté")
        r.add(re.sub("[0-9a-f]{40}", "…", x))
    return sorted(r)


def raisons():
    for nom, ou, outil in CAS:
        base = T / nom
        es = git_de(base / "src", outil)
        ds = depots(base / "src", es, base / "depots-B", False)
        for genre in ("sain", "autre commit", "objet faussé"):
            d = base / "raisons"
            vider(d)
            (d / "dep").mkdir(parents=True)
            d2 = ds if genre == "sain" else (autre_commit if genre == "autre commit" else objet_fausse)(ds, es, d / "dep")
            print(f"{nom}|B|{genre}|{raison(d2, es, d)}", flush=True)
            vider(d)


def objets(g, commit):
    """Forme canonique d'un dépôt superficiel : sha256 des objets atteints (commit, arbres, blobs), triés par nom."""
    noms = sorted({l.split()[0] for l in git(g, "rev-list", "--objects", "--no-walk", commit).decode(errors="replace").splitlines()})
    s = hashlib.sha256()
    for n in noms:
        t = git(g, "cat-file", "-t", n).decode().strip()
        x = git(g, "cat-file", t, n)
        s.update(f"{n} {t} {len(x)}\n".encode() + x)
    return len(noms), s.hexdigest()[:16]


def determinisme():
    """Deux rapatriements superficiels du même commit : paquets identiques à l'octet ? objets identiques ?"""
    for nom, ou, outil in CAS:
        base = T / nom
        if not (base / "src").exists():
            continue
        es = git_de(base / "src", outil)
        r = []
        for k in "12":
            d = base / ("det-" + k)
            vider(d)
            ds = depots(base / "src", es, d, False)
            r.append(({u: sorted(hashlib.sha256(f.read_bytes()).hexdigest()[:12] for f in g.glob("objects/pack/*.pack")) for u, g in ds.items()},
                      {e["commit"][:8]: objets(ds[https(e["depot"])], e["commit"]) for e in es}))
        for u in r[0][0]:
            print(f"{nom}|{nom_depot(u)}|paquet identique à l'octet : {r[0][0][u] == r[1][0][u]}")
        print(f"{nom}|objets identiques : {r[0][1] == r[1][1]}|{r[0][1]}", flush=True)
        for k in "12":
            vider(base / ("det-" + k))


def archive():
    """Témoin de D5 : fermer.py (git archive) sur un dépôt qui a export-ignore et export-subst."""
    for depot, commit in TEMOINS:
        d = T / "temoin"
        vider(d)
        d.mkdir()
        e = X.entree("generic", depot, None, "git", commit=commit, depot=f"https://github.com/{depot}")
        f = F.Fermeture(d / "nous", {}, False)
        (d / "nous").mkdir()
        f.git(e)
        ds = depots(d, [e], d / "depots", False)
        for c, (n, abs_, diff) in ecarts_archive(ds, [e], d / "nous/deps").items():
            print(f"{depot}|{c}|{n} fichiers au commit|absents du tar {len(abs_)} {abs_[:5]}|différents {len(diff)} {diff[:5]}", flush=True)
        vider(d)


def d2():
    """Un fichier changé dans le tar de la fermeture : sha256 face à fermeture.json et à bom.json."""
    for nom, ou, outil in CAS:
        n = T / nom / "nous"
        fs = {f["chemin"]: f for f in json.loads((n / "fermeture.json").read_text())["fichiers"]}
        bom = (n / "bom.json").read_text()
        for f in sorted((n / "deps/git").glob("*.tar")):
            b = bytearray(f.read_bytes())
            sain = hashlib.sha256(b).hexdigest()
            with tarfile.open(f) as t:
                m = max((m for m in t if m.isreg()), key=lambda m: m.size)
            b[m.offset_data] ^= 1
            x = hashlib.sha256(b).hexdigest()
            att = fs["git/" + f.name]["sha256"]
            print(f"{nom}|{f.name[-20:]}|sain : fermeture.json {sain == att}, bom.json {sain in bom}|altéré : fermeture.json {x == att}, bom.json {x in bom}", flush=True)


def sans_mandataire():
    """npm hors réseau, dépôt superficiel servi par insteadOf, sans mandataire : npm passe-t-il à git clone ?"""
    for nom, ou, outil in CAS:
        if outil != "npm":
            continue
        base = T / nom
        t = base / "t"
        vider(t)
        (t / "maison").mkdir(parents=True)
        shutil.copytree(base / "src", t / "src", symlinks=True)
        es = git_de(base / "src", outil)
        ds = depots(base / "src", es, base / "depots-B", False)
        (t / "serveur.py").write_text(H.SERVEUR)
        code, sortie = H.lancer(t / "src", f"{H.PY} -I {t}/serveur.py {base}/nous/deps/npm 4873 & sleep 1; npm ci --ignore-scripts --no-audit --no-fund --registry=http://127.0.0.1:4873/",
                                {"PATH": f"{H.NODE}:/usr/bin:/bin", "HOME": str(t / "maison"), "npm_config_cache": str(t / "cache"), "npm_config_update_notifier": "false", "npm_config_fetch_retries": "0", **reglage(t, ds)})
        print(f"{nom}|sans mandataire|code {code}|{' / '.join(x.strip() for x in sortie.splitlines() if 'error' in x)[:300]}", flush=True)
        vider(t)


def cargo(src, deps, tmp, forme, ds, altere):
    v = tmp / "vendor"
    v.mkdir()
    conf = '[source.crates-io]\nreplace-with = "fermeture"\n'

    def poser(d, sha):
        fs = {f.relative_to(d).as_posix(): hashlib.sha256(f.read_bytes()).hexdigest() for f in sorted(d.rglob("*")) if f.is_file()}
        (d / ".cargo-checksum.json").write_text(json.dumps({"files": fs, "package": sha}))

    for c in sorted((deps / "cargo").glob("*.crate")):
        with tarfile.open(c) as t:
            t.extractall(v, filter="data")
        poser(v / c.name.removesuffix(".crate"), hashlib.sha256(c.read_bytes()).hexdigest())
    env = {"PATH": f"{R.CARGO}:/usr/bin:/bin", "HOME": str(tmp / "maison"), "CARGO_HOME": str(tmp / "cargo"), "CARGO_TERM_COLOR": "never"}
    if forme == "A":
        ts = tars(deps)
        for k, (u, q, c) in enumerate(sorted(set(re.findall(r'source = "git\+([^?"#]+)(?:\?([^"#]*))?#([0-9a-f]{40})"', (src / "Cargo.lock").read_text())))):
            conf += f'[source."g{k}"]\ngit = "{u}"\nreplace-with = "fermeture"\n' + (re.sub(r"(\w+)=(.*)", r'\1 = "\2"', q) + "\n" if q else "")
            noms = {p["name"] for p in tomllib.loads((src / "Cargo.lock").read_text())["package"] if p.get("source", "").endswith("#" + c)}
            for chemin, x in ts[c].items():
                if chemin.rsplit("/", 1)[-1] != "Cargo.toml":
                    continue
                n = tomllib.loads(x.decode()).get("package", {}).get("name")
                if n in noms:
                    sous = chemin.removesuffix("Cargo.toml")
                    utiles = [y for y in ts[c] if y.startswith(sous + "src/") and y.endswith(".rs")]
                    gros = max(utiles, key=lambda y: len(ts[c][y])) if utiles else None
                    for y, z in ts[c].items():
                        if y.startswith(sous):
                            p = v / f"{n}-git" / y.removeprefix(sous)
                            p.parent.mkdir(parents=True, exist_ok=True)
                            p.write_bytes(z + (b"\n// altere\n" if altere and y == gros else b""))
                    poser(v / f"{n}-git", None)
    else:
        env |= {"CARGO_NET_GIT_FETCH_WITH_CLI": "true", **reglage(tmp, ds)}
    conf += f'[source.fermeture]\ndirectory = "{v}"\n'
    (tmp / "cargo").mkdir(parents=True)
    (tmp / "cargo/config.toml").write_text(conf)
    return H.lancer(src, f"cargo build --locked {'--offline ' if forme == 'A' else ''}--target-dir {tmp}/target -j 6", env, delai=1800)


def npm(src, deps, tmp, forme, ds, altere):
    """Serveur de la boucle locale pour le registre (replace-registry-host par défaut : npmjs) ; mandataire https de rejeu, qui ne sert que
    les adresses de la fermeture et répond 404 au reste (npm passe alors à git clone)."""
    (tmp / "serveur.py").write_text(SERVEUR)
    fs = json.loads((deps.parent / "fermeture.json").read_text())["fichiers"]
    carte = {f["url"]: str(deps / f["chemin"]) for f in fs if f["chemin"].startswith("npm-url/")}
    es = git_de(src, "npm")
    if forme == "A":
        # le tar de la fermeture, servi à l'adresse de codeload que npm demande d'abord
        ts = tars(deps)
        (tmp / "codeload").mkdir()
        for e in es:
            m = re.fullmatch(r"https://github\.com/([^/]+)/([^/]+?)(?:\.git)?", https(e["depot"]))
            f = tmp / "codeload" / (e["commit"] + ".tar.gz")
            gros = max((c for c in ts[e["commit"]] if c.endswith(".js")), key=lambda c: len(ts[e["commit"]][c]))
            with tarfile.open(f, "w:gz") as t:
                for c, x in ts[e["commit"]].items():
                    x += b"\n// altere\n" if altere and c == gros else b""
                    i = tarfile.TarInfo("source/" + c)
                    i.size = len(x)
                    t.addfile(i, io.BytesIO(x))
            carte[f"https://codeload.github.com/{m.group(1)}/{m.group(2)}/tar.gz/{e['commit']}"] = str(f)
    (tmp / "carte.json").write_text(json.dumps(carte))
    sans = {"_PACOTE_NO_PREPARE_": "\n".join(sorted({e["depot_verrou"] for e in es}))} if SANS_PREPARATION else {}
    cert, ac = certificat(tmp, {u.split("/")[2] for u in carte} or {"banc.invalid"})
    code, sortie = H.lancer(src, f"{H.PY} -I {tmp}/serveur.py {deps} 4873 {tmp}/carte.json {cert} & sleep 1; "
                         "npm ci --ignore-scripts --no-audit --no-fund --registry=http://127.0.0.1:4873/",
                    {"PATH": f"{H.NODE}:/usr/bin:/bin", "HOME": str(tmp / "maison"), "npm_config_cache": str(tmp / "cache"), "npm_config_update_notifier": "false", "NODE_EXTRA_CA_CERTS": str(ac),
                     "npm_config_fetch_retries": "0", "npm_config_https_proxy": "http://127.0.0.1:4873/", "npm_config_noproxy": "127.0.0.1", **sans, **reglage(tmp, ds)})
    for j in sorted((tmp / "cache/_logs").glob("*.log")):
        sortie += "".join(l for l in j.read_text(errors="replace").splitlines(True) if re.search(r"fatal|pathspec|reference is not a tree|unable to read", l))
    return code, sortie


def git_de(src, outil):
    es = [e for e in X.fusion(verrous.LECTEURS[outil](src, ".", {})) if e["source"] == "git"]
    if outil == "npm":
        l = [v.get("resolved", "") for v in json.loads((src / "package-lock.json").read_text())["packages"].values()]
        es = [{**e, "depot_verrou": x} for e in es for x in [next(y for y in l if y.endswith(e["commit"]))]]
    return es


def installes(src, ds, es):
    """npm : chaque fichier installé d'une dépendance git est-il celui du commit ? (identiques, différents, absents de l'arbre)"""
    n = [0, 0, 0]
    for e in es:
        arbre = {}
        for l in git(ds[https(e["depot"])], "ls-tree", "-r", "-z", e["commit"]).decode(errors="replace").split("\0"):
            if l:
                arbre[l.split("\t", 1)[1]] = l.split()[2]
        for d in src.rglob("node_modules/*/package.json"):
            q = json.loads(d.read_text())
            if hashlib.sha1(b"blob %d\0" % len(d.read_bytes()) + d.read_bytes()).hexdigest() != arbre.get("package.json") or not q.get("name"):
                continue
            for f in d.parent.rglob("*"):
                if f.is_file() and "node_modules" not in f.relative_to(d.parent).parts:
                    b = f.read_bytes()
                    h = hashlib.sha1(b"blob %d\0" % len(b) + b).hexdigest()
                    a = arbre.get(f.relative_to(d.parent).as_posix())
                    n[0 if a == h else 1 if a else 2] += 1
    return n


if __name__ == "__main__":
    print(subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip())
    motif = sys.argv[1] if len(sys.argv) > 1 else ""
    if motif in ("determinisme", "archive", "raisons", "d2", "sans_mandataire"):
        {"determinisme": determinisme, "archive": archive, "raisons": raisons, "d2": d2, "sans_mandataire": sans_mandataire}[motif]()
        sys.exit(0)
    for nom, ou, outil in CAS:
        if motif not in nom:
            continue
        base = T / nom
        if not (base / "nous").exists():
            vider(base)
            base.mkdir(parents=True)
            if "/" in ou[0]:
                src = R.sources("git/" + nom, *ou)
            else:
                d = next(x for x in corpus.scenarios() if x[0] == ou[0] and x[1] == ou[1])[2]
                src = corpus.arbre(d, base / "src")
            f, faits, b = F.fermer(src, base / "nous", [{"type": outil}])
            print(f"{nom}|fermeture|{len(f.fichiers)} fichiers|{len(f.refus)} refus", [(x["purl"], x["raison"][:80]) for x in f.refus[:3]], flush=True)
        src0, deps = base / "src", base / "nous/deps"
        es = git_de(src0, outil)
        SANS_PREPARATION = False
        vider(base / "depots-B")
        arbres = depots(src0, es, base / "depots-B", False)
        print(f"{nom}|dépendances git|{len(es)} : " + ", ".join(f"{e['nom']} {nom_depot(e['depot'])}@{e['commit'][:8]}" for e in es[:6]))
        for forme in "ABC":
            ds = {}
            if forme != "A":
                dd = base / ("depots-" + forme)
                if forme == "C":
                    vider(dd)
                ds = depots(src0, es, dd, True) if forme == "C" else arbres
                po = sum(f.stat().st_size for f in dd.rglob("*") if f.is_file())
                print(f"{nom}|{forme}|{len(ds)} dépôts, {po} octets")
                if forme == "B":
                    for c, (n, abs_, diff) in ecarts_archive(ds, es, deps).items():
                        print(f"{nom}|D5 {c}|{n} fichiers au commit|absents du tar {len(abs_)} {abs_[:4]}|différents {len(diff)} {diff[:4]}")
            genres = ["saine", "fichier changé"] if forme == "A" else ["saine", "autre commit", "objet faussé"]
            while genres:
                genre = genres.pop(0)
                t = base / "t"
                vider(t)
                (t / "maison").mkdir(parents=True)
                src = t / "src"
                shutil.copytree(src0, src, symlinks=True)
                avant = H.empreinte_sources(src)
                d2, pourquoi = ds, ""
                if genre in ("autre commit", "objet faussé"):
                    (t / "dep").mkdir()
                    d2 = (autre_commit if genre == "autre commit" else objet_fausse)(ds, es, t / "dep")
                    pourquoi = f"|git : {raison(d2, es, t)}"
                code, sortie = {"cargo": cargo, "npm": npm}[outil](src, deps, t, forme, d2, genre != "saine")
                meme = H.empreinte_sources(src) == avant
                plus = f"|installés {installes(src, arbres, es)}" if outil == "npm" and code == 0 else ""
                l = [x.strip() for x in sortie.splitlines() if x.strip() and "SERVEUR" not in x]
                err = [x for x in l if re.search(r"error|fatal|Caused|ERR|missing|shallow|not our ref|mismatch|failed", x, re.I)]
                print(f"{nom}|{forme}|{genre}|code {code}{', sans préparation' if SANS_PREPARATION else ''}|sources {'inchangées' if meme else 'MODIFIÉES'}{plus}{pourquoi}|{' / '.join((err or l)[:4] + l[-1:])[:420]}", flush=True)
                (base / f"sortie-{forme}-{genre.replace(' ', '-')}.txt").write_text(sortie)
                vider(t)
                if genre == "saine" and code != 0:
                    if "git dep preparation failed" in sortie and not SANS_PREPARATION:
                        SANS_PREPARATION = True
                        genres.insert(0, "saine")
                        continue
                    break
