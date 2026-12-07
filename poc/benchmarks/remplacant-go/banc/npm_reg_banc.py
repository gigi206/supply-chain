"""Dispositif du banc : recopie les archives vérifiées d'une fermeture à plat (nous/deps/npm) dans la forme du registre
(<nom>/-/<fichier>.tgz, chemin de l'URL du verrou), pour registre_tls.py (cadrage-npm-binaire.md).
Usage : python3 -I npm_reg_banc.py <package-lock.json> <nous/deps/npm> <dossier neuf du registre>
"""
import json
import pathlib
import shutil
import sys
import urllib.parse

verrou, nous, reg = sys.argv[1], pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
n = 0
for k, v in json.load(open(verrou))["packages"].items():
    r = v.get("resolved", "")
    if not k or not r.startswith("https://registry.npmjs.org/"):
        continue
    nom = v.get("name") or k.split("node_modules/")[-1]
    c = reg / urllib.parse.unquote(urllib.parse.urlsplit(r).path).lstrip("/")
    if c.exists():
        continue
    c.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(nous / (nom.lstrip("@").replace("/", "-") + "-" + v["version"] + ".tgz"), c)
    n += 1
print(f"{n} archives au registre de banc")
