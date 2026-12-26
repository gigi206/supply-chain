"""Compare deux passages de N-mutations quand le code a changé entre les deux : les lignes ont bougé, les refus sont appariés par
fichier et texte du refus. Un même texte présent plusieurs fois dans un fichier est apparié dans l'ordre des lignes si son nombre n'a pas
changé, sinon il est mis à part, à lire à la main.

Usage : python3 -I comparer_texte.py <avant> <après>
"""
import collections
import re
import sys


def lire(f):
    r = collections.defaultdict(list)
    for x in open(f, encoding="utf-8").read().split("## détail")[1].splitlines():
        m = re.match(r"([TLRAN]) \d+ (\S+):(\d+) \[(\w+)\] (.*)", x + " ")
        if m:
            r[m[2], m[5].rsplit(" | ", 1)[0].strip()].append((int(m[3]), m[1]))
    return {k: sorted(v) for k, v in r.items()}


a, b = lire(sys.argv[1]), lire(sys.argv[2])
n = lambda r: sum(map(len, r.values()))  # noqa: E731
tenu = lambda r: sum(v in "TL" for x in r.values() for _, v in x)  # noqa: E731
print(f"sites : {n(a)} puis {n(b)} ; tenus : {tenu(a)} puis {tenu(b)}")
passages, perdus, communs = collections.Counter(), [], 0
for k in a:
    if len(a[k]) != len(b.get(k, [])):
        continue
    for (la, va), (lb, vb) in zip(a[k], b[k]):
        communs += 1
        if va != vb:
            passages[va + "->" + vb] += 1
        if va in "TL" and vb not in "TL":
            perdus.append(f"{va}->{vb} {k[0]}:{la} puis {lb} {k[1]}")
print(f"appariés : {communs} ; passages : {dict(sorted(passages.items()))}")
print("perdus :", "aucun" if not perdus else "")
for x in perdus:
    print("  ", x)
for titre, x, y in (("ôtés ou changés de nombre, avant", a, b), ("ajoutés ou changés de nombre, après", b, a)):
    print(titre + " :")
    for k in sorted(x):
        if len(x[k]) != len(y.get(k, [])):
            print("  ", " ".join(f"{v}@{l}" for l, v in x[k]), k[0], k[1][:170])
