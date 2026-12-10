"""Phase 3c du chapitre pip (cadrage-pip-binaire.md, section 5, prédictions PI-21 à PI-27 commitées avant ce script).

Hors espace de noms : PI-26c (réseau ouvert, PyPI, --cert seul) et PI-27 (durées, chaque lancement sous unshare -rn comme en
phase 2). Puis le script se relance sous unshare -rn pour PI-21 à PI-26b et PI-27 (3') : copie du mandataire faite de captures
pypi contrôlées et d'une **copie** (pas un lien) de la roue des témoins ; un mandataire relancé par cas, avec ses options.

Usage : python3 -I -B pip_binaire3c.py <dossier de travail neuf>
"""
import os
import posixpath
import re
import shutil
import statistics
import subprocess
import sys
import time

BANC = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, BANC)
from pip_binaire2 import CAS, MISE, PY, etiquettes, exigences, sha  # noqa: E402
from pip_binaire3 import B64J, CAPTURES, LOGIN, MDP, Banc, norm, resume, roue_rp  # noqa: E402

UNE = "rfc8785-0.1.4-py3-none-any.whl"
OPTS3 = [["--disable-pip-version-check"], ["--no-input"], ["--keyring-provider", "disabled"], ["--retries", "0"],
         ["--timeout", "30"]]


def tls(w):
    subprocess.run(["bash", os.path.join(BANC, "ac_banc.sh"), os.path.join(w, "tls")], check=True)
    t = os.path.join(w, "tls")
    open(os.path.join(t, "ext"), "w").write(
        "subjectAltName=DNS:localhost,IP:127.0.0.1\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\n"
        "extendedKeyUsage=serverAuth\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid\n")
    subprocess.run(["openssl", "x509", "-req", "-in", f"{t}/srv.csr", "-CA", f"{t}/ac.pem", "-CAkey", f"{t}/ac.key",
                    "-CAcreateserial", "-days", "2", "-extfile", f"{t}/ext", "-out", f"{t}/srv.pem"], check=True,
                   stderr=subprocess.DEVNULL)


def duree(w, ident, opts, timeout, dedans_ns=False):
    """PI-27 : 10 lancements de pip sur canari-rp, médiane."""
    irp = os.path.join(w, "idx-rp")
    rp = os.path.join(irp, "canari_rp-1.0-py3-none-any.whl")
    ds = []
    for i in range(10):
        d = os.path.join(w, "pi27", ident, str(i))
        for s in ("maison", "tmp", "out"):
            os.makedirs(os.path.join(d, s))
        v = os.path.join(d, "verrou.txt")
        open(v, "w").write(f"canari-rp==1.0 --hash=sha256:{sha(rp)}\n")
        cmd = ([] if dedans_ns else ["unshare", "-rn"]) + [
            "strace", "-f", "-qq", "-e", "trace=execve", "-o", f"{d}/strace", "env", "-i", f"HOME={d}/maison", f"TMPDIR={d}/tmp",
            f"PATH={os.path.dirname(PY)}", "PIP_CONFIG_FILE=/dev/null", PY, "-I", "-B", "-m", "pip", "--isolated", "download",
            "--no-deps", "--require-hashes", "--no-index", "--find-links", irp, "--no-cache-dir", "--only-binary=:all:",
            "-d", f"{d}/out", "-r", v, "--python-version", "3.13", "--implementation", "cp", "--abi", "none", "--platform", "any",
            "--ignore-requires-python", *opts]
        s = time.monotonic()
        if timeout:
            r = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=300).returncode
        else:
            r = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode
        ds.append(time.monotonic() - s)
        if r != 0 or os.listdir(f"{d}/out") != ["canari_rp-1.0-py3-none-any.whl"]:
            print(f"    PI-27 {ident} lancement {i} : code {r}, sortie {os.listdir(f'{d}/out')}", flush=True)
    print(f"PI-27 {ident} : médiane {statistics.median(ds):.3f} s ; min {min(ds):.3f} s ; max {max(ds):.3f} s ; "
          f"valeurs {' '.join(f'{x:.3f}' for x in ds)}", flush=True)


def copie(w):
    src = os.path.join(CAPTURES, "pypi-proxy")
    dst = os.path.join(w, "copie", "pypi-proxy")
    shutil.copytree(src, dst)
    attendu = {}
    for l in open(os.path.join(BANC, "nexus-captures.sha256")):
        h, p = l.split(None, 1)
        if p.strip().startswith("./pypi-proxy/"):
            attendu[p.strip()[len("./pypi-proxy/"):]] = h
    vus = {os.path.relpath(os.path.join(r, x), dst): sha(os.path.join(r, x)) for r, _, fs in os.walk(dst) for x in fs}
    if vus != attendu:
        sys.exit("ARRÊT : captures pypi différentes des sommes")
    import json
    n = norm(UNE.split("-")[0])
    e = {f["filename"]: f for f in json.load(open(os.path.join(dst, "simple", n, ".corps")))["files"]}[UNE]
    src_roue = os.path.join(CAS, "nous-roues/deps/pip", UNE)
    h = sha(src_roue)
    if e["hashes"]["sha256"] != h:
        sys.exit("ARRÊT : empreinte différente de l'index capturé")
    chemin = posixpath.normpath(posixpath.join(f"/repository/pypi-proxy/simple/{n}/", e["url"]))
    local = os.path.join(w, "copie", "pypi-proxy", chemin[len("/repository/pypi-proxy/"):]) + ".corps"
    os.makedirs(os.path.dirname(local), exist_ok=True)
    shutil.copyfile(src_roue, local)
    print(f"copie : {len(vus)} fichiers de captures égaux aux sommes ; {UNE} copiée en {chemin}", flush=True)
    return chemin, h


def mandataire(w, nom, port, options):
    j = os.path.join(w, f"journal-{nom}-{port}")
    m = subprocess.Popen([sys.executable, "-I", "-B", os.path.join(BANC, "mandataire_banc.py"), str(port), os.path.join(w, "copie"),
                          j, os.path.join(w, "tls/srv.pem"), os.path.join(w, "tls/srv.key"), "copie",
                          "--exige-auth", os.path.join(w, "exige"), *options], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         text=True)
    if m.stdout.readline().strip() != "prêt":
        sys.exit(f"ARRÊT : mandataire {nom} non prêt")
    return m, j


def dedans(w):
    subprocess.run(["ip", "link", "set", "lo", "up"], check=True)
    os.umask(0o077)
    open(os.path.join(w, "exige"), "w").write(f"Basic {B64J}")
    open(os.path.join(w, "netrc-juste"), "w").write(f"machine localhost\nlogin {LOGIN}\npassword {MDP}\n")
    os.umask(0o022)
    chemin, h = copie(w)
    ex = exigences(os.path.join(CAS, "src/install/requirements.txt"))
    nom, tags = etiquettes(UNE)
    base = "https://localhost:18443/repository/pypi-proxy"
    va = (ex[nom], ["--index-url", f"{base}/simple/", "--ignore-requires-python", *tags])
    vb = (f"{nom} @ https://localhost:18443{chemin} --hash=sha256:{h}", ["--no-index", "--ignore-requires-python", *tags])
    b = Banc(w)

    def cas(ident, opts_m, variante, autres=None, **k):
        m, j = mandataire(w, ident, 18443, opts_m)
        m2 = j2 = None
        if autres:
            m2, j2 = mandataire(w, ident, 18444, [])
        try:
            b.journal, b.pos = j, 0
            x = b.lance(ident, variante[0], list(variante[1]), **k)
        finally:
            for mm in (m, m2):
                if mm:
                    mm.terminate()
                    mm.wait()
        sortie_juste = x["sortie"] == [UNE] and sha(os.path.join(x["dir"], "out", UNE)) == h
        d2 = open(j2).read().split("\n") if j2 and os.path.exists(j2) else []
        hashes = "HASHES" in x["log"]
        ignore = next((l.strip() for l in x["log"].splitlines() if "Ignoring" in l), "")
        print(f"{ident} : {resume(x)} ; roue juste : {sortie_juste} ; « DO NOT MATCH THE HASHES » : {hashes}"
              + (f" ; second mandataire (18444) : {' '.join(l for l in d2 if l) or 'aucune demande'}" if autres else "")
              + (f" ; {ignore}" if ignore else ""), flush=True)

    cas("PI-21a", ["--altere", UNE], va)
    cas("PI-21b", ["--altere", UNE], vb)
    cas("PI-22", ["--index-hors"], va)
    cas("PI-23a", ["--redirige", UNE], vb)
    cas("PI-23b", ["--redirige", UNE], va)
    cas("PI-24", ["--redirige-vers", "https://localhost:18444", UNE], vb, autres=True)
    v25 = re.sub(r"(rfc8785==0\.1\.4)", r'\1 ; sys_platform == "win32"', ex[nom], count=1)
    cas("PI-25", [], (v25, va[1]))
    vip = (f"{nom} @ https://127.0.0.1:18443{chemin} --hash=sha256:{h}", vb[1])
    cas("PI-26a", [], (vip[0], ["--cert", os.path.join(w, "tls/ac.pem"), *vip[1]]), ssl=False)
    cas("PI-26b", [], (vip[0], ["--cert", os.path.join(w, "tls/ac.pem"), "--use-deprecated=legacy-certs", *vip[1]]), ssl=False)
    duree(w, "3-dedans", [o for g in OPTS3 for o in g], timeout=False, dedans_ns=True)


def main():
    w = sys.argv[1]
    if len(sys.argv) > 2 and sys.argv[2] == "--dedans":
        dedans(w)
        return
    if os.path.exists(w):
        sys.exit(f"ARRÊT : {w} existe déjà")
    os.makedirs(w)
    debut_mur = time.time() - 1
    print(f"début {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}", flush=True)
    tls(w)
    irp = os.path.join(w, "idx-rp")
    os.makedirs(irp)
    os.makedirs(os.path.join(w, "canaris"))
    roue_rp(irp, os.path.join(w, "canaris"))
    # PI-26c : PyPI, --cert seul (réseau ouvert)
    ferm = open(os.path.join(CAS, "nous-roues/fermeture.json")).read()
    url = next(u for u in re.findall(r'https://files\.pythonhosted\.org/[^"]*\.whl', ferm) if u.endswith("/" + UNE))
    nom, tags = etiquettes(UNE)
    d = os.path.join(w, "PI-26c")
    for s in ("maison", "tmp", "out"):
        os.makedirs(os.path.join(d, s))
    open(f"{d}/verrou.txt", "w").write(f"{nom} @ {url} --hash=sha256:{sha(os.path.join(CAS, 'nous-roues/deps/pip', UNE))}\n")
    r = subprocess.run(["env", "-i", f"HOME={d}/maison", f"TMPDIR={d}/tmp", f"PATH={os.path.dirname(PY)}", "PIP_CONFIG_FILE=/dev/null",
                        PY, "-I", "-B", "-m", "pip", "--isolated", "download", "--no-deps", "--require-hashes", "--only-binary=:all:",
                        "--no-cache-dir", "--disable-pip-version-check", "--no-input", "--keyring-provider", "disabled",
                        "--retries", "0", "--timeout", "30", "--cert", os.path.join(w, "tls/ac.pem"), "--no-index",
                        "--ignore-requires-python", *tags, "-d", f"{d}/out", "-r", f"{d}/verrou.txt"],
                       stdin=subprocess.DEVNULL, stdout=open(f"{d}/log", "w"), stderr=subprocess.STDOUT, timeout=300).returncode
    err = next((l.strip() for l in open(f"{d}/log") if "ERROR" in l or "Error" in l), "")
    print(f"PI-26c : code {r} ; sortie {sorted(os.listdir(f'{d}/out')) or 'vide'}" + (f"\n    {err[:220]}" if err else ""), flush=True)
    # PI-27 : durées, hors de l'espace de noms du harnais, unshare -rn par lancement (comme en phase 2)
    duree(w, "1-phase2-sans-timeout", [], timeout=False)
    duree(w, "2-phase2-avec-timeout", [], timeout=True)
    duree(w, "3-options-phase3", [o for g in OPTS3 for o in g], timeout=False)
    for g in OPTS3:
        duree(w, "1+" + "=".join(g), g, timeout=False)
    r = subprocess.run(["unshare", "-rn", sys.executable, "-I", "-B", os.path.abspath(__file__), w, "--dedans"]).returncode
    nh = 0
    for racine, ds_, fs in os.walk(MISE):
        for y in ds_ + fs:
            try:
                if os.lstat(os.path.join(racine, y)).st_mtime >= debut_mur:
                    nh += 1
            except FileNotFoundError:
                pass
    print(f"dossier de Python de mise : {nh} entrée(s) modifiée(s) depuis le début", flush=True)
    print(f"fin {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())} ; code {r}", flush=True)
    sys.exit(r)


if __name__ == "__main__":
    main()
