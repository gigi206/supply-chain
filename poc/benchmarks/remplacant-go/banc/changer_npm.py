"""Aide du banc : parmi les archives réellement servies par registre_banc.py (journal), la plus grosse qui n'est pas un paquet de
plateforme (npm et pnpm les traitent en optionnels) est remplacée, lien rompu, par une archive valide dont le package.json de tête
reçoit un champ « x-altered ». Affiche le chemin changé, relatif au dossier deps/npm.

Usage : python3 -I changer_npm.py <journal du registre> <deps/npm>
"""
import gzip
import io
import os
import pathlib
import re
import sys
import tarfile
import urllib.parse

d = pathlib.Path(sys.argv[2])
servis = [d / urllib.parse.unquote(l.split()[1]).lstrip("/") for l in open(sys.argv[1]) if l.startswith("200")]
p = max((x for x in servis if not re.search(r"linux|darwin|win32|binding|android|freebsd|wasm", str(x))), key=lambda x: x.stat().st_size)
src = tarfile.open(p, "r:gz")
out = io.BytesIO()
dst = tarfile.open(fileobj=out, mode="w")
for m in src.getmembers():
    c = src.extractfile(m).read() if m.isreg() else None
    if m.name.endswith("/package.json") and m.name.count("/") == 1:
        c = c.replace(b'"name"', b'"x-altered": true, "name"', 1)
        m.size = len(c)
    dst.addfile(m, io.BytesIO(c) if c is not None else None)
dst.close()
os.unlink(p)
p.write_bytes(gzip.compress(out.getvalue()))
print(p.relative_to(d))
