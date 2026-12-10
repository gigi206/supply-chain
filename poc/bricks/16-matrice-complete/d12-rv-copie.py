#!/usr/bin/env python3
# Brique 16, Debian 12, RV : générateur des copies bookworm du rejeu de la 07d (envoi 3 ; accord « Lancer l'envoi 3 (Reco.) »,
# question 2026-12-10T17:04:56Z, réponse 17:25:11Z). Dessin : resultats/d12-rv-dessin.md (807643cb).
# Produit, sans toucher aux fichiers de la 07d :
#   rejeu-d12.sh               en-tête neuf + fonctions v() à etape_lire_vsa de rejeu-go-4.sh (lignes 159 à 459) + pied neuf
#   rejeu-d12/verifier_deb.py, rebuild_deb.sh, vsa_deb.py   copies de rejeu/ de la 07d, en-tête de commentaire réécrit
#   resultats/d12-rv-copie.diff   diff de chaque copie avec son original, et le compte de chaque remplacement
# Remplacements explicites seulement (chacun doit s'appliquer au moins une fois), puis contrôle de sortie : zéro occurrence de
# s6b, trixie (hors lignes de commentaire qui décrivent les outils de la VM), debian13, 07d/e9, e9-, 17cc214b, c8945ca4, et de
# sample-app-deb non suivi de 12. Sinon rien n'est écrit (code 1). La politique (rejeu-d12/politique-replay-deb12.md) est rédigée
# à part, pas générée.
# Usage (racine du dépôt) : python3 -I poc/bricks/16-matrice-complete/d12-rv-copie.py
import difflib, os, re, sys

H = "poc/bricks/16-matrice-complete"
S = "poc/bricks/07d-deb-go126"

COMMUNS = [
    ("/home/replay/s6b/trixie-amd64-go.tar", "/home/replay/d12rv/bookworm-amd64-go.tar"),
    ("/home/replay/s6b", "/home/replay/d12rv"),
    ("~/s6b/", "~/d12rv/"),
    ("/var/tmp/s6b-r4", "/var/tmp/d12rv-r4"),
    ("sbuild-debian13", "sbuild-debian12"),
    ('"builds/fermetures/sample-app-deb"', '"builds/fermetures/sample-app-deb12"'),
]

CORPS = COMMUNS + [
    ("~/.cache/supply-chain-poc/07d/e9", "~/.cache/supply-chain-poc/16/rv"),
    ("--unit=s6b-", "--unit=d12rv-"),
    ("poc/bricks/07d-deb-go126/rejeu/", "poc/bricks/16-matrice-complete/rejeu-d12/"),
    ("rejeu/", "rejeu-d12/"),
    ("politique-replay-deb-go.md", "politique-replay-deb12.md"),
    ("e9-", "d12-rv-"),
    ("DEPOT_VSA=builds/vsa/sample-app-deb ", "DEPOT_VSA=builds/vsa/sample-app-deb12 "),
    # git sans configuration de l'hôte (règle du propriétaire), pour le clone de Forgejo et le bundle
    ('GIT_TERMINAL_PROMPT=0 git -c http.sslCAInfo="$CA" clone',
     'GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 git -c http.sslCAInfo="$CA" clone'),
    ('git -C "$x/git" bundle create', 'GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$x/git" bundle create'),
    # grep -q en bout de tube sous pipefail : course avec git (SC2337) ; lecture par <<< à la place
    ('git -C "$h" branch -r --contains "$c" | grep -q . ||', 'grep -q . <<< "$(git -C "$h" branch -r --contains "$c")" ||'),
    ('git -C "$h" branch -r --contains HEAD | grep -q . ||', 'grep -q . <<< "$(git -C "$h" branch -r --contains HEAD)" ||'),
]

VERIF = COMMUNS + [
    ("--chroot=/opt/sbuild/trixie-amd64.tar --dist=trixie", "--chroot=/opt/sbuild/bookworm-amd64.tar --dist=bookworm"),
    ("travail/cc/opt/sbuild/trixie-amd64.tar", "travail/cc/opt/sbuild/bookworm-amd64.tar"),
]

REBUILD = COMMUNS + [
    ("--dist=trixie", "--dist=bookworm"),
]

VSA = COMMUNS

ENTETE_PY = ("# Copie bookworm (brique 16, Debian 12, RV, 10/12/2026), produite par d12-rv-copie.py depuis {src} :\n"
             "# chemins de RV (~/d12rv, /var/tmp/d12rv-r4), image sbuild-debian12, fermeture sample-app-deb12, chroot bookworm.\n")
ENTETE_SH = ("# Copie bookworm (brique 16, Debian 12, RV, 10/12/2026), produite par d12-rv-copie.py depuis {src} :\n"
             "# chemins de RV (~/d12rv, /var/tmp/d12rv-r4), fermeture sample-app-deb12, chroot bookworm-amd64-go.tar, --dist=bookworm.\n")

INTERDITS = [r"s6b", r"debian13", r"07d/e9", r"e9-", r"17cc214b", r"c8945ca4", r"sample-app-deb(?!12)"]


def appliquer(texte, regles, nom, compte):
    for a, b in regles:
        n = texte.count(a)
        if n == 0:
            # une règle commune peut ne pas concerner ce fichier ; une règle propre, si
            if (a, b) not in COMMUNS:
                sys.exit(f"REFUS : {nom} : remplacement sans effet : {a!r}")
            continue
        texte = texte.replace(a, b)
        compte.append(f"{nom} : {n} × {a!r} -> {b!r}")
    return texte


def controle(nom, texte):
    restes = []
    for i, l in enumerate(texte.splitlines(), 1):
        for m in INTERDITS:
            if re.search(m, l):
                restes.append(f"{nom}:{i} [{m}] {l.strip()[:120]}")
        if "trixie" in l and not (l.lstrip().startswith("#") and "trixie" in l and ("de trixie" in l or "candidats de trixie" in l)):
            restes.append(f"{nom}:{i} [trixie] {l.strip()[:120]}")
    return restes


def reecrire_entete(texte, entete, src):
    # remplace les lignes de commentaire « Copie 07d … » du haut par l'en-tête de RV
    lignes = texte.splitlines(keepends=True)
    debut = 1 if lignes and lignes[0].startswith("#!") else 0
    i = debut
    while i < len(lignes) and lignes[i].startswith("# ") and ("Copie 07d" in lignes[i] or i > debut and
                                                                   ("go1.26.10" in lignes[i] or "trixie-amd64-go.tar" in lignes[i] or "f5e6bcb0" in lignes[i])):
        i += 1
    if i == debut:
        sys.exit(f"REFUS : en-tête « Copie 07d » introuvable dans {src}")
    return "".join(lignes[:debut]) + entete.format(src=src) + "".join(lignes[i:])


compte, restes, sorties = [], [], {}

src = open(f"{S}/rejeu-go-4.sh", encoding="utf-8").read().splitlines(keepends=True)
corps = "".join(src[158:459])   # lignes 159 (v()) à 459 (fin d'etape_lire_vsa)
if not corps.startswith("v() {") or "etape_lire_vsa" not in corps or not corps.rstrip().endswith("}"):
    sys.exit("REFUS : bornes du corps de rejeu-go-4.sh inattendues")
corps = appliquer(corps, CORPS, "rejeu-d12.sh", compte)
entete = open(f"{H}/rejeu-d12-entete.sh", encoding="utf-8").read()
pied = open(f"{H}/rejeu-d12-pied.sh", encoding="utf-8").read()
sorties[f"{H}/rejeu-d12.sh"] = (entete + "\n" + corps + "\n" + pied, f"{S}/rejeu-go-4.sh (corps, lignes 159 à 459)", "".join(src[158:459]))

for nom, regles, ent in (("verifier_deb.py", VERIF, ENTETE_PY), ("rebuild_deb.sh", REBUILD, ENTETE_SH), ("vsa_deb.py", VSA, ENTETE_PY)):
    o = open(f"{S}/rejeu/{nom}", encoding="utf-8").read()
    t = reecrire_entete(o, ent, f"{S}/rejeu/{nom}")
    t = appliquer(t, regles, f"rejeu-d12/{nom}", compte)
    sorties[f"{H}/rejeu-d12/{nom}"] = (t, f"{S}/rejeu/{nom}", o)

for chemin, (t, _, _) in sorties.items():
    restes += controle(os.path.basename(chemin), t)
if restes:
    print("REFUS : occurrences restantes, rien n'est écrit :")
    print("\n".join(restes))
    sys.exit(1)

d = ["# d12-rv-copie.py : remplacements appliqués", *compte, ""]
for chemin, (t, origine, o) in sorties.items():
    d += list(difflib.unified_diff(o.splitlines(), t.splitlines(), origine, chemin, lineterm="", n=0)) + [""]
for chemin, (t, _, _) in sorties.items():
    if os.path.exists(chemin):
        sys.exit(f"REFUS : {chemin} existe déjà")
for chemin, (t, _, _) in sorties.items():
    open(chemin, "w", encoding="utf-8").write(t)
    os.chmod(chemin, 0o664)
open(f"{H}/resultats/d12-rv-copie.diff", "w", encoding="utf-8").write("\n".join(d) + "\n")
print("\n".join(compte))
print(f"écrits : {', '.join(sorties)} ; diff : {H}/resultats/d12-rv-copie.diff ; contrôle de sortie : 0 occurrence interdite")
