"""Complément de sun-fichiers (brique 13a, point C1) : lignes de l'en-tête Sun de math/log.go, seul fichier à en-tête Sun lié au
binaire du rpm (sun-fichiers.log), lues dans le golang-src 1.25.9-1.el9_7 de la fermeture du rpm. Rien écrit, rien sur le réseau.
Usage : sun-entete.py <rpm golang-src> <sha256>"""
import hashlib, struct, subprocess, sys

src, sha = sys.argv[1:3]
a = open(src, "rb").read()
assert hashlib.sha256(a).hexdigest() == sha, "sha256 golang-src"


def fin_entete(k):
    assert a[k:k + 4] == b"\x8e\xad\xe8\x01", "magie d'en-tête"
    n, t = struct.unpack(">II", a[k + 8:k + 16])
    return k + 16 + 16 * n + t


k = (fin_entete(96) + 7) & ~7
c = subprocess.run(["zstd", "-dc"], input=a[fin_entete(k):], capture_output=True, check=True).stdout
k, vu = 0, 0
while True:
    h = c[k:k + 110]
    assert h[:6] in (b"070701", b"070702"), "en-tête cpio"
    t, nl = int(h[54:62], 16), int(h[94:102], 16)
    nom = c[k + 110:k + 110 + nl - 1].decode()
    k += (110 + nl + 3) & ~3
    if nom == "TRAILER!!!":
        break
    if nom.lstrip("./") == "usr/lib/golang/src/math/log.go":
        vu += 1
        texte = c[k:k + t].decode()
        print(f"math/log.go : {t} octets, sha256 {hashlib.sha256(c[k:k + t]).hexdigest()}")
        bloc = [l for l in texte.splitlines()[:40] if l.startswith("//")]
        for l in bloc:
            print(f"     {l}")
        print(f"« is preserved » dans l'en-tête : {sum('is preserved' in l for l in bloc)}")
    k = (k + t + 3) & ~3
print(f"membres math/log.go lus : {vu}")
sys.exit(0 if vu == 1 else 1)
