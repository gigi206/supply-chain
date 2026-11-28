#!/usr/bin/env python3
"""Jalon B30 (28/11/2026) : produit notre undici.js pour Node, en remplaçant les modules llhttp d'amont (base64) par les
nôtres, reconnus par leur sha256. Tout autre en-tête wasm en base64 fait échouer le script.
Usage : b30-undici.py <undici.js amont> <sortie> <préfixe sha256 amont llhttp> <notre llhttp.wasm> <préfixe sha256 amont simd> <notre llhttp_simd.wasm>
"""
import base64
import hashlib
import re
import sys

src, dst, h1, f1, h2, f2 = sys.argv[1:7]
table = {h1: open(f1, "rb").read(), h2: open(f2, "rb").read()}
b = open(src, "rb").read()
vus = []


def remplacer(m):
    brut = m.group(0)
    d = base64.b64decode(brut + b"=" * (-len(brut) % 4))
    h = hashlib.sha256(d).hexdigest()
    # Les empreintes d'amont sont données par leur préfixe mesuré (16 caractères hexadécimaux).
    cles = [k for k in table if h.startswith(k)]
    if len(cles) != 1:
        print(f"en-tête wasm inconnu : {len(d)} o, {h}", file=sys.stderr)
        sys.exit(1)
    vus.append(cles[0])
    print(f"amont {h}")
    n = table[cles[0]]
    print(f"remplacé {h[:16]}… ({len(d)} o) par {hashlib.sha256(n).hexdigest()[:16]}… ({len(n)} o)")
    return base64.b64encode(n)


nb = re.sub(rb"AGFzbQ[A-Za-z0-9+/=]*", remplacer, b)
if sorted(vus) != sorted(table):
    print(f"remplacements attendus 2, vus {len(vus)}", file=sys.stderr)
    sys.exit(1)
open(dst, "wb").write(nb)
