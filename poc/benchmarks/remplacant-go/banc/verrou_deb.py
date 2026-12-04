"""Convertit le verrou deb de la plateforme (poc/packaging/verrou-deb.txt : nom, version, architecture, sha256, taille, chemin du pool)
en debs.lock.yaml, la forme que lit « closure fetch » pour le type deb. L'instantané et le sha256 de l'InRelease sont ceux de la 06
(s4b.sh, l. 38-39 : signataires vérifiés en S1). Rien n'est lu sur le réseau ; l'adresse passe en https (même instantané).

Usage : python3 -I verrou_deb.py <verrou-deb.txt> <instantané https> <sha256 de l'InRelease> <debs.lock.yaml>
"""
import re
import sys

verrou, instantane, inrelease, sortie = sys.argv[1:5]
assert re.fullmatch(r"https://snapshot\.debian\.org/archive/debian/\d{8}T\d{6}Z", instantane), instantane
assert re.fullmatch(r"[0-9a-f]{64}", inrelease), inrelease
l = ["lockfileVersion: 1", "lockfileVendor: debian", "repositories:", "- id: debian", f"  url: {instantane}", "  suite: trixie",
     "  components: main", "  architectures: amd64", f"  inrelease: sha256:{inrelease}", "packages:"]
n = 0
for ligne in open(verrou, encoding="utf-8"):
    c = ligne.split()
    if not c:
        continue
    nom, version, arch, sha, taille, chemin = c
    assert re.fullmatch(r"[0-9a-f]{64}", sha) and taille.isdigit() and chemin.startswith("pool/"), ligne
    l += ["- repository: debian", f"  name: {nom}", f"  version: '{version}'", f"  architecture: {arch}", f"  filename: {chemin}",
          f"  checksum: sha256:{sha}", f"  size: '{taille}'"]
    n += 1
open(sortie, "w", encoding="utf-8").write("\n".join(l) + "\n")
print(f"{n} paquets")
