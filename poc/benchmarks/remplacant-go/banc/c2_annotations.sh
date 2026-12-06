#!/usr/bin/env bash
# Chapitre C6 + C2 (constat C2) : annotations « hermeto:backend:… » des SBOM d'un dossier de rejeu, fichier par fichier.
# SPDX : commentaires des annotations de paquet ; CycloneDX : textes du bloc « annotations » de premier niveau, et nombre de
# composants. Lecture seule, sans réseau. Le chemin de chaque bom.json dit quel outil l'a écrit (Hermeto, façade, closure natif).
# Usage : bash c2_annotations.sh <dossier de rejeu>
set -u
D=$1
cd "$D" || exit 1
find . -name 'bom*.json' | sort | python3 -I -c '
import json, sys
for p in sys.stdin.read().split():
    try:
        d = json.load(open(p))
    except Exception as e:
        print(p, "illisible", type(e).__name__)
        continue
    if "spdxVersion" in d:
        n = sorted({a["comment"] for q in d.get("packages", []) for a in q.get("annotations", []) if "backend:" in a.get("comment", "")})
        k, c = "SPDX", len(d.get("packages", []))
    else:
        n = sorted({str(a.get("text")) for a in d.get("annotations", []) if "backend:" in str(a.get("text"))})
        k, c = "CDX", len(d.get("components", []))
    print(p, k, "paquets/composants=%d" % c, "annotations=" + (",".join(x.replace("hermeto:backend:", "") for x in n) or "aucune"))
'
