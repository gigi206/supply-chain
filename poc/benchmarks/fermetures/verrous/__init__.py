"""Un lecteur de verrou par format. Chacun : lecteur(racine des sources, sous-dossier, options) -> liste d'entrées (commun.entree)."""
from . import au_dela, autres, javascript, python

LECTEURS = {"gomod": autres.gomod, "npm": javascript.npm, "yarn": javascript.yarn, "pnpm": javascript.pnpm, "pip": python.pip,
            "uv": python.uv, "x-uv": python.uv, "bundler": autres.bundler, "cargo": autres.cargo, "maven": autres.maven,
            "x-maven": autres.maven, "generic": autres.fichiers, **au_dela.LECTEURS}
