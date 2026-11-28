#!/usr/bin/env python3
"""Jalon B34 (28/11/2026) : retire le code précompilé des crates vendues d'une liaison (dossier produit par fetchCargoVendor,
crates sous source-registry-*/), sous la règle de B29 (« Oui tout wasm » : tout binaire compilé en amont est retiré).

Critère, extension OU signature (union) :
- extensions .a .dll .exe .lib .o .obj .so .dylib .wasm .node .pdb (le motif de B31, élargi aux objets et au wasm) ;
- signatures : archive ar (!<arch>), PE (MZ), wasm (\\0asm), ELF, Mach-O.
Les tables de données générées (DFA, .fst, .bin.deflate…) ne sont pas du code : elles restent (limite écrite).

Un fichier retiré mais inclus par include_bytes!/include_str! dans un .rs de sa crate est remplacé par un fichier vide
(napi-build : node-*.lib du module windows, compilé sans condition), sinon la crate ne compile plus.
Les entrées des .cargo-checksum.json sont retirées (fetchCargoVendor les laisse vides : "files": {}).
Rien n'est exécuté. Usage : b34-nettoyer-crates.py <dossier vendor inscriptible>
"""
import json
import os
import re
import sys

vendor = sys.argv[1]
ext = re.compile(r"\.(a|dll|exe|lib|o|obj|so|dylib|wasm|node|pdb)$")
signatures = (b"!<arch>\n", b"MZ", b"\0asm", b"\x7fELF",
              b"\xfe\xed\xfa\xce", b"\xfe\xed\xfa\xcf", b"\xce\xfa\xed\xfe", b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe")
inclusion = re.compile(r'include_(?:bytes|str)!\s*\(\s*"([^"]+)"')


def compile_amont(p):
    if ext.search(p):
        return True
    with open(p, "rb") as f:
        tete = f.read(8)
    return any(tete.startswith(s) for s in signatures)


retires = vides = 0
for registre in sorted(d for d in os.listdir(vendor) if d.startswith("source-")):
    base = os.path.join(vendor, registre)
    for crate in sorted(os.listdir(base)):
        d = os.path.join(base, crate)
        if not os.path.isdir(d):
            continue
        inclus = set()
        cibles = []
        for racine, _, fichiers in os.walk(d):
            for f in fichiers:
                p = os.path.join(racine, f)
                if os.path.islink(p):
                    continue
                if f.endswith(".rs"):
                    with open(p, encoding="utf-8", errors="replace") as h:
                        for m in inclusion.finditer(h.read()):
                            inclus.add(os.path.normpath(os.path.join(racine, m.group(1))))
                if compile_amont(p):
                    cibles.append(p)
        if not cibles:
            continue
        touches = []
        for p in sorted(cibles):
            os.chmod(p, 0o644)
            if os.path.normpath(p) in inclus:
                open(p, "wb").close()
                vides += 1
                print(f"B34 : vidé   {registre}/{os.path.relpath(p, base)}")
            else:
                os.remove(p)
                retires += 1
                print(f"B34 : retiré {registre}/{os.path.relpath(p, base)}")
            touches.append(os.path.relpath(p, d))
        c = os.path.join(d, ".cargo-checksum.json")
        if os.path.exists(c):
            j = json.load(open(c))
            if any(r in j.get("files", {}) for r in touches):
                for r in touches:
                    j["files"].pop(r, None)
                os.chmod(c, 0o644)
                json.dump(j, open(c, "w"))
print(f"B34 : fichiers retirés : {retires} ; vidés (inclus par include_bytes!) : {vides}")
