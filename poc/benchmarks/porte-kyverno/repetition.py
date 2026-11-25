"""Répétition locale de l'essai dans un pod (jalon 3), sans cluster : les conteneurs du Job que pod.py génère, avec leurs arguments, variables
et montages, sur la couche que pod.py assemble : racine en lecture seule, ConfigMaps montées comme par kubelet (liens vers ..data), /tmp et
/partage bornés, utilisateur 65532. Conteneurs d'outils : racine busybox et cosign, scripts du service sans retouche (scan-verifier.sh,
horodatage.sh). Attendus : le verdict de bout.py au champ près, celui d'ec validate input sur le même fichier de scan, et la conclusion.
Pas de vsa ni de TSA ici : horodatage ne dit que le nombre de signatures qu'il a extraites du verdict.
Usage : par bout.sh repetition (PORTE_BIN, si ce n'est pas bin/porte)."""
import datetime, importlib.util, json, os, pathlib, re, resource, shutil, subprocess, sys, tarfile, time

ICI, C = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1])
CAS = ["normale", "deb", "deb_fermeture_deb_absente", "taskrun_seul", "selection_trente_six", "sujet_autre_depot", "aucune_signature", "source_absente", "resultats_url_vide", "lecture_tue_champ", "lecture_octets_url", "fermeture_absente"]


def charger(nom):
    s = importlib.util.spec_from_file_location(nom, ICI / f"{nom}.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


b, pod, cs, gen = charger("bout"), charger("pod"), charger("cas_scan"), charger("generer")
k, z, V = b.k, b.z, b.V
pod.binaires = lambda C, cosign: {"porte": pathlib.Path(b.BIN), "kyverno": C / f"bin/kyverno-{V}", "cosign": pathlib.Path(cosign)}
R07 = ICI.parents[1] / "bricks/07a-sbom-grype/politique/porte"
R08 = ICI.parents[1] / "bricks/08-trust-plane/politique/porte"


class Noeud:
    """Ce que kubelet ferait des volumes et des conteneurs d'un Job, ici pour un pod à la fois."""

    def __init__(self, banc, T):
        self.T, self.vol, self.racines = T, {}, {}
        (T / "v").mkdir()
        pod.couche(C, banc.o["cosign"], T / "couche.tar")
        self.taille = (T / "couche.tar").stat().st_size
        for n in ("porte", "outils"):
            r = T / f"racine-{n}"
            r.mkdir()
            if n == "porte":
                with tarfile.open(T / "couche.tar") as t:
                    t.extractall(r, filter="data")
            else:
                (r / "bin").mkdir()
                shutil.copy2("/usr/bin/busybox", r / "bin/busybox")
                shutil.copy2(banc.o["cosign"], r / "bin/cosign")
                os.chmod(r / "bin/cosign", 0o755)
                for a in ("sh", "sed", "grep", "base64", "sha256sum", "cut", "mktemp", "cat", "head", "tr", "wc"):
                    (r / "bin" / a).symlink_to("busybox")
            for d in ("tmp", "partage", "etc/porte", "politiques", "dev", "proc"):
                (r / d).mkdir(parents=True, exist_ok=True)
            (r / "etc/hosts").write_text(f"127.0.0.1 localhost {z.HOTE}\n")
            (r / "etc/resolv.conf").write_text("")
            (r / "dev/null").touch()
            z.lance("mount", "--bind", str(r), str(r))
            z.lance("mount", "-o", "remount,bind,ro", str(r))
            z.lance("mount", "--bind", "/dev/null", str(r / "dev/null"))
            self.racines[n] = r

    def volumes(self, job, cms):
        """ConfigMap : ..<date>/fichier, lien ..data, un lien par clé ; emptyDir : mémoire bornée."""
        for d in self.vol.values():
            subprocess.run(["umount", str(d)], capture_output=True)
        shutil.rmtree(self.T / "v")
        self.vol = {}
        for v in job["spec"]["template"]["spec"]["volumes"]:
            d = self.T / "v" / v["name"]
            d.mkdir(parents=True)
            if "configMap" in v:
                data = cms[v["configMap"]["name"]]
                items = {i["path"]: data[i["key"]] for i in v["configMap"].get("items", [])} or data
                (d / "..2026_11_25").mkdir()
                (d / "..data").symlink_to("..2026_11_25")
                for n, x in items.items():
                    assert "/" not in n
                    (d / "..2026_11_25" / n).write_text(x)
                    (d / n).symlink_to(f"..data/{n}")
            else:
                z.lance("mount", "-t", "tmpfs", "-o", f"size={v['emptyDir']['sizeLimit'].replace('Mi', 'm')},mode=1777", "tmpfs", str(d))
            self.vol[v["name"]] = d

    def lancer(self, c):
        """Un conteneur : montages du Job, variables du Job seules."""
        assert c["securityContext"]["readOnlyRootFilesystem"]
        r = self.racines["porte" if "command" not in c else "outils"]
        l = []
        for m in c["volumeMounts"]:
            p = r / m["mountPath"].lstrip("/")
            z.lance("mount", "--bind", str(self.vol[m["name"]]), str(p))
            l.append(p)
            if m.get("readOnly"):
                z.lance("mount", "-o", "remount,bind,ro", str(p))
        env = {e["name"]: e["value"] for e in c["env"]} | ({} if "command" not in c else {"PATH": "/bin"})
        a = c["command"] if "command" in c else ["/porte", *c["args"]]
        t = time.monotonic()
        q = subprocess.run(["unshare", "--map-user=65532", "--map-group=65532", f"--root={r}", "--wd=/", *a], capture_output=True, text=True, timeout=300, env=env)
        q.duree = time.monotonic() - t
        for p in reversed(l):
            z.lance("umount", str(p))
        return q


def iso(d):
    return d.strftime("%Y-%m-%dT%H:%M:%SZ")


def scans(dg):
    """Énoncés signés par le scanner, du plus ancien au plus récent : {cas: [énoncé, ou octets signés tels quels]}."""
    n = datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0)
    h = lambda x: iso(n - datetime.timedelta(hours=x))
    s = lambda age, vulns=cs.VULNS, mal=(): cs.enonce(cs.predicat(h(age), h(age + 6), vulns, mal), digest=dg)
    return {"propre": [s(1)], "kev": [s(1, cs.KEV)], "aucun": [], "ancien_kev_recent_propre": [s(30, cs.KEV), s(1)], "ancien_propre_recent_kev": [s(30), s(1, cs.KEV)], "malveillant": [s(1, mal=["MAL-1"])],
            "trop_vieux": [s(200)], "autre_digest": [cs.enonce(cs.predicat(h(1), h(6)), digest=cs.A)],
            "recent_illisible_kev": [s(30), {**s(1, cs.KEV), "subject": "x"}]}


def ec_scan(banc, f):
    d = banc.z.d
    p = (R07 / "policy-scan.yaml").read_text().replace("/etc/porte/regles-scan", str(d / "regles-scan"))
    (d / "policy-scan.yaml").write_text(p)
    (d / "regles-scan").mkdir(exist_ok=True)
    shutil.copy(R07 / "scan.rego", d / "regles-scan/scan.rego")
    q = subprocess.run([str(C / "bin/ec"), "validate", "input", "--file", str(f), "--policy", str(d / "policy-scan.yaml"), "--info", "--show-successes", "--output", "json"], capture_output=True, text=True, timeout=120, env=banc.env())
    x = json.loads(q.stdout)["filepaths"][0]
    return ("admis" if x["success"] else "refus", sorted({v["metadata"]["code"] for v in x.get("violations") or []}))


def main():
    banc = b.Banc("travail-repetition")
    T = banc.z.d / "noeud"
    T.mkdir()
    img = {n: banc.z.image(depot.split("/", 1)[1], f"image {n}")[7:] for n, depot in (("D", k.DEPOT), ("F", k.DF), ("FD", k.DFD))}
    rep = {k.D: img["D"], k.F: img["F"], k.FD: img["FD"]}
    noeud = Noeud(banc, T)
    banc.z.cle("scanner")
    cm = {"chains.pub": (banc.z.d / "chains.pub").read_text(), "ca-poc.crt": banc.z.ca.read_text(), "scanner.pub": (banc.z.d / "scanner.pub").read_text(), "vsa.pub": "x", "vsa.sh": "exit 0\n", "tsa-racine-confiance.json": "{}",
          "horodatage.sh": (R08 / "horodatage.sh").read_text(), "scan-verifier.sh": (R07 / "scan-verifier.sh").read_text()}

    def job(ref, source):
        l, j = pod.manifestes(T / "m", "porte@sha256:" + "0" * 64, ref, source=source, outils="outils@sha256:" + "0" * 64, bundles=f"{z.REG}/horodatage/bundles")
        noeud.volumes(j, {"porte": cm, **{x["metadata"]["name"]: x["data"] for x in l}})
        s = j["spec"]["template"]["spec"]
        return {c["name"]: c for c in (*s["initContainers"], *s["containers"])}

    ecrits, ko = k.ecrits(), 0
    c = b.substituer(ecrits["normale"], rep)
    banc.preparer(c)
    t = job(c["ref"], c["source"].get("git"))
    print("#", subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip(), f"; couche {noeud.taille / 1e6:.0f} Mo, conteneurs {list(t)}", flush=True)
    # Témoins du confinement
    q = noeud.lancer({**t["porte"], "command": None} | {"command": ["/bin/sh", "-c", "true"]})
    r = subprocess.run(["unshare", "--map-user=65532", f"--root={noeud.racines['porte']}", "--wd=/", "/bin/sh"], capture_output=True, text=True)
    ko += r.returncode == 0
    print(f"témoin sans shell dans l'image de la porte : code {r.returncode} {r.stderr.strip()[:80]} ; avec, dans les outils : {q.returncode}")
    for nom, f, x in (("racine", "/verdict.json", "porte"), ("configuration", "/etc/porte/verdict.json", "porte"), ("politiques", "/politiques/verdict.json", "porte")):
        q = noeud.lancer({**t[x], "args": [f if a == "/partage/ec.json" else a for a in t[x]["args"]]})
        ko += q.returncode != 3 or "read-only" not in q.stderr
        print(f"témoin {nom} en lecture seule : code {q.returncode} {q.stderr.strip()[-100:]}")
    print("-- jugement de l'image, horodatage, conclusion")
    for n in CAS:   # un nom inconnu arrête
        c = b.substituer(ecrits[n], rep)
        banc.preparer(c)
        attendu = banc.porte(c)[4]
        t = job(c["ref"], c["source"].get("git"))
        p = noeud.lancer(t["porte"])
        h, q = noeud.lancer(t["horodatage"]), noeud.lancer(t["conclure"])
        autre = noeud.lancer({**t["conclure"], "args": [a if a != c["ref"] else a[:-1] + ("0" if a[-1] != "0" else "1") for a in t["conclure"]["args"]]})
        f = noeud.vol["partage"] / "ec.json"
        try:
            v = json.loads(f.read_text())
        except (ValueError, OSError) as x:
            v = {"verdict": f"absent ({x}) {p.stderr[-200:]}"}
        pareil = {a: x for a, x in v.items() if a != "heure"} == {a: x for a, x in attendu.items() if a != "heure"} and p.stdout == f.read_text()
        codes, prevu = (p.returncode, q.returncode, autre.returncode), {"admis": (0, 0, 3), "refus": (0, 1, 3), "panne": (3, 1, 3)}.get(v["verdict"])
        m = re.search(r"HORODATAGE\|refus\|(?:\d+/(\d+) enveloppe|(aucune attestation))", h.stdout)
        lues = -1 if not m else int(m[1] or 0)
        reste = sorted(x.name for x in noeud.vol["tmp"].iterdir() if not x.name.startswith("tmp."))   # tmp.* : mktemp des scripts du service
        bon = pareil and codes == prevu and not reste and lues == len(v.get("attestations") or [])
        ko += not bon
        print(f"{'OK' if bon else 'KO'}|{n}|{v['verdict']}|codes {codes} attendus {prevu}|même verdict {pareil}|signatures lues par horodatage.sh {lues} sur {len(v.get('attestations') or [])}|{p.duree:.1f} s|/tmp {reste}|{v.get('motif', '')[:90]}", flush=True)
    print("-- scan : scan-verifier.sh du service, puis ec validate input et le conteneur scan sur le même fichier")
    c = b.substituer(ecrits["normale"], rep)
    banc.preparer(c)
    for n in scans(img["D"]):
        # Une image par cas : les bundles posés restent
        d = banc.z.image("builds/sample-app", f"scan {n}")
        ref = f"{z.REG}/builds/sample-app@{d}"
        for e in scans(d[7:])[n]:
            banc.z.bundle("builds/scan/sample-app", d, "scanner", banc.z.dsse("scanner", e), cs.TYPE, sujet="builds/sample-app")
        t = job(ref, None)
        sv = noeud.lancer(t["scan-verifier"])
        f = noeud.vol["partage"] / "scan-entree.json"
        lu = len(json.loads(f.read_text())["statements"]) if f.exists() else -1
        ec = ec_scan(banc, f)
        p = noeud.lancer(t["scan"])
        v = json.loads(p.stdout)
        po = (v["verdict"], sorted({x["code"] for x in v["violations"] or []}))
        bon = po == ec and p.returncode == {"admis": 0, "refus": 1}.get(po[0])
        ko += not bon
        print(f"{'OK' if bon else 'KO'}|{n}|{len(scans(d[7:])[n])} signé(s), {lu} lu(s)|ec {ec}|porte {po} code {p.returncode}|{p.duree:.1f} s|{sv.stdout.strip().splitlines()[-1][:120] if sv.stdout.strip() else sv.stderr[-120:]}", flush=True)
    print(f"BILAN {ko} KO ; mémoire maximale d'un processus {resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss // 1024} Mo (Zot compris)")
    banc.z.fin()
    sys.exit(ko > 0)


sys.argv[1:] = [str(C)]
main()
