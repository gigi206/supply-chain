# Brique 16, cadrage de Debian 12 : inventaire à HEAD de ce qui nomme la suite (trixie, bookworm) ou l'image sbuild-debian13,
# classé par des règles écrites ici avant le lancement (modèle : auto-amorcage/z-releve.py). Hôte seul : git grep sur l'arbre
# de HEAD, hors .claude. Retouché après la relecture du conseiller (après a62b6977), avant tout lancement.
# Passe 1 (suite et image) : seuls .md et .log sont du texte non listé ; tout autre fichier (.json, .txt, .patch compris) passe
# par les classes de zone. Repli : « K autre brique » groupé par brique, listé ; un compte non nul y est attendu (scripts des
# 05, 07a, 08 hors politique, 14, 17…). HORS CLASSE = hors de poc/bricks et hors texte ; listé, code 1 s'il y en a.
# Passe 2 (noms de la chaîne deb : tâches, pipelines, dépôts), limitée à la porte (D), à la 09 (E), au rejeu indépendant (F), à
# l'observabilité et aux KPI (G), à zot.json et à la tsa de la 08 : dit si ces noms servent de clé hors de la chaîne deb.
# Limite : le motif voit des noms, pas des valeurs (empreinte de l'InRelease, URL de l'instantané, versions du verrou, empreinte
# du chroot) ; packaging/verrou-deb.txt est lu à part.
# Usage (racine du dépôt) : python3 -I poc/bricks/16-matrice-complete/d12-inventaire.py > …/resultats/d12-inventaire.log
import subprocess
import sys
from collections import Counter, defaultdict
from datetime import datetime, timezone

B = "poc/bricks/"
MOTIF = r"trixie|bookworm|sbuild-debian13|debian13|debian-13"
NOMS = r"prefetch-deb|construire-builder|construire-deb|builder-sbuild|sample-app-deb|builds/builders|builds/fermetures"
REJEU_ZERO = {B + "08-trust-plane/rejeu.sh", B + "07d-deb-go126/rejeu-bloc.sh"}
ZONE_2 = ("D", "E", "F", "G", "Z")


def git(*a):
    return subprocess.run(["git", *a], capture_output=True, text=True, check=False).stdout


def classer(f):
    if f.endswith((".md", ".log")):
        return "A texte ou journal (.md, .log)"
    if "/resultats/" in f:
        return "B banc ou lecture archivés (resultats/)"
    if f.startswith((B + "16-matrice-complete/auto-amorcage/taches/", B + "16-matrice-complete/auto-amorcage/pipelines/")):
        return "H chaîne deb en service : tâches et pipelines signées du chantier"
    if f.startswith(B + "16-matrice-complete/"):
        return "C scripts de la 16 et du chantier (lecture, banc, outil)"
    if f.startswith(B + "08-trust-plane/politique/") or f.endswith(".rego"):
        return "D porte et politique de la 08 (rego, ConfigMap, CronJob)"
    if f.startswith(B + "09-openpgp-signing/"):
        return "E signature OpenPGP et lien (09)"
    if f.startswith((B + "10-independent-replay/", B + "07d-deb-go126/rejeu/")):
        return "F rejeu indépendant (10, rejeu/ de la 07d)"
    if f.startswith((B + "19-observabilite/", B + "19b-journalisation/", B + "20-kpi/")):
        return "G observabilité et KPI (19, 19b, 20)"
    if f in (B + "08-trust-plane/stockage/zot.json",) or f.startswith(B + "08-trust-plane/tsa/"):
        return "Z Zot (zot.json) et horodatage (tsa de la 08)"
    if f in REJEU_ZERO:
        return "J rejeu de zéro (rejeu.sh, rejeu-bloc.sh)"
    if f.startswith((B + "07d-deb-go126/builder/", B + "07d-deb-go126/deb/", B + "07d-deb-go126/fermetures/",
                     B + "07d-deb-go126/packaging/")):
        return "H chaîne deb : tâches, pipelines et sources de la 07d"
    if f.startswith((B + "06-deb-sbuild/", B + "07d-deb-go126/")):
        return "I scripts de mesure ou fichiers signés de la 06 et de la 07d"
    if f.startswith(B):
        return "K autre brique : " + f[len(B):].split("/", 1)[0]
    return "HORS CLASSE"


def passe(motif, titre, filtre):
    lignes, fichiers = Counter(), defaultdict(Counter)
    for l in git("grep", "-n", "-I", "-E", motif, "HEAD", "--", ".", ":!.claude").splitlines():
        f = l.split(":", 3)[1]
        c = classer(f)
        if not filtre(c):
            continue
        lignes[c] += 1
        fichiers[c][f] += 1
    print(f"## {titre} : {sum(lignes.values())} lignes, {sum(len(v) for v in fichiers.values())} fichiers")
    for c in sorted(lignes):
        print(f"  {lignes[c]:5d} lignes, {len(fichiers[c]):4d} fichiers : {c}")
    for c in sorted(lignes):
        if c[0] in "AB":
            continue
        print(f"### {c}")
        for f, k in sorted(fichiers[c].items()):
            print(f"  {k:4d}  {f}")
    return len(fichiers["HORS CLASSE"])


print(f"# d12-inventaire.py, {datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')}, "
      f"{git('rev-parse', '--short=8', 'HEAD').strip()}")
hors = passe(MOTIF, "passe 1, suite et image (" + MOTIF + ")", lambda c: True)
print(("OK   " if not hors else "KO   ") + f"passe 1 : fichiers hors classe : {hors}")
k2 = passe(NOMS, "passe 2, noms de la chaîne deb (" + NOMS + "), zones D E F G Z", lambda c: c[0] in ZONE_2)
print(f"INFO passe 2 : {k2} fichier hors classe (attendu 0, la passe est filtrée)")
print(f"# fin ; hors classe {hors}")
sys.exit(1 if hors else 0)
