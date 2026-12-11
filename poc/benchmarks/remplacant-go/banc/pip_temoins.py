"""Témoins PW0 à PW15 du code pip (cadrage-pip-binaire.md : « Témoins » et « Additif avant banc/pip_temoins.sh », écrits avant
ce script). closure fetch sur une demande entière (pip-sigstore) ou petite (rfc8785 seul), par un mandataire de banc qui sert une
copie de la capture authentifiée du vrai Nexus avec les roues (nexus/captures-pip-roues-auth, passage 36b : cadrage-pip-binaire.md,
« Témoins pip sur la capture authentifiée ») ; nous-roues ne sert plus que de contrôle des roues capturées et de référence de PW3 ;
réseau ouvert, HTTPS_PROXY mort pour closure. PW16 à PW26 : la même chose par la façade (closure copié sous le nom hermeto,
fetch-deps avec allow_binary ou binary) ; PH1 à PH3 : le filtre de roues de Hermeto, exécuté par son interpréteur
(pip_filtre_hermeto.py) ; cadrage-pip-binaire.md, « Façade avec des roues ».
Identifiants CANARIS du banc, jamais réels. Le nom de 127.0.1.1 est écrit <nom> dans le journal.

Usage : python3 -I -B pip_temoins.py <closure> <dossier de travail neuf> [<sortie de référence, pour PW3 : celle de l'essai, ou nous-roues dans le rejeu (égales, essai 1)>]
"""
import base64
import collections
import hashlib
import json
import os
import posixpath
import re
import shutil
import socket
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
BANC = os.path.dirname(os.path.abspath(__file__))
MI = os.path.join(HOME, ".local/share/mise/installs")
PYDIR = os.path.join(MI, "python/3.13.12/bin")
CAP = os.path.join(HOME, ".cache/supply-chain-argo-l3/remplacant-go/nexus/captures-pip-roues-auth")
CAS = os.path.join(HOME, ".cache/supply-chain-argo-l3/fermetures/reel/pip-sigstore")
LOGIN, MDP, FAUX = "canari-login-7f3a", "canari-mdp-91bd", "canari-faux-2c5e"
LIMITE = '#a b"c\\d'  # PW5 : blanc, guillemet, barre oblique inverse, « # » en tête
NL = "canari-nl\nsuite-9e1d"  # PW6
PORT = 18443
PIPB = f"https://localhost:{PORT}/repository/pypi-proxy/simple/"
CARB = f"https://127.0.0.1:{PORT}/repository/cargo-proxy/"
RFC = "rfc8785-0.1.4-py3-none-any.whl"
MORT = "http://127.0.0.1:9"


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def b64(l, m):
    return base64.b64encode(f"{l}:{m}".encode()).decode()


def norm(n):
    return re.sub(r"[-_.]+", "-", n).lower()


closure, W = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
ESSAI = sys.argv[3] if len(sys.argv) > 3 else ""
if os.path.exists(W):
    sys.exit(f"ARRÊT : {W} existe déjà")
os.makedirs(W)
NOM = socket.gethostbyaddr("127.0.1.1")[0]
# façade : copie du binaire sous le nom hermeto (les bancs copient au lieu de lier)
HERMETO = os.path.join(W, "bin-hermeto", "hermeto")
os.makedirs(os.path.dirname(HERMETO))
shutil.copy2(closure, HERMETO)


def net(s):
    return s.replace(W, "<W>").replace(HOME, "~").replace(NOM, "<nom>")


def tls():
    subprocess.run(["bash", os.path.join(BANC, "ac_banc.sh"), os.path.join(W, "tls")], check=True, stdout=subprocess.DEVNULL)
    t = os.path.join(W, "tls")
    open(os.path.join(t, "ext"), "w").write(
        f"subjectAltName=DNS:localhost,DNS:{NOM},IP:127.0.0.1\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\n"
        "extendedKeyUsage=serverAuth\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid\n")
    subprocess.run(["openssl", "x509", "-req", "-in", f"{t}/srv.csr", "-CA", f"{t}/ac.pem", "-CAkey", f"{t}/ac.key",
                    "-CAcreateserial", "-days", "2", "-extfile", f"{t}/ext", "-out", f"{t}/srv.pem"], check=True,
                   stderr=subprocess.DEVNULL)


def index_de(copie, projet):
    return json.load(open(os.path.join(copie, "pypi-proxy/simple", norm(projet), ".corps")))


def chemin_fichier(projet, url):
    return posixpath.normpath(posixpath.join(f"/repository/pypi-proxy/simple/{norm(projet)}/", url))


def copie_entiere():
    """Capture authentifiée (pypi et cargo, roues comprises) copiée et contrôlée ; les 330 roues de nous-roues contrôlées contre
    les roues capturées et les empreintes des index."""
    d = os.path.join(W, "copie")
    attendu = {}
    for l in open(os.path.join(BANC, "nexus-captures-pip-roues-auth.sha256")):
        h, p = l.split(None, 1)
        p = p.strip()
        if p.startswith(("./pypi-proxy/", "./cargo-proxy/")):
            attendu[p[2:]] = h
    for x in ("pypi-proxy", "cargo-proxy"):
        shutil.copytree(os.path.join(CAP, x), os.path.join(d, x))
    vus = {os.path.relpath(os.path.join(r, x), d): sha(os.path.join(r, x)) for r, _, fs in os.walk(d) for x in fs}
    if vus != attendu:
        sys.exit("ARRÊT : capture authentifiée différente des sommes")
    roues = sorted(x for x in os.listdir(os.path.join(CAS, "nous-roues/deps/pip")) if x.endswith(".whl"))
    for r in roues:
        projet = r.split("-")[0]
        f = {x["filename"]: x for x in index_de(d, projet)["files"]}[r]
        src = os.path.join(CAS, "nous-roues/deps/pip", r)
        local = os.path.join(d, "pypi-proxy", chemin_fichier(projet, f["url"])[len("/repository/pypi-proxy/"):]) + ".corps"
        if not (f["hashes"]["sha256"] == sha(src) == (sha(local) if os.path.isfile(local) else None)):
            sys.exit(f"ARRÊT : {r} : roue capturée absente, ou empreinte différente de l'index capturé ou de nous-roues")
    if len(roues) != 330:
        sys.exit(f"ARRÊT : {len(roues)} roues dans nous-roues, 330 attendues")
    print(f"copie entière : {len(vus)} fichiers de la capture authentifiée égaux aux sommes ; {len(roues)} roues de nous-roues égales "
          "aux roues capturées et aux empreintes des index", flush=True)
    return d


def copie_petite(nom, modif=None):
    """Index et fichiers de rfc8785 seuls (copiés de la copie entière), avec une modification de l'index ou de la copie."""
    d = os.path.join(W, nom)
    e = os.path.join(W, "copie", "pypi-proxy")
    for p in ("simple/rfc8785/.corps", "simple/rfc8785/.meta", "packages/rfc8785/0.1.4/rfc8785-0.1.4.tar.gz.corps",
              "packages/rfc8785/0.1.4/rfc8785-0.1.4.tar.gz.meta", f"packages/rfc8785/0.1.4/{RFC}.corps",
              f"packages/rfc8785/0.1.4/{RFC}.meta"):
        os.makedirs(os.path.dirname(os.path.join(d, "pypi-proxy", p)), exist_ok=True)
        shutil.copyfile(os.path.join(e, p), os.path.join(d, "pypi-proxy", p))
    if modif:
        modif(d)
    return d


def source(nom, lignes):
    s = os.path.join(W, "src-" + nom)
    os.makedirs(os.path.join(s, "install"))
    open(os.path.join(s, "install/requirements.txt"), "w").write(lignes)
    return s


def mandataire(ident, copie, port, options, hote=None):
    j = os.path.join(W, ident, f"journal-{port}")
    os.makedirs(os.path.dirname(j), exist_ok=True)
    cmd = [sys.executable, "-I", "-B", os.path.join(BANC, "mandataire_banc.py"), str(port), copie, j,
           os.path.join(W, "tls/srv.pem"), os.path.join(W, "tls/srv.key"), "copie", *options] + (["--hote", hote] if hote else [])
    m = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if m.stdout.readline().strip() != "prêt":
        sys.exit(f"ARRÊT : mandataire {ident} non prêt")
    return m, j


def journal(j):
    if not os.path.exists(j):
        return collections.Counter()
    c = collections.Counter()
    for l in open(j):
        x = l.split()
        if not x:
            continue
        genre = "roue" if x[1].endswith(".whl") else ("index" if "/simple/" in x[1] else ("crate" if "/cargo-proxy/" in x[1] else "autre"))
        c[f"{x[0]} {genre} {x[2] if len(x) > 2 else '-'}"] += 1
    return c


def strace_compte(p):
    ok, ko, suspens = collections.Counter(), collections.Counter(), {}
    for l in open(p):
        m = re.match(r'(\d+) +execve\("([^"]+)", .*\) = (-?\d+)', l)
        if m:
            (ok if m.group(3) == "0" else ko)[os.path.basename(m.group(2))] += 1
            continue
        m = re.match(r'(\d+) +execve\("([^"]+)", .*<unfinished \.\.\.>', l)
        if m:
            suspens[m.group(1)] = m.group(2)
            continue
        m = re.match(r'(\d+) +<\.\.\. execve resumed>.*= (-?\d+)', l)
        if m:
            (ok if m.group(2) == "0" else ko)[os.path.basename(suspens.pop(m.group(1)))] += 1
    return ok, ko


def lance(ident, src, roues=True, mdp=MDP, pip_url=PIPB, proxies=True, path=None, extra=None, strace=False, maison=None, entree=None):
    """entree : objet pip d'une demande de la façade (closure appelé hermeto, fetch-deps), qui lit elle-même HERMETO_* ;
    roues est alors sans effet."""
    d = os.path.join(W, ident)
    os.makedirs(d, exist_ok=True)
    h = maison or os.path.join(d, "maison")
    os.makedirs(h, exist_ok=True)
    env = {"HOME": h, "PATH": path or f"{PYDIR}:/usr/bin:/bin", "SSL_CERT_FILE": os.path.join(W, "tls/ac.pem"),
           "HTTPS_PROXY": MORT, "HTTP_PROXY": MORT}
    if proxies:
        env.update({"HERMETO_PIP__PROXY_URL": pip_url, "HERMETO_CARGO__PROXY_URL": CARB})
        if mdp is not None:
            for t in ("PIP", "CARGO"):
                env[f"HERMETO_{t}__PROXY_LOGIN"], env[f"HERMETO_{t}__PROXY_PASSWORD"] = LOGIN, mdp
    env.update(extra or {})
    out = os.path.join(d, "out")
    cmd = [closure, "fetch", src, out, '[{"type": "pip", "path": "install"}]'] + (["--wheels"] if roues else []) + \
        (["--hermeto-proxies"] if proxies else [])
    if entree is not None:
        cmd = [HERMETO, "fetch-deps", json.dumps({"packages": entree if isinstance(entree, list) else [entree]}), "--source", src,
               "--output", out]
    if strace:
        cmd = ["strace", "-f", "-qq", "-e", "trace=execve", "-o", os.path.join(d, "strace")] + cmd
    t = time.monotonic()
    p = subprocess.run(cmd, env=env, capture_output=True, text=True, stdin=subprocess.DEVNULL)
    log = p.stdout + p.stderr
    open(os.path.join(d, "log"), "w").write(log)
    cj = os.path.join(out, "closure.json")
    c = json.load(open(cj)) if os.path.exists(cj) else {"files": [], "refused": []}
    pip = [f for f in c["files"] if f["path"].startswith("pip/")]
    return {"code": p.returncode, "s": time.monotonic() - t, "log": log, "c": c, "out": out, "d": d,
            "roues": sum(1 for f in pip if f["path"].endswith(".whl")), "sdists": sum(1 for f in pip if not f["path"].endswith(".whl")),
            "refus": c["refused"]}


def raisons(x, n=2):
    r = collections.Counter(re.sub(r"[0-9a-f]{16,}", "<hex>", y["reason"])[:150] for y in x["refus"])
    return "; ".join(f"{k} ×{v}" for k, v in r.most_common(n)) or "aucune"


def resume(x, j=None):
    s = f"code {x['code']} en {x['s']:.0f} s ; roues {x['roues']} ; sdists {x['sdists']} ; refus {len(x['refus'])} ({net(raisons(x))})"
    if j:
        s += f" ; journal {dict(sorted(journal(j).items()))}"
    return s


def canaris(x, valeurs):
    n = 0
    for v in valeurs:
        n += x["log"].count(v)
        for r, _, fs in os.walk(x["d"]):
            for f in fs:
                if f in ("journal-18443", "journal-18444") or r.endswith("maison") or "/maison/" in r:
                    continue
                try:
                    n += open(os.path.join(r, f), "rb").read().count(v.encode())
                except OSError:
                    pass
    return n


def arret(m):
    for x in m:
        if x:
            x.terminate()
            x.wait()


print(f"début {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())} ; binaire {sha(closure)[:16]}", flush=True)
tls()
entiere = copie_entiere()
exige = os.path.join(W, "exige")
os.umask(0o077)
open(exige, "w").write("Basic " + b64(LOGIN, MDP))
os.umask(0o022)
lignes_rfc = ("rfc8785==0.1.4 \\\n    --hash=sha256:520d690b448ecf0703691c76e1a34a24ddcd4fc5bc41d589cb7c58ec651bcd48 \\\n"
              "    --hash=sha256:e545841329fe0eee4f6a3b44e7034343100c12b4ec566dc06ca9735681deb4da\n")
src_petite = source("petite", lignes_rfc)
petite = copie_petite("copie-petite")
src_entiere = os.path.join(CAS, "src")
mise_avant = os.path.join(W, "repere")
open(mise_avant, "w").close()

# PW0 à PW2 : interpréteur
for ident, k in (("PW0", {"path": f"{HOME}/.local/share/mise/shims:/usr/bin:/bin"}), ("PW1", {"extra": {"CLOSURE_PYTHON": "python3"}}),
                 ("PW2", {"extra": {"CLOSURE_PYTHON": "/usr/bin/python3"}})):
    m, j = mandataire(ident, petite, PORT, ["--exige-auth", exige])
    try:
        x = lance(ident, src_petite, **k)
    finally:
        arret([m])
    print(f"{ident} : {resume(x, j)}", flush=True)

# PW3 : demande entière, identifiants justes
m, j = mandataire("PW3", entiere, PORT, ["--exige-auth", exige])
try:
    x = lance("PW3", src_entiere)
finally:
    arret([m])
eg = "non comparé"
if ESSAI:
    a = {f: sha(os.path.join(ESSAI, "deps/pip", f)) for f in os.listdir(os.path.join(ESSAI, "deps/pip"))}
    b = {f: sha(os.path.join(x["out"], "deps/pip", f)) for f in os.listdir(os.path.join(x["out"], "deps/pip"))} if os.path.isdir(
        os.path.join(x["out"], "deps/pip")) else {}
    eg = f"{a == b} ({len(b)} fichiers)"
urls = collections.Counter(("préfixe des fichiers du mandataire" if f["url"].startswith(f"https://localhost:{PORT}/repository/pypi-proxy/packages/")
                            else f["url"].split("/")[2]) for f in x["c"]["files"] if f["path"].endswith(".whl"))
print(f"PW3 : {resume(x, j)} ; deps/pip égal à la référence : {eg} ; URL des roues : {dict(urls)}", flush=True)
pw3, pw3_j = x, journal(j)

# PW4a : identifiants faux partout ; PW4b : fichiers pypi refusés en 401
m, j = mandataire("PW4a", entiere, PORT, ["--exige-auth", exige])
try:
    x = lance("PW4a", src_entiere, mdp=FAUX, strace=True)
finally:
    arret([m])
ok, _ = strace_compte(os.path.join(x["d"], "strace"))
print(f"PW4a : {resume(x, j)} ; lancements de python3 : {ok.get('python3', 0)} ; {net(x['log'].strip().splitlines()[-1][:200]) if x['log'].strip() else ''}",
      flush=True)
m, j = mandataire("PW4b", entiere, PORT, ["--exige-auth", exige, "--non-autorise", "/pypi-proxy/packages/"])
try:
    x = lance("PW4b", src_entiere)
finally:
    arret([m])
print(f"PW4b : {resume(x, j)}", flush=True)

# PW5 : mot de passe limite ; PW6 : retour à la ligne
ex5 = os.path.join(W, "exige-limite")
open(ex5, "w").write("Basic " + b64(LOGIN, LIMITE))
m, j = mandataire("PW5", petite, PORT, ["--exige-auth", ex5])
try:
    x = lance("PW5", src_petite, mdp=LIMITE)
finally:
    arret([m])
print(f"PW5 : {resume(x, j)}", flush=True)
m, j = mandataire("PW6", petite, PORT, ["--exige-auth", exige])
try:
    x = lance("PW6", src_petite, mdp=NL)
finally:
    arret([m])
print(f"PW6 : {resume(x, j)} ; occurrences de la valeur (« canari-nl », « suite-9e1d ») : {canaris(x, ['canari-nl', 'suite-9e1d'])}",
      flush=True)

# PW7 : index au filename menteur (une roue annoncée, URL et sha256 du sdist canari à backend interne)
can = os.path.join(W, "canaris")
os.makedirs(can)
idx7 = os.path.join(W, "pw7-gen")
subprocess.run([sys.executable, "-I", "-B", os.path.join(BANC, "pip_canaris.py"), idx7, os.path.join(W, "pw7-verrous"), can],
               check=True, stdout=subprocess.DEVNULL)
be = os.path.join(idx7, "canari_backend-1.0.tar.gz")
hb = sha(be)


def menteur(d):
    os.makedirs(os.path.join(d, "pypi-proxy/simple/canari-backend"))
    os.makedirs(os.path.join(d, "pypi-proxy/packages/canari-backend/1.0"))
    json.dump({"meta": {"api-version": "1.1"}, "name": "canari-backend", "versions": ["1.0"], "files": [
        {"filename": "canari_backend-1.0-py3-none-any.whl", "url": "../../packages/canari-backend/1.0/canari_backend-1.0.tar.gz",
         "hashes": {"sha256": hb}}]}, open(os.path.join(d, "pypi-proxy/simple/canari-backend/.corps"), "w"))
    shutil.copyfile(os.path.join(d, "pypi-proxy/simple/rfc8785/.meta"), os.path.join(d, "pypi-proxy/simple/canari-backend/.meta"))
    shutil.copyfile(be, os.path.join(d, "pypi-proxy/packages/canari-backend/1.0/canari_backend-1.0.tar.gz.corps"))


avant7 = sorted(os.listdir(can))
c7 = copie_petite("copie-pw7", menteur)
m, j = mandataire("PW7", c7, PORT, ["--exige-auth", exige])
try:
    x = lance("PW7", source("pw7", f"canari-backend==1.0 --hash=sha256:{hb}\n"))
finally:
    arret([m])
ecrit = sorted(f["path"] for f in x["c"]["files"])
print(f"PW7 : {resume(x, j)} ; écrits {ecrit} ; canaris écrits : {sorted(set(os.listdir(can)) - set(avant7)) or 'aucun'}", flush=True)


# PW8 : lien d'index portant « %0A »
def saut(d):
    p = os.path.join(d, "pypi-proxy/simple/rfc8785/.corps")
    i = json.load(open(p))
    for f in i["files"]:
        if f["filename"] == RFC:
            f["url"] = f["url"] + "%0A--pre%20x.whl"
    json.dump(i, open(p, "w"))


c8 = copie_petite("copie-pw8", saut)
m, j = mandataire("PW8", c8, PORT, ["--exige-auth", exige])
try:
    x = lance("PW8", src_petite)
finally:
    arret([m])
print(f"PW8 : {resume(x, j)}", flush=True)

# PW9 : mandataire pip par une adresse IP
m, j = mandataire("PW9", petite, PORT, ["--exige-auth", exige])
try:
    x = lance("PW9", src_petite, pip_url=f"https://127.0.0.1:{PORT}/repository/pypi-proxy/simple/")
finally:
    arret([m])
print(f"PW9 : {resume(x, j)}", flush=True)

# PW10 : une roue altérée, demande entière, sous identifiants
m, j = mandataire("PW10", entiere, PORT, ["--exige-auth", exige, "--altere", RFC])
try:
    x = lance("PW10", src_entiere)
finally:
    arret([m])
print(f"PW10 : {resume(x, j)} ; refus de {RFC} : {net(next((y['reason'][:160] for y in x['refus'] if 'rfc8785' in y['purl']), 'aucun'))}",
      flush=True)

# PW11 : faux python3 qui écrit une roue altérée
fb = os.path.join(W, "faux-python", "bin")
os.makedirs(fb)
open(os.path.join(fb, "python3"), "w").write(
    "#!/bin/sh\nfor a; do case $a in --version) echo 'pip 26.0.1 from /faux/pip (python 3.13)'; exit 0;; esac; done\n"
    "out=; req=; prev=\nfor a; do [ \"$prev\" = -d ] && out=$a; [ \"$prev\" = -r ] && req=$a; prev=$a; done\n"
    # commandes internes du shell seules : le PATH de pip ne tient que le lien python3 (passage 2 : « sed: not found »)
    "read -r l < \"$req\"; u=${l#*@ }; u=${u%% *}; n=${u##*/}\nprintf 'roue faussee' > \"$out/$n\"\n")
os.chmod(os.path.join(fb, "python3"), 0o755)
m, j = mandataire("PW11", petite, PORT, ["--exige-auth", exige])
try:
    x = lance("PW11", src_petite, extra={"CLOSURE_PYTHON": os.path.join(fb, "python3")})
finally:
    arret([m])
print(f"PW11 : {resume(x, j)}", flush=True)

# PW12 : canaris de l'appelant
h12 = os.path.join(W, "PW12", "maison")
os.makedirs(os.path.join(h12, ".config/pip"))
open(os.path.join(h12, ".config/pip/pip.conf"), "w").write("[global]\nrequire-virtualenv = true\nindex-url = https://127.0.0.1:9/simple/\n")
os.umask(0o077)
open(os.path.join(h12, ".netrc"), "w").write(f"machine localhost\nlogin {LOGIN}\npassword {FAUX}\n")
os.umask(0o022)
kr, ckr = os.path.join(W, "keyring-bin"), os.path.join(W, "canaris-keyring")
os.makedirs(kr)
os.makedirs(ckr)
open(os.path.join(kr, "keyring"), "w").write(f'#!/bin/sh\necho "$@" > {ckr}/keyring-$$\nexit 1\n')
os.chmod(os.path.join(kr, "keyring"), 0o755)
m, j = mandataire("PW12", petite, PORT, ["--exige-auth", exige])
try:
    x = lance("PW12", src_petite, path=f"{kr}:{PYDIR}:/usr/bin:/bin", strace=True, maison=h12,
              extra={"PIP_INDEX_URL": "https://127.0.0.1:9/simple/", "PIP_REQUIRE_VIRTUALENV": "1"})
finally:
    arret([m])
ok, ko = strace_compte(os.path.join(x["d"], "strace"))
print(f"PW12 : {resume(x, j)} ; canaris keyring : {len(os.listdir(ckr))} ; lancés {dict(ok)} ; tentatives échouées {dict(ko)}", flush=True)

# PW13 : redirection vers un autre nom de la boucle locale
ex13 = os.path.join(W, "note-auth")
open(ex13, "w").write("Basic " + b64(LOGIN, MDP))
m, j = mandataire("PW13", petite, PORT, ["--exige-auth", exige, "--redirige-vers", f"https://{NOM}:18444", RFC])
m2, j2 = mandataire("PW13", petite, 18444, ["--note-auth", ex13], hote="127.0.1.1")
try:
    x = lance("PW13", src_petite)
finally:
    arret([m, m2])
print(f"PW13 : {resume(x, j)} ; second mandataire ({'<nom>'}:18444) : {dict(sorted(journal(j2).items())) or 'aucune demande'}", flush=True)

# PW14 : roue en entrée url sur un hôte hors de la liste revue (sans mandataire)
x = lance("PW14", source("pw14", f"rfc8785 @ https://localhost:{PORT}/repository/pypi-proxy/packages/rfc8785/0.1.4/{RFC} "
                                 "--hash=sha256:520d690b448ecf0703691c76e1a34a24ddcd4fc5bc41d589cb7c58ec651bcd48\n"),
          proxies=False, strace=True)
ok, _ = strace_compte(os.path.join(x["d"], "strace"))
print(f"PW14 : {resume(x)} ; lancements de python3 : {ok.get('python3', 0)}", flush=True)

# PW15 : demande entière sans --wheels
m, j = mandataire("PW15", entiere, PORT, ["--exige-auth", exige])
try:
    x = lance("PW15", src_entiere, roues=False, strace=True)
finally:
    arret([m])
ok, _ = strace_compte(os.path.join(x["d"], "strace"))
print(f"PW15 : {resume(x, j)} ; lancements de python3 : {ok.get('python3', 0)}", flush=True)


# PW16 à PW26 : la façade (closure appelé hermeto) avec des roues (cadrage-pip-binaire.md, « Façade avec des roues »)
def fichiers_pip(out):
    d = os.path.join(out, "deps/pip")
    return {f: sha(os.path.join(d, f)) for f in os.listdir(d)} if os.path.isdir(d) else {}


def facade(x):
    b = os.path.join(x["out"], "bom.json")
    marques = "-"
    if os.path.exists(b):
        marques = sum(1 for c in json.load(open(b)).get("components", [])
                      if any(p.get("name") == "hermeto:pip:package:binary" for p in c.get("properties", [])))
    netrc = [os.path.relpath(os.path.join(r, f), x["out"]) for r, _, fs in os.walk(x["out"]) for f in fs if "netrc" in f]
    return (f"bom.json {'présent' if os.path.exists(b) else 'absent'} ; composants marqués hermeto:pip:package:binary : {marques} ; "
            f"canaris (login, mot de passe, base64) : {canaris(x, [LOGIN, MDP, b64(LOGIN, MDP)])} ; netrc sous la sortie : {netrc or 'aucun'}")


ref = fichiers_pip(pw3["out"])
src_deux = os.path.join(W, "src-deux")
for d in ("a", "b"):
    os.makedirs(os.path.join(src_deux, d))
    open(os.path.join(src_deux, d, "requirements.txt"), "w").write(lignes_rfc)
for ident, e, st in (("PW16", {"type": "pip", "path": "install", "allow_binary": True}, True),
                     ("PW17", {"type": "pip", "path": "install", "binary": {}}, False),
                     ("PW18", {"type": "pip", "path": "install", "binary": {"packages": "rfc8785"}}, False),
                     ("PW19", {"type": "pip", "path": "install"}, True)):
    m, j = mandataire(ident, entiere, PORT, ["--exige-auth", exige])
    try:
        x = lance(ident, src_entiere, entree=e, strace=st)
    finally:
        arret([m])
    s = f"{ident} : {resume(x, j)} ; deps/pip égal à PW3 : {fichiers_pip(x['out']) == ref} ; journal égal à PW3 : {journal(j) == pw3_j}"
    if st:
        ok, _ = strace_compte(os.path.join(x["d"], "strace"))
        s += f" ; lancements de python3 : {ok.get('python3', 0)}"
    print(f"{s} ; {facade(x)}", flush=True)

for ident, e, k in (("PW20", {"type": "pip", "path": "install", "binary": {"x": 1}}, {}),
                    ("PW21", {"type": "pip", "path": "install", "allow_binary": "true"}, {}),
                    ("PW22", {"type": "pip", "path": "install", "allow_binary": True}, {"extra": {"CLOSURE_PYTHON": os.path.join(fb, "python3")}}),
                    # décision « Refuser » (cadrage-pip-binaire.md, « Conception ») : PW23 à PW26
                    ("PW23", {"type": "pip", "path": "install", "binary": {"arch": ":all:", "os": ":all:", "py_impl": ":all:"}}, {}),
                    ("PW24", {"type": "pip", "path": "install", "allow_binary": True, "binary": {}}, {}),
                    ("PW25", [{"type": "pip", "path": "a", "allow_binary": True}, {"type": "pip", "path": "b"}], {"src": src_deux}),
                    ("PW26", {"type": "pip", "path": "install", "allow_binary": "x"}, {})):
    m, j = mandataire(ident, petite, PORT, ["--exige-auth", exige])
    try:
        x = lance(ident, k.pop("src", src_petite), entree=e, **k)
    finally:
        arret([m])
    erreur = [l for l in x["log"].splitlines() if "ERROR" in l or "Error" in l][:1]
    print(f"{ident} : {resume(x, j)} ; {facade(x)} ; première erreur : {net(erreur[0][:200]) if erreur else 'aucune'}", flush=True)

# PH1 à PH5 : le filtre de roues et le modèle d entrée de Hermeto 0.64.0, exécutés par son interpréteur (pip_filtre_hermeto.py)
hpy = os.path.join(HOME, ".cache/supply-chain-poc/outils/hermeto/bin/python")
if os.path.exists(hpy):
    p = subprocess.run([hpy, "-I", "-B", os.path.join(BANC, "pip_filtre_hermeto.py"), os.path.join(CAS, "nous-roues/deps/pip")],
                       capture_output=True, text=True, stdin=subprocess.DEVNULL)
    print(net((p.stdout + p.stderr).strip()), flush=True)
else:
    print("PH : interpréteur de Hermeto absent (N)", flush=True)

n = subprocess.run(["find", os.path.join(MI, "python/3.13.12"), "-newer", mise_avant], capture_output=True, text=True).stdout.split()
print(f"dossier de Python de mise : {len(n)} entrée(s) modifiée(s) depuis le début", flush=True)
print(f"fin {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}", flush=True)
