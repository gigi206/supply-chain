"""Dispositif du banc (chapitre pnpm, conception point 4 et D-P4) : réécrit pnpm-workspace.yaml en ne gardant que les blocs de
premier niveau packages, catalog et catalogs (par le texte, sans lecteur YAML) ; « packages: [] » si le fichier n'en a pas, ou
s'il est absent. Écrit sur la sortie standard les clés retirées.
Usage : python3 -I pnpm_reduire.py <pnpm-workspace.yaml (peut être absent)> <sortie>"""
import os, re, sys

source, sortie = sys.argv[1], sys.argv[2]
texte = open(source, encoding="utf-8").read() if os.path.isfile(source) else ""
blocs, cle = [], None
for ligne in texte.splitlines():
    m = re.match(r"^([A-Za-z_][\w-]*)\s*:", ligne)
    if m:
        cle = m.group(1)
        blocs.append([cle, [ligne]])
    elif cle is not None and (ligne.startswith((" ", "\t", "-")) or not ligne.strip()):
        blocs[-1][1].append(ligne)
gardes = [b for b in blocs if b[0] in ("packages", "catalog", "catalogs")]
retirees = [b[0] for b in blocs if b[0] not in ("packages", "catalog", "catalogs")]
if not any(b[0] == "packages" for b in gardes):
    gardes.insert(0, ["packages", ["packages: []"]])
open(sortie, "w", encoding="utf-8").write("\n".join(l for b in gardes for l in b[1]).rstrip() + "\n")
print("retirées : " + (", ".join(retirees) or "aucune"))
