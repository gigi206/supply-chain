"""Dispositif du banc (chapitre pnpm, PB-H) : noms demandés au DNS, lus dans les sendto et sendmmsg d'une trace strace (-s 512 -x).
Chaque chaîne envoyée est décodée (échappements C), puis lue comme une requête DNS (en-tête de 12 octets, une question).
Usage : python3 -I pnpm_dns.py <strace>"""
import collections, re, sys

def octets(s):
    out, i = bytearray(), 0
    while i < len(s):
        c = s[i]
        if c == "\\" and i + 1 < len(s):
            n = s[i + 1]
            if n == "x":
                out.append(int(s[i + 2:i + 4], 16)); i += 4; continue
            if n.isdigit():
                j = i + 1
                while j < len(s) and j < i + 4 and s[j].isdigit():
                    j += 1
                out.append(int(s[i + 1:j], 8) & 0xFF); i = j; continue
            out.append({"n": 10, "t": 9, "r": 13, "v": 11, "f": 12, "\\": 92, '"': 34}.get(n, ord(n))); i += 2; continue
        out.append(ord(c)); i += 1
    return bytes(out)

def question(b):
    if len(b) < 17 or b[4:6] != b"\x00\x01":
        return None
    i, noms = 12, []
    while i < len(b) and b[i]:
        n = b[i]
        if n > 63 or i + 1 + n > len(b):
            return None
        noms.append(b[i + 1:i + 1 + n].decode("ascii", "replace")); i += 1 + n
    return ".".join(noms) if noms else None

noms = collections.Counter()
for ligne in open(sys.argv[1], encoding="utf-8", errors="replace"):
    if "sendto(" not in ligne and "sendmmsg(" not in ligne:
        continue
    for s in re.findall(r'"((?:[^"\\]|\\.)*)"', ligne):
        q = question(octets(s))
        if q:
            noms[q] += 1
print(" ; ".join(f"{n} ({c})" for n, c in sorted(noms.items())) or "aucun nom lu")
