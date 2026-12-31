#!/usr/bin/env python3
"""Brique 22, étape C, préparation du choix 6 : une note FDO_PACKAGING_METADATA dans le binaire rend-elle valkey visible au scan ?

Hôte seul, sans réseau (lancer sous unshare -rn). Prend le vrai valkey-server construit à l'étape C, y ajoute la note standard des
binaires ELF (section .note.package, celle qu'écrit ld --package-metadata), puis joue Syft et Grype comme scanner.sh : CycloneDX, puis grype
sur le SBOM. Version déclarée 8.0.0, fausse exprès : témoin positif. Aucun binaire n'est exécuté.
Usage : python3 -I valkey-note.py <valkey-server> <dossier de travail, absent> <base Grype> <syft> <grype>
"""
import json
import os
import struct
import subprocess
import sys

binaire, w, base, syft, grype = sys.argv[1:]
CPE = "cpe:2.3:a:lfprojects:valkey:{}:*:*:*:*:*:*:*"
N = {"name": "valkey", "version": "8.0.0"}
CAS = {
    "sans note": None,
    "nom et version": {"type": "generic", **N},
    "champ appCpe (norme systemd)": {"type": "generic", **N, "appCpe": CPE.format("8.0.0")},
    "champ cpe (lu par Syft)": {"type": "generic", **N, "cpe": CPE.format("8.0.0")},
    "champ purl github": {"type": "generic", **N, "purl": "pkg:github/valkey-io/valkey@8.0.0"},
    "tous les champs": {"type": "generic", **N, "cpe": CPE.format("8.0.0"), "appCpe": CPE.format("8.0.0"), "vendor": "lfprojects", "system": "lfprojects"},
    "version 9.2.2, tous les champs": {"type": "generic", "name": "valkey", "version": "9.2.2", "cpe": CPE.format("9.2.2"), "appCpe": CPE.format("9.2.2")},
}
env = {"PATH": "/usr/bin:/bin", "HOME": w, "SYFT_CHECK_FOR_APP_UPDATE": "false", "GRYPE_CHECK_FOR_APP_UPDATE": "false", "GRYPE_DB_AUTO_UPDATE": "false",
       "GRYPE_DB_VALIDATE_AGE": "false", "GRYPE_DB_CACHE_DIR": base}


def jouer(*a):
    r = subprocess.run(a, env=env, capture_output=True, text=True, check=False)
    if r.returncode:
        sys.exit(f"KO {a[0]} : {r.returncode} {r.stderr[:300]}")
    return r.stdout


os.makedirs(w)
print(jouer(syft, "--version").strip(), ";", jouer(grype, "--version").strip())
for i, (nom, note) in enumerate(CAS.items()):
    d = f"{w}/{i}"
    os.makedirs(d + "/racine/usr/bin")
    cible = d + "/racine/usr/bin/valkey-server"
    if note is None:
        jouer("/usr/bin/cp", binaire, cible)
    else:
        x = json.dumps(note, separators=(",", ":")).encode() + b"\0"
        with open(d + "/note", "wb") as f:
            f.write(struct.pack("<III", 4, len(x), 0xCAFE1A7E) + b"FDO\0" + x + b"\0" * (-len(x) % 4))
        jouer("/usr/bin/objcopy", "--add-section", f".note.package={d}/note", "--set-section-flags", ".note.package=noload,readonly", binaire, cible)
    jouer(syft, "scan", f"dir:{d}/racine", "-o", f"cyclonedx-json={d}/sbom.json", "-q")
    c = [x for x in json.load(open(d + "/sbom.json")).get("components", []) if x["type"] != "file"]
    jouer(grype, f"sbom:{d}/sbom.json", "-o", "json", "--file", d + "/grype.json", "-q")
    m = json.load(open(d + "/grype.json"))["matches"]
    v = c[0] if c else {}
    cpes = [v.get("cpe", "")] + [p["value"] for p in v.get("properties", []) if p["name"] == "syft:cpe23"]
    print(f"{nom} : {len(c)} composant(s) {v.get('name', '')} {v.get('version', '')} {v.get('purl', '')} ; CPE {sorted({':'.join(z.split(':')[3:5]) for z in cpes if z})} ; {len(m)} avis")
