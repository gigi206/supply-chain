"""Phase 2 du chapitre pip (cadrage-pip-binaire.md, section 4, prédictions PI-11a à PI-11e commitées avant ce script) : une
invocation du vrai pip download par roue de pip-sigstore (330), étiquettes forcées lues dans le nom, sans réseau (unshare -rn),
index local en lecture seule ; variante a (exigence réelle du verrou) et variante b (référence directe à la roue).

Usage : python3 -I -B pip_binaire2.py <dossier de travail neuf> [a|b …] [--filtre <sous-chaîne> --version <X.Y>=<X.Y.Z>]
(complément PI-11f : seules les roues dont le nom contient la sous-chaîne, version forcée remplacée)
"""
import hashlib
import os
import re
import shutil
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
MISE = os.path.join(HOME, ".local/share/mise/installs/python/3.13.12")
PY = os.path.join(MISE, "bin/python3.13")
CAS = os.path.join(HOME, ".cache/supply-chain-argo-l3/fermetures/reel/pip-sigstore")


def court(s):
    return s.replace(MISE, "<mise>").replace(HOME, "~")


def exigences(chemin):
    t = open(chemin).read().replace("\\\n", " ")
    r = {}
    for ligne in t.splitlines():
        if ligne and ligne[0].isalnum():
            nom = re.split(r"[=;\s]", ligne, maxsplit=1)[0].lower().replace("_", "-")
            r[nom] = " ".join(ligne.split())
    return r


def etiquettes(roue):
    t = roue[:-4].split("-")
    py, abi, plat = t[-3], t[-2], t[-1]
    p = py.split(".")[0]
    m = re.fullmatch(r"([a-z]+?)(\d)(\d+)", p)
    if p.startswith("py") or not m:
        impl, ver = "cp", "3.13"
    else:
        impl, ver = m.group(1), f"{m.group(2)}.{m.group(3)}"
    args = ["--implementation", impl, "--python-version", ver, "--abi", abi.split(".")[0]]
    for x in plat.split("."):
        args += ["--platform", x]
    return t[0].lower().replace("_", "-"), args


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def main():
    w = sys.argv[1]
    reste = sys.argv[2:]
    filtre, remplace = "", {}
    if "--filtre" in reste:
        i = reste.index("--filtre"); filtre = reste[i + 1]; del reste[i:i + 2]
    if "--version" in reste:
        i = reste.index("--version"); k, x = reste[i + 1].split("="); remplace[k] = x; del reste[i:i + 2]
    variantes = reste or ["a", "b"]
    if os.path.exists(w):
        sys.exit(f"ARRÊT : {w} existe déjà")
    os.makedirs(w)
    index = os.path.join(w, "index")
    shutil.copytree(os.path.join(CAS, "nous-roues/deps/pip"), index)
    for f in os.listdir(index):
        os.chmod(os.path.join(index, f), 0o444)
    os.chmod(index, 0o555)
    ex = exigences(os.path.join(CAS, "src/install/requirements.txt"))
    roues = sorted(f for f in os.listdir(index) if f.endswith(".whl") and filtre in f)
    print(f"début {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())} ; {len(roues)} roues ; {len(ex)} exigences", flush=True)
    for v in variantes:
        ok, echecs, durees, progs, nm, nh = 0, [], [], {}, 0, 0
        debut = time.monotonic()
        debut_mur = time.time() - 1
        for i, roue in enumerate(roues):
            nom, args = etiquettes(roue)
            args = [remplace.get(x, x) for x in args]
            d = os.path.join(w, v, f"{i:03d}")
            for s in ("maison", "tmp", "out"):
                os.makedirs(os.path.join(d, s))
            verrou = os.path.join(d, "verrou.txt")
            if v == "a":
                open(verrou, "w").write(ex[nom] + "\n")
            else:
                open(verrou, "w").write(f"{nom} @ file://{index}/{roue} --hash=sha256:{sha(os.path.join(index, roue))}\n")
            repere = os.path.join(d, "repere")
            open(repere, "w").close()
            env = [f"HOME={d}/maison", f"TMPDIR={d}/tmp", f"PATH={os.path.dirname(PY)}", "PIP_CONFIG_FILE=/dev/null"]
            cmd = ["unshare", "-rn", "strace", "-f", "-qq", "-e", "trace=execve", "-o", f"{d}/strace", "env", "-i", *env,
                   PY, "-I", "-B", "-m", "pip", "--isolated", "download", "--no-deps", "--require-hashes", "--no-index",
                   "--find-links", index, "--no-cache-dir", "--only-binary=:all:", "-d", f"{d}/out", "-r", verrou, *args]
            s = time.monotonic()
            r = subprocess.run(cmd, stdout=open(f"{d}/log", "w"), stderr=subprocess.STDOUT).returncode
            durees.append(time.monotonic() - s)
            sortie = os.listdir(f"{d}/out")
            juste = r == 0 and sortie == [roue] and sha(f"{d}/out/{roue}") == sha(os.path.join(index, roue))
            if juste:
                ok += 1
            else:
                err = next((l.strip() for l in open(f"{d}/log") if "ERROR" in l), "")
                echecs.append(f"{roue} : code {r}, sortie {sortie}, {court(err)[:160]}")
            for l in open(f"{d}/strace"):
                m = re.search(r'execve\("([^"]*)"', l)
                if m and l.rstrip().endswith("= 0"):
                    progs[court(m.group(1))] = progs.get(court(m.group(1)), 0) + 1
            for racine, _, fs in os.walk(f"{d}/maison"):
                nm += len(fs)
            if i == len(roues) - 1 or i % 50 == 0:
                print(f"  {v} : {i + 1} roues, {ok} justes, {time.monotonic() - debut:.0f} s", flush=True)
        # écritures sous le dossier de Python de mise depuis le début de la variante
        for racine, ds, fs in os.walk(MISE):
            for x in ds + fs:
                try:
                    if os.lstat(os.path.join(racine, x)).st_mtime >= debut_mur:
                        nh += 1
                except FileNotFoundError:
                    pass
        durees.sort()
        print(f"PI-11{v} : {ok} sur {len(roues)} justes ; durée totale {sum(durees):.0f} s ; par invocation min {durees[0]:.2f} s, "
              f"médiane {durees[len(durees) // 2]:.2f} s, max {durees[-1]:.2f} s ; programmes lancés (réussis) : "
              f"{' '.join(f'{p}×{n}' for p, n in sorted(progs.items()))} ; fichiers sous les HOME : {nm} ; "
              f"entrées du dossier de Python de mise modifiées : {nh}", flush=True)
        for e in echecs:
            print(f"    ÉCHEC {e}", flush=True)
    print(f"fin {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}", flush=True)


if __name__ == "__main__":
    main()
