#!/usr/bin/env python3
"""Brique 22 : image de build pour le C, tirée de l'image signée sbuild-debian13 (627a3614), sans réseau et sans rien installer.

L'archive opt/sbuild/trixie-amd64.tar de cette image est un système Debian 13 complet (gcc 14, make, libc6-dev). Elle devient ici, octet pour
octet, l'unique couche d'une image OCI : le digest de la couche est donc l'empreinte de ce fichier, relisible par qui a l'image signée.
Usage : python3 -I image-c.py <layout de sbuild-debian13> <dossier de sortie, absent>
Toutes les empreintes de la source sont vérifiées. Ne signe rien, ne publie rien.
"""
import hashlib
import json
import os
import sys
import tarfile

SOURCE = "sha256:627a3614d734941c33108f0936edc5b3ee8029f1dd04bd270b70d2339569726e"
FICHIER = "opt/sbuild/trixie-amd64.tar"
source, sortie = sys.argv[1:]


def blob(d):
    return os.path.join(source, "blobs", *d.split(":"))


def somme(f, dest=None):
    h, n = hashlib.sha256(), 0
    while b := f.read(1 << 20):
        h.update(b)
        n += len(b)
        if dest:
            dest.write(b)
    return "sha256:" + h.hexdigest(), n


def lire(d):
    b = open(blob(d), "rb").read()
    assert "sha256:" + hashlib.sha256(b).hexdigest() == d, f"{d} : contenu altéré"
    return json.loads(b)


couche = lire(SOURCE)["layers"][-1]["digest"]
with open(blob(couche), "rb") as f:
    assert somme(f)[0] == couche, f"{couche} : contenu altéré"
b = os.path.join(sortie, "blobs/sha256")
os.makedirs(b)
with tarfile.open(blob(couche)) as t:
    assert [m.name for m in t if m.isfile()] == [FICHIER], "couche inattendue"
with tarfile.open(blob(couche)) as t, open(os.path.join(sortie, "couche"), "wb") as g:
    digest, taille = somme(t.extractfile(FICHIER), g)
os.rename(os.path.join(sortie, "couche"), os.path.join(b, digest[7:]))


def poser(x):
    d = json.dumps(x, sort_keys=True, separators=(",", ":")).encode()
    h = hashlib.sha256(d).hexdigest()
    with open(os.path.join(b, h), "wb") as g:
        g.write(d)
    return {"digest": "sha256:" + h, "size": len(d)}


config = poser({"architecture": "amd64", "os": "linux", "config": {"Env": ["PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"]},
                "rootfs": {"type": "layers", "diff_ids": [digest]}})
M = "application/vnd.oci.image."
manifeste = poser({"schemaVersion": 2, "mediaType": M + "manifest.v1+json", "config": {"mediaType": M + "config.v1+json", **config},
                   "layers": [{"mediaType": M + "layer.v1.tar", "digest": digest, "size": taille}],
                   "annotations": {"org.opencontainers.image.base.digest": SOURCE}})
with open(os.path.join(sortie, "index.json"), "w", encoding="utf-8") as g:
    json.dump({"schemaVersion": 2, "mediaType": M + "index.v1+json", "manifests": [{"mediaType": M + "manifest.v1+json", **manifeste}]}, g)
with open(os.path.join(sortie, "oci-layout"), "w", encoding="utf-8") as g:
    g.write('{"imageLayoutVersion":"1.0.0"}')
print(manifeste["digest"], digest, taille)
