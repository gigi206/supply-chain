#!/usr/bin/env python3
"""Jalon B24 (27/11/2026) : fermeture de `vite build` dans un yarn.lock de yarn berry (format 10), en lecture seule.

Racines : vite et @vitejs/plugin-react, plus les paquets importés par webui/src hors tests (spécificateurs nus).
Affiche la taille de la fermeture et les paquets natifs ou wasm qu'elle contient, d'après leur NOM.
Usage : b24-fermeture.py <dossier webui>
"""
import os
import re
import sys

webui = sys.argv[1]
lignes = open(os.path.join(webui, "yarn.lock"), encoding="utf-8").read().splitlines()

# Entrées : en-tête non indenté "desc1, desc2":, puis champs indentés de 2, sous-champs de 4.
entrees = {}  # descripteur -> {"nom", "version", "deps": [descripteurs]}
courant = None
section = None
for l in lignes:
    if not l or l.startswith("#"):
        continue
    if not l.startswith(" "):
        if l.startswith("__metadata"):
            courant = None
            continue
        descs = [d.strip().strip('"') for d in l.rstrip(":").split(", ")]
        courant = {"descs": descs, "version": None, "deps": [], "resolution": None}
        for d in descs:
            entrees[d] = courant
        section = None
        continue
    if courant is None:
        continue
    if l.startswith("    ") and section in ("dependencies", "optionalDependencies"):
        m = re.match(r'\s+"?([^":]+(?::[^":]+)?)"?: "?([^"]+)"?$', l)
        if m:
            courant["deps"].append(f"{m.group(1)}@{m.group(2)}")
        continue
    m = re.match(r"  (\w+):\s*(.*)$", l)
    if m:
        section = m.group(1)
        if section == "version":
            courant["version"] = m.group(2).strip('"')
        if section == "resolution":
            courant["resolution"] = m.group(2).strip('"')


def nom(desc):
    return desc.rsplit("@", 1)[0] if not desc.startswith("@") else "@" + desc[1:].rsplit("@", 1)[0]


def trouver(desc):
    if desc in entrees:
        return entrees[desc]
    n, r = nom(desc), desc[len(nom(desc)) + 1:]
    for cand in (f"{n}@npm:{r}", f"{n}@{r}"):
        if cand in entrees:
            return entrees[cand]
    return None


pkg = open(os.path.join(webui, "package.json"), encoding="utf-8").read()
import json

pj = json.loads(pkg)
declares = {**pj.get("dependencies", {}), **pj.get("devDependencies", {})}

# Spécificateurs nus importés par webui/src hors tests.
importes = set()
for racine, _, fichiers in os.walk(os.path.join(webui, "src")):
    for f in fichiers:
        if not re.search(r"\.(ts|tsx|js|jsx)$", f) or re.search(r"\.(test|spec)\.", f) or "__tests__" in racine:
            continue
        texte = open(os.path.join(racine, f), encoding="utf-8").read()
        for m in re.finditer(r"""(?:from\s+|import\s*\(\s*|import\s+)['"]([^'".][^'"]*)['"]""", texte):
            s = m.group(1)
            p = "/".join(s.split("/")[:2]) if s.startswith("@") else s.split("/")[0]
            importes.add(p)
importes_declares = sorted(p for p in importes if p in declares)
importes_non_declares = sorted(p for p in importes if p not in declares)
print(f"importés par webui/src (hors tests) et déclarés : {len(importes_declares)} : {' '.join(importes_declares)}")
print(f"importés non déclarés (alias, chemins internes, intégrés) : {' '.join(importes_non_declares)}")

racines = ["vite", "@vitejs/plugin-react"] + importes_declares
vus = {}
pile = []
for r in racines:
    e = trouver(f"{r}@{declares[r]}")
    if e is None:
        print(f"racine introuvable : {r}@{declares[r]}")
        continue
    pile.append(e)
while pile:
    e = pile.pop()
    k = e["resolution"] or e["descs"][0]
    if k in vus:
        continue
    vus[k] = e
    for d in e["deps"]:
        f = trouver(d)
        if f is None:
            print(f"dépendance introuvable : {d}")
            continue
        pile.append(f)

print(f"fermeture de vite build : {len(vus)} paquets (sur {len({id(v) for v in entrees.values()})} entrées du verrou)")
motif = re.compile(r"(binding|linux|darwin|win32|android|freebsd|openharmony|wasm|wasi|native|esbuild|swc|oxide|watcher|fsevents|napi|lightningcss-)", re.I)
natifs = sorted(k for k in vus if motif.search(k.split("@npm:")[0] if "@npm:" in k else k))
print(f"noms natifs ou wasm dans la fermeture : {len(natifs)}")
for k in natifs:
    print(f"  {k}")
lx = [k for k in natifs if "linux-x64-gnu" in k]
print(f"pour linux-x64-gnu : {' '.join(lx)}")
print(f"@unrs dans la fermeture : {sum(1 for k in vus if k.startswith('@unrs/'))} ; esbuild : {sum(1 for k in vus if 'esbuild' in k)}")
