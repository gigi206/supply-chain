"""PH1 à PH5 (cadrage-pip-binaire.md, « Façade avec des roues ») : le seul filtre de roues de Hermeto 0.64.0 (WheelsFilter,
python/pip/package_distributions.py), exécuté par l'interpréteur de Hermeto sur les noms des roues d'un dossier. Aucun code de
Hermeto n'est copié ici : le script importe le paquet installé. Ce n'est pas une mesure de l'outil entier ; les sdists se
déduisent de la politique (package_policy), imprimée par projet.

Usage : <python de Hermeto> -I -B pip_filtre_hermeto.py <dossier des roues>
"""
import collections
import logging
import os
import sys

import pydantic
from hermeto.core.models.input import PipBinaryFilters, PipPackageInput
from hermeto.core.package_managers.python.pip.package_distributions import WheelsFilter
from packaging.utils import canonicalize_name, parse_wheel_filename


class Roue:
    def __init__(self, nom):
        self.filename = nom


roues = sorted(x for x in os.listdir(sys.argv[1]) if x.endswith(".whl"))
projets = sorted({canonicalize_name(parse_wheel_filename(r)[0]) for r in roues})
print(f"{len(roues)} roues, {len(projets)} projets")
for ident, filtre in (("PH1", PipBinaryFilters.with_allow_binary_behavior()), ("PH2", PipBinaryFilters()),
                      ("PH3", PipBinaryFilters(packages="rfc8785"))):
    w = WheelsFilter(filtre)
    politiques = collections.Counter(w.package_policy(p).name for p in projets)
    retenues = [r for r in roues if Roue(r) in w]
    if ident == "PH3":
        retenues = [r for r in retenues if canonicalize_name(parse_wheel_filename(r)[0]) == "rfc8785"]
    print(f"{ident} : roues retenues par le filtre {len(retenues)}" + (f" ({', '.join(retenues)})" if len(retenues) < 4 else "")
          + f" ; politique par projet {dict(sorted(politiques.items()))}")

# PH4 et PH5 (additif du cadrage) : formes d'entrée lues par le modèle d'entrée de Hermeto, sans lancer l'outil
avis = []


class Capte(logging.Handler):
    def emit(self, r):
        avis.append(f"{r.levelname} {r.getMessage()[:80]}")


logging.getLogger().addHandler(Capte())
for ident, entree in (("PH4", {"type": "pip", "allow_binary": "true"}), ("PH5", {"type": "pip", "binary": {"x": 1}})):
    avis.clear()
    try:
        m = PipPackageInput.model_validate(entree)
        b = m.binary
        r = (f"acceptée ; allow_binary {m.allow_binary} ; binary " +
             (f"arch {b.arch}, os {b.os}, py_impl {b.py_impl}, abi {b.abi}, packages {b.packages}" if b else "aucun"))
    except pydantic.ValidationError as e:
        r = "refusée : " + "; ".join(f"{'.'.join(map(str, x['loc']))} {x['type']}" for x in e.errors())
    print(f"{ident} : {r} ; avis {avis or 'aucun'}")

# PH6 et PH6b (décision « Refuser », cadrage) : formes d'allow_binary admises par le modèle d'entrée de Hermeto
formes = [True, False, 1, 0, 2, 1.0, 0.0, None, "true", "True", "TRUE", "false", "1", "0", "yes", "no", "on", "off", "t", "f",
          "y", "n", "", "x", " true", "Yes", "ON", "T", "No", "OFF", "F"]
res = collections.defaultdict(list)
for v in formes:
    try:
        m = PipPackageInput.model_validate({"type": "pip", "allow_binary": v})
        res["vrai" if m.binary is not None else "faux"].append(repr(v))
    except pydantic.ValidationError:
        res["refusé"].append(repr(v))
print("PH6 : " + " ; ".join(f"{k} {', '.join(res[k])}" for k in ("vrai", "faux", "refusé")))

# PH7 (contrôle après le rejeu 37, cadrage) : le filtre des trois :all:, seule forme de binary que la façade admet
w = WheelsFilter(PipBinaryFilters(arch=":all:", os=":all:", py_impl=":all:"))
politiques = collections.Counter(w.package_policy(p).name for p in projets)
print(f"PH7 : roues retenues par le filtre {len([r for r in roues if Roue(r) in w])} ; politique par projet "
      f"{dict(sorted(politiques.items()))}")
