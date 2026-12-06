# Chantier d'auto-amorçage, Z : relevé à HEAD des épingles vers les quatre anciens bundles dont l'image (ou celle d'une tâche
# épinglée) est l'amorce, lus dans le cadrage de C (lignes 28 à 30) et dans C3 (lignes 11 et 12) : prefetch-deb@4dac0609,
# construire-builder@ee7e49ac, builder-sbuild@271dbb2f, prefetch-deb-sample-app@83169ee0. Le relevé de l'amorce (z-releve.py) ne
# voit pas ces épingles. Classes écrites ici avant le lancement ; une occurrence qu'aucune ne couvre est HORS CLASSE.
# Contrôle en plus : aucun script joué par le rejeu n'applique les .patch de la 06 qui citent l'amorce.
# Usage (racine du dépôt) : python3 -I poc/bricks/16-matrice-complete/auto-amorcage/z-epingles.py
import re
import subprocess
import sys
from collections import Counter, defaultdict
from datetime import datetime, timezone

B = "poc/bricks/"
MOTIF = r"4dac0609|ee7e49ac|271dbb2f|83169ee0"


def git(*a):
    return subprocess.run(["git", *a], capture_output=True, text=True, check=False).stdout


ANCIENS_SIGNES = {  # fichiers signés anciens eux-mêmes et ceux qui les épinglent (hors liste, hors tables F_*)
    B + "06-deb-sbuild/builder/prefetch-deb.signee.yaml", B + "06-deb-sbuild/builder/construire-builder.signee.yaml",
    B + "07d-deb-go126/builder/construire-builder.signee.yaml", B + "07d-deb-go126/builder/builder-sbuild.signee.yaml",
    B + "06-deb-sbuild/builder/builder-sbuild.signee.yaml", B + "06-deb-sbuild/builder/prefetch-deb-sample-app.signee.yaml",
    B + "07d-deb-go126/builder/prefetch-deb-sample-app.signee.yaml",
}
HORS_ETAPES_JOUEES = {  # cadrage de C, lignes 47 et 48, et C45 : lignes lues par des étapes que le rejeu ne joue pas
    B + "06-deb-sbuild/s4b.sh", B + "07d-deb-go126/porte-go-9.sh", B + "07d-deb-go126/pipeline-go.sh",
    B + "07d-deb-go126/fermeture-go.sh",
}


def classer(f, ligne):
    if f.endswith((".md", ".log", ".tsv", ".json", ".jsonl", ".txt", ".patch")):
        return "texte ou journal"
    if "/resultats/" in f:
        return "banc ou lecture archivés (resultats/)"
    if f.startswith(B + "16-matrice-complete/auto-amorcage/"):
        return "script ou fichier de ce chantier"
    if f in ANCIENS_SIGNES:
        return "fichier signé ancien"
    if f in HORS_ETAPES_JOUEES:
        return "script repris, ligne lue par une étape non jouée (cadrage, lignes 47 et 48)"
    if re.search(r"/porte-go(-[0-9]+)?\.sh$", f) and f != B + "07d-deb-go126/porte-go-9.sh":
        return "étape close de la 07d (porte-go d'une révision antérieure)"
    if f.endswith((".yaml", ".yml", ".rego", ".sh", ".py")) and re.match(r"\s*#", ligne):
        return "commentaire"
    return "HORS CLASSE"


print(f"# z-epingles.py, {datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')}, {git('rev-parse', '--short=8', 'HEAD').strip()}")
classes, fichiers, hors = Counter(), defaultdict(set), []
for l in git("grep", "-n", "-I", "-E", MOTIF, "HEAD", "--", ".", ":!.claude").splitlines():
    _, f, n, ligne = l.split(":", 3)
    c = classer(f, ligne)
    classes[c] += 1
    fichiers[c].add(f)
    if c == "HORS CLASSE":
        hors.append(f"{f}:{n}: {ligne.strip()[:170]}")
print(f"occurrences : {sum(classes.values())} lignes, {len({x for s in fichiers.values() for x in s})} fichiers")
for c, k in sorted(classes.items(), key=lambda x: -x[1]):
    print(f"  {k:5d} lignes, {len(fichiers[c]):4d} fichiers : {c}")
    if c not in ("texte ou journal", "banc ou lecture archivés (resultats/)"):
        for f in sorted(fichiers[c]):
            print(f"         {f}")
print(("OK   " if not hors else "KO   ") + f"lignes hors classe : {len(hors)}")
for h in hors:
    print("     " + h)

patchs = [f for f in git("ls-tree", "-r", "--name-only", "HEAD", B + "06-deb-sbuild").split() if f.endswith(".patch")]
noms = [p.rsplit("/", 1)[-1] for p in patchs]
joues = [B + "08-trust-plane/rejeu.sh", B + "07d-deb-go126/rejeu-bloc.sh", B + "06-deb-sbuild/rejeu-entrees.sh",
         B + "06-deb-sbuild/s4a.sh", B + "06-deb-sbuild/s4b.sh", B + "06-deb-sbuild/s4c.sh", B + "06-deb-sbuild/s4d.sh"]
cites = sorted({(j.removeprefix(B), p) for j in joues for p in noms if p in git("show", f"HEAD:{j}")})
print(("OK   " if not cites else "KO   ") + f".patch de la 06 ({len(noms)}) cités par les scripts du rejeu ({len(joues)}) : {len(cites)}")
for j, p in cites:
    print(f"     {j} cite {p}")
print(f"# fin ; hors classe {len(hors)} ; .patch cités {len(cites)}")
sys.exit(1 if hors or cites else 0)
