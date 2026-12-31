#!/usr/bin/env python3
"""Brique 22, étape B : cas du banc regles.sh, faits des provenances réelles de caddy, de sample-app et du deb de la 07d.

Usage : python3 -I regles.py <cache supply-chain-poc> <taches.yml> <sortie>
FABRIQUÉS : la tâche commune, sa recette et son image de build, la liste revue étendue, et toute provenance dite « modifiée ».
"""
import base64
import copy
import hashlib
import json
import sys

cache, liste, sortie = sys.argv[1:]
REG = "sc-stockage.poc.test:5000"
FORGE = "https://sc-stockage.poc.test:3000/workspace"
LISTE = open(liste, encoding="utf-8").read()


def fab(nom):
    return "sha256:" + hashlib.sha256(("brique 22, banc des règles : " + nom).encode()).hexdigest()


def lire(chemin):
    t = open(f"{cache}/{chemin}", encoding="utf-8").read()
    return [json.loads(x) for x in t.splitlines() if x.strip()] if chemin.endswith(".jsonl") else [json.loads(t)]


SA, SAF = lire("10/provenance.json"), lire("03/f2/prov.json")
CA, CAF = lire("21/c1/construire-2/prov.jsonl"), lire("21/c1/prefetch-1/prov.jsonl")
DEB, DEBF = lire("07d/construction-go-4/prov.json"), lire("07d/fermeture-go/prov.json")
COMMUNE, RECETTE, BUILDER, AUTRE = fab("tâche commune"), fab("recette"), fab("image de build"), fab("autre")
CADDY_T = "sha256:37f0d39526affb3c65eec2ab066203a9bf1c57dd28706ea07443f8515d597c9b"
ANCIENNE_T = "sha256:4dcbc4b7468137d894bb40085b32b9cc816a37bfece3204ed06466ee4741eb6b"
assert CADDY_T in LISTE and ANCIENNE_T in LISTE and COMMUNE not in LISTE


def modifier(provs, tache, f):
    """Applique f à chaque TaskRun de cette tâche, puis le réencode ; les empreintes de la dépendance suivent son bundle."""
    r, n = copy.deepcopy(provs), 0
    for p in r:
        for d in p["predicate"]["buildDefinition"]["resolvedDependencies"]:
            if not d.get("content"):
                continue
            tr = json.loads(base64.b64decode(d["content"]))
            if tr["metadata"]["labels"]["tekton.dev/task"] == tache:
                f(tr)
                bundle = next(x["value"] for x in tr["spec"]["taskRef"]["params"] if x["name"] == "bundle")
                d["uri"], d["digest"] = bundle.split("@")[0], {"sha256": bundle.split("@sha256:")[1]}
                d["content"] = base64.b64encode(json.dumps(tr).encode()).decode()
                n += 1
    assert n >= 1, (tache, n)
    return r


def construire(digest, **params):
    def f(tr):
        for x in tr["spec"]["taskRef"]["params"]:
            if x["name"] == "bundle":
                x["value"] = f"{REG}/tekton/tasks/construire-image@{digest}"
        tr["spec"].setdefault("params", [])
        tr["spec"]["params"] += [{"name": k.replace("_", "-"), "value": v} for k, v in params.items()]
    return f


def sans_fermeture(tr):
    for x in tr["spec"]["params"]:
        if x["name"] == "fermeture":
            x["value"] = "aucune"
    avant = len(tr["status"]["results"])
    tr["status"]["results"] = [x for x in tr["status"]["results"] if x["name"] != "FERMETURE_ARTIFACT_INPUTS"]
    assert len(tr["status"]["results"]) == avant - 1


def renommer(provs, nom, digest):
    """FABRIQUÉ : provenances d'une fermeture, sous un autre nom et un autre digest, dans le sujet et dans les résultats de publication."""
    r, n = copy.deepcopy(provs), 0
    for p in r:
        s = p["subject"][0]
        s["name"], s["digest"]["sha256"] = nom, digest
        for d in p["predicate"]["buildDefinition"]["resolvedDependencies"]:
            if d.get("content"):
                tr = json.loads(base64.b64decode(d["content"]))
                for x in tr["status"].get("results", []):
                    if x["name"] in ("IMAGE_URL", "IMAGE_DIGEST"):
                        x["value"], n = nom if x["name"] == "IMAGE_URL" else "sha256:" + digest, n + 1
                d["content"] = base64.b64encode(json.dumps(tr).encode()).decode()
    assert n == 2 * len(r), n
    return r


def attendus(**v):
    return {"attendu_" + k: x for k, x in v.items()}


# La provenance de la fermeture des sources du deb n'est pas sur l'hôte : fabriquée depuis celle de sample-app
DEB_SRC = renommer(SAF, f"{REG}/builds/fermetures/sample-app-sources", "50dc73f72d04be852a04f5de86683f4afee9ffdc78144124cbfbb7dbf454bd21")


def commit(provs, depot):
    return next(d["digest"]["sha1"] for p in provs for d in p["predicate"]["buildDefinition"]["resolvedDependencies"]
                if d["uri"] == f"git+{FORGE}/{depot}.git")


TETE = f"  oci://{REG}/tekton/tasks/construire-image:\n"
assert LISTE.count(TETE) == 1
ETENDUE = LISTE.replace(TETE, TETE + f"    - ref: {COMMUNE}\n")
# La fermeture du deb a été faite par prefetch-deb 4dac0609, retirée de la liste le 06/12/2026 : liste de l'époque, reconstituée ici
TETE_DEB = f"  oci://{REG}/tekton/tasks/prefetch-deb:\n"
ANCIEN_PREFETCH = next(b for p in DEBF for d in p["predicate"]["buildDefinition"]["resolvedDependencies"] if d.get("content")
                       for tr in [json.loads(base64.b64decode(d["content"]))] if tr["metadata"]["labels"]["tekton.dev/task"] == "prefetch-deb"
                       for b in [next(x["value"] for x in tr["spec"]["taskRef"]["params"] if x["name"] == "bundle").split("@")[1]])
assert ANCIEN_PREFETCH.startswith("sha256:4dac0609") and LISTE.count(TETE_DEB) == 1
EPOQUE = LISTE.replace(TETE_DEB, TETE_DEB + f"    - ref: {ANCIEN_PREFETCH}\n")
SC, SS = ("caddy", commit(CA, "caddy")), ("sample-app", commit(SA, "sample-app"))
DECL = attendus(tache=CADDY_T, fermeture="gomod")                       # caddy tel que déclaré en vigueur
NEUVE = attendus(tache=COMMUNE, recette=RECETTE, builder=BUILDER, fermeture="gomod")
AUCUNE = {**NEUVE, "attendu_fermeture": "aucune"}
BON = {"recette_sha256": RECETTE, "builder": BUILDER}


def par(digest, provs=CA, **p):
    return modifier(provs, "construire-image", construire(digest, **p))


def doubler(provs, **change):
    """FABRIQUÉ : ajoute une seconde construire-image, dont un paramètre diffère."""
    r = copy.deepcopy(provs)
    for p in r:
        deps = p["predicate"]["buildDefinition"]["resolvedDependencies"]
        for d in list(deps):
            if d.get("content"):
                tr = json.loads(base64.b64decode(d["content"]))
                if tr["metadata"]["labels"]["tekton.dev/task"] == "construire-image":
                    for x in tr["spec"]["params"]:
                        x["value"] = change.get(x["name"].replace("-", "_"), x["value"])
                    deps.append({**d, "content": base64.b64encode(json.dumps(tr).encode()).decode()})
    return r


SANS_F = modifier(par(COMMUNE, **BON), "preparer-entrees", sans_fermeture)
SEULS = [p for p in CA if "taskRef" in p["predicate"]["buildDefinition"]["externalParameters"]["runSpec"]]
assert len(SEULS) == 2
CAS = {  # nom : provenances, fermetures, source, valeurs attendues, liste
    "sample-app": (SA, SAF, SS, {}, LISTE),
    "deb": (DEB, DEBF + DEB_SRC, SS, {}, EPOQUE),
    "deb-prefetch-retire": (DEB, DEBF + DEB_SRC, SS, {}, LISTE),
    "deb-fermeture-manquante": (DEB, DEBF, SS, {}, EPOQUE),
    "caddy": (CA, CAF, SC, DECL, LISTE),
    "caddy-sans-valeur": (CA, CAF, SC, {}, LISTE),
    "caddy-autre-tache": (par(ANCIENNE_T), CAF, SC, DECL, LISTE),
    "commune": (par(COMMUNE, **BON), CAF, SC, NEUVE, ETENDUE),
    "commune-non-inscrite": (par(COMMUNE, **BON), CAF, SC, NEUVE, LISTE),
    "commune-sans-recette": (par(COMMUNE), CAF, SC, NEUVE, ETENDUE),
    "commune-autre-recette": (par(COMMUNE, recette_sha256=AUTRE, builder=BUILDER), CAF, SC, NEUVE, ETENDUE),
    "commune-autre-builder": (par(COMMUNE, recette_sha256=RECETTE, builder=AUTRE), CAF, SC, NEUVE, ETENDUE),
    "tache-approuvee-bons-parametres": (par(ANCIENNE_T, **BON), CAF, SC, NEUVE, ETENDUE),
    "aucune": (SANS_F, [], SC, AUCUNE, ETENDUE),
    "aucune-mais-fermeture": (par(COMMUNE, **BON), CAF, SC, AUCUNE, ETENDUE),
    "gomod-sans-fermeture": (SANS_F, [], SC, NEUVE, ETENDUE),
    "sample-app-aucune": (SA, SAF, SS, AUCUNE, ETENDUE),
    "deb-aucune": (DEB, DEBF + DEB_SRC, SS, AUCUNE, EPOQUE),
    "sample-app-autre-tache": (par(CADDY_T, provs=SA), SAF, SS, {}, LISTE),
    "sample-app-commune": (par(COMMUNE, provs=SA, **BON), SAF, SS, {}, ETENDUE),
    "sample-app-commune-declaree": (par(COMMUNE, provs=SA, **BON), SAF, SS, NEUVE, ETENDUE),
    "commune-deux-dont-une-mauvaise": (doubler(par(COMMUNE, **BON), recette_sha256=AUTRE), CAF, SC, NEUVE, ETENDUE),
    "commune-valeur-mal-formee": (par(COMMUNE, recette_sha256="absente", builder=BUILDER), CAF, SC, {**NEUVE, "attendu_recette": "absente"}, ETENDUE),
    "taskruns-seuls": (SEULS, CAF, SC, DECL, LISTE),
}
for nom, (provs, ferms, (depot, c), valeurs, lst) in CAS.items():
    s = provs[0]["subject"][0]
    refs = {}
    for f in ferms:
        x = f["subject"][0]
        refs.setdefault(f"{x['name']}@sha256:{x['digest']['sha256']}", []).append(f)
    with open(f"{sortie}/{nom}.json", "w", encoding="utf-8") as h:
        json.dump({"attestations": [{"statement": p} for p in provs],
                   "image": {"ref": f"{s['name']}@sha256:{s['digest']['sha256']}", "signatures": [{"keyid": "", "sig": "simulée par le banc"}],
                             "source": {"git": {"url": f"{FORGE}/{depot}.git", "revision": c}}},
                   "banc_fermetures": refs, "banc_attendus": valeurs}, h)
    with open(f"{sortie}/{nom}.yml", "w", encoding="utf-8") as h:
        h.write(lst)
print(f"{len(CAS)} cas écrits")
