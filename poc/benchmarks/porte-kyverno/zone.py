"""Registre jetable du jalon 3 : Zot en TLS sous sc-stockage.poc.test:5000, dans un espace réseau, de montage et de processus vide
(unshare -rnm). Écrit ce que Chains écrit (image, .sig, .att) et des bundles au nouveau format. Clés d'essai jetables, aucune de la
plateforme. Bibliothèque standard, openssl et zot."""
import base64, hashlib, json, os, pathlib, shutil, ssl, subprocess, time, urllib.error, urllib.request

HOTE = "sc-stockage.poc.test"
REG = f"{HOTE}:5000"
MANIFESTE = "application/vnd.oci.image.manifest.v1+json"
DSSE, BUNDLE = "application/vnd.dsse.envelope.v1+json", "application/vnd.dev.sigstore.bundle.v0.3+json"


def sha(b):
    return "sha256:" + hashlib.sha256(b).hexdigest()


def lance(*a, entree=None):
    p = subprocess.run(a, input=entree, capture_output=True)
    if p.returncode:
        raise SystemExit(f"KO   {a[:3]} : {p.stderr.decode(errors='replace')[-400:]}")
    return p.stdout


class Zone:
    def __init__(self, d, zot):
        self.d = pathlib.Path(d)
        shutil.rmtree(self.d, ignore_errors=True)
        (self.d / "zot").mkdir(parents=True)
        self.ca = self.d / "ca.crt"
        lance("ip", "link", "set", "lo", "up")
        hosts = self.d / "hosts"
        hosts.write_text(f"127.0.0.1 localhost {HOTE}\n")
        lance("mount", "--bind", str(hosts), "/etc/hosts")
        p = self.d / "pki"
        p.mkdir()
        lance("openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:P-256", "-nodes", "-days", "2", "-subj", "/CN=essai", "-keyout", str(p / "ca.key"), "-out", str(self.ca),
              "-addext", "basicConstraints=critical,CA:TRUE", "-addext", "keyUsage=critical,keyCertSign,cRLSign")
        lance("openssl", "req", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:P-256", "-nodes", "-subj", f"/CN={HOTE}", "-keyout", str(p / "zot.key"), "-out", str(p / "zot.csr"))
        (p / "ext").write_text(f"subjectAltName=DNS:{HOTE}\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid\n")
        lance("openssl", "x509", "-req", "-in", str(p / "zot.csr"), "-CA", str(self.ca), "-CAkey", str(p / "ca.key"), "-CAcreateserial", "-days", "2", "-extfile", str(p / "ext"), "-out", str(p / "zot.crt"))
        (self.d / "zot.json").write_text(json.dumps({"distSpecVersion": "1.1.1", "storage": {"rootDirectory": str(self.d / "zot"), "gc": False, "dedupe": False},
                                                     "http": {"address": "127.0.0.1", "port": "5000", "tls": {"cert": str(p / "zot.crt"), "key": str(p / "zot.key")}}, "log": {"level": "error"}}))
        self.p = subprocess.Popen([zot, "serve", str(self.d / "zot.json")], stdout=open(self.d / "zot.log", "wb"), stderr=subprocess.STDOUT)
        self.ctx = ssl.create_default_context(cafile=str(self.ca))
        dernier = None
        for _ in range(100):
            try:
                self.http("GET", "/v2/")
                return
            except (urllib.error.URLError, ConnectionError) as x:
                dernier = x
                time.sleep(0.3)
        self.fin()
        raise SystemExit(f"KO   Zot ne répond pas : {dernier} {(self.d / 'zot.log').read_text()[-300:]}")

    def fin(self):
        self.p.terminate()
        self.p.wait()

    def http(self, methode, chemin, corps=None, genre="application/octet-stream"):
        r = urllib.request.Request(chemin if chemin.startswith("http") else f"https://{REG}{chemin}", data=corps, method=methode, headers={"Content-Type": genre} if corps is not None else {})
        with urllib.request.urlopen(r, context=self.ctx, timeout=30) as f:
            return f.status, dict(f.headers), f.read()

    def blob(self, depot, b):
        l = self.http("POST", f"/v2/{depot}/blobs/uploads/", b"")[1]["Location"]
        self.http("PUT", l + ("&" if "?" in l else "?") + "digest=" + sha(b), b)
        return {"digest": sha(b), "size": len(b)}

    def manifeste(self, depot, m, etiquette=None):
        b = json.dumps(m).encode()
        self.http("PUT", f"/v2/{depot}/manifests/{etiquette or sha(b)}", b, MANIFESTE)
        return sha(b)

    def efface(self, depot, etiquette):
        try:
            self.http("DELETE", f"/v2/{depot}/manifests/{etiquette}")
        except urllib.error.HTTPError as x:
            if x.code != 404:
                raise

    def image(self, depot, texte):
        c = self.blob(depot, json.dumps({"architecture": "amd64", "os": "linux", "config": {}, "rootfs": {"type": "layers", "diff_ids": [sha(texte.encode())]}}).encode())
        l = self.blob(depot, texte.encode())
        return self.manifeste(depot, {"schemaVersion": 2, "mediaType": MANIFESTE, "config": {"mediaType": "application/vnd.oci.image.config.v1+json", **c},
                                      "layers": [{"mediaType": "application/vnd.oci.image.layer.v1.tar", **l}]}, "v1")

    def cle(self, nom):
        s, p = self.d / f"{nom}.key", self.d / f"{nom}.pub"
        lance("openssl", "genpkey", "-algorithm", "EC", "-pkeyopt", "ec_paramgen_curve:P-256", "-out", str(s))
        lance("openssl", "pkey", "-in", str(s), "-pubout", "-out", str(p))
        return nom

    def signe(self, cle, b):
        return base64.b64encode(lance("openssl", "dgst", "-sha256", "-sign", str(self.d / f"{cle}.key"), entree=b)).decode()

    def dsse(self, cles, enonce, genre="application/vnd.in-toto+json"):
        b = enonce if isinstance(enonce, bytes) else json.dumps(enonce).encode()
        pae = b"DSSEv1 %d %s %d %s" % (len(genre), genre.encode(), len(b), b)
        return {"payloadType": genre, "payload": base64.b64encode(b).decode(), "signatures": [{"keyid": "", "sig": self.signe(c, pae)} for c in ([cles] if isinstance(cles, str) else cles)]}

    def couches(self, depot, digest, suffixe, l):
        """Étiquette .att ou .sig : une couche par élément (octets, type, annotations), au format de cosign avant les bundles."""
        x = [{"mediaType": t, **self.blob(depot, b), "annotations": a} for b, t, a in l]
        c = self.blob(depot, json.dumps({"architecture": "", "os": "", "config": {}, "rootfs": {"type": "layers", "diff_ids": [y["digest"] for y in x]}}).encode())
        self.manifeste(depot, {"schemaVersion": 2, "mediaType": MANIFESTE, "config": {"mediaType": "application/vnd.oci.image.config.v1+json", **c}, "layers": x}, f"sha256-{digest[7:]}.{suffixe}")

    def att(self, depot, digest, enveloppes):
        vide = {"dev.cosignproject.cosign/signature": "", "dev.sigstore.cosign/certificate": "", "dev.sigstore.cosign/chain": ""}
        self.couches(depot, digest, "att", [(e if isinstance(e, bytes) else json.dumps(e).encode(), DSSE, vide) for e in enveloppes])

    def sig(self, depot, digest, cles, reference=None):
        b = json.dumps({"critical": {"identity": {"docker-reference": reference or f"{REG}/{depot}"}, "image": {"docker-manifest-digest": digest}, "type": "cosign container image signature"}, "optional": None}).encode()
        self.couches(depot, digest, "sig", [(b, "application/vnd.dev.cosign.simplesigning.v1+json", {"dev.cosignproject.cosign/signature": self.signe(c, b)}) for c in cles])

    def bundle(self, depot, digest, cle, enveloppe, type_predicat, sujet=None):   # sujet : dépôt de l'image, si ce n'est pas celui-ci
        der = lance("openssl", "pkey", "-pubin", "-in", str(self.d / f"{cle}.pub"), "-outform", "DER")
        b = json.dumps({"mediaType": BUNDLE, "verificationMaterial": {"publicKey": {"hint": base64.b64encode(hashlib.sha256(der).digest()).decode()}}, "dsseEnvelope": enveloppe}).encode()
        n = len(self.http("GET", f"/v2/{sujet or depot}/manifests/{digest}")[2])
        return self.manifeste(depot, {"schemaVersion": 2, "mediaType": MANIFESTE, "artifactType": BUNDLE, "config": {"mediaType": "application/vnd.oci.empty.v1+json", **self.blob(depot, b"{}")},
                                      "layers": [{"mediaType": BUNDLE, **self.blob(depot, b)}], "subject": {"mediaType": MANIFESTE, "digest": digest, "size": n},
                                      "annotations": {"dev.sigstore.bundle.content": "dsse-envelope", "dev.sigstore.bundle.predicateType": type_predicat}})


def outils():
    """Chemins donnés par l'appelant (mise, hors de l'espace vide)."""
    return {n: os.environ[f"PORTE_{n.upper()}"] for n in ("zot", "cosign")}
