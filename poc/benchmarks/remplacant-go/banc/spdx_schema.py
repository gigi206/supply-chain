"""Seconde validation des SPDX de closure : schéma JSON officiel SPDX 2.3 (spdx/spdx-spec, étiquette v2.3, schemas/spdx-schema.json),
par jsonschema du système. Témoins : un type de relation inconnu et un champ requis retiré doivent être refusés.
Usage : /usr/bin/python3 -I spdx_schema.py <schéma> <bom.spdx.json>…"""
import collections
import copy
import hashlib
import json
import sys

import jsonschema

brut = open(sys.argv[1], "rb").read()
v = jsonschema.Draft7Validator(json.loads(brut))
print("schéma", v.schema["$id"], hashlib.sha256(brut).hexdigest(), "; jsonschema", jsonschema.__version__)
bons, rel, dernier = 0, collections.Counter(), None
for f in sys.argv[2:]:
    d = json.load(open(f))
    e = list(v.iter_errors(d))
    bons += not e
    rel.update(r["relationshipType"] for r in d.get("relationships", []))
    print("KO  " if e else "OK  ", f, len(d["packages"]), "paquets", "; ".join(x.message[:160] for x in e[:3]))
    dernier = d if d.get("relationships") else dernier
a, b = copy.deepcopy(dernier), copy.deepcopy(dernier)
a["relationships"][0]["relationshipType"] = "INCONNU_OF"
del b["creationInfo"]
print("témoins refusés :", all(list(v.iter_errors(x)) for x in (a, b)))
print("relations :", dict(rel))
print(f"bilan : {bons} documents valides sur {len(sys.argv) - 2}")
sys.exit(bons != len(sys.argv) - 2)
