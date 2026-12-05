"""Borne pour le cadrage generic : sur les cas et les altérations du banc des lecteurs (diff_lecteurs.py --alterations N, même
suite aléatoire, tous types parcourus pour la consommer), lectures generic que closure read accepte et dont le verrou porte une clé
hors du modèle de Hermeto 0.64.0 (models.py, extra="forbid" : lu). Chacune deviendrait un ÉCART si closure refusait les clés
inconnues, puisque l'oracle les ignore. Compte aussi les verrous lus en version 1.1 (acceptée par l'oracle, pas par Hermeto)
et ceux qui portent auth (ignoré par closure et par l'oracle). Borne aussi « artifacts obligatoire » : lectures acceptées sans clé
artifacts (ou avec artifacts nul), et lectures acceptées à 0 entrée. Le texte des lectures acceptées sans clé metadata est affiché. Compte enfin les lectures acceptées dont un artefact maven porte
un classifier non vide (seules celles-là changeraient si le PURL portait le classifier), et les textes (lus ou non) qui contiennent
« closure- », préfixe candidat d'une version du format étendu.

Usage : python3 -I alterations_generic.py <binaire closure> <N> <dossier de travail neuf>"""
import collections
import json
import pathlib
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import diff_lecteurs as L  # noqa: E402

binaire, n, travail = sys.argv[1], int(sys.argv[2]), pathlib.Path(sys.argv[3])
if travail.exists():
    sys.exit(f"ARRÊT : {travail} existe déjà")
travail.mkdir(parents=True)

HAUT = {"metadata", "artifacts"}
META = {"version"}
URL = {"download_url", "checksum", "filename", "auth"}
MAVEN = {"type", "filename", "checksum", "attributes", "auth"}
ATTR = {"repository_url", "group_id", "artifact_id", "version", "classifier", "type"}


def hors_modele(d):
    r = set()
    if not isinstance(d, dict):
        return r
    r |= {f"haut:{k}" for k in d if k not in HAUT}
    m = d.get("metadata")
    if isinstance(m, dict):
        r |= {f"metadata:{k}" for k in m if k not in META}
    for a in d.get("artifacts") or []:
        if not isinstance(a, dict):
            continue
        if a.get("type") == "maven":
            r |= {f"maven:{k}" for k in a if k not in MAVEN}
            t = a.get("attributes")
            if isinstance(t, dict):
                r |= {f"attributes:{k}" for k in t if k not in ATTR}
        else:
            r |= {f"url:{k}" for k in a if k not in URL}
    return r


def lire(d):
    """None si refusé ou illisible, sinon le nombre d'entrées."""
    r = subprocess.run([binaire, "read", str(d), json.dumps([{"type": "generic"}])], capture_output=True, text=True)
    try:
        sortie = json.loads(r.stdout)
    except ValueError:
        return None
    if any("kind" in pk for pk in sortie):  # refusal, unreadable…
        return None
    return sum(len(pk.get("entries", [])) for pk in sortie)


def examiner(d, ou, compte, cles):
    if "closure-" in (d / "artifacts.lock.yaml").read_text(encoding="utf-8", errors="replace"):
        compte[(ou, "textes qui contiennent closure-")] += 1
    nb = lire(d)
    if nb is None:
        compte[(ou, "refusées par closure")] += 1
        return
    compte[(ou, "acceptées")] += 1
    if nb == 0:
        compte[(ou, "acceptées à 0 entrée")] += 1
    try:
        y = L.yaml_strict.lire((d / "artifacts.lock.yaml").read_text(encoding="utf-8"))
    except Exception:  # noqa: BLE001 : lu par closure, illisible pour l'analyseur de l'oracle
        compte[(ou, "acceptées, YAML illisible pour l'oracle")] += 1
        return
    if isinstance(y, dict) and y.get("artifacts") is None:
        compte[(ou, "acceptées sans artifacts (absente ou nulle)")] += 1
    if isinstance(y, dict) and "metadata" not in y:
        compte[(ou, "acceptées sans clé metadata")] += 1
        print(f"--- {ou} acceptée sans clé metadata :\n" + (d / "artifacts.lock.yaml").read_text(encoding="utf-8") + "---")
    if isinstance(y, dict) and any(isinstance(a, dict) and a.get("type") == "maven" and isinstance(a.get("attributes"), dict)
                                   and a["attributes"].get("classifier") for a in y.get("artifacts") or []):
        compte[(ou, "acceptées avec un classifier non vide")] += 1
    h = hors_modele(y)
    if h:
        compte[(ou, "acceptées avec une clé hors modèle")] += 1
        print(f"{ou} : clés du haut {sorted(y)} ; {nb} entrées ; hors modèle {sorted(h)}")
        cles.update(h)
    if isinstance(y, dict) and isinstance(y.get("metadata"), dict) and y["metadata"].get("version") == "1.1":
        compte[(ou, "acceptées en version 1.1")] += 1
    if isinstance(y, dict) and any(isinstance(a, dict) and "auth" in a for a in y.get("artifacts") or []):
        compte[(ou, "acceptées avec auth")] += 1


compte, cles = collections.Counter(), collections.Counter()
rnd = L.random.Random(1)
cas = list(L.cas())
for t, racine in cas:
    if t == "generic":
        print(f"cas generic : {racine.relative_to(L.CACHE)}")
        examiner(racine, "cas", compte, cles)
for t, racine in cas:
    for d in L.alterations(t, racine, n, travail, rnd):
        if t == "generic":
            examiner(d, "altérations", compte, cles)
for k, v in sorted(compte.items()):
    print(f"{k[0]} : {k[1]} : {v}")
for k, v in sorted(cles.items()):
    print(f"clé hors modèle {k} : {v} lectures")
