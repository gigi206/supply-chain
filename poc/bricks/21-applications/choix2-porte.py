#!/usr/bin/env python3
"""Brique 21, choix 2 : entrées du banc choix2-porte.sh, dérivées de deux provenances réelles de Chains.

Usage : python3 -I choix2-porte.py <provenance de sample-app> <provenance de sa fermeture> <taches.yml> <dossier de sortie>
Les empreintes de variantes et l'application « caddy » sont FABRIQUÉES ici : aucune tâche ni image de ce nom n'existe.
"""
import base64
import copy
import hashlib
import json
import sys

src, src_f, liste, sortie = sys.argv[1:]
REG = "sc-stockage.poc.test:5000"
GIT = "https://sc-stockage.poc.test:3000/workspace/sample-app.git"
PROV = json.load(open(src, encoding="utf-8"))
FERM = json.load(open(src_f, encoding="utf-8"))
LISTE = open(liste, encoding="utf-8").read()


def fab(nom):
    return hashlib.sha256(("brique 21, banc du choix 2 : " + nom).encode()).hexdigest()


CONSTRUIRE_2, CONSTRUIRE_3, PREPARER_2 = fab("construire-image 2"), fab("construire-image 3"), fab("preparer-entrees 2")
COMMIT_CADDY, COMMIT_AUTRE = fab("commit")[:40], fab("autre commit")[:40]
COMMIT = next(d["digest"]["sha1"] for d in PROV["predicate"]["buildDefinition"]["resolvedDependencies"]
              if d["uri"] == "git+" + GIT)


def taches(prov):
    """Couples (dépendance, TaskRun décodé) des tâches de la provenance."""
    for d in prov["predicate"]["buildDefinition"]["resolvedDependencies"]:
        if d.get("content"):
            yield d, json.loads(base64.b64decode(d["content"]))


def reecrire(prov, f):
    """Applique f(nom de tâche, TaskRun, dépendance) à chaque TaskRun, puis le réencode."""
    p = copy.deepcopy(prov)
    for d, tr in taches(p):
        f(tr["metadata"]["labels"]["tekton.dev/task"], tr, d)
        d["content"] = base64.b64encode(json.dumps(tr).encode()).decode()
    return p


def reference(tr, d, tache, digest):
    for par in tr["spec"]["taskRef"]["params"]:
        if par["name"] == "bundle":
            par["value"] = f"{REG}/tekton/tasks/{tache}@sha256:{digest}"
        if par["name"] == "name":
            par["value"] = tache
    tr["metadata"]["labels"]["tekton.dev/task"] = tache
    d["uri"], d["digest"] = f"{REG}/tekton/tasks/{tache}", {"sha256": digest}


def changer(prov, tache, digest, nom=None):
    vus = []

    def f(n, tr, d):
        if n == tache:
            vus.append(n)
            reference(tr, d, nom or tache, digest)
    p = reecrire(prov, f)
    assert vus == [tache], (tache, vus)
    return p


def sans_kata(prov):
    vus = []

    def f(n, tr, _d):
        if n.startswith("construire-image"):
            assert tr["spec"]["podTemplate"].pop("runtimeClassName") == "kata"
            vus.append(n)
    p = reecrire(prov, f)
    assert len(vus) == 1, vus
    return p


def en_caddy(prov):
    """Même provenance, dépôt, commit, image et fermeture renommés « caddy » (contenus des TaskRun compris)."""
    def texte(x):
        for a, b in ((GIT, GIT.replace("sample-app", "caddy")), (COMMIT, COMMIT_CADDY),
                     (f"{REG}/builds/sample-app", f"{REG}/builds/caddy"),
                     (f"{REG}/builds/fermetures/sample-app", f"{REG}/builds/fermetures/caddy")):
            x = x.replace(a, b)
        return x
    p = json.loads(texte(json.dumps(prov)))
    for d in p["predicate"]["buildDefinition"]["resolvedDependencies"]:
        if d.get("content"):
            d["content"] = base64.b64encode(texte(base64.b64decode(d["content"]).decode()).encode()).decode()
    return p


def etendre(ajouts):
    """Liste revue avec des références de plus : {tâche: empreinte}, sous la clé existante ou sous une clé neuve."""
    lignes = LISTE.split("\n")
    for tache, digest in ajouts.items():
        cle = f"  oci://{REG}/tekton/tasks/{tache}:"
        if cle in lignes:
            assert lignes.count(cle) == 1
            i = lignes.index(cle) + 1
            while i < len(lignes) and lignes[i].startswith("    "):
                i += 1
            lignes[i:i] = [f"    - ref: sha256:{digest}"]
        else:
            while lignes[-1] == "":
                lignes.pop()
            lignes += [cle, f"    - ref: sha256:{digest}", ""]
    return "\n".join(lignes)


def source(depot, commit):
    return {"git": {"url": f"https://sc-stockage.poc.test:3000/workspace/{depot}.git", "revision": commit}}


S, SC = source("sample-app", COMMIT), source("caddy", COMMIT_CADDY)
CADDY, FERM_C = en_caddy(PROV), en_caddy(FERM)
VAR = {"construire-image": CONSTRUIRE_2, "preparer-entrees": PREPARER_2}
V_CADDY = changer(changer(CADDY, "construire-image", CONSTRUIRE_2), "preparer-entrees", PREPARER_2)
RENOMMEE = "construire-image-caddy"
P_RENOMMEE = "preparer-entrees-caddy"

# nom : (provenance jugée, provenance de sa fermeture, source attendue, références ajoutées à la liste)
CAS = {
    "T0": (PROV, FERM, S, {}),
    "T1": (PROV, FERM, S, VAR),
    "V1": (V_CADDY, FERM_C, SC, {}),
    "V2": (V_CADDY, FERM_C, SC, VAR),
    "V3": (changer(V_CADDY, "construire-image", CONSTRUIRE_3), FERM_C, SC, VAR),
    "V4": (sans_kata(V_CADDY), FERM_C, SC, VAR),
    "N1": (sans_kata(changer(V_CADDY, "construire-image", CONSTRUIRE_2, RENOMMEE)), FERM_C, SC,
           {RENOMMEE: CONSTRUIRE_2, "preparer-entrees": PREPARER_2}),
    "N2": (changer(V_CADDY, "preparer-entrees", PREPARER_2, P_RENOMMEE), FERM_C, SC,
           {"construire-image": CONSTRUIRE_2, P_RENOMMEE: PREPARER_2}),
    "S1": (V_CADDY, FERM_C, S, VAR),
    "S2": (V_CADDY, FERM_C, source("caddy", COMMIT_AUTRE), VAR),
    "C1": (CADDY, FERM_C, SC, VAR),
    "C2": (changer(PROV, "construire-image", CONSTRUIRE_2), FERM, S, VAR),
}

for nom, (prov, ferm, attendue, ajouts) in CAS.items():
    s = ferm["subject"][0]
    entree = {
        "attestations": [{"statement": prov}],
        "image": {"ref": f"{prov['subject'][0]['name']}@sha256:{prov['subject'][0]['digest']['sha256']}",
                  "source": attendue, "signatures": [{"keyid": "", "sig": "simulée par le banc"}]},
        "banc_fermeture": {"ref": f"{s['name']}@sha256:{s['digest']['sha256']}", "enonce": ferm},
    }
    with open(f"{sortie}/{nom}.json", "w", encoding="utf-8") as f:
        json.dump(entree, f)
    with open(f"{sortie}/{nom}.yml", "w", encoding="utf-8") as f:
        f.write(etendre(ajouts))
    noms = " ".join(f"{tr['metadata']['labels']['tekton.dev/task']}@{d['digest']['sha256'][:8]}" for d, tr in taches(prov))
    print(f"{nom} {noms}")
