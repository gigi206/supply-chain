#!/usr/bin/env python3
"""Brique 22, étape C, préparation du choix 6 : un SBOM CycloneDX posé dans l'image par la recette rend-il valkey visible au scan ?

Hôte seul, sans réseau (lancer sous unshare -rn). Fabrique des images OCI d'une couche (valkey-server réel et le SBOM), puis joue Syft sur
l'image, comme scanner.sh (oci-dir, CycloneDX), et Grype sur le SBOM obtenu. Version 8.0.0 : fausse exprès, témoin positif. Rien n'est exécuté.
Usage : python3 -I valkey-sbom.py <valkey-server> <dossier de travail, absent> <base Grype> <syft> <grype>
"""
import hashlib
import io
import json
import os
import subprocess
import sys
import tarfile

binaire, w, base, syft, grype = sys.argv[1:]
env = {"PATH": "/usr/bin:/bin", "HOME": w, "SYFT_CHECK_FOR_APP_UPDATE": "false", "GRYPE_CHECK_FOR_APP_UPDATE": "false", "GRYPE_DB_AUTO_UPDATE": "false",
       "GRYPE_DB_VALIDATE_AGE": "false", "GRYPE_DB_CACHE_DIR": base}


def jouer(*a):
    r = subprocess.run(a, env=env, capture_output=True, text=True, check=False)
    if r.returncode:
        sys.exit(f"KO {a[0]} : {r.returncode} {r.stderr[:300]}")
    return r.stdout


def bom(version, *autres):
    c = [("valkey", version, f"cpe:2.3:a:lfprojects:valkey:{version}:*:*:*:*:*:*:*"), *autres]
    return json.dumps({"bomFormat": "CycloneDX", "specVersion": "1.6", "version": 1, "components": [
        {"type": "application", "bom-ref": n, "name": n, "version": v, "purl": f"pkg:generic/{n}@{v}", "cpe": cpe} for n, v, cpe in c]}).encode()


def image(d, fichiers):
    b = d + "/blobs/sha256/"
    os.makedirs(b)
    t = io.BytesIO()
    with tarfile.open(fileobj=t, mode="w") as f:
        for nom, x in fichiers.items():
            i = tarfile.TarInfo(nom)
            i.size, i.mode = len(x), 0o755
            f.addfile(i, io.BytesIO(x))

    def poser(x):
        h = hashlib.sha256(x).hexdigest()
        open(b + h, "wb").write(x)
        return {"digest": "sha256:" + h, "size": len(x)}
    M = "application/vnd.oci.image."
    c = poser(t.getvalue())
    g = poser(json.dumps({"architecture": "amd64", "os": "linux", "config": {}, "rootfs": {"type": "layers", "diff_ids": [c["digest"]]}}).encode())
    m = poser(json.dumps({"schemaVersion": 2, "mediaType": M + "manifest.v1+json", "config": {"mediaType": M + "config.v1+json", **g},
                          "layers": [{"mediaType": M + "layer.v1.tar", **c}]}).encode())
    open(d + "/index.json", "w").write(json.dumps({"schemaVersion": 2, "manifests": [{"mediaType": M + "manifest.v1+json", **m}]}))
    open(d + "/oci-layout", "w").write('{"imageLayoutVersion":"1.0.0"}')


LUA = ("lua", "5.1.5", "cpe:2.3:a:lua:lua:5.1.5:*:*:*:*:*:*:*")
CAS = {"sans SBOM": (None, []), "SBOM 8.0.0, options de scanner.sh": (bom("8.0.0"), []),
       "SBOM 8.0.0, catalogueur de SBOM ajouté": (bom("8.0.0"), ["--select-catalogers", "+sbom-cataloger"]),
       "SBOM 8.0.0 et lua 5.1.5, catalogueur ajouté": (bom("8.0.0", LUA), ["--select-catalogers", "+sbom-cataloger"]),
       "SBOM 9.2.2, catalogueur ajouté": (bom("9.2.2"), ["--select-catalogers", "+sbom-cataloger"])}
os.makedirs(w)
print(jouer(syft, "--version").strip(), ";", jouer(grype, "--version").strip())
for i, (nom, (s, options)) in enumerate(CAS.items()):
    d = f"{w}/{i}"
    image(d + "/image", {"usr/bin/valkey-server": open(binaire, "rb").read(), **({"usr/share/sbom/valkey.cdx.json": s} if s else {})})
    jouer(syft, "scan", f"oci-dir:{d}/image", *options, "-o", f"cyclonedx-json={d}/sbom.json", "-q")
    c = [x for x in json.load(open(d + "/sbom.json")).get("components", []) if x["type"] not in ("file", "operating-system")]
    jouer(grype, f"sbom:{d}/sbom.json", "-o", "json", "--file", d + "/grype.json", "-q")
    m = json.load(open(d + "/grype.json"))["matches"]
    par = {n: sum(x["artifact"]["name"] == n for x in m) for n in sorted({x["artifact"]["name"] for x in m})}
    print(f"{nom} : {[(v['name'], v.get('version'), v.get('purl'), v.get('cpe')) for v in c]} ; {len(m)} avis {par or ''}")
