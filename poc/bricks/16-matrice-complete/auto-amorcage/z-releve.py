# Chantier d'auto-amorçage, Z : relevé à HEAD de chaque occurrence de l'amorce trixie (7378260c, trixie-20261104,
# amont/library/debian, oci/amont), classée par des règles écrites ici, avant de lancer. Hôte seul : git grep sur l'arbre de
# HEAD, rien d'autre. Une occurrence qu'aucune règle ne couvre est HORS CLASSE : elle change la question de clôture.
# Contrôles en plus : aucune image d'amorce dans les fichiers signés de C2 et C3 ; tables F_* de rejeu-bloc.sh sans les
# fichiers signés de la 06 et de la 07d ; commentaires « S1 amorce » de rejeu.sh relevés (à corriger s'ils sont en retard).
# Usage (racine du dépôt) : python3 -I poc/bricks/16-matrice-complete/auto-amorcage/z-releve.py | tee …/z-releve.log
import re
import subprocess
import sys
from collections import Counter, defaultdict
from datetime import datetime, timezone

MOTIF = r"7378260c|trixie-20261104|amont/library/debian|oci/amont"
AMORCE = re.compile(r"7378260c|trixie-20261104|amont/library/debian")
B = "poc/bricks/"


def git(*a):
    return subprocess.run(["git", *a], capture_output=True, text=True, check=False).stdout


ETAPES_CLOSES = {  # cadrage de C, ligne 51, et scripts de mesure des briques closes : les rejouer tirerait l'amorce
    B + "06-deb-sbuild/s1.sh", B + "06-deb-sbuild/s2.sh", B + "06-deb-sbuild/s5.sh",
    B + "07d-deb-go126/openpgp-go.sh", B + "07d-deb-go126/openpgp-go-4.sh", B + "07d-deb-go126/builder-go.sh",
    B + "09-openpgp-signing/o2.sh", B + "09-openpgp-signing/o2-releve.sh", B + "09-openpgp-signing/o3.sh",
    B + "09-openpgp-signing/o4.sh", B + "09-openpgp-signing/o4-releve.sh",
}
HORS_ETAPES_JOUEES = {  # scripts que le rejeu reprend, ligne hors des étapes jouées (lu en C45)
    (B + "06-deb-sbuild/s4a.sh", 43),  # AMORCE ; le rejeu ne joue que reseau (B6), qui ne la lit pas
    (B + "07d-deb-go126/pipeline-go.sh", 347), (B + "07d-deb-go126/pipeline-go.sh", 348),  # etape_provenance, non jouée
}
SIGNES_ANCIENS = {  # fichiers signés des anciennes tâches (image d'amorce), hors de la liste depuis c1342317
    B + "06-deb-sbuild/builder/prefetch-deb.signee.yaml", B + "06-deb-sbuild/builder/construire-builder.signee.yaml",
    B + "07d-deb-go126/builder/construire-builder.signee.yaml",
}
COMMENTAIRES = {  # lignes de commentaire, relues une à une
    (B + "08-trust-plane/politique/porte/taches.yml", 51),  # en-tête historique de prefetch-deb (06, S4a) ; refs à jour dessous
    (B + "06-deb-sbuild/builder/prefetch-deb.yaml", 5),  # modèle de la 06
}


def classer(f, n, ligne):
    if f.endswith((".md", ".log", ".tsv", ".json", ".jsonl", ".txt", ".patch")):
        return "texte ou journal"
    if "oci/amont" in ligne and not AMORCE.search(ligne):
        return "autre image du cache oci/amont (pas l'amorce trixie)"
    if "/resultats/" in f:
        return "banc ou lecture archivés (resultats/)"
    if f.startswith(B + "16-matrice-complete/auto-amorcage/"):
        return "script de ce chantier (lecture, banc, outil)"
    if f in ETAPES_CLOSES:
        return "étape close, interdite après le 09/12 si rejouée"
    if (f, n) in HORS_ETAPES_JOUEES:
        return "script repris par le rejeu, ligne hors des étapes jouées"
    if f in SIGNES_ANCIENS:
        return "fichier signé ancien, hors liste et hors tables F_*"
    if (f, n) in COMMENTAIRES:
        return "commentaire"
    if f == B + "07d-deb-go126/rejeu-bloc.sh" and "remplacer_texte" in ligne:
        return "texte remplacé par une variante"
    return "HORS CLASSE"


tete = git("rev-parse", "--short=8", "HEAD").strip()
print(f"# z-releve.py, {datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')}, {tete}")
sortie = git("grep", "-n", "-I", "-E", MOTIF, "HEAD", "--", ".", ":!.claude")
classes, fichiers, hors = Counter(), defaultdict(set), []
for l in sortie.splitlines():
    _, f, n, ligne = l.split(":", 3)
    c = classer(f, int(n), ligne)
    classes[c] += 1
    fichiers[c].add(f)
    if c == "HORS CLASSE":
        hors.append(f"{f}:{n}: {ligne.strip()[:160]}")
print(f"occurrences : {sum(classes.values())} lignes, {len({x for s in fichiers.values() for x in s})} fichiers")
for c, k in sorted(classes.items(), key=lambda x: -x[1]):
    print(f"  {k:5d} lignes, {len(fichiers[c]):4d} fichiers : {c}")
for c in ("étape close, interdite après le 09/12 si rejouée", "script repris par le rejeu, ligne hors des étapes jouées",
          "fichier signé ancien, hors liste et hors tables F_*", "commentaire", "texte remplacé par une variante"):
    for f in sorted(fichiers.get(c, ())):
        print(f"     {c[:28]:28s} {f}")
print(("OK   " if not hors else "KO   ") + f"lignes hors classe : {len(hors)}")
for h in hors:
    print("     " + h)

k = 0
neufs = [f for f in git("ls-tree", "-r", "--name-only", "HEAD", B + "16-matrice-complete/auto-amorcage/taches",
                         B + "16-matrice-complete/auto-amorcage/pipelines").split() if f.endswith(".yaml")]
a = [f for f in neufs if AMORCE.search(git("show", f"HEAD:{f}"))]
print(("OK   " if neufs and not a else "KO   ") + f"fichiers signés de C2 et C3 : {len(neufs)}, dont {len(a)} citant l'amorce")
k += bool(a) or not neufs
frere = git("show", "HEAD:" + B + "07d-deb-go126/rejeu-bloc.sh")
t = [s for s in SIGNES_ANCIENS if s.removeprefix(B) in frere]
print(("OK   " if not t else "KO   ") + f"fichiers signés anciens cités par rejeu-bloc.sh : {len(t)}")
k += bool(t)
liste = git("show", "HEAD:" + B + "08-trust-plane/politique/porte/taches.yml")
refs = re.findall(r"ref: sha256:([0-9a-f]{8})", liste)
v = [r for r in refs if r in ("4dac0609", "ee7e49ac")]
print(("OK   " if len(refs) == 21 and not v else "KO   ") + f"liste de la porte : {len(refs)} références, dont {len(v)} anciennes")
k += bool(v) or len(refs) != 21
print("commentaires « S1 amorce » des scripts du rejeu (relevé, non classé) :")
for f in (B + "08-trust-plane/rejeu.sh", B + "07d-deb-go126/rejeu-bloc.sh"):
    for i, l in enumerate(git("show", f"HEAD:{f}").splitlines(), 1):
        if re.search(r"S1,? amorce|s1\.sh amorce|S1 sauf amorce", l):
            print(f"     {f.removeprefix(B)}:{i}: {l.strip()[:150]}")
print(f"# fin ; hors classe {len(hors)} ; contrôles en écart {k}")
sys.exit(1 if hors or k else 0)
