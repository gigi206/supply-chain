"""Phase 3b du chapitre pip (cadrage-pip-binaire.md, section 5, prédictions PI-20a à PI-20f commitées avant ce script), réseau
ouvert, vrai PyPI : la plus petite roue de chaque exigence de pip-sigstore (26), variante a (exigence réelle, étiquettes forcées,
--index-url https://pypi.org/simple/) et variante b (référence directe à l'URL files.pythonhosted.org lue dans
nous-roues/fermeture.json, --no-index) ; noms demandés au DNS relevés par pnpm_dns.py ; PI-20d : SSL_CERT_FILE sur la seule
autorité d'un banc.

Usage : python3 -I -B pip_binaire3b.py <dossier de travail neuf>
"""
import os
import re
import subprocess
import sys
import time

BANC = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, BANC)
from pip_binaire2 import CAS, MISE, PY, court, etiquettes, exigences, sha  # noqa: E402
from pip_binaire3 import OPTS, norm, programmes  # noqa: E402


def lance(w, ident, verrou, args, ssl=None):
    d = os.path.join(w, "cas", ident)
    for s in ("maison", "tmp", "out"):
        os.makedirs(os.path.join(d, s))
    v = os.path.join(d, "verrou.txt")
    open(v, "w").write(verrou + "\n")
    env = [f"HOME={d}/maison", f"TMPDIR={d}/tmp", f"PATH={os.path.dirname(PY)}", "PIP_CONFIG_FILE=/dev/null"]
    if ssl:
        env.append(f"SSL_CERT_FILE={ssl}")
    cmd = ["strace", "-f", "-qq", "-e", "trace=execve,sendto,sendmmsg", "-s", "512", "-x", "-o", f"{d}/strace", "env", "-i", *env,
           PY, "-I", "-B", "-m", "pip", "--isolated", "download", "--no-deps", "--require-hashes", "--only-binary=:all:",
           "--no-cache-dir", *OPTS, "--retries", "0", "--timeout", "30", "-d", f"{d}/out", "-r", v, *args]
    s = time.monotonic()
    try:
        r = subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=open(f"{d}/log", "w"), stderr=subprocess.STDOUT,
                           timeout=300).returncode
    except subprocess.TimeoutExpired:
        r = "délai"
    duree = time.monotonic() - s
    log = open(f"{d}/log", errors="replace").read()
    noms = subprocess.run([sys.executable, "-I", "-B", os.path.join(BANC, "pnpm_dns.py"), f"{d}/strace"], capture_output=True,
                          text=True).stdout.strip()
    err = next((l.strip() for l in log.splitlines() if "ERROR" in l or "Error" in l), "")
    return {"code": r, "sortie": sorted(os.listdir(f"{d}/out")), "duree": duree, "progs": programmes(f"{d}/strace"),
            "maison": sum(len(fs) for _, _, fs in os.walk(f"{d}/maison")), "dns": noms, "err": court(err)[:220], "dir": d}


def main():
    w = sys.argv[1]
    if os.path.exists(w):
        sys.exit(f"ARRÊT : {w} existe déjà")
    os.makedirs(w)
    debut_mur = time.time() - 1
    print(f"début {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}", flush=True)
    subprocess.run(["bash", os.path.join(BANC, "ac_banc.sh"), os.path.join(w, "tls")], check=True)
    rd = os.path.join(CAS, "nous-roues/deps/pip")
    ferm = open(os.path.join(CAS, "nous-roues/fermeture.json")).read()
    url = {u.rsplit("/", 1)[1]: u for u in re.findall(r'https://files\.pythonhosted\.org/[^"]*\.whl', ferm)}
    roues = sorted(f for f in os.listdir(rd) if f.endswith(".whl"))
    if sorted(url) != roues:
        sys.exit(f"ARRÊT : URL de fermeture.json ({len(url)}) différentes des roues ({len(roues)})")
    petites = {}
    for r in roues:
        n = norm(r.split("-")[0])
        if n not in petites or os.path.getsize(os.path.join(rd, r)) < os.path.getsize(os.path.join(rd, petites[n])):
            petites[n] = r
    petites = sorted(petites.values())
    ex = exigences(os.path.join(CAS, "src/install/requirements.txt"))
    print(f"roues : {len(petites)} (la plus petite de chaque exigence), {sum(os.path.getsize(os.path.join(rd, r)) for r in petites)} "
          f"octets", flush=True)
    for nomv in ("a", "b"):
        ok, durees, progs, nm, dns, echecs = 0, [], {}, 0, {}, []
        for i, r in enumerate(petites):
            nom, args = etiquettes(r)
            h = sha(os.path.join(rd, r))
            if nomv == "a":
                x = lance(w, f"PI-20a-{i:02d}", ex[nom], ["--index-url", "https://pypi.org/simple/", "--ignore-requires-python", *args])
            else:
                x = lance(w, f"PI-20b-{i:02d}", f"{nom} @ {url[r]} --hash=sha256:{h}", ["--no-index", "--ignore-requires-python", *args])
            durees.append(x["duree"])
            if x["code"] == 0 and x["sortie"] == [r] and sha(os.path.join(x["dir"], "out", r)) == h:
                ok += 1
            else:
                echecs.append(f"{r} : {x['code']} {x['sortie']} {x['err']}")
            for p, n in x["progs"].items():
                progs[p] = progs.get(p, 0) + n
            nm += x["maison"]
            for n in sorted(set(re.findall(r"(\S+) \(\d+\)", x["dns"]))) or ["aucun nom lu"]:
                dns[n] = dns.get(n, 0) + 1
        durees.sort()
        print(f"PI-20{nomv} : {ok} sur {len(petites)} justes ; durée totale {sum(durees):.1f} s ; par invocation min "
              f"{durees[0]:.2f} s, médiane {durees[len(durees) // 2]:.2f} s, max {durees[-1]:.2f} s ; programmes : "
              f"{' '.join(f'{p}×{n}' for p, n in sorted(progs.items()))} ; HOME : {nm} ; noms demandés au DNS (nombre "
              f"d'invocations qui les demandent) : {dns}", flush=True)
        for e in echecs:
            print(f"    ÉCHEC {e}", flush=True)
    r = petites[0]
    nom, args = etiquettes(r)
    x = lance(w, "PI-20d", f"{nom} @ {url[r]} --hash=sha256:{sha(os.path.join(rd, r))}",
              ["--no-index", "--ignore-requires-python", *args], ssl=os.path.join(w, "tls/ac.pem"))
    print(f"PI-20d ({r}) : code {x['code']} ; sortie {x['sortie'] or 'vide'} ; {x['duree']:.2f} s ; DNS : {x['dns'] or 'aucun'}"
          f"\n    {x['err']}", flush=True)
    nh = 0
    for racine, ds, fs in os.walk(MISE):
        for y in ds + fs:
            try:
                if os.lstat(os.path.join(racine, y)).st_mtime >= debut_mur:
                    nh += 1
            except FileNotFoundError:
                pass
    print(f"dossier de Python de mise : {nh} entrée(s) modifiée(s) depuis le début", flush=True)
    print(f"fin {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}", flush=True)


if __name__ == "__main__":
    main()
