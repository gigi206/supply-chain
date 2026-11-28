#!/usr/bin/env python3
"""Jalon B28 (28/11/2026) : tire de node_modules/.yarn-state.yml (yarn 4, linker node-modules) la liste des emplacements.

Sortie TSV : resolution, nom, version, emplacement (relatif à node_modules). Le paquet de l'espace de travail est ignoré.
Une résolution patch: donne le nom et la version de son archive npm de base (le correctif n'est pas appliqué).
Usage : b28-emplacements.py <.yarn-state.yml> > b28/emplacements.tsv
"""
import re
import sys

lignes = open(sys.argv[1], encoding="utf-8").read().splitlines()
sortie = []
courant = None
dans_lieux = False
for l in lignes:
    if not l or l.startswith("#"):
        continue
    if not l.startswith(" "):
        courant = l.rstrip(":").strip('"')
        dans_lieux = False
        continue
    if l.strip() == "locations:":
        dans_lieux = True
        continue
    if dans_lieux and l.strip().startswith("- "):
        lieu = l.strip()[2:].strip('"')
        if courant is None or courant == "__metadata" or "@workspace:" in courant:
            continue
        # Paquet « virtuel » (dépendances paires) : même archive que la résolution npm qui suit le « # ».
        courant_reel = re.sub(r'@virtual:[0-9a-f]+#', '@', courant)
        m = re.match(r'^(@?[^@]+)@patch:(@?[^@]+)@npm%3A([^#]+)#', courant_reel)
        if m:
            nom, version = m.group(2), m.group(3)
        else:
            m = re.match(r'^(@?[^@]+)@npm:(.+)$', courant_reel)
            if not m:
                print(f"résolution non reconnue : {courant}", file=sys.stderr)
                sys.exit(1)
            nom, version = m.group(1), m.group(2)
        if not lieu.startswith("node_modules/"):
            print(f"emplacement hors node_modules : {lieu}", file=sys.stderr)
            sys.exit(1)
        sortie.append((courant, nom, version, lieu[len("node_modules/"):]))
    elif not l.startswith("    "):
        dans_lieux = False

print("# B28 : tiré de .yarn-state.yml par b28-emplacements.py ; colonnes : resolution, nom, version, emplacement")
for r in sorted(sortie, key=lambda x: (x[3], x[0])):
    print("\t".join(r))
print(f"{len(sortie)} emplacements, {len({(n, v) for _, n, v, _ in sortie})} archives", file=sys.stderr)
