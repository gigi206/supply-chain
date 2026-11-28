#!/usr/bin/env python3
"""Jalon B31 (28/11/2026) : retire les bibliothèques précompilées des crates vendues d'une source de rustc, comme le
« snippet » de Guix (find-files "vendor" "\\.(a|dll|exe|lib)$") et B26, puis retire leurs entrées des .cargo-checksum.json
(sinon cargo refuse la crate). Rien n'est exécuté. Usage : b31-nettoyer-vendor.py <dossier vendor>
"""
import json
import os
import re
import sys

vendor = sys.argv[1]
motif = re.compile(r"\.(a|dll|exe|lib)$")
total = 0
for crate in sorted(os.listdir(vendor)):
    d = os.path.join(vendor, crate)
    if not os.path.isdir(d):
        continue
    retires = []
    for racine, _, fichiers in os.walk(d):
        for f in fichiers:
            if motif.search(f):
                p = os.path.join(racine, f)
                os.chmod(p, 0o644)
                os.remove(p)
                retires.append(os.path.relpath(p, d))
    if not retires:
        continue
    total += len(retires)
    c = os.path.join(d, ".cargo-checksum.json")
    if os.path.exists(c):
        j = json.load(open(c))
        for r in retires:
            j.get("files", {}).pop(r, None)
        os.chmod(c, 0o644)
        json.dump(j, open(c, "w"))
print(f"B31 : bibliothèques vendues retirées : {total}")
