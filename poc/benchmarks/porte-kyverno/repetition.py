"""Répétition locale de l'essai dans un pod (jalon 3), sans cluster : l'enveloppe, Kyverno et cosign dans une racine vide en lecture seule,
utilisateur 65532, /tmp borné, configuration montée en lecture seule, environnement réduit (HOME, TMPDIR) ; le verdict est déposé dans
/partage puis conclu. Attendu : le verdict de bout.py, au champ près. Usage : par bout.sh repetition (PORTE_BIN)."""
import importlib.util, json, os, pathlib, resource, shutil, subprocess, sys, time

ICI, C = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1])
CAS = ["normale", "deb", "deb_fermeture_deb_absente", "taskrun_seul", "selection_trente_six", "sujet_autre_depot", "aucune_signature", "source_absente", "resultats_url_vide", "lecture_tue_champ", "lecture_octets_url", "fermeture_absente"]
s = importlib.util.spec_from_file_location("bout", ICI / "bout.py")
b = importlib.util.module_from_spec(s)
s.loader.exec_module(b)
k, z, V = b.k, b.z, b.V


def monter(*a):
    z.lance("mount", *a)


def racine(banc):
    """Ce que le pod aurait : image d'une couche, /etc/porte, /partage, /tmp, et ce que le moteur de conteneurs ajoute (/dev/null, /proc, hosts)."""
    r = banc.z.d / "racine"
    for d in ("tmp", "partage", "etc/porte", "dev", "proc", "politiques"):
        (r / d).mkdir(parents=True)
    for n, f in (("porte", b.BIN), ("kyverno", C / f"bin/kyverno-{V}"), ("cosign", banc.o["cosign"])):
        shutil.copy2(f, r / n)
        os.chmod(r / n, 0o755)
    for f in (banc.z.d / "politiques").iterdir():
        shutil.copy2(f, r / "politiques" / f.name)
    shutil.copy2(banc.z.d / "chains.pub", r / "etc/porte/chains.pub")
    shutil.copy2(banc.z.ca, r / "etc/porte/ca-poc.crt")
    (r / "etc/hosts").write_text(f"127.0.0.1 localhost {z.HOTE}\n")
    (r / "etc/resolv.conf").write_text("")
    (r / "dev/null").touch()
    taille = sum(f.stat().st_size for f in r.rglob("*") if f.is_file())
    monter("--bind", str(r), str(r))
    monter("-o", "remount,bind,ro", str(r))
    for d, t in (("tmp", "256m"), ("partage", "16m")):
        monter("-t", "tmpfs", "-o", f"size={t},mode=1777", "tmpfs", str(r / d))
    monter("--bind", "/dev/null", str(r / "dev/null"))
    return r, taille


def pod(r, *a):
    return subprocess.run(["unshare", "--map-user=65532", "--map-group=65532", f"--root={r}", "--wd=/", *a], capture_output=True, text=True, timeout=300, env={"HOME": "/tmp", "TMPDIR": "/tmp"})


def main():
    banc = b.Banc("travail-repetition")
    img = {n: banc.z.image(depot.split("/", 1)[1], f"image {n}")[7:] for n, depot in (("D", k.DEPOT), ("F", k.DF), ("FD", k.DFD))}
    rep = {k.D: img["D"], k.F: img["F"], k.FD: img["FD"]}
    r, taille = racine(banc)
    print("#", subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip(), f"; racine {taille / 1e6:.0f} Mo, {sum(1 for _ in (r / 'politiques').iterdir())} fichiers de politique", flush=True)
    ecrits, ko = k.ecrits(), 0
    noms = CAS   # un nom inconnu arrête
    # Témoins du confinement
    p = pod(r, "/bin/sh", "-c", "true")
    print(f"témoin sans shell : code {p.returncode} {p.stderr.strip()[:100]}")
    c = b.substituer(ecrits["normale"], rep)
    banc.preparer(c)
    base = ["/porte", "juger", "-kyverno", "/kyverno", "-politiques", "/politiques", "-image", c["ref"], "-cosign", "/cosign", "-cle", "/etc/porte/chains.pub", "-ca", "/etc/porte/ca-poc.crt"]
    for nom, f in (("racine en lecture seule", "/verdict.json"), ("configuration en lecture seule", "/etc/porte/verdict.json")):
        p = pod(r, *base, "-a-conclure", f)
        ko += p.returncode != 3 or "read-only" not in p.stderr
        print(f"témoin {nom} : code {p.returncode} {p.stderr.strip()[-100:]}")
    for n in noms:
        c = b.substituer(ecrits[n], rep)
        banc.preparer(c)
        attendu = banc.porte(c)[4]
        for f in (r / "partage").iterdir():
            f.unlink()
        src = c["source"].get("git", {})
        t = time.monotonic()
        p = pod(r, "/porte", "juger", "-kyverno", "/kyverno", "-politiques", "/politiques", "-image", c["ref"], "-cosign", "/cosign", "-cle", "/etc/porte/chains.pub", "-ca", "/etc/porte/ca-poc.crt",
                "-a-conclure", "/partage/verdict.json", *(["-url", src["url"], "-revision", src["revision"]] if src else []))
        t = time.monotonic() - t
        q = pod(r, "/porte", "conclure", "-verdict", "/partage/verdict.json", "-image", c["ref"])
        autre = pod(r, "/porte", "conclure", "-verdict", "/partage/verdict.json", "-image", c["ref"][:-1] + ("0" if c["ref"][-1] != "0" else "1"))
        try:
            v = json.loads((r / "partage/verdict.json").read_text())
        except (ValueError, OSError) as x:
            v = {"verdict": f"absent ({x}) {p.stderr[-200:]}"}
        pareil = {a: x for a, x in v.items() if a != "heure"} == {a: x for a, x in attendu.items() if a != "heure"} and p.stdout == (r / "partage/verdict.json").read_text()
        codes = (p.returncode, q.returncode, autre.returncode)
        prevu = {"admis": (0, 0, 3), "refus": (0, 1, 3), "panne": (3, 1, 3)}.get(v["verdict"])
        reste = sorted(x.name for x in (r / "tmp").iterdir())
        bon = pareil and codes == prevu and not reste
        ko += not bon
        print(f"{'OK' if bon else 'KO'}|{n}|{v['verdict']}|codes {codes} attendus {prevu}|même verdict {pareil}|{t:.1f} s|/tmp {reste}|{v.get('motif', '')[:110]}", flush=True)
    print(f"BILAN {ko} KO sur {len(noms)} cas et 2 témoins ; mémoire maximale d'un processus {resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss // 1024} Mo (Zot compris)")
    banc.z.fin()
    sys.exit(ko > 0)


sys.argv[1:] = [str(C)]
main()
