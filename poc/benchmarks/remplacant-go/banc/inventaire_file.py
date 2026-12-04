#!/usr/bin/env python3
"""Inventaire des entrées « file » de tous les verrous des corpus (cadrage-file-racine.md), contrôlées : existence, type, empreintes, lien.

Usage : python3 -I inventaire_file.py <binaire closure> <dossier>... (résultat : resultats/file-racine-inventaire.txt)
"""
import hashlib
import json
import os
import subprocess
import sys

B = sys.argv[1]
RACINES = sys.argv[2:]
TYPES = {"package-lock.json": "npm", "pnpm-lock.yaml": "pnpm", "yarn.lock": "yarn", "uv.lock": "uv", "poetry.lock": "poetry"}
vus = 0
for racine in RACINES:
    for d, sous, fichiers in os.walk(racine):
        sous[:] = [s for s in sous if s not in ("node_modules", ".git", "deps", ".yarn")]
        for f in fichiers:
            if f not in TYPES:
                continue
            t = TYPES[f]
            p = subprocess.run([B, "read", d, json.dumps([{"type": t}])], capture_output=True, text=True)
            if p.returncode != 0:
                continue
            vus += 1
            for pk in (json.loads(p.stdout) if p.stdout.lstrip().startswith("[") else []):
                for e in pk.get("entries", []):
                    if e["source"] != "file" or "vendor" in e["props"] or e["form"] == "yarn zip":
                        continue
                    chemin = os.path.join(d, e["url"])
                    reel = os.path.realpath(chemin)
                    dedans = reel == os.path.realpath(d) or reel.startswith(os.path.realpath(d) + "/")
                    if os.path.isfile(reel):
                        b = open(reel, "rb").read()
                        res = []
                        for alg, h in e["hashes"].items():
                            res.append(f"{alg}:{'ok' if hashlib.new(alg, b).hexdigest() == h else 'FAUX'}")
                        etat = "fichier " + (",".join(res) or "sans empreinte")
                    elif os.path.isdir(reel):
                        etat = "DOSSIER " + ("avec empreinte" if e["hashes"] else "sans empreinte")
                    else:
                        etat = "ABSENT"
                    print(f"{d} [{t}] {e['name']} {e['url']} : {etat}{'' if dedans else ' ; LIEN HORS DU DOSSIER DU VERROU'}"
                          f"{' ; form=' + e['form'] if e['form'] else ''}")
print(f"verrous lus : {vus}", file=sys.stderr)
