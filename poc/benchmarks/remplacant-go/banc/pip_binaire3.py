"""Phase 3a du chapitre pip (cadrage-pip-binaire.md, section 5, prédictions PI-12 à PI-19 commitées avant ce script), hors
ligne : tout le script se relance lui-même sous unshare -rn (boucle locale levée), puis sert une copie construite du mandataire
(captures pypi du vrai Nexus contrôlées par banc/nexus-captures.sha256, plus les 330 roues de nous-roues posées aux chemins des
index capturés, par liens physiques) par mandataire_banc.py en mode « copie », TLS de ac_banc.sh, --exige-auth aux canaris.

Usage : python3 -I -B pip_binaire3.py <dossier de travail neuf>
"""
import base64
import hashlib
import json
import os
import posixpath
import re
import shutil
import subprocess
import sys
import time
import zipfile

BANC = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, BANC)
from pip_binaire2 import CAS, HOME, MISE, PY, court, etiquettes, exigences, sha  # noqa: E402

PYD = "/usr/bin/python3"
CAPTURES = os.path.join(HOME, ".cache/supply-chain-argo-l3/remplacant-go/nexus/captures")
PORT = 18443
BASE = f"https://localhost:{PORT}/repository/pypi-proxy"
LOGIN, MDP, FAUX = "canari-login-7f3a", "canari-mdp-91bd", "canari-faux-2c5e"
B64J = base64.b64encode(f"{LOGIN}:{MDP}".encode()).decode()
B64F = base64.b64encode(f"{LOGIN}:{FAUX}".encode()).decode()
OPTS = ["--disable-pip-version-check", "--no-input", "--keyring-provider", "disabled"]


def norm(n):
    return re.sub(r"[-_.]+", "-", n).lower()


def programmes(trace):
    pend, ok = {}, {}
    for ligne in open(trace):
        m = re.match(r"(\d+)\s+(.*)", ligne)
        pid, reste = (m.group(1), m.group(2)) if m else ("", ligne)
        reste = reste.rstrip()
        if reste.startswith('execve("'):
            p = court(reste[8:reste.index('"', 8)])
            if "unfinished" in reste:
                pend[pid] = p
            elif reste.endswith("= 0"):
                ok[p] = ok.get(p, 0) + 1
        elif "execve resumed>" in reste and reste.endswith("= 0") and pid in pend:
            p = pend.pop(pid)
            ok[p] = ok.get(p, 0) + 1
    return ok


class Banc:
    def __init__(self, w):
        self.w = w
        self.journal = os.path.join(w, "journal")
        self.pos = 0

    def demandes(self):
        if not os.path.exists(self.journal):
            return []
        with open(self.journal) as j:
            j.seek(self.pos)
            t = j.read()
            self.pos = j.tell()
        return [l for l in t.splitlines() if l]

    def lance(self, ident, verrou, args, py=PY, path=None, ssl=True, netrc="juste", retire=(), sup_env=()):
        """Une invocation de pip download ; rend un dict de relevés."""
        d = os.path.join(self.w, "cas", ident)
        for s in ("maison", "tmp", "out"):
            os.makedirs(os.path.join(d, s))
        v = os.path.join(d, "verrou.txt")
        with open(os.open(v, os.O_WRONLY | os.O_CREAT, 0o600), "w") as f:
            f.write(verrou + "\n")
        env = [f"HOME={d}/maison", f"TMPDIR={d}/tmp", f"PATH={path or os.path.dirname(py)}", "PIP_CONFIG_FILE=/dev/null"]
        if ssl:
            env.append(f"SSL_CERT_FILE={self.w}/tls/ac.pem")
        if netrc:
            env.append(f"NETRC={self.w}/netrc-{netrc}")
        env += list(sup_env)
        opts, i = [], 0
        while i < len(OPTS):
            n = 2 if OPTS[i] == "--keyring-provider" else 1
            if OPTS[i] not in retire:
                opts += OPTS[i:i + n]
            i += n
        cmd = ["strace", "-f", "-qq", "-e", "trace=execve", "-o", f"{d}/strace", "env", "-i", *env,
               py, "-I", "-B", "-m", "pip", "--isolated", "download", "--no-deps", "--require-hashes", "--only-binary=:all:",
               "--no-cache-dir", *opts, "--retries", "0", "--timeout", "30", "-d", f"{d}/out", "-r", v, *args]
        self.demandes()
        s = time.monotonic()
        try:
            r = subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=open(f"{d}/log", "w"), stderr=subprocess.STDOUT,
                               timeout=300).returncode
        except subprocess.TimeoutExpired:
            r = "délai"
        duree = time.monotonic() - s
        log = open(f"{d}/log", errors="replace").read()
        nm = sum(len(fs) for _, _, fs in os.walk(f"{d}/maison"))
        err = next((l.strip() for l in log.splitlines() if "ERROR" in l or "Error" in l), "")
        return {"code": r, "sortie": sorted(os.listdir(f"{d}/out")), "duree": duree, "progs": programmes(f"{d}/strace"),
                "maison": nm, "demandes": self.demandes(), "log": log, "err": court(err)[:220], "dir": d}


def resume(x):
    progs = " ".join(f"{p}×{n}" for p, n in sorted(x["progs"].items()))
    dem = " ".join(sorted(x["demandes"])) or "aucune"
    return (f"code {x['code']} ; sortie {x['sortie'] or 'vide'} ; {x['duree']:.2f} s ; programmes : {progs} ; "
            f"HOME : {x['maison']} fichier(s) ; demandes : {dem}" + (f"\n    {x['err']}" if x["err"] else ""))


def roue_rp(index, canaris):
    """Roue canari py3-none-any à Requires-Python: <3.13 (PI-13)."""
    di = "canari_rp-1.0.dist-info"
    f = {"canari_rp/__init__.py": f"import os\nopen(os.path.join({canaris!r}, 'rp-import-' + str(os.getpid())), 'w').close()\n",
         f"{di}/METADATA": "Metadata-Version: 2.1\nName: canari-rp\nVersion: 1.0\nRequires-Python: <3.13\n",
         f"{di}/WHEEL": "Wheel-Version: 1.0\nGenerator: banc\nRoot-Is-Purelib: true\nTag: py3-none-any\n"}
    rec = []
    for n in sorted(f):
        h = hashlib.sha256(f[n].encode()).digest()
        rec.append(f"{n},sha256={base64.urlsafe_b64encode(h).rstrip(b'=').decode()},{len(f[n].encode())}")
    f[f"{di}/RECORD"] = "\n".join(rec + [f"{di}/RECORD,,"]) + "\n"
    p = os.path.join(index, "canari_rp-1.0-py3-none-any.whl")
    with zipfile.ZipFile(p, "w", zipfile.ZIP_DEFLATED) as z:
        for n in sorted(f):
            zi = zipfile.ZipInfo(n, date_time=(2023, 11, 14, 22, 13, 20))
            zi.external_attr = 0o644 << 16
            z.writestr(zi, f[n])
    return p


def copie_mandataire(w):
    """Copie construite : captures pypi contrôlées, puis les 330 roues aux chemins des index capturés. Rend {roue: (url, sha)}."""
    src = os.path.join(CAPTURES, "pypi-proxy")
    dst = os.path.join(w, "copie", "pypi-proxy")
    shutil.copytree(src, dst)
    attendu = {}
    for l in open(os.path.join(BANC, "nexus-captures.sha256")):
        h, p = l.split(None, 1)
        if p.strip().startswith("./pypi-proxy/"):
            attendu[p.strip()[len("./pypi-proxy/"):]] = h
    vus = {}
    for racine, _, fs in os.walk(dst):
        for x in fs:
            q = os.path.join(racine, x)
            vus[os.path.relpath(q, dst)] = sha(q)
    if vus != attendu:
        sys.exit(f"ARRÊT : captures pypi différentes des sommes ({len(vus)} fichiers, {len(attendu)} sommes)")
    print(f"captures pypi : {len(vus)} fichiers, égaux aux {len(attendu)} lignes de nexus-captures.sha256", flush=True)
    roues_dir = os.path.join(CAS, "nous-roues/deps/pip")
    roues = sorted(f for f in os.listdir(roues_dir) if f.endswith(".whl"))
    index = {}
    for r in roues:
        n = norm(r.split("-")[0])
        if n not in index:
            index[n] = {f["filename"]: f for f in json.load(open(os.path.join(dst, "simple", n, ".corps")))["files"]}
    urls = {}
    for r in roues:
        e = index[norm(r.split("-")[0])][r]
        h = sha(os.path.join(roues_dir, r))
        if e["hashes"]["sha256"] != h:
            sys.exit(f"ARRÊT : empreinte de {r} différente de l'index capturé")
        chemin = posixpath.normpath(posixpath.join(f"/repository/pypi-proxy/simple/{norm(r.split('-')[0])}/", e["url"]))
        if not chemin.startswith("/repository/pypi-proxy/packages/"):
            sys.exit(f"ARRÊT : lien de {r} hors du préfixe : {chemin}")
        local = os.path.join(w, "copie", "pypi-proxy", chemin[len("/repository/pypi-proxy/"):]) + ".corps"
        os.makedirs(os.path.dirname(local), exist_ok=True)
        os.link(os.path.join(roues_dir, r), local)
        urls[r] = (f"https://localhost:{PORT}{chemin}", h)
    print(f"roues posées : {len(urls)} (liens physiques vers nous-roues, empreintes égales aux index capturés)", flush=True)
    return urls


def dedans(w):
    debut_mur = time.time() - 1
    subprocess.run(["ip", "link", "set", "lo", "up"], check=True)
    b = Banc(w)
    subprocess.run(["bash", os.path.join(BANC, "ac_banc.sh"), os.path.join(w, "tls")], check=True)
    # passage 2 : truststore (pip 26, par défaut) refuse le TLS vers une adresse IP (passage 1, « check_hostname requires
    # server_hostname ») ; le certificat du mandataire est refait par la même autorité, avec DNS:localhost en plus
    t = os.path.join(w, "tls")
    open(os.path.join(t, "ext"), "w").write(
        "subjectAltName=DNS:localhost,IP:127.0.0.1\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\n"
        "extendedKeyUsage=serverAuth\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid\n")
    subprocess.run(["openssl", "x509", "-req", "-in", f"{t}/srv.csr", "-CA", f"{t}/ac.pem", "-CAkey", f"{t}/ac.key",
                    "-CAcreateserial", "-days", "2", "-extfile", f"{t}/ext", "-out", f"{t}/srv.pem"], check=True,
                   stderr=subprocess.DEVNULL)
    umask = os.umask(0o077)
    open(os.path.join(w, "exige"), "w").write(f"Basic {B64J}")
    open(os.path.join(w, "netrc-juste"), "w").write(f"machine localhost\nlogin {LOGIN}\npassword {MDP}\n")
    open(os.path.join(w, "netrc-faux"), "w").write(f"machine localhost\nlogin {LOGIN}\npassword {FAUX}\n")
    os.umask(umask)
    idx, ver, can = (os.path.join(w, x) for x in ("idx", "verrous", "canaris"))
    subprocess.run([sys.executable, "-I", "-B", os.path.join(BANC, "pip_canaris.py"), idx, ver, can], check=True,
                   stdout=subprocess.DEVNULL)
    urls = copie_mandataire(w)
    ex = exigences(os.path.join(CAS, "src/install/requirements.txt"))
    roues = sorted(urls)
    taille = {r: os.path.getsize(os.path.join(CAS, "nous-roues/deps/pip", r)) for r in roues}
    petites = {}
    for r in roues:
        n = norm(r.split("-")[0])
        if n not in petites or taille[r] < taille[petites[n]]:
            petites[n] = r
    petites = sorted(petites.values())
    une = min(roues, key=lambda r: taille[r])
    print(f"exigences : {len(ex)} ; roues : {len(roues)} ; plus petites par exigence : {len(petites)} ; roue des témoins : {une}",
          flush=True)

    def va(r):
        nom, args = etiquettes(r)
        return ex[nom], ["--index-url", f"{BASE}/simple/", "--ignore-requires-python", *args]

    def vb(r):
        nom, args = etiquettes(r)
        return f"{nom} @ {urls[r][0]} --hash=sha256:{urls[r][1]}", ["--no-index", "--ignore-requires-python", *args]

    def canaris_ecrits():
        n = sorted(os.listdir(can))
        for x in n:
            os.remove(os.path.join(can, x))
        return n

    # PI-12 : sdist en référence directe sous --only-binary=:all:
    be = os.path.join(idx, "canari_backend-1.0.tar.gz")
    canaris_ecrits()
    x = b.lance("PI-12", f"canari-backend @ file://{be} --hash=sha256:{sha(be)}", ["--no-index"], ssl=False, netrc=None)
    print(f"PI-12 : {resume(x)} ; canaris : {canaris_ecrits() or 'aucun'}", flush=True)

    # PI-13 : Requires-Python
    irp = os.path.join(w, "idx-rp")
    os.makedirs(irp)
    rp = roue_rp(irp, can)
    for ident, extra in (("PI-13a", ["--python-version", "3.13"]), ("PI-13b", ["--python-version", "3.13", "--ignore-requires-python"]),
                         ("PI-13c", ["--python-version", "3.12"])):
        x = b.lance(ident, f"canari-rp==1.0 --hash=sha256:{sha(rp)}",
                    ["--no-index", "--find-links", irp, "--implementation", "cp", "--abi", "none", "--platform", "any", *extra],
                    ssl=False, netrc=None)
        print(f"{ident} : {resume(x)} ; canaris : {canaris_ecrits() or 'aucun'}", flush=True)

    # mandataire de banc, copie construite
    m = subprocess.Popen([sys.executable, "-I", "-B", os.path.join(BANC, "mandataire_banc.py"), str(PORT), os.path.join(w, "copie"),
                          b.journal, os.path.join(w, "tls/srv.pem"), os.path.join(w, "tls/srv.key"), "copie",
                          "--exige-auth", os.path.join(w, "exige")], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if m.stdout.readline().strip() != "prêt":
        sys.exit("ARRÊT : mandataire non prêt")
    try:
        # PI-15 : vérification de version
        v, a = va(une)
        print(f"PI-15a : {resume(b.lance('PI-15a', v, a, retire=('--disable-pip-version-check',)))}", flush=True)
        v, a = vb(une)
        print(f"PI-15b : {resume(b.lance('PI-15b', v, a, retire=('--disable-pip-version-check',)))}", flush=True)

        # PI-16 : keyring canari
        kr = os.path.join(w, "keyring-bin")
        os.makedirs(kr)
        ckr = os.path.join(w, "canaris-keyring")
        os.makedirs(ckr)
        with open(os.path.join(kr, "keyring"), "w") as f:
            f.write(f'#!/bin/sh\necho "$@" > {ckr}/keyring-$$\nexit 1\n')
        os.chmod(os.path.join(kr, "keyring"), 0o755)
        nom, args = etiquettes(une)
        for ident, retire in (("PI-16a", ("--no-input", "--keyring-provider")), ("PI-16b", ("--keyring-provider",)),
                              ("PI-16c", ("--no-input",))):
            x = b.lance(ident, ex[nom], ["--index-url", f"https://{LOGIN}@localhost:{PORT}/repository/pypi-proxy/simple/",
                                         "--ignore-requires-python", *args],
                        path=f"{os.path.dirname(PY)}:{kr}", netrc=None, retire=retire)
            ecrits = sorted(os.listdir(ckr))
            args_kr = sorted({open(os.path.join(ckr, e)).read().strip() for e in ecrits})
            for e in ecrits:
                os.remove(os.path.join(ckr, e))
            print(f"{ident} : {resume(x)} ; canaris keyring : {len(ecrits)} {args_kr}", flush=True)

        # PI-17 : écho des identifiants
        marques = ["Basic ", LOGIN, MDP, FAUX, B64J, B64F, B64J[:4], B64F[:4]]

        def echo(x):
            t = x["log"]
            n = {mq: t.count(mq) for mq in marques}
            n["authoriz (casse ignorée)"] = t.lower().count("authoriz")
            return " ".join(f"{k}:{c}" for k, c in n.items())
        v, a = va(une)
        x = b.lance("PI-17a", v, ["-v", *a], netrc="faux")
        print(f"PI-17a : {resume(x)} ; occurrences : {echo(x)}", flush=True)
        v, a = va(une)
        a = [y for y in a]
        i = a.index("--index-url")
        del a[i:i + 2]
        x = b.lance("PI-17b", f"--index-url https://{LOGIN}:{FAUX}@localhost:{PORT}/repository/pypi-proxy/simple/\n{v}",
                    ["-v", *a], netrc=None)
        print(f"PI-17b : {resume(x)} ; occurrences : {echo(x)}", flush=True)
        v, a = vb(une)
        x = b.lance("PI-17c", v, ["-v", *a], netrc="faux")
        print(f"PI-17c : {resume(x)} ; occurrences : {echo(x)}", flush=True)

        # PI-18 : TLS
        v, a = vb(une)
        print(f"PI-18a : {resume(b.lance('PI-18a', v, a, ssl=False))}", flush=True)
        print(f"PI-18b : {resume(b.lance('PI-18b', v, ['--cert', os.path.join(w, 'tls/ac.pem'), *a], ssl=False))}", flush=True)

        # PI-19 : pip de Debian, lien seul dans le PATH
        bind = os.path.join(w, "debian-bin")
        os.makedirs(bind)
        os.symlink(PYD, os.path.join(bind, "python3"))
        ok, progs, nm, dem, echecs = 0, {}, 0, {}, []
        for r in petites:
            v, a = vb(r)
            x = b.lance(f"PI-19-{r}", v, a, py=os.path.join(bind, "python3"), path=bind)
            if x["code"] == 0 and x["sortie"] == [r] and sha(os.path.join(x["dir"], "out", r)) == urls[r][1]:
                ok += 1
            else:
                echecs.append(f"{r} : {x['code']} {x['sortie']} {x['err']}")
            for p, n in x["progs"].items():
                progs[p] = progs.get(p, 0) + n
            nm += x["maison"]
            for d in x["demandes"]:
                k = d.split(" ", 1)[0] + (" juste" if d.endswith(" juste") else " autre")
                dem[k] = dem.get(k, 0) + 1
        vers = subprocess.run([PYD, "-I", "-B", "-m", "pip", "--version"], capture_output=True, text=True).stdout.split()[:2]
        print(f"PI-19 ({' '.join(vers)}) : {ok} sur {len(petites)} justes ; programmes : "
              f"{' '.join(f'{p}×{n}' for p, n in sorted(progs.items()))} ; HOME : {nm} ; demandes : {dem}", flush=True)
        for e in echecs:
            print(f"    ÉCHEC {e}", flush=True)

        # PI-14 : les 330 roues, variantes a et b
        for nomv, fv in (("a", va), ("b", vb)):
            ok, durees, progs, nm, dem, echecs = 0, [], {}, 0, {}, []
            for i, r in enumerate(roues):
                v, a = fv(r)
                x = b.lance(f"PI-14{nomv}-{i:03d}", v, a)
                durees.append(x["duree"])
                if x["code"] == 0 and x["sortie"] == [r] and sha(os.path.join(x["dir"], "out", r)) == urls[r][1]:
                    ok += 1
                else:
                    echecs.append(f"{r} : {x['code']} {x['sortie']} {x['err']}")
                for p, n in x["progs"].items():
                    progs[p] = progs.get(p, 0) + n
                nm += x["maison"]
                for d in x["demandes"]:
                    code, chemin = d.split(" ")[:2]
                    genre = ("index" if chemin.startswith("/repository/pypi-proxy/simple/") else
                             "fichier" if chemin.startswith("/repository/pypi-proxy/packages/") else "autre")
                    auth = d.split(" ")[2] if len(d.split(" ")) > 2 else "-"
                    k = f"{code} {genre} {auth}"
                    dem[k] = dem.get(k, 0) + 1
                if i % 50 == 0 or i == len(roues) - 1:
                    print(f"  {nomv} : {i + 1} roues, {ok} justes", flush=True)
            durees.sort()
            print(f"PI-14{nomv} : {ok} sur {len(roues)} justes ; durée totale {sum(durees):.0f} s ; par invocation min "
                  f"{durees[0]:.2f} s, médiane {durees[len(durees) // 2]:.2f} s, max {durees[-1]:.2f} s ; programmes : "
                  f"{' '.join(f'{p}×{n}' for p, n in sorted(progs.items()))} ; HOME : {nm} ; demandes (code, genre, "
                  f"identifiants) : {dem}", flush=True)
            for e in echecs:
                print(f"    ÉCHEC {e}", flush=True)
    finally:
        m.terminate()
        m.wait()
    nh = 0
    for racine, ds, fs in os.walk(MISE):
        for y in ds + fs:
            try:
                if os.lstat(os.path.join(racine, y)).st_mtime >= debut_mur:
                    nh += 1
            except FileNotFoundError:
                pass
    print(f"dossier de Python de mise : {nh} entrée(s) modifiée(s) depuis le début", flush=True)


def main():
    w = sys.argv[1]
    if len(sys.argv) > 2 and sys.argv[2] == "--dedans":
        dedans(w)
        return
    if os.path.exists(w):
        sys.exit(f"ARRÊT : {w} existe déjà")
    os.makedirs(w)
    print(f"début {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}", flush=True)
    r = subprocess.run(["unshare", "-rn", sys.executable, "-I", "-B", os.path.abspath(__file__), w, "--dedans"]).returncode
    print(f"fin {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())} ; code {r}", flush=True)
    sys.exit(r)


if __name__ == "__main__":
    main()
