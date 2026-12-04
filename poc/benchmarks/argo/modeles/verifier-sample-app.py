#!/usr/bin/env python3
"""Jalon 1a de l'ADR 0008, passe B (PB10) : contrôles à sec de modeles/sample-app-v1.yaml, sans cluster.

- attesteur/testdata/sample-app-v1.json est la conversion du YAML (yq -o json | jq -S ., comme banc-v1.json) ;
- le Dockerfile inscrit dans l'étape construire est celui de la brique 04, octet pour octet, et son sha256 est celui que
  l'étape contrôle ;
- aucune expression {{…}} dans les commandes et arguments (les paramètres passent par env) ;
- ni ttlStrategy, ni publication sous builds/, ni script ; Kata par le podSpecPatch de construire.
Usage : verifier-sample-app.py (depuis n'importe où). Sortie : OK ou KO par contrôle, code 1 si un KO.
"""
import hashlib
import json
import pathlib
import subprocess
import sys

ici = pathlib.Path(__file__).resolve().parent
racine = ici.parent.parent.parent.parent
heure = lambda: subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True, check=True).stdout.strip()
ko = 0


def verdict(ok, msg):
    global ko
    ko += not ok
    print(("OK   " if ok else "KO   ") + msg)


print(heure(), "verifier-sample-app.py")
yq = subprocess.run(["yq", "-o", "json", str(ici / "sample-app-v1.yaml")], capture_output=True, check=True).stdout
conv = subprocess.run(["jq", "-S", "."], input=yq, capture_output=True, check=True).stdout
fichier = (ici.parent / "attesteur/testdata/sample-app-v1.json").read_bytes()
verdict(conv == fichier, f"testdata/sample-app-v1.json = conversion du YAML ({len(fichier)} octets, sha256 {hashlib.sha256(fichier).hexdigest()[:16]}…)")

m = json.loads(conv)
g = {t["name"]: t for t in m["spec"]["templates"]}
script = g["construire"]["container"]["args"][0]
debut = "cat > /tmp/df/Dockerfile <<'FIN'\n"
corps = script.split(debut, 1)[1].split("\nFIN\n", 1)[0] + "\n" if debut in script else ""
ref = (racine / "poc/bricks/04-hermetic-repro/Dockerfile").read_bytes()
h = hashlib.sha256(corps.encode()).hexdigest()
verdict(corps.encode() == ref, f"Dockerfile de construire = poc/bricks/04-hermetic-repro/Dockerfile (sha256 {h})")
verdict(f'[ "$(sha256sum < /tmp/df/Dockerfile | cut -c1-64)" = {h} ]' in script, "le sha256 contrôlé par l'étape est celui du Dockerfile")
verdict(h == "d56985c19fe26f361b824ac7de71b88590310356fcbba0bc4842323c200b0619", "sha256 égal à celui du journal r3 de la 10 pour f5e6bcb0")

expr = [(n, s) for n, t in g.items() if "container" in t for s in t["container"].get("command", []) + t["container"].get("args", []) if "{{" in s]
verdict(not expr, f"aucune expression {{{{…}}}} dans les commandes et arguments ({len(expr)} trouvée(s))")
verdict("ttlStrategy" not in m["spec"], "pas de ttlStrategy")
verdict(not any("script" in t for t in g.values()), "pas de gabarit script")
img = [e["value"] for e in g["publier"]["container"]["env"] if e["name"] == "IMAGE"]
verdict(img == ["sc-stockage.poc.test:5000/argo/sample-app"], f"publication sous argo/ : {img}")
verdict(json.loads(g["construire"].get("podSpecPatch", "{}")) == {"runtimeClassName": "kata"}, "construire sous Kata par son podSpecPatch")
verdict([v["name"] for t in g.values() for v in t.get("volumes", []) if "secret" in v] == ["zot"] and "zot" in [v["name"] for v in g["publier"].get("volumes", [])],
        "un seul volume secret, dans publier")
print(heure(), f"bilan : {ko} KO")
sys.exit(1 if ko else 0)
