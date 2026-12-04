"""Convertit la liste rpm contrôlée de la 05 (resultats/m4b-liste.txt : adresse, sha256, taille ; 222 rpm du buildroot de Rocky 9.7,
tirés des primary vérifiés de vault 9.7) en rpms.lock.yaml, la forme de rpm-lockfile-prototype que lisent Hermeto et « closure fetch ».
repoid : nom du dépôt dans l'adresse, en minuscules (baseos, appstream) ; nom et evr tirés du nom de fichier (pas d'époque : elle
n'y figure pas). Rien n'est lu sur le réseau.

Usage : python3 -I verrou_rpm.py <m4b-liste.txt> <rpms.lock.yaml>
"""
import re
import sys

liste, sortie = sys.argv[1:3]
motif = re.compile(r"https://dl\.rockylinux\.org/vault/rocky/9\.7/(BaseOS|AppStream)/x86_64/os/Packages/./([^/]+)\.(x86_64|noarch)\.rpm")
l = ["lockfileVersion: 1", "lockfileVendor: redhat", "arches:", "- arch: x86_64", "  packages:"]
n = 0
for ligne in open(liste, encoding="utf-8"):
    c = ligne.split()
    if not c:
        continue
    url, sha, taille = c
    m = motif.fullmatch(url)
    assert m and re.fullmatch(r"[0-9a-f]{64}", sha) and taille.isdigit(), ligne
    nvr = m.group(2)
    nom, version, release = nvr.rsplit("-", 2)
    l += [f"  - url: {url}", f"    repoid: {m.group(1).lower()}", f"    size: {taille}", f"    checksum: sha256:{sha}",
          f"    name: {nom}", f"    evr: {version}-{release}"]
    n += 1
l += ["  source: []", "  module_metadata: []"]
open(sortie, "w", encoding="utf-8").write("\n".join(l) + "\n")
print(f"{n} paquets")
