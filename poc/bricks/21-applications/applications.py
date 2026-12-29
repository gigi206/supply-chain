#!/usr/bin/env python3
"""Brique 21 : lecture et contrôle des déclarations d'application (choix 1 : un fichier de ce dépôt, applications/<nom>.json).

Usage, à la racine du dépôt :
  python3 -I poc/bricks/21-applications/applications.py verifier          contrôle toutes les déclarations
  python3 -I poc/bricks/21-applications/applications.py source <nom>      source attendue, au format de ec (input.image.source)
  python3 -I poc/bricks/21-applications/applications.py recette <nom> <sortie>   empreinte de la tâche de construction déclarée

Une déclaration n'est lue que si elle est approuvée, c'est-à-dire commitée : le contenu vient de HEAD, et tout écart avec le
fichier de travail est refusé. Limite : un commit local suffit, rien ne prouve ici l'accord du propriétaire.
Bibliothèque standard seule. Tout champ inconnu, absent ou en double est refusé. Code 0 si tout est conforme, 1 sinon.
"""
import json
import re
import subprocess
import sys

DOSSIER = "poc/bricks/21-applications/applications"
LISTE = "poc/bricks/08-trust-plane/politique/porte/taches.yml"
REGISTRE = "sc-stockage.poc.test:5000"
FORGE = "https://sc-stockage.poc.test:3000"
VERSION = "supply-chain.example/v1alpha1"
NOM = r"[a-z0-9]([a-z0-9-]{0,38}[a-z0-9])?"
EMPREINTE = r"sha256:[0-9a-f]{64}"
# Formes que la porte sait juger aujourd'hui pour une image (porte.rego : _constructions, _attendues, _forme)
ECOSYSTEMES = {"gomod"}
TACHES = {"image": "construire-image"}


class Refus(Exception):
    pass


def git(*args):
    r = subprocess.run(["git", *args], capture_output=True, check=False)
    if r.returncode != 0:
        raise Refus(f"git {args[0]} : {r.stderr.decode(errors='replace').strip()[:200]}")
    return r.stdout


def lire(chemin):
    """Contenu de HEAD, exigé égal au fichier de travail et à l'index."""
    if git("status", "--porcelain=v1", "--ignored", "--", chemin):
        raise Refus(f"{chemin} : différent de la version commitée, non approuvé")
    return git("show", f"HEAD:{chemin}").decode("utf-8")


def sans_double(paires):
    d = dict(paires)
    if len(d) != len(paires):
        raise Refus("champ en double : " + ", ".join(sorted({k for k, _ in paires if [x for x, _ in paires].count(k) > 1})))
    return d


def objet(x, champs, ou):
    if not isinstance(x, dict):
        raise Refus(f"{ou} : objet attendu")
    if set(x) != set(champs):
        raise Refus(f"{ou} : champs {sorted(x)}, attendus {sorted(champs)}")
    return [x[c] for c in champs]


def texte(x, motif, ou):
    if not isinstance(x, str) or not re.fullmatch(motif, x):
        raise Refus(f"{ou} : valeur refusée {json.dumps(x, ensure_ascii=False)[:120]}")
    return x


def liste(x, ou):
    if not isinstance(x, list) or not x:
        raise Refus(f"{ou} : liste non vide attendue")
    return x


def unique(valeurs, ou):
    if len(set(valeurs)) != len(valeurs):
        raise Refus(f"{ou} : valeur en double")


def approuvees(texte_liste, tache):
    """Empreintes inscrites pour une tâche dans la liste revue ; même lecture que listee (commun.sh)."""
    dans, refs = False, set()
    for ligne in texte_liste.split("\n"):
        mots = ligne.split()
        if mots[:1] == [f"oci://{REGISTRE}/tekton/tasks/{tache}:"]:
            dans = True
        elif re.match(r"  [^ ]", ligne):
            dans = False
        elif dans and mots[:2] == ["-", "ref:"] and len(mots) == 3:
            refs.add(mots[2])
    return refs


def controler(brut, nom, texte_liste):
    doc = json.loads(brut, object_pairs_hook=sans_double)
    version, genre, meta, spec = objet(doc, ["apiVersion", "kind", "metadata", "spec"], "racine")
    texte(version, re.escape(VERSION), "apiVersion")
    texte(genre, "Application", "kind")
    (n,) = objet(meta, ["name"], "metadata")
    if texte(n, NOM, "metadata.name") != nom:
        raise Refus(f"metadata.name : {n}, fichier {nom}.json")
    source, fermetures, sorties = objet(spec, ["source", "closures", "outputs"], "spec")
    depot, commit = objet(source, ["repository", "commit"], "spec.source")
    texte(depot, f"workspace/{NOM}", "spec.source.repository")
    texte(commit, r"[0-9a-f]{40}", "spec.source.commit")
    vues = []
    for i, f in enumerate(liste(fermetures, "spec.closures")):
        eco, chemin = objet(f, ["ecosystem", "path"], f"spec.closures[{i}]")
        if not isinstance(eco, str) or eco not in ECOSYSTEMES:
            raise Refus(f"spec.closures[{i}].ecosystem : {eco!r} non jugé par la porte (admis : {sorted(ECOSYSTEMES)})")
        texte(chemin, r"\.|[A-Za-z0-9_-][A-Za-z0-9._-]*(/[A-Za-z0-9_-][A-Za-z0-9._-]*)*", f"spec.closures[{i}].path")
        vues.append((eco, chemin))
    unique(vues, "spec.closures")
    noms = []
    for i, s in enumerate(liste(sorties, "spec.outputs")):
        ou = f"spec.outputs[{i}]"
        nom_sortie, genre_sortie, cible, recette = objet(s, ["name", "type", "repository", "recipe"], ou)
        noms.append(texte(nom_sortie, NOM, f"{ou}.name"))
        if not isinstance(genre_sortie, str) or genre_sortie not in TACHES:
            raise Refus(f"{ou}.type : {genre_sortie!r} (admis : {sorted(TACHES)})")
        if cible != f"builds/{nom}":
            raise Refus(f"{ou}.repository : {cible!r}, attendu 'builds/{nom}' (une application ne publie que chez elle)")
        tache, empreinte = objet(recette, ["task", "digest"], f"{ou}.recipe")
        if tache != TACHES[genre_sortie]:
            raise Refus(f"{ou}.recipe.task : {tache!r}, attendu {TACHES[genre_sortie]!r} (la sécurité tient à ce nom)")
        texte(empreinte, EMPREINTE, f"{ou}.recipe.digest")
        if empreinte not in approuvees(texte_liste, tache):
            raise Refus(f"{ou}.recipe.digest : {empreinte[:15]} absente de la liste revue pour {tache}")
    unique(noms, "spec.outputs[].name")
    return doc


def toutes():
    """Déclarations de HEAD, plus tout fichier non commité du dossier (refusé)."""
    if git("status", "--porcelain=v1", "--ignored", "--", DOSSIER):
        raise Refus(f"{DOSSIER} : contient un fichier modifié ou non commité")
    fichiers = git("ls-tree", "-r", "-z", "--full-tree", "HEAD", "--", DOSSIER).decode().split("\0")
    texte_liste = lire(LISTE)
    docs, depots = {}, []
    for entree in filter(None, fichiers):
        infos, chemin = entree.split("\t", 1)
        m = re.fullmatch(re.escape(DOSSIER) + f"/({NOM})\\.json", chemin)
        if not m or infos.split()[0] != "100644":
            raise Refus(f"{chemin} : fichier inattendu dans le dossier des déclarations")
        try:
            docs[m[1]] = controler(lire(chemin), m[1], texte_liste)
        except (Refus, ValueError) as e:
            raise Refus(f"{m[1]} : {e}") from e
        depots += [s["repository"] for s in docs[m[1]]["spec"]["outputs"]]
    unique(depots, "spec.outputs[].repository, toutes applications")
    return docs


def main(args):
    # Hors de la racine, git ne verrait pas les chemins et le contrôle des fichiers modifiés passerait en silence
    if git("rev-parse", "--show-prefix").strip():
        raise Refus("à lancer à la racine du dépôt")
    docs = toutes()
    if args == ["verifier"]:
        for n, d in docs.items():
            print(f"OK   {n} : {d['spec']['source']['repository']}@{d['spec']['source']['commit'][:8]}, "
                  + ", ".join(f"{s['name']} par {s['recipe']['digest'][7:15]}" for s in d["spec"]["outputs"]))
        print(f"{len(docs)} déclaration(s) conforme(s)")
        return
    if len(args) < 2 or args[1] not in docs:
        raise Refus("usage : verifier | source <nom> | recette <nom> <sortie>, avec une application déclarée")
    spec = docs[args[1]]["spec"]
    if args[0] == "source" and len(args) == 2:
        s = spec["source"]
        print(json.dumps({"git": {"url": f"{FORGE}/{s['repository']}.git", "revision": s["commit"]}}, separators=(",", ":")))
    elif args[0] == "recette" and len(args) == 3 and args[2] in [s["name"] for s in spec["outputs"]]:
        print(next(s["recipe"]["digest"] for s in spec["outputs"] if s["name"] == args[2]))
    else:
        raise Refus("commande ou sortie inconnue")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (Refus, ValueError) as e:
        print(f"REFUS {e}", file=sys.stderr)
        sys.exit(1)
