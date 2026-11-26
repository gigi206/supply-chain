#!/usr/bin/env python3
"""Banc B2 (à sec) : analyse d'une fermeture de dérivations Nix.

Entrée : le JSON de `nix derivation show -r <installable>` (fichier en argument).
Sortie : comptes (M1), graines binaires (M2), origine des sources (M3),
et la liste des noms de dérivations (pour le recouvrement de M4).
Lecture seule, aucun accès réseau.
"""
import json
import re
import sys
from collections import Counter


def charger(chemin):
    with open(chemin, encoding="utf-8") as f:
        brut = json.load(f)
    # Nix récent enveloppe les dérivations ({"derivations": {...}, "version": N}).
    if isinstance(brut, dict) and "derivations" in brut and isinstance(brut["derivations"], dict):
        brut = brut["derivations"]
    return {base(k): v for k, v in brut.items()}


def base(chemin):
    return chemin.rsplit("/", 1)[-1]


def variables(drv):
    """Variables d'une dérivation : env, et structuredAttrs (nixpkgs 26.05 met
    les variables des fetchers, dont urls en liste, hors de env). Les listes
    de chaînes sont jointes par des espaces, comme dans env."""
    res = dict(drv.get("env", {}))
    for k, v in (drv.get("structuredAttrs") or {}).items():
        if isinstance(v, list) and all(isinstance(x, str) for x in v):
            v = " ".join(v)
        elif isinstance(v, bool):
            v = "1" if v else ""
        res.setdefault(k, v)
    return res


def est_fod(drv):
    sorties = drv.get("outputs", {})
    if len(sorties) != 1:
        return False
    s = next(iter(sorties.values()))
    return bool(s.get("hash")) or bool(s.get("hashAlgo") and s.get("hash") is not None)


def chemins_sortie(drv):
    # Le format de Nix 2.34 omet le chemin des sorties fixées dans "outputs" :
    # on le lit aussi dans l'environnement (variable du nom de la sortie).
    res = []
    for nom_sortie, s in drv.get("outputs", {}).items():
        p = s.get("path") or variables(drv).get(nom_sortie)
        if p:
            res.append(base(p))
    return res


def nom(cle, drv):
    n = drv.get("name") or variables(drv).get("name")
    if n:
        return n
    return re.sub(r"^[a-z0-9]{32}-", "", cle).removesuffix(".drv")


HOTES_GIT = re.compile(
    r"(github\.com|githubusercontent\.com|gitlab\.|codeberg\.org|sr\.ht|bitbucket\.org|"
    r"git\.savannah|gitweb|/cgit/|git\.kernel\.org|salsa\.debian\.org|gitea\.)"
)


def origine(drv):
    env = variables(drv)
    # Clone réel : variables propres à fetchgit. Le passage de 16:39:23Z testait
    # « rev », que portent aussi les archives de fetchFromGitHub : 48 archives
    # .tar.gz y avaient été comptées comme clones.
    if "deepClone" in env or "leaveDotGit" in env:
        return "clone git"
    urls = (env.get("urls") or env.get("url") or "").split()
    if not urls:
        return "FOD sans URL (vendoring, npm, autre)"
    u = urls[0]
    if HOTES_GIT.search(u):
        return "archive d'un hébergeur git"
    if u.startswith("mirror://"):
        return "archive de miroir (" + u.split("/")[2] + ")"
    return "autre archive"


# Heuristique par le nom (borne basse) : archives de toolchains binaires amont.
# Premier passage : « rust-1.91.1-x86_64-unknown-linux-gnu » manquait au motif.
GRAINE_NOM = re.compile(
    r"(bootstrap-tools|busybox|hex0-seed|bootstrap-seeds|-binary$|unknown-linux|linux-amd64|linux-x64|"
    r"x86_64-linux|i686-linux|prebuilt|\.whl$)"
)


def main():
    fermeture = charger(sys.argv[1])
    etiquette = sys.argv[2]
    fods = {k: v for k, v in fermeture.items() if est_fod(v)}
    sortie_fod = {}
    for k, v in fods.items():
        for p in chemins_sortie(v):
            sortie_fod[p] = k

    print(f"== {etiquette}")
    print(f"M1 dérivations : {len(fermeture)} ; FOD : {len(fods)} ; à compiler : {len(fermeture) - len(fods)}")

    # M2 : graines = FOD exécutées comme builder, ou reconnues par leur nom.
    graines_builder = Counter()
    for k, v in fermeture.items():
        b = v.get("builder", "")
        if b.startswith("/nix/store/") or b.startswith("/"):
            p = b.split("/")[3] if b.startswith("/nix/store/") else None
            if p and p in sortie_fod:
                graines_builder[nom(sortie_fod[p], fods[sortie_fod[p]])] += 1
    graines_nom = sorted({nom(k, v) for k, v in fods.items() if GRAINE_NOM.search(nom(k, v))})
    print("M2 graines exécutées comme builder (nom : nombre de dérivations qui l'exécutent) :")
    for n, c in sorted(graines_builder.items()):
        print(f"   {n} : {c}")
    if not graines_builder:
        print("   aucune")
    execs = sorted({nom(k, v) for k, v in fods.items() if variables(v).get("executable") == "1"})
    print("M2 FOD téléchargées comme exécutables : " + (", ".join(execs) if execs else "aucune"))
    print("M2 FOD reconnues par leur nom : " + (", ".join(graines_nom) if graines_nom else "aucune"))
    # Chemin le plus court de la racine (dérivation dont personne ne dépend) à chaque graine.
    utilisees = {d for v in fermeture.values() for d in v.get("inputs", {}).get("drvs", {})}
    racines = [k for k in fermeture if k not in utilisees]
    for k, v in fods.items():
        if not GRAINE_NOM.search(nom(k, v)):
            continue
        prec = {r: None for r in racines}
        file = list(racines)
        while file:
            c = file.pop(0)
            if c == k:
                break
            for d in fermeture[c].get("inputs", {}).get("drvs", {}):
                if d not in prec and d in fermeture:
                    prec[d] = c
                    file.append(d)
        chaine, c = [], k
        while c:
            chaine.append(nom(c, fermeture[c]))
            c = prec.get(c)
        print("M2 chemin : " + " <- ".join(chaine))
    builtins = Counter(v.get("builder", "") for v in fermeture.values() if v.get("builder", "").startswith("builtin:"))
    print("M2 builders internes à Nix : " + ", ".join(f"{b} ({c})" for b, c in sorted(builtins.items())))

    # M3 : origine des sources.
    orig = Counter(origine(v) for v in fods.values())
    print("M3 origine des FOD :")
    for o, c in orig.most_common():
        print(f"   {o} : {c} ({100 * c / len(fods):.1f} %)")

    hotes = Counter()
    for v in fods.values():
        if origine(v) == "autre archive":
            env = variables(v)
            u = (env.get("urls") or env.get("url") or "").split()[0]
            hotes[u.split("/")[2] if "://" in u else u[:40]] += 1
    print("M3 hôtes des « autres archives » (10 premiers) : "
          + ", ".join(f"{h} ({c})" for h, c in hotes.most_common(10)))

    # Noms des dérivations, pour le recouvrement (M4).
    with open(sys.argv[3], "w", encoding="utf-8") as f:
        for k in sorted(fermeture):
            f.write(k + "\n")


if __name__ == "__main__":
    main()
