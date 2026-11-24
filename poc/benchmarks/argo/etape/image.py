#!/usr/bin/env python3
"""Image OCI d'un seul binaire, reproductible au bit près (dates nulles, couche non compressée).

Usage : image.py <binaire> <nom dans l'image> <dossier de layout>. Affiche le digest du manifeste.
"""
import hashlib
import io
import json
import pathlib
import sys
import tarfile

binaire, nom, out = pathlib.Path(sys.argv[1]).read_bytes(), sys.argv[2], pathlib.Path(sys.argv[3])
blobs = out / "blobs/sha256"
blobs.mkdir(parents=True)


def poser(b):
    d = hashlib.sha256(b).hexdigest()
    (blobs / d).write_bytes(b)
    return {"digest": "sha256:" + d, "size": len(b)}


t = io.BytesIO()
with tarfile.open(fileobj=t, mode="w", format=tarfile.USTAR_FORMAT) as tar:
    i = tarfile.TarInfo(nom)
    i.size, i.mode, i.mtime = len(binaire), 0o755, 0
    tar.addfile(i, io.BytesIO(binaire))
couche = poser(t.getvalue())
conf = poser(json.dumps({"architecture": "amd64", "os": "linux", "created": "1970-01-01T00:00:00Z",
                         "config": {"Entrypoint": ["/" + nom], "User": "65532:65532"},
                         "rootfs": {"type": "layers", "diff_ids": [couche["digest"]]}}, sort_keys=True).encode())
M = "application/vnd.oci.image."
man = poser(json.dumps({"schemaVersion": 2, "mediaType": M + "manifest.v1+json", "config": {"mediaType": M + "config.v1+json", **conf},
                        "layers": [{"mediaType": M + "layer.v1.tar", **couche}]}, sort_keys=True).encode())
(out / "oci-layout").write_text('{"imageLayoutVersion":"1.0.0"}')
(out / "index.json").write_text(json.dumps({"schemaVersion": 2, "mediaType": M + "index.v1+json",
                                            "manifests": [{"mediaType": M + "manifest.v1+json", **man}]}))
print(man["digest"])
