#!/usr/bin/env python3
"""Usage : python3 -I jalon2-sondes-hote.py <pods de jalon2-pods.py>. Banc des sondes du jalon 2 sur l'hôte (busybox 1.37.0, comme l'image) : chemins redirigés vers un dossier jetable.
Cas : nominal ; jeton retiré après DEBUT ; jeton changé après DEBUT ; outil corrompu ; T1c (montage refusé hors root)."""
import json, pathlib, subprocess, sys, tempfile, time

PODS = pathlib.Path(sys.argv[1])


def scripts(nom, d):
    p = json.loads((PODS / f"{nom}.json").read_text())["spec"]
    r = {}
    for c in p["initContainers"] + p["containers"]:
        s = c["command"][2]
        s = (s.replace("/var/run/secrets/kubernetes.io/serviceaccount", f"{d}/sa").replace("/var/run/argo", f"{d}/argo")
             .replace("/dev/termination-log", f"{d}/term").replace("cp /bin/busybox", "cp /usr/bin/busybox"))
        if c["name"] == "main" and "t1c2" in s:   # diag : le montage devient le dossier jetable lui-même (témoin de la recherche)
            s = s.replace("mkdir -p /mnt/k\n", "").replace("mount -t virtiofs kataShared /mnt/k", "true").replace("umount /mnt/k", "true").replace("/mnt/k", d)
        if c["name"] == "main":
            s = s.replace(f"{d}/sa", f"{d}/sa-main")   # main ne monte pas le volume projeté
        r[c["name"]] = s
    return r


def cas(nom, alteration):
    with tempfile.TemporaryDirectory(dir=pathlib.Path.home() / ".cache/supply-chain-argo-l3/j2") as d:
        sa = pathlib.Path(d, "sa"); sa.mkdir(); pathlib.Path(d, "argo").mkdir()
        (sa / "token").write_text("jeton-factice-" + "x" * 900)
        (sa / "ca.crt").write_text("-----BEGIN CERTIFICATE-----\nfactice\n")
        (sa / "namespace").write_text("essai-kata-argo")
        s = scripts(nom, d)
        i = subprocess.run(["busybox", "sh", "-c", s["init"]], capture_output=True, text=True)
        w = subprocess.Popen(["busybox", "sh", "-c", s["wait"]], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        time.sleep(1)
        m = subprocess.run(["busybox", "sh", "-c", s["main"]], capture_output=True, text=True)
        if alteration == "jeton-retire":
            (sa / "token").unlink()
        elif alteration == "jeton-change":
            (sa / "token").write_text("autre")
        elif alteration == "outil-corrompu":
            pathlib.Path(d, "argo/busybox").write_text("x")
        out, _ = w.communicate(timeout=60)
        term = pathlib.Path(d, "term").read_text() if pathlib.Path(d, "term").exists() else "(absent)"
        print(f"### {nom} {alteration}")
        print(f"  init code {i.returncode} : {i.stdout.strip()} {i.stderr.strip()[:100]}")
        print(f"  main code {m.returncode} : {m.stdout.strip()} | {m.stderr.strip()[:100]}")
        print(f"  term : {term}")
        print(f"  wait code {w.returncode} : {out.strip()}")
        return i.returncode, m.returncode, w.returncode, term, out, m.stdout


ok = True
r = cas("j2-01", "nominal")
ok &= r[0] == 0 and r[1] == 0 and r[2] == 0 and r[3] == "main outil=ok empreinte=egal jeton=absent" and r[4].count("empreinte=egal") == 2
for a in ("jeton-retire", "jeton-change", "outil-corrompu"):
    r = cas("j2-01", a)
    ok &= r[2] == 1 and "DEBUT jeton=present empreinte=egal" in r[4] and "APRES" in r[4]
r = cas("j2-t1c", "nominal")
ok &= r[2] == 0 and r[3] == "main outil=ok empreinte=egal jeton=absent"
r = cas("j2-diag", "nominal")
ok &= r[2] == 0 and "t1c2 montage=oui" in r[5] and "temoin-jeton.sha-trouves=1 egaux=1 temoin-outil.sha-egaux=1" in r[5] and "contenu-egal-au-jeton=1" in r[5]
print("BILAN", "OK" if ok else "KO")
sys.exit(0 if ok else 1)
