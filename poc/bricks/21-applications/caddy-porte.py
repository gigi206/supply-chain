#!/usr/bin/env python3
"""Brique 21, fin de l'étape C : entrées du banc caddy-porte.sh, faites des provenances réelles de caddy.

Usage : python3 -I caddy-porte.py <sample-app.json> <sa fermeture.json> <caddy.jsonl> <fermeture de caddy.jsonl> <taches.yml> <sortie>
Seuls fabriqués : la liste étendue (P-2 et suivants), le commit de P-5 et le retrait de Kata de P-6.
"""
import base64
import copy
import json
import sys

sa, sa_f, ca, ca_f, liste, sortie = sys.argv[1:]
REG = "sc-stockage.poc.test:5000"
FORGE = "https://sc-stockage.poc.test:3000/workspace"
CONSTRUIRE = "37f0d39526affb3c65eec2ab066203a9bf1c57dd28706ea07443f8515d597c9b"
PREPARER = "3883ee292b2c12c79f08d0da9957585742b72795f1a9b38617a7f1e8f33d4250"
COMMIT = "0d98caea58f794f88e709b1bef2880996a471bca"
LISTE = open(liste, encoding="utf-8").read()


def enonces(chemin):
    t = open(chemin, encoding="utf-8").read()
    return [json.loads(x) for x in t.splitlines() if x.strip()] if chemin.endswith(".jsonl") else [json.loads(t)]


SA, SAF, CA, CAF = (enonces(x) for x in (sa, sa_f, ca, ca_f))
assert len(CA) == 2 and len(CAF) == 2, (len(CA), len(CAF))


def etendre(ajouts):
    lignes = LISTE.split("\n")
    for tache, digest in ajouts.items():
        assert digest not in LISTE, tache
        cle = f"  oci://{REG}/tekton/tasks/{tache}:"
        assert lignes.count(cle) == 1, tache
        i = lignes.index(cle) + 1
        while lignes[i].startswith("    "):
            i += 1
        lignes[i:i] = [f"    - ref: sha256:{digest}"]
    return "\n".join(lignes)


def sans_kata(provs):
    n, sortie_p = 0, copy.deepcopy(provs)
    for p in sortie_p:
        for d in p["predicate"]["buildDefinition"]["resolvedDependencies"]:
            if not d.get("content"):
                continue
            tr = json.loads(base64.b64decode(d["content"]))
            if tr.get("metadata", {}).get("labels", {}).get("tekton.dev/task") == "construire-image":
                assert tr["spec"]["podTemplate"].pop("runtimeClassName") == "kata"
                d["content"] = base64.b64encode(json.dumps(tr).encode()).decode()
                n += 1
    assert n == 1, n
    return sortie_p


def source(depot, commit):
    return {"git": {"url": f"{FORGE}/{depot}.git", "revision": commit}}


C_SA = next(d["digest"]["sha1"] for d in SA[0]["predicate"]["buildDefinition"]["resolvedDependencies"]
            if d["uri"] == f"git+{FORGE}/sample-app.git")
DEUX = {"construire-image": CONSTRUIRE, "preparer-entrees": PREPARER}
SC, SS = source("caddy", COMMIT), source("sample-app", C_SA)
CAS = {
    "P0": (SA, SAF, SS, {}), "P1": (CA, CAF, SC, {}), "P2": (CA, CAF, SC, DEUX),
    "P3": (CA, CAF, SC, {"construire-image": CONSTRUIRE}), "P4": (CA, CAF, SS, DEUX),
    "P5": (CA, CAF, source("caddy", "0" * 40), DEUX), "P6": (sans_kata(CA), CAF, SC, DEUX), "P7": (SA, SAF, SS, DEUX),
}
for nom, (provs, ferms, attendue, ajouts) in CAS.items():
    s, f = provs[0]["subject"][0], ferms[0]["subject"][0]
    entree = {
        "attestations": [{"statement": p} for p in provs],
        "image": {"ref": f"{s['name']}@sha256:{s['digest']['sha256']}", "source": attendue,
                  "signatures": [{"keyid": "", "sig": "simulée par le banc"}]},
        "banc_fermeture": {"ref": f"{f['name']}@sha256:{f['digest']['sha256']}", "enonces": ferms},
    }
    with open(f"{sortie}/{nom}.json", "w", encoding="utf-8") as h:
        json.dump(entree, h)
    with open(f"{sortie}/{nom}.yml", "w", encoding="utf-8") as h:
        h.write(etendre(ajouts))
    print(f"{nom} {entree['image']['ref'].split('/', 1)[1][:34]} ; {len(provs)} provenance(s) ; fermeture "
          f"{f['digest']['sha256'][:8]}, {len(ferms)} ; ajouts : {' '.join(ajouts) or 'aucun'}")
