#!/usr/bin/env python3
"""Inventaire des entrées de source « local » de tous les verrous des corpus (cadrage-local-racine.md) : chemin, forme, dans ou
hors du dossier du verrou, existence.

Usage : python3 -I inventaire_local.py <binaire closure> <dossier>... (résultat : resultats/local-racine-inventaire.txt)
"""
import collections
import json
import os
import re
import subprocess
import sys

B = sys.argv[1]
RACINES = sys.argv[2:]
TYPES = {"package-lock.json": "npm", "pnpm-lock.yaml": "pnpm", "yarn.lock": "yarn", "uv.lock": "uv", "poetry.lock": "poetry",
         "Pipfile.lock": "pipfile", "composer.lock": "composer", "Gemfile.lock": "bundler"}
SIMPLE = re.compile(r"^[A-Za-z0-9._@+-]+$")
vus, refus, compte = 0, 0, collections.Counter()
for racine in RACINES:
    for d, sous, fichiers in os.walk(racine):
        sous[:] = [s for s in sous if s not in ("node_modules", ".git", "deps", ".yarn", "vendor")]
        for f in fichiers:
            if f not in TYPES:
                continue
            t = TYPES[f]
            p = subprocess.run([B, "read", d, json.dumps([{"type": t}])], capture_output=True, text=True)
            if p.returncode != 0 or not p.stdout.lstrip().startswith("["):
                refus += 1
                continue
            vus += 1
            for pk in json.loads(p.stdout):
                for e in pk.get("entries", []):
                    if e["source"] != "local":
                        continue
                    u = e.get("url")
                    if u is None:
                        compte[(t, "sans chemin")] += 1
                        continue
                    forme = "simple" if all(SIMPLE.match(s) for s in u.split("/")) else "NON SIMPLE"
                    reel = os.path.realpath(os.path.join(d, u))
                    dedans = reel == os.path.realpath(d) or reel.startswith(os.path.realpath(d) + "/")
                    etat = "dossier" if os.path.isdir(reel) else ("fichier" if os.path.isfile(reel) else "ABSENT")
                    compte[(t, forme, "dedans" if dedans else "HORS DU DOSSIER DU VERROU", etat)] += 1
                    if forme != "simple" or not dedans or etat != "dossier":
                        print(f"{d} [{t}] {e['name']} {u!r} : {forme}, {'dedans' if dedans else 'HORS DU DOSSIER DU VERROU'}, {etat}")
for k, n in sorted(compte.items()):
    print(f"total {' / '.join(k)} : {n}")
print(f"verrous lus : {vus} ; refusés par closure read : {refus}")
