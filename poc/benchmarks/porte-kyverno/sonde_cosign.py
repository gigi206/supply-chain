"""Sonde K1 à K9 : ce que cosign rend des attestations d'une image, dans la zone jetable (zone.py). Rien n'est jugé ici.
Usage : par bout.sh sonde (PORTE_ZOT, PORTE_COSIGN ; unshare -rnm)."""
import base64, collections, hashlib, importlib.util, json, pathlib, subprocess, sys

ICI, C = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1])


def charger(nom):
    s = importlib.util.spec_from_file_location(nom, ICI / f"{nom}.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


z, k = charger("zone"), charger("cas_image")
V1, V02, AUTRE_TYPE = "https://slsa.dev/provenance/v1", "https://slsa.dev/provenance/v0.2", "https://x.example/y"
O = z.outils()
zone = z.Zone(C / "travail-zone", O["zot"])
CHAINS, AUTRE = zone.cle("chains"), zone.cle("autre")
(zone.d / "home").mkdir()


def cosign(sous, ref, *opts, cle=CHAINS, env=None):
    p = subprocess.run([O["cosign"], sous, "--key", str(zone.d / f"{cle}.pub"), "--insecure-ignore-tlog", "--registry-cacert", str(zone.ca), *opts, ref], capture_output=True, text=True, timeout=120,
                       env={"PATH": "/usr/bin:/bin", "HOME": str(zone.d / "home"), **(env or {})})
    l = []
    for x in p.stdout.splitlines():
        try:
            l.append(json.loads(x))
        except ValueError:
            pass
    err = next((x for x in p.stderr.splitlines() if x.startswith(("Error", "error"))), "").strip()
    return p.returncode, l, err, p.stderr


def enonce(digest, n, type_=V1, sujet=None, **plus):
    return {"_type": "https://in-toto.io/Statement/v1", "subject": [{"name": sujet or f"{z.REG}/builds/app", "digest": {"sha256": digest[7:]}}], "predicateType": type_, "predicate": {"n": n, **plus}}


n_img = 0


def image():
    global n_img
    n_img += 1
    depot = f"builds/e{n_img}"
    return depot, zone.image(depot, f"essai {n_img}")


def rendus(l):
    """Numéros (predicate.n) des énoncés rendus."""
    r = []
    for x in l:
        try:
            r.append(json.loads(base64.b64decode(x["payload"]))["predicate"].get("n", "?"))
        except (KeyError, ValueError, TypeError):
            r.append("illisible")
    return sorted(map(str, r))


def dire(nom, depot, d, *opts, **kw):
    code, l, err, brut = cosign("verify-attestation", f"{z.REG}/{depot}@{d}", *opts, **kw)
    print(f"{nom}|code {code}|rendus {rendus(l)}|{err[:230]}", flush=True)
    return code, l


print("#", subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip(), subprocess.run([O["cosign"], "version"], capture_output=True, text=True, env={"HOME": str(zone.d / "home")}).stdout.split("GitVersion:")[-1].split()[0])
T1 = ("--type", "slsaprovenance1")
# K1, K2 : types
dp, d = image()
zone.att(dp, d, [zone.dsse(CHAINS, enonce(d, 1)), zone.dsse(CHAINS, enonce(d, 2)), zone.dsse(CHAINS, enonce(d, 3)), zone.dsse(CHAINS, enonce(d, 4, V02)), zone.dsse(CHAINS, enonce(d, 5, AUTRE_TYPE)), zone.dsse(CHAINS, enonce(d, 6, "https://slsa.dev/provenance/v1.1"))])
dire("K1 sans --type (6 attestations : v1 ×3, v0.2, autre, v1.1)", dp, d)
dire("K2 slsaprovenance1", dp, d, *T1)
for t in ("slsaprovenance02", "slsaprovenance", V1, V02, AUTRE_TYPE, "custom"):
    dire(f"K1 --type {t}", dp, d, "--type", t)
# K3 : autre clé, contenu altéré
dp, d = image()
alteree = zone.dsse(CHAINS, enonce(d, 2))
alteree["payload"] = base64.b64encode(json.dumps(enonce(d, "altere")).encode()).decode()
zone.att(dp, d, [zone.dsse(AUTRE, enonce(d, 1)), alteree, zone.dsse(CHAINS, enonce(d, 3)), zone.dsse([AUTRE, CHAINS], enonce(d, 4)), zone.dsse([CHAINS, AUTRE], enonce(d, 5)), zone.dsse(CHAINS, enonce(d, 6), "application/json")])
dire("K3 autre clé 1, altérée 2, bonne 3, deux signatures 4 et 5, payloadType json 6", dp, d, *T1)
dp, d = image()
zone.att(dp, d, [zone.dsse(AUTRE, enonce(d, 1))])
dire("K3 autre clé seule", dp, d, *T1)
# K4 : octets
dp, d = image()
brut = json.dumps(enonce(d, 1, zeta="é", nombre=12345678901234567890), indent=3, ensure_ascii=False).encode() + b"\n"
zone.att(dp, d, [zone.dsse(CHAINS, brut)])
_, l = dire("K4 octets", dp, d, *T1)
print("K4 contenu rendu égal aux octets signés :", bool(l) and base64.b64decode(l[0]["payload"]) == brut, "; clés de la ligne :", sorted(l[0]) if l else None, "; signature rendue :", bool(l) and l[0].get("signatures") == zone_sig if (zone_sig := (l[0].get("signatures") if l else None)) else None)
# K5 : sujet
dp, d = image()
autre = "sha256:" + "1" * 64
zone.att(dp, d, [zone.dsse(CHAINS, enonce(d, 1, sujet="autre.example/depot")), zone.dsse(CHAINS, enonce(autre, 2)), zone.dsse(CHAINS, {**enonce(autre, 3), "subject": [{"name": "x", "digest": {"sha256": "1" * 64}}, {"name": "y", "digest": {"sha256": d[7:]}}]}),
                 zone.dsse(CHAINS, {**enonce(d, 4), "subject": []}), zone.dsse(CHAINS, {**enonce(d, 5), "subject": [{"name": "x", "digest": {"sha512": "a" * 128}}]})])
dire("K5 autre nom 1, autre digest 2, deux sujets 3, aucun sujet 4, sha512 5", dp, d, *T1)
# Contenus illisibles à côté d'une bonne
for nom, mauvaise in {"couche non JSON": b"pas du JSON", "énoncé non JSON": zone.dsse(CHAINS, b"pas du JSON"), "énoncé liste": zone.dsse(CHAINS, b"[]"), "sans signatures": {"payloadType": "application/vnd.in-toto+json", "payload": "e30=", "signatures": []}, "couche vide": b"{}"}.items():
    dp, d = image()
    zone.att(dp, d, [mauvaise, zone.dsse(CHAINS, enonce(d, 1))])
    dire(f"K3 {nom} à côté d'une bonne", dp, d, *T1)
dp, d = image()
zone.couches(dp, d, "att", [(json.dumps(zone.dsse(CHAINS, enonce(d, 1))).encode(), "text/plain", {}), (json.dumps(zone.dsse(CHAINS, enonce(d, 2))).encode(), z.DSSE, {})])
dire("K3 couche d'un autre type (1) à côté d'une bonne (2)", dp, d, *T1)
# K6, K6 bis : bundles
dp, d = image()
zone.att(dp, d, [zone.dsse(CHAINS, enonce(d, "att"))])
dire("K6 .att seul", dp, d, *T1)
zone.bundle(dp, d, AUTRE, zone.dsse(AUTRE, enonce(d, "bundle-autre")), V1)
dire("K6 .att et bundle d'une autre clé", dp, d, *T1)
zone.bundle(dp, d, CHAINS, zone.dsse(CHAINS, enonce(d, "bundle-chains")), V1)
dire("K6 bis .att, bundle d'une autre clé et bundle de Chains", dp, d, *T1)
dp, d = image()
zone.att(dp, d, [zone.dsse(CHAINS, enonce(d, "att-recent"))])
zone.sig(dp, d, [CHAINS])
print("signature d'image, .sig seul :", cosign("verify", f"{z.REG}/{dp}@{d}")[0])
zone.bundle(dp, d, CHAINS, zone.dsse(CHAINS, enonce(d, "bundle-ancien")), V1)
dire("K6 bis .att récent et bundle de Chains", dp, d, *T1)
c, l, err, _ = cosign("verify", f"{z.REG}/{dp}@{d}")
print("signature d'image, .sig et bundle d'attestation :", c, err[:200])
dp, d = image()
zone.att(dp, d, [zone.dsse(CHAINS, enonce(d, "att"))])
zone.bundle(dp, d, CHAINS, zone.dsse(CHAINS, enonce(d, "bundle-autre-type", AUTRE_TYPE)), AUTRE_TYPE)
dire("K6 .att v1 et bundle de Chains d'un autre type, --type v1", dp, d, *T1)
# K8 : absences
dp, d = image()
dire("K8 aucune attestation", dp, d, *T1)
zone.att(dp, d, [zone.dsse(CHAINS, enonce(d, 1, V02))])
dire("K8 attestation d'un autre type seulement", dp, d, *T1)
dire("K8 image absente", "builds/absent", "sha256:" + "2" * 64, *T1)
zone.att("builds/absent2", "sha256:" + "3" * 64, [zone.dsse(CHAINS, enonce("sha256:" + "3" * 64, 1))])
dire("K8 image absente, .att présent", "builds/absent2", "sha256:" + "3" * 64, *T1)
code, l, err, _ = cosign("verify-attestation", f"{z.HOTE}:5001/builds/x@{d}", *T1)
print(f"K8 registre injoignable|code {code}|{err[:200]}")
code, l, err, _ = cosign("verify-attestation", f"inconnu.example:5000/builds/x@{d}", *T1)
print(f"K8 nom inconnu|code {code}|{err[:200]}")
# Signature d'image
dp, d = image()
zone.sig(dp, d, [CHAINS], reference="autre.example/depot")
c, l, err, _ = cosign("verify", f"{z.REG}/{dp}@{d}")
print("signature d'image pour un autre nom de dépôt :", c, err[:160], json.dumps(l)[:200])
dp, d = image()
zone.sig(dp, d, [AUTRE])
print("signature d'image d'une autre clé :", *cosign("verify", f"{z.REG}/{dp}@{d}")[::2][:2])
dp, d = image()
zone.sig(dp, d, [AUTRE, CHAINS])
c, l, err, _ = cosign("verify", f"{z.REG}/{dp}@{d}")
print("signature d'image, autre clé et bonne :", c, len(l[0]) if l else 0, "rendue(s)")
zone.fin()
