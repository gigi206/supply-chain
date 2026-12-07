# Brique 16, cadrage de Debian 12 : inventaire à HEAD de ce qui nomme la suite trixie ou l'image sbuild-debian13, classé par
# des règles écrites ici avant le lancement (modèle : auto-amorcage/z-releve.py). Hôte seul : git grep sur l'arbre de HEAD,
# hors .claude. Une occurrence qu'aucune classe ne couvre est HORS CLASSE et listée. Les classes D (porte), E (signature de la
# 09), F (rejeu indépendant) et G (observabilité, KPI) disent si la cible touche des briques hors de la chaîne deb.
# Usage (racine du dépôt) : python3 -I poc/bricks/16-matrice-complete/d12-inventaire.py | tee …/resultats/d12-inventaire.log
import subprocess
import sys
from collections import Counter, defaultdict
from datetime import datetime, timezone

B = "poc/bricks/"
MOTIF = r"trixie|sbuild-debian13|debian13|debian-13"
TEXTE = (".md", ".log", ".tsv", ".json", ".jsonl", ".txt", ".patch", ".asc", ".csv")
REJEU_ZERO = {B + "08-trust-plane/rejeu.sh", B + "07d-deb-go126/rejeu-bloc.sh"}


def git(*a):
    return subprocess.run(["git", *a], capture_output=True, text=True, check=False).stdout


def classer(f):
    if f.endswith(TEXTE):
        return "A texte ou journal"
    if "/resultats/" in f:
        return "B banc ou lecture archivés (resultats/)"
    if f.startswith((B + "16-matrice-complete/auto-amorcage/taches/", B + "16-matrice-complete/auto-amorcage/pipelines/")):
        return "H chaîne deb en service : tâches et pipelines signées du chantier"
    if f.startswith(B + "16-matrice-complete/"):
        return "C scripts de la 16 et du chantier (lecture, banc, outil)"
    if f.startswith(B + "08-trust-plane/politique/") or f.endswith(".rego"):
        return "D porte (politique de la 08, règles rego)"
    if f.startswith(B + "09-openpgp-signing/"):
        return "E signature OpenPGP et lien (09)"
    if f.startswith((B + "10-independent-replay/", B + "07d-deb-go126/rejeu/")):
        return "F rejeu indépendant (10, rejeu/ de la 07d)"
    if f.startswith((B + "19-observabilite/", B + "19b-journalisation/", B + "20-kpi/")):
        return "G observabilité et KPI (19, 19b, 20)"
    if f in REJEU_ZERO:
        return "J rejeu de zéro (rejeu.sh, rejeu-bloc.sh)"
    if f.startswith((B + "07d-deb-go126/builder/", B + "07d-deb-go126/deb/", B + "07d-deb-go126/fermetures/",
                     B + "07d-deb-go126/packaging/")):
        return "H chaîne deb : tâches, pipelines et sources de la 07d"
    if f.startswith((B + "06-deb-sbuild/", B + "07d-deb-go126/")):
        return "I scripts de mesure ou fichiers signés de la 06 et de la 07d"
    return "HORS CLASSE"


print(f"# d12-inventaire.py, {datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')}, "
      f"{git('rev-parse', '--short=8', 'HEAD').strip()}")
lignes, fichiers = Counter(), defaultdict(Counter)
for l in git("grep", "-n", "-I", "-E", MOTIF, "HEAD", "--", ".", ":!.claude").splitlines():
    _, f, _n, _ligne = l.split(":", 3)
    c = classer(f)
    lignes[c] += 1
    fichiers[c][f] += 1
print(f"occurrences : {sum(lignes.values())} lignes, {sum(len(v) for v in fichiers.values())} fichiers")
for c in sorted(lignes):
    print(f"  {lignes[c]:5d} lignes, {len(fichiers[c]):4d} fichiers : {c}")
for c in sorted(lignes):
    if c[0] in "AB":
        continue
    print(f"## {c}")
    for f, k in sorted(fichiers[c].items()):
        print(f"  {k:4d}  {f}")
hors = len(fichiers["HORS CLASSE"])
print(("OK   " if not hors else "KO   ") + f"fichiers hors classe : {hors}")
print(f"# fin ; hors classe {hors}")
sys.exit(1 if hors else 0)
