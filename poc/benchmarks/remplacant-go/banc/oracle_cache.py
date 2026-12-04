"""fermer.py (gelé à 2c396824), lancé tel quel, avec le même cache en lecture seule que « fermeture fermer --cache » : get() lit d'abord
<cache>/<hôte>/<chemin> (sans requête, sans « .. »), puis le réseau. Le cache n'est pas cru : l'adresse passe controler_url, et chaque
fichier est vérifié par fermer.py comme un fichier reçu. Rien n'est écrit dans fermetures/.

Usage : python3 -I oracle_cache.py <cache> <sources> <sortie> '<paquets>' [--complement f.json] [--reglage f.json] [--roues]
"""
import json
import pathlib
import sys
import urllib.parse

ICI = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(ICI.parent.parent / "fermetures"))
import fermer as F  # noqa: E402
from verrous import commun as X  # noqa: E402
from verrous import yaml_strict  # noqa: E402

CACHE = pathlib.Path(sys.argv[1])
ORIGINE = F.get


def get(u, accept=None):
    F.controler_url(u)
    p = urllib.parse.urlsplit(u)
    if not p.query and not p.fragment and p.path and ".." not in p.path.split("/"):
        f = CACHE / p.hostname / p.path.lstrip("/")
        if f.is_file():
            return f.read_bytes()
    return ORIGINE(u, accept)


F.get = get

if __name__ == "__main__":
    a = sys.argv[2:]
    roues = "--roues" in a
    a = [x for x in a if x != "--roues"]
    comp, regl = {}, None
    for opt in ("--complement", "--reglage"):
        if opt in a:
            i = a.index(opt)
            if opt == "--complement":
                comp = json.loads(pathlib.Path(a[i + 1]).read_text())
            else:
                regl = a[i + 1]
            a = a[:i] + a[i + 2:]
    src, sortie, paquets = a
    try:
        f, faits, b = F.fermer(src, sortie, json.loads(paquets), comp, roues, F.lire_reglage(regl, src) if regl else None)
    except (X.Refus, yaml_strict.Illisible) as e:
        print(f"REFUS : {e}", file=sys.stderr)
        sys.exit(1)
    print(f"{len(f.fichiers)} fichiers, {sum(x['taille'] for x in f.fichiers)} octets, {len(b['components'])} composants, {len(f.refus)} refusés")
    sys.exit(2 if f.refus else 0)
