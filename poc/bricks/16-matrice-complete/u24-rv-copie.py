#!/usr/bin/env python3
# Brique 16, Ubuntu 24.04, RV : générateur des copies noble du rejeu de Debian 12. Dessin : resultats/u24-rv-dessin.md.
# Produit, sans toucher aux fichiers de Debian 12 :
#   rejeu-u24.sh               rejeu-d12.sh, en-tête de commentaire réécrit
#   rejeu-u24/verifier_deb.py, rebuild_deb.sh, vsa_deb.py   copies de rejeu-d12/, en-tête de commentaire réécrit
#   resultats/u24-rv-copie.diff   compte de chaque remplacement, et diff de chaque copie avec son original
# Remplacements explicites seulement ; chaque règle doit servir au moins une fois. Contrôle de sortie : zéro occurrence des noms
# de Debian 12 et de trixie (hors commentaires qui décrivent les outils de la VM). Sinon rien n'est écrit (code 1).
# La politique (rejeu-u24/politique-replay-u24.md) est rédigée à part, pas générée.
# Usage (racine du dépôt) : python3 -I poc/bricks/16-matrice-complete/u24-rv-copie.py
import difflib
import os
import re
import sys

H = "poc/bricks/16-matrice-complete"
REGLES = [
    ("sample-app-deb12", "sample-app-ubuntu2404"),
    ("sbuild-debian12", "sbuild-ubuntu2404"),
    ("bookworm-amd64-go.tar", "noble-amd64-go-node.tar"),
    ("bookworm-amd64.tar", "noble-amd64.tar"),
    ("--dist=bookworm", "--dist=noble"),
    ("politique-replay-deb12.md", "politique-replay-u24.md"),
    ("rejeu-d12", "rejeu-u24"),
    ("d12-d2-build.log", "u24-d2-build.log"),
    ("d12-rv-", "u24-rv-"),
    ("supply-chain-poc/16/rv", "supply-chain-poc/16/u24-rv"),
    ("d12rv", "u24rv"),
    ("comme anon() de d12-d2.sh", "comme anon() du script de D"),
    # essai de la VSA en session A, sur la répétition du jour : le délai de 24 h n'est pas tenu, 3 KO attendus au lieu de 2
    ("# la répétition (lien établi). Attendu (07d : délai de 24 h déjà écoulé) : refus, exactement sur les deux conditions que la",
     "# la répétition (lien établi, le jour même du build). Attendu : refus, exactement sur les trois conditions que la"),
    ("# répétition ne peut pas tenir (lien établi au départ et à la fin), délai tenu, Go du domaine go1.26.10, et aucun énoncé écrit",
     "# répétition ne peut pas tenir (lien établi au départ et à la fin, délai de 24 h), Go du domaine go1.26.10, et aucun énoncé écrit"),
    ('[ "$k" = 2 ]', '[ "$k" = 3 ]'),
    ("'^OK   timeVerified .* au moins 24 h'", "'^KO   timeVerified .* au moins 24 h'"),
    ("refus attendu (2 KO : lien établi au départ et à la fin ; délai tenu ; go1.26.10)", "refus attendu (3 KO : lien établi au départ et à la fin, délai de 24 h ; go1.26.10)"),
    # règle du propriétaire : curl -q en premier argument (aucune configuration de l'hôte)
    ('curl -fsS --cacert "$CA"', 'curl -q -fsS --cacert "$CA"'),
    ('curl -s --cacert "$CA"', 'curl -q -s --cacert "$CA"'),
]
INTERDITS = [r"bookworm", r"debian.?12", r"deb12", r"d12", r"ca044da7", r"aab5cf5e", r"debian13", r"s6b-", r"poc/16/rv"]

ENTETE = {
    "rejeu-u24.sh": """# Brique 16, Ubuntu 24.04, RV : rejeu du deb noble 9a39e898 dans sc-replay et VSA. GÉNÉRÉ par u24-rv-copie.py depuis le script de
# rejeu de Debian 12 (remplacements listés dans resultats/u24-rv-copie.diff). Ne pas éditer à la main : modifier le générateur.
# Dessin et prédictions : resultats/u24-rv-dessin.md. Étapes, chacune sur accord nommé du propriétaire :
#   transporter, verifier, repetition, vsa_essai   session A (lectures anonymes de Zot et de Forgejo ; sudo dans la VM ; rien signé)
#   rebuild                             session B, au moins 24 h après la fin du build (virsh domif-setlink : lien coupé)
#   vsa, pousser_vsa, lire_vsa          session B, après la poussée git qui fige la politique
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/rejeu-u24.sh <étape>   (journal :
#   resultats/u24-rv-<étape>.log, refusé s'il existe ; adresses de Zot et de la VM masquées)
""",
    "py": """# Copie noble (brique 16, Ubuntu 24.04, RV), produite par u24-rv-copie.py depuis la copie de Debian 12 :
# chemins de RV (~/u24rv, /var/tmp/u24rv-r4), image sbuild-ubuntu2404, fermeture sample-app-ubuntu2404, chroot noble avec Go et Node.
""",
    "sh": """# Copie noble (brique 16, Ubuntu 24.04, RV), produite par u24-rv-copie.py depuis la copie de Debian 12 :
# chemins de RV (~/u24rv, /var/tmp/u24rv-r4), fermeture sample-app-ubuntu2404, chroot noble-amd64-go-node.tar, --dist=noble.
""",
}


def reecrire(texte, entete, borne):
    # remplace les lignes de commentaire entre le shebang (s'il existe) et la première ligne qui satisfait borne
    lignes = texte.splitlines(keepends=True)
    debut = 1 if lignes[0].startswith("#!") else 0
    fin = next(i for i in range(debut, len(lignes)) if borne(lignes[i]))
    if fin == debut or any(not x.startswith("#") for x in lignes[debut:fin]):
        sys.exit("REFUS : en-tête inattendu")
    return "".join(lignes[:debut]) + entete + "".join(lignes[fin:])


vus = {a: 0 for a, _ in REGLES}
compte, restes, sorties = [], [], {}
for nom, src, entete, borne in (
        ("rejeu-u24.sh", "rejeu-d12.sh", ENTETE["rejeu-u24.sh"], lambda x: x.startswith("set -euo")),
        ("rejeu-u24/verifier_deb.py", "rejeu-d12/verifier_deb.py", ENTETE["py"], lambda x: x.startswith("# Brique 06")),
        ("rejeu-u24/vsa_deb.py", "rejeu-d12/vsa_deb.py", ENTETE["py"], lambda x: x.startswith("# Brique 06")),
        ("rejeu-u24/rebuild_deb.sh", "rejeu-d12/rebuild_deb.sh", ENTETE["sh"], lambda x: x.startswith("# Brique 06"))):
    o = open(f"{H}/{src}", encoding="utf-8").read()
    t = reecrire(o, entete, borne)
    for a, b in REGLES:
        n = t.count(a)
        if n:
            t = t.replace(a, b)
            vus[a] += n
            compte.append(f"{nom} : {n} × {a!r} -> {b!r}")
    for i, l in enumerate(t.splitlines(), 1):
        for m in INTERDITS:
            if re.search(m, l):
                restes.append(f"{nom}:{i} [{m}] {l.strip()[:140]}")
        if "trixie" in l and not l.lstrip().startswith("#"):
            restes.append(f"{nom}:{i} [trixie] {l.strip()[:140]}")
    sorties[f"{H}/{nom}"] = (t, f"{H}/{src}", o)
restes += [f"règle sans effet : {a!r}" for a, n in vus.items() if n == 0]
if restes:
    print("REFUS, rien n'est écrit :")
    print("\n".join(restes))
    sys.exit(1)
for chemin in sorties:
    if os.path.exists(chemin):
        sys.exit(f"REFUS : {chemin} existe déjà")
d = ["# u24-rv-copie.py : remplacements appliqués", *compte, ""]
for chemin, (t, src, o) in sorties.items():
    d += list(difflib.unified_diff(o.splitlines(), t.splitlines(), src, chemin, lineterm="", n=0)) + [""]
os.makedirs(f"{H}/rejeu-u24", exist_ok=True)
for chemin, (t, _, _) in sorties.items():
    open(chemin, "w", encoding="utf-8").write(t)
    os.chmod(chemin, 0o664)
open(f"{H}/resultats/u24-rv-copie.diff", "w", encoding="utf-8").write("\n".join(d) + "\n")
print("\n".join(compte))
print("contrôle de sortie : 0 occurrence interdite")
