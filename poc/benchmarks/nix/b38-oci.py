"""Jalon B38 (30/11/2026) : archive Docker de dockerTools (tar.gz) vers une disposition OCI (image-layout 1.0.0), dans une
dérivation Nix. Le digest du manifeste devient ainsi une sortie de la construction, au lieu de dépendre de l'outil de poussée.
Usage : python3 -I b38-oci.py <archive.tar.gz> <sortie> <étiquette>
- configuration : octets identiques à ceux de l'archive (mêmes diff_ids, même date 1970) ;
- couches : chaque layer.tar compressé par gzip, niveau 9, mtime 0, sans nom de fichier ; son sha256 non compressé doit
  être égal au diff_id de la configuration, sinon arrêt ;
- manifeste OCI sans annotation ni date ; index.json avec la seule étiquette org.opencontainers.image.ref.name.
JSON écrit avec des clés triées et sans espace : mêmes octets d'un passage à l'autre."""
import gzip, hashlib, json, os, sys, tarfile

src, out, etiquette = sys.argv[1:4]
J = lambda o: json.dumps(o, sort_keys=True, separators=(",", ":")).encode()
blobs = os.path.join(out, "blobs", "sha256")
os.makedirs(blobs)


def blob(data):
    h = hashlib.sha256(data).hexdigest()
    with open(os.path.join(blobs, h), "wb") as f:
        f.write(data)
    return {"digest": "sha256:" + h, "size": len(data)}


with tarfile.open(src, "r:gz") as t:
    def lire(n):
        f = t.extractfile(t.getmember(n))
        assert f is not None, "pas un fichier : " + n
        return f.read()
    m = json.loads(lire("manifest.json"))
    assert len(m) == 1, "une seule image attendue"
    conf_octets = lire(m[0]["Config"])
    diff_ids = json.loads(conf_octets)["rootfs"]["diff_ids"]
    assert len(diff_ids) == len(m[0]["Layers"])
    couches = []
    for nom, d in zip(m[0]["Layers"], diff_ids):
        brut = lire(nom)
        assert "sha256:" + hashlib.sha256(brut).hexdigest() == d, "diff_id différent : " + nom
        couches.append(dict(blob(gzip.compress(brut, compresslevel=9, mtime=0)),
                            mediaType="application/vnd.oci.image.layer.v1.tar+gzip"))

conf = dict(blob(conf_octets), mediaType="application/vnd.oci.image.config.v1+json")
man = {"schemaVersion": 2, "mediaType": "application/vnd.oci.image.manifest.v1+json", "config": conf, "layers": couches}
md = dict(blob(J(man)), mediaType="application/vnd.oci.image.manifest.v1+json",
          annotations={"org.opencontainers.image.ref.name": etiquette})
with open(os.path.join(out, "index.json"), "wb") as f:
    f.write(J({"schemaVersion": 2, "mediaType": "application/vnd.oci.image.index.v1+json", "manifests": [md]}))
with open(os.path.join(out, "oci-layout"), "wb") as f:
    f.write(J({"imageLayoutVersion": "1.0.0"}))
print("B38 : manifeste %s ; %d couches, %d octets compressés ; configuration %s"
      % (md["digest"], len(couches), sum(c["size"] for c in couches), conf["digest"]))
