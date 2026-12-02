"""Complément de sun-fichiers (brique 13a, point C1) : occurrences de « Sun Microsystems » et de « is preserved » dans chaque
fichier non binaire du rpm sample-app (notices, %license, %doc), pour compter la notice dans le paquet lui-même et pas seulement
dans le spec. Le binaire usr/bin/sample-app est exclu. Rien écrit, rien sur le réseau.
Usage : sun-notice-rpm.py <rpm sample-app> <sha256>"""
import hashlib, struct, subprocess, sys

rpm, sha = sys.argv[1:3]
a = open(rpm, "rb").read()
assert hashlib.sha256(a).hexdigest() == sha, "sha256 rpm"


def fin_entete(k):
    assert a[k:k + 4] == b"\x8e\xad\xe8\x01", "magie d'en-tête"
    n, t = struct.unpack(">II", a[k + 8:k + 16])
    return k + 16 + 16 * n + t


k = (fin_entete(96) + 7) & ~7
c = subprocess.run(["zstd", "-dc"], input=a[fin_entete(k):], capture_output=True, check=True).stdout
k, total = 0, [0, 0]
while True:
    h = c[k:k + 110]
    assert h[:6] in (b"070701", b"070702"), "en-tête cpio"
    mode, t, nl = int(h[14:22], 16), int(h[54:62], 16), int(h[94:102], 16)
    nom = c[k + 110:k + 110 + nl - 1].decode()
    k += (110 + nl + 3) & ~3
    if nom == "TRAILER!!!":
        break
    n = nom.lstrip("./")
    if mode & 0o170000 == 0o100000 and n != "usr/bin/sample-app":
        f = c[k:k + t]
        s, p = f.count(b"Sun Microsystems"), f.count(b"is preserved")
        total[0] += s; total[1] += p
        print(f"{n:60} {t:8} octets : « Sun Microsystems » {s}, « is preserved » {p}")
    k = (k + t + 3) & ~3
print(f"total hors binaire : « Sun Microsystems » {total[0]}, « is preserved » {total[1]}")
