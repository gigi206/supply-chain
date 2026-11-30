"""Convertit un SBOM CycloneDX XML (cyclonedx-ruby 1.1.0, schéma 1.1) en un JSON minimal, pour les comptes de commun.sh :
composants (nom, version, purl, licences, empreintes) ; un document XML n'a pas d'arêtes en 1.1. Usage : xml2json.py entrée sortie
"""
import json
import sys
import xml.etree.ElementTree as ET


def local(tag):
    return tag.rsplit("}", 1)[-1]


def enfant(e, nom):
    return next((c for c in e if local(c.tag) == nom), None)


racine = ET.parse(sys.argv[1]).getroot()
sortie = {"bomFormat": "CycloneDX", "specVersion": racine.tag.split("/bom/")[-1].split("}")[0], "components": []}
comps = enfant(racine, "components")
for c in (comps if comps is not None else []):
    d = {}
    for k in ("name", "version", "purl"):
        e = enfant(c, k)
        d[k] = e.text if e is not None else None
    lic = enfant(c, "licenses")
    if lic is not None:
        d["licenses"] = [{"license": {local(x.tag): x.text for x in l}} for l in lic]
    has = enfant(c, "hashes")
    if has is not None:
        d["hashes"] = [{"alg": h.get("alg"), "content": h.text} for h in has]
    sortie["components"].append(d)
json.dump(sortie, open(sys.argv[2], "w"), indent=1, sort_keys=True)
