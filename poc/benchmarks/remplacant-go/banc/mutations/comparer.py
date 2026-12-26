"""Compare deux passages de N-mutations, refus par refus (fichier:ligne), et suit les 59 refus sensibles visés le 2026-12-26.

Usage : python3 -I comparer.py <avant> <après> <liste des refus sensibles>
"""
import collections
import re
import sys


def lire(f):
    r = {}
    for x in open(f, encoding="utf-8").read().split("## détail")[1].splitlines():
        m = re.match(r"([TLRAN]) \d+ (\S+:\d+) \[\w+\] (.*)", x)
        if m:
            r[m[2]] = (m[1], m[3])
    return r


a, b = lire(sys.argv[1]), lire(sys.argv[2])
vises = [m[1] for m in re.finditer(r"^[RAN] +\S+ +(\S+:\d+) ", open(sys.argv[3], encoding="utf-8").read().split("## sensibles")[1], re.M)]
print(f"sites : {len(a)} puis {len(b)} ; mêmes sites : {a.keys() == b.keys()}")
tenu = lambda r: sum(v[0] in "TL" for v in r.values())  # noqa: E731
print(f"tenus : {tenu(a)} puis {tenu(b)}")
print("passages :", dict(sorted(collections.Counter(a[k][0] + "->" + b[k][0] for k in a if k in b and a[k][0] != b[k][0]).items())))
print("perdus :", [k for k in a if a[k][0] in "TL" and b.get(k, "?")[0] not in "TL"] or "aucun")
print(f"visés : {len(vises)} ; verdicts après : {dict(collections.Counter(b[k][0] for k in vises))}")
for k in vises:
    if b[k][0] not in "TL":
        print("  visé, non tenu :", b[k][0], k, b[k][1][:140])
print("gagnés sans être visés :")
for k in a:
    if a[k][0] not in "TL" and b[k][0] in "TL" and k not in vises:
        print("  ", a[k][0] + "->" + b[k][0], k, b[k][1][:140])
