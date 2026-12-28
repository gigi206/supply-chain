"""Chemins de l'hôte (~/.cache/supply-chain-poc) cités par les scripts du rejeu de zéro, lus sur la branche principale par git.
Usage : python3 -I -B entrees_rejeu.py <commit>. ABSENT : chemin cité et absent. VIDÉ : chemin présent dont le dossier, ou un
dossier en dessous, a été modifié le 11/12/2026 de 00:10 à 00:50 (heure de Paris) : contenu à contrôler par empreinte.
Limite : les chemins composés à l'exécution (TAG, boucles) ne sont pas vus. Lecture seule."""
import os, re, subprocess, sys

R = sys.argv[1]
HOME = os.path.expanduser("~")
BASE = HOME + "/.cache/supply-chain-poc"
B = "poc/bricks/"
T8 = B + "08-trust-plane/"
SCRIPTS = [T8 + x + ".sh" for x in "commun preparer vm rejeu distro stockage openbao tekton tsa politique cilium preuves kata buildkit construction voie-d fuites kyverno-admission kyverno-permanent".split()]
SCRIPTS += [B + x for x in """01-forgejo-sync/forgejo.sh 01-forgejo-sync/executeur.sh 03-deps-closure/prefetch.sh 05-rpm-mock/s1.sh 05-rpm-mock/m5b-rejeu.sh
05-rpm-mock/m5b-republier.sh 05-rpm-mock/m1b-signature.sh 05-rpm-mock/m1b-pipeline.sh 05-rpm-mock/m1b-artefact.sh 05-rpm-mock/m1b-fermeture.sh
05-rpm-mock/m1b-construction.sh 06-deb-sbuild/rejeu-entrees.sh 06-deb-sbuild/s4a.sh 06-deb-sbuild/s4b.sh 06-deb-sbuild/s4d.sh 06-deb-sbuild/s4d3.sh
06-deb-sbuild/s6a.sh 07a-sbom-grype/entrees-scan.sh 07a-sbom-grype/plateforme.sh 07a-sbom-grype/vex-openbao.sh 07d-deb-go126/rejeu-bloc.sh
07d-deb-go126/pipeline-go.sh 07d-deb-go126/fermeture-go.sh 07d-deb-go126/construction-go-4.sh 07d-deb-go126/rejeu-go-4.sh 07d-deb-go126/porte-go-9.sh
07d-deb-go126/entree-go.sh 07d-deb-go126/deb-go-4.sh 07d-deb-go126/openbao-lien-go.sh 07d-deb-go126/openpgp-go-4.sh 07d-deb-go126/signes-go-4.sh
08b-rke2/rke2.sh 08c-durcissement/durcissement.sh 08c-durcissement/secrets.sh 08c-durcissement/sortie-builds.sh 10-independent-replay/replay.sh
19-observabilite/observabilite.sh 19b-journalisation/journalisation.sh 20-kpi/kpi-pose.sh""".split()]


def lire(f):
    p = subprocess.run(["git", "show", f"{R}:{f}"], capture_output=True, text=True)
    if p.returncode:
        print(f"# absent de {R} : {f}", file=sys.stderr)
    return p.stdout


def developper(s, v):
    for _ in range(8):
        n = re.sub(r"\$\{([A-Za-z_]\w*)(?::?-([^{}]*))?\}|\$([A-Za-z_]\w*)", lambda m: v.get(m[1] or m[3], m[2] or m[0]), s)
        if n == s:
            break
        s = n
    return s


def variables(texte, v):
    for l in texte.splitlines():
        for m in re.finditer(r"(?:^\s*|;\s*|&&\s*|local\s+|\s)([A-Za-z_]\w*)=(\"[^\"]*\"|'[^']*'|[^\s;)]*)", l):
            x = developper(m[2].strip("\"'"), v)
            if x.startswith(BASE) and "$(" not in x and m[1] not in v:
                v[m[1]] = x
    return v


commun = variables(lire(T8 + "commun.sh"), {"HOME": HOME})
DEBUT, FIN = 1796944200, 1796946600   # 2026-12-10T23:10:00Z, 23:50:00Z


def vide(x):
    return os.path.isdir(x) and any(DEBUT <= os.stat(d).st_mtime < FIN for d, _, _ in os.walk(x))


vus = {}
etat = {}
for f in SCRIPTS:
    texte = lire(f)
    v = variables(texte, dict(commun))
    for i, l in enumerate(texte.splitlines(), 1):
        if l.lstrip().startswith("#"):
            continue
        for m in re.finditer(r"[^\s\"'();|&<>]*(?:\$\{?\w|~/)[^\s\"'();|&<>]*", l.replace('"', "")):
            x = developper(m[0].split("=", 1)[-1].replace("~/", HOME + "/", 1), v)
            if x.startswith(BASE + "/") and not re.search(r"[$*?`{}\[\]\\]", x):
                x = x.rstrip("/,:.")
                if x not in etat:
                    etat[x] = "ABSENT" if not os.path.exists(x) else "VIDÉ" if vide(x) else ""
                if etat[x] and not x.startswith(BASE + "/08/travail"):
                    vus.setdefault(x, []).append((f[len(B):], i, l.strip()[:150]))
for x in sorted(vus):
    print(etat[x], x.replace(HOME, "~"))
    for f, i, l in vus[x][:3]:
        print(f"    {f}:{i}  {l}")
print(f"# {len(SCRIPTS)} scripts, {len(vus)} chemins absents ou vidés (08/travail exclu : le démontage l'efface)")
