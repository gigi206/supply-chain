"""PH1 à PH3 (cadrage-pip-binaire.md, « Façade avec des roues ») : le seul filtre de roues de Hermeto 0.64.0 (WheelsFilter,
python/pip/package_distributions.py), exécuté par l'interpréteur de Hermeto sur les noms des roues d'un dossier. Aucun code de
Hermeto n'est copié ici : le script importe le paquet installé. Ce n'est pas une mesure de l'outil entier ; les sdists se
déduisent de la politique (package_policy), imprimée par projet.

Usage : <python de Hermeto> -I -B pip_filtre_hermeto.py <dossier des roues>
"""
import collections
import os
import sys

from hermeto.core.models.input import PipBinaryFilters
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
