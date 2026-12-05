#!/usr/bin/env python3
"""Inventaire pour cadrage-local-dev-js.md : entrées de source « local » des verrous npm, pnpm et yarn des corpus, rangées en
projets (racine, espace de travail, importeur pnpm) et paquets locaux pris comme dépendances ; pour npm, drapeaux dev,
optional et devOptional du verrou sur le dossier du paquet.

Usage : python3 -I inventaire_local_dev.py <binaire closure> <dossier>..."""
import collections
import json
import os
import re
import subprocess
import sys

B = sys.argv[1]
RACINES = sys.argv[2:]
TYPES = {"package-lock.json": "npm", "pnpm-lock.yaml": "pnpm", "yarn.lock": "yarn"}
compte = collections.Counter()
for racine in RACINES:
    for d, sous, fichiers in os.walk(racine):
        sous[:] = [s for s in sous if s not in ("node_modules", ".git", "deps", ".yarn", "vendor")]
        for f in fichiers:
            if f not in TYPES:
                continue
            t = TYPES[f]
            p = subprocess.run([B, "read", d, json.dumps([{"type": t}])], capture_output=True, text=True)
            if p.returncode != 0 or not p.stdout.lstrip().startswith("["):
                continue
            locales = [e for pk in json.loads(p.stdout) for e in pk.get("entries", []) if e["source"] == "local"]
            if not locales:
                continue
            texte = open(os.path.join(d, f), encoding="utf-8").read()
            projets = {"."}
            npm = {}
            if t == "npm":
                pk = json.loads(texte).get("packages", {})
                npm = {(k or "."): v for k, v in pk.items() if "node_modules" not in k.split("/")}
                # un dossier hors node_modules est un projet s'il est la racine ou un espace de travail déclaré
                ws = (pk.get("") or {}).get("workspaces") or []
                ws = ws.get("packages", []) if isinstance(ws, dict) else ws
            elif t == "pnpm":
                projets |= set(re.findall(r"^  ([^\s:][^:]*):\s*$", texte.split("\npackages:")[0].split("importers:")[-1], re.M))
            for e in locales:
                u = os.path.normpath(e.get("url") or ".")
                if t == "npm":
                    v = npm.get(u, {})
                    lien = any(x.get("link") and os.path.normpath(x.get("resolved", "")) == u for k, x in json.loads(texte).get("packages", {}).items())
                    genre = "projet" if u == "." else ("dépendance (lien node_modules)" if lien else "dossier sans lien")
                    drap = "/".join(k for k in ("dev", "optional", "devOptional") if v.get(k)) or "-"
                elif t == "pnpm":
                    genre = "projet (importeur)" if u in projets or u == "." else "dépendance (directory)"
                    drap = "?"
                else:
                    genre = "projet" if u == "." else "autre (espace de travail, link, portal, file)"
                    drap = "?"
                compte[(t, genre, drap)] += 1
                if not genre.startswith("projet"):
                    print(f"{d} [{t}] {e['name']} {e.get('url')!r} : {genre} ; drapeaux {drap}")
for k, n in sorted(compte.items()):
    print(f"total {' / '.join(k)} : {n}")
