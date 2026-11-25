"""L5 (bundles à côté des attestations classiques) et L6 (images, signatures et enveloppes réelles, copies en lecture seule) : vrai ec et
enveloppe sur les mêmes images. Usage : par bout.sh bundles | reel (PORTE_ZOT, PORTE_COSIGN, PORTE_ORAS ; unshare -rnmp)."""
import base64, hashlib, importlib.util, json, os, pathlib, subprocess, sys

ICI, C, QUOI = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1]), sys.argv[2]
sys.argv[1:] = [str(C)]


def charger(nom):
    s = importlib.util.spec_from_file_location(nom, ICI / f"{nom}.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


b = charger("bout")
k, z, p = b.k, b.z, b.p
print("#", subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip(), QUOI, flush=True)
B = b.Banc(f"travail-bout-{QUOI}")


def extraction(texte):
    """Le vrai horodatage.sh, jusqu'à son appel à cosign : signatures qu'il lit dans le verdict, ou son refus."""
    s = (ICI.parents[1] / "bricks/08-trust-plane/politique/porte/horodatage.sh").read_text()
    f, i = B.z.d / "verdict.json", s.index("COSIGN_REPOSITORY=$BUNDLES cosign")
    f.write_text(texte)
    assert s.count("EC=/partage/ec.json") == 1
    r = subprocess.run(["sh", "-c", s[:i].replace("EC=/partage/ec.json", f"EC={f}") + "cat sigs-ec"], capture_output=True, text=True, env=B.env())
    return r.stdout.split() if r.returncode == 0 else r.stdout.strip()


def dire(nom, c, cle="chains.pub"):
    e, r = B.ec(c, cle), B.porte(c, cle)
    refus = {x[0] for x in e["refus"]} - b.INTEGRES
    cl = p.classer({"refus": {x for x in e["refus"] if x[0] not in b.INTEGRES}, "avertis": e["avertis"]}, *r[:4])
    s1, s2 = (sorted(x) if isinstance(x := extraction(y), list) else x for y in (e["json"], r[5] if len(r) > 5 else ""))
    ici = "panne" if r[3] else "refus" if r[0] else "admis"
    print(f"{nom}|{cl}|ec {'refus ' + str(sorted(x[0] for x in e['refus'])) if e['refus'] else 'admis'} ({e['att']} att, {e['sig']} sig)|ici {ici} {sorted(r[0])} {r[3][:170]}|horodatage.sh : {len(s1) if isinstance(s1, list) else s1} / {len(s2) if isinstance(s2, list) else s2} {'égales' if s1 == s2 else 'différentes'}"
          + (f"|{e['err'][-200:]}" if "ec en erreur" in refus else ""), flush=True)
    return e, r


def bundles():
    f = {n: B.z.image(d.split("/", 1)[1], f"fermeture {n}")[7:] for n, d in (("F", k.DF), ("FD", k.DFD))}
    bonne = lambda fin: k.prov(k.NORMALE, fin=fin)
    mauvaise = lambda fin: k.prov([*k.NORMALE, k.intruse()], fin=fin)
    n = 0
    d = B.z.image("builds/sample-app", "deux signatures")
    c = b.substituer(k.cas([bonne("2026-11-24T10:00:00Z")]), {k.D: d[7:], k.F: f["F"], k.FD: f["FD"]})
    B.preparer(c)
    B.z.att("builds/sample-app", d, [B.z.dsse(["chains", "autre"], json.dumps(k.pret(c["enonces"][0])).encode())])
    dire("H1 enveloppe à deux signatures (clé, autre)", c)
    B.z.att("builds/sample-app", d, [B.z.dsse(["autre", "chains"], json.dumps(k.pret(c["enonces"][0])).encode())])
    dire("H2 enveloppe à deux signatures (autre, clé)", c)
    for nom, att, bun, sig, ferm in (
            ("B0 témoin : .att bonne", [bonne("2026-11-24T10:00:00Z")], [], 1, 0),
            ("B0 témoin : .att mauvaise récente et bonne ancienne", [mauvaise("2026-11-24T12:00:00Z"), bonne("2026-11-24T10:00:00Z")], [], 1, 0),
            ("B1 .att bonne, bundle de la clé, bonne aussi", [bonne("2026-11-24T10:00:00Z")], [("chains", bonne("2026-11-24T10:00:00Z"))], 1, 0),
            ("B2 .att mauvaise récente et bonne ancienne, bundle de la clé : bonne ancienne", [mauvaise("2026-11-24T12:00:00Z"), bonne("2026-11-24T10:00:00Z")], [("chains", bonne("2026-11-24T10:00:00Z"))], 1, 0),
            ("B3 comme B2, sans .sig", [mauvaise("2026-11-24T12:00:00Z"), bonne("2026-11-24T10:00:00Z")], [("chains", bonne("2026-11-24T10:00:00Z"))], 0, 0),
            ("B4 .att bonne, bundle d'une autre clé", [bonne("2026-11-24T10:00:00Z")], [("autre", bonne("2026-11-24T10:00:00Z"))], 1, 0),
            ("B5 .att bonne, fermeture avec un bundle de la clé", [bonne("2026-11-24T10:00:00Z")], [], 1, 1),
            ("B6 .att bonne, bundle de la clé d'un autre type", [bonne("2026-11-24T10:00:00Z")], [("chains", {**bonne("2026-11-24T10:00:00Z"), "predicateType": "https://x.example/y", "predicate": {}})], 1, 0),
            ("B7 bundle de la clé seul, .sig", [], [("chains", bonne("2026-11-24T10:00:00Z"))], 1, 0),
            ("B8 .att bonne, referrer d'un autre genre", [bonne("2026-11-24T10:00:00Z")], "autre genre", 1, 0)):
        n += 1
        d = B.z.image("builds/sample-app", f"bundles {n}")
        fer = B.z.image("builds/fermetures/sample-app", f"fermeture {n}")[7:]
        rep = {k.D: d[7:], k.F: fer, k.FD: f["FD"]}
        c = b.substituer(k.cas(att, signatures=sig), rep)
        B.preparer(c)
        if bun == "autre genre":
            m = len(B.z.http("GET", f"/v2/builds/sample-app/manifests/{d}")[2])
            B.z.manifeste("builds/sample-app", {"schemaVersion": 2, "mediaType": z.MANIFESTE, "artifactType": "application/x.essai", "config": {"mediaType": "application/vnd.oci.empty.v1+json", **B.z.blob("builds/sample-app", b"{}")},
                                                "layers": [{"mediaType": "text/plain", **B.z.blob("builds/sample-app", b"x")}], "subject": {"mediaType": z.MANIFESTE, "digest": d, "size": m}})
        else:
            for cle, e in bun:
                e = b.substituer(e, rep)
                B.z.bundle("builds/sample-app", d, cle, B.enveloppe(e, cle), e["predicateType"])
        if ferm:
            x = b.substituer(k.fermeture(), rep)
            B.z.bundle("builds/fermetures/sample-app", "sha256:" + fer, "chains", B.enveloppe(x), x["predicateType"])
        dire(nom, c)


def layout(d, ref, depot, etiquette=None):
    r = subprocess.run([os.environ["PORTE_ORAS"], "cp", "--from-oci-layout", f"{d}@{ref}" if ref.startswith("sha256:") else f"{d}:{ref}", "--to-ca-file", str(B.z.ca), f"{z.REG}/{depot}{etiquette or '@' + ref}"], capture_output=True, text=True, env=B.env())
    if r.returncode:
        print("KO   copie", ref, r.stderr[-300:])


def reel():
    H = pathlib.Path.home() / ".cache/supply-chain-poc"
    L3, LF = H / "10/essais/referrer-porte/layout", H / "w/b04-1.26.11/app-layout"
    (B.z.d / "ancienne.pub").write_bytes((H / "10/essais/referrer-porte/porte/chains.pub").read_bytes())
    (B.z.d / "actuelle.pub").write_bytes((ICI.parents[1] / "bricks/08-trust-plane/resultats/chains-cle-publique.pem").read_bytes())
    D3 = "sha256:3a7ca1b14dbf13c6655c500fee01460937c2bee4473e32073459e713707923b5"
    lignes = lambda f: [json.loads(x) for x in (C / "reel" / f).read_text().splitlines()]
    layout(L3, D3, "builds/sample-app")
    for s in ("sig", "att"):
        layout(L3, f"sha256-{D3[7:]}.{s}", "builds/sample-app", f":sha256-{D3[7:]}.{s}")
    fer = lignes("fermeture-74c265e7.att.jsonl")
    B.z.att("builds/fermetures/sample-app", "sha256:" + k.F, fer)
    src = lambda rev=k.REV: {"git": {"url": k.GIT, "revision": rev}}
    c3 = {"ref": f"{k.DEPOT}@{D3}", "source": src(), "signatures": 1, "enonces": [], "fermetures": {}}
    e, r = dire("R1 3a7ca1b1, clé d'alors, source attendue", c3, "ancienne.pub")
    dire("R1 3a7ca1b1, clé d'alors, sans source", {**c3, "source": {}}, "ancienne.pub")
    dire("R1 3a7ca1b1, clé d'alors, mauvaise révision", {**c3, "source": src("d" * 40)}, "ancienne.pub")
    dire("R1 3a7ca1b1, clé actuelle", c3, "actuelle.pub")
    # Le verdict archivé de la brique 10 : mêmes signatures d'enveloppes que le .att, et que notre verdict ?
    a = json.load(open(H / "10/essais/referrer-porte/ec-avant-source.json"))["components"][0]
    arch = sorted(s["sig"] for x in a["attestations"] for s in x["signatures"])
    nous = sorted(extraction(r[5]))
    print(f"R1 verdict archivé du 03/11 : {len(arch)} signatures, les mêmes que les nôtres : {arch == nous} ; violations archivées {sorted(v['metadata']['code'] for v in a.get('violations') or [])}, succès {len(a.get('successes') or [])}")
    # f5e6bcb0 : image réelle, enveloppes réelles, signature d'image reprise du verdict archivé (charge utile de Chains reconstruite)
    DF5 = "sha256:" + k.D
    tag = next((m["annotations"].get("org.opencontainers.image.ref.name") for m in json.loads((LF / "index.json").read_text())["manifests"] if m["digest"] == DF5), None)
    print("f5e6bcb0 dans le layout :", tag)
    layout(LF, tag or DF5, "builds/sample-app", "@" + DF5 if not tag else f":{tag}")
    B.z.att("builds/sample-app", DF5, lignes("sample-app-f5e6bcb0.att.jsonl"))
    for verdict in ("porte-ba-webhook", "porte-ba-rattrapage"):
        x = json.load(open(C / f"reel/{verdict}.json"))["components"][0]
        print(f"{verdict} : {len(x.get('signatures') or [])} signature(s) d'image, {len(x['attestations'])} attestations")
        charge = json.dumps({"critical": {"identity": {"docker-reference": x["containerImage"].split("@")[0]}, "image": {"docker-manifest-digest": DF5}, "type": "cosign container image signature"}, "optional": None}, separators=(",", ":")).encode()
        for s in x.get("signatures") or []:
            (B.z.d / "s").write_bytes(base64.b64decode(s["sig"]))
            v = subprocess.run(["openssl", "dgst", "-sha256", "-verify", str(B.z.d / "actuelle.pub"), "-signature", str(B.z.d / "s")], input=charge, capture_output=True, text=False)
            print("  signature d'image vérifiée sur la charge reconstruite :", v.stdout.decode().strip())
            if v.returncode == 0:
                B.z.couches("builds/sample-app", DF5, "sig", [(charge, "application/vnd.dev.cosign.simplesigning.v1+json", {"dev.cosignproject.cosign/signature": s["sig"]})])
    c5 = {**c3, "ref": f"{k.DEPOT}@{DF5}"}
    dire("R2 f5e6bcb0, clé actuelle, source attendue", c5, "actuelle.pub")
    dire("R2 f5e6bcb0, clé actuelle, sans source", {**c5, "source": {}}, "actuelle.pub")
    dire("R2 f5e6bcb0, clé actuelle, mauvaise révision", {**c5, "source": src("d" * 40)}, "actuelle.pub")
    dire("R2 f5e6bcb0, clé d'alors", c5, "ancienne.pub")
    B.z.efface("builds/fermetures/sample-app", f"sha256-{k.F}.att")
    dire("R2 f5e6bcb0, fermeture sans attestation", c5, "actuelle.pub")
    B.z.efface("builds/sample-app", f"sha256-{DF5[7:]}.sig")
    dire("R2 f5e6bcb0, sans signature d'image ni fermeture", c5, "actuelle.pub")


{"bundles": bundles, "reel": reel}[QUOI]()
B.z.fin()
