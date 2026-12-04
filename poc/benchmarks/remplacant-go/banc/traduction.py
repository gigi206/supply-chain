"""Traduction des sorties de l'oracle (fermer.py, en français) vers les sorties de l'outil (closure, en anglais), pour les bancs.

La table vient du passage du code source en anglais : chaque littéral de chaîne français du code Go, avec sa traduction, à la même
place (traduction-chaines.json, 498 paires distinctes, tirées du contrôle des jetons : seules les chaînes ont changé). Rien n'est
traduit à la main ici, sauf les clés dont le sens dépend du fichier (refus, depot).

Stricte : une clé française sans correspondance, ou un texte qui garde une marque du français après traduction, lève Intraduisible.
Le banc compte alors un écart ; il ne normalise rien.
"""
import json
import pathlib
import re

TABLE = [tuple(x[:2]) for x in json.loads((pathlib.Path(__file__).with_name("traduction-chaines.json")).read_text())]


class Intraduisible(Exception):
    pass


# clés dont la traduction dépend du fichier (seuls conflits de la table)
CLES_FERMETURE = {"refus": "refused", "hotes": "hosts", "depots_maven": "maven_repositories", "roues": "wheels"}       # closure.json : liste des refus ; dans « vendor », refusés -> refused
CLES_LECTURE = {"refus": "refusal"}         # sortie de « read » et des sondes
CLES_ENTREE = {"depot": "repo"}             # EntryJSON

MARQUES = re.compile(r"[éèêëàâùûüôîïçœ«»]|\s:\s|\s;\s|\b(?:le|la|les|des|du|est|pour|dans|sans|avec|aucun|aucune|illisible|verrou|"
                     r"empreinte|refusée?s?|prévue?s?|fichier|chemin|dépôt|entrée|sortie|paquet|réglage|complément|roues?|fermeture|non-ferme|oui|"
                     r"registre|aretes|licences)\b", re.I)
ADRESSE = re.compile(r"[a-z][a-z0-9+.-]*://\S+|pkg:\S+")


def marque(s):
    """Une marque du français hors des adresses et des PURL (données, pas texte : « …/le/… » n'en est pas une)."""
    return MARQUES.search(ADRESSE.sub(" ", s))


VERBE = re.compile(r"%(?:\[\d+\])?[-+# 0]*\d*(?:\.\d+)?[sdvqxXfgt%]")

EXACT = {}
for fr, en in TABLE:
    EXACT.setdefault(fr, en)

# gabarits : les littéraux avec verbes de format, du plus long en texte fixe au plus court ; un gabarit sans texte fixe français
# (« %s : %s ») ne sert qu'en dernier, et ses morceaux sont traduits à leur tour.
GABARITS = []
for fr, en in TABLE:
    if "%" not in fr or "%%" in fr:
        continue
    vf, ve = VERBE.findall(fr), VERBE.findall(en)
    if vf != ve or not vf:
        continue
    morceaux = VERBE.split(fr)
    motif = "".join(re.escape(m) + ("(.*?)" if i < len(vf) else "") for i, m in enumerate(morceaux))
    fixe = "".join(morceaux)
    GABARITS.append((len(fixe.strip()), re.compile(motif + r"\Z", re.S), VERBE.split(en), bool(re.search(r"[^\W\d_]", fixe))))
GABARITS.sort(key=lambda g: -g[0])
FORTS = [g for g in GABARITS if g[3]]    # texte fixe avec des lettres
FAIBLES = [g for g in GABARITS if not g[3]]  # « %s : %s » : ponctuation seule, en dernier recours

# fragments (littéraux sans verbe, concaténés à du texte variable) : du plus long au plus court
FRAGMENTS = sorted(((fr, en) for fr, en in TABLE if "%" not in fr and len(fr) >= 3 and marque(fr)), key=lambda p: -len(p[0]))


def message(s, profondeur=0):
    """Un texte de l'oracle (raison de refus, preuve, propriété) en anglais, ou Intraduisible."""
    if not isinstance(s, str):
        return s
    if s in EXACT:
        return EXACT[s]
    if s.startswith("supply-chain:") and s[13:] in EXACT:  # propriété nommée d'après un drapeau d'entrée (binaire, interne…)
        return "supply-chain:" + EXACT[s[13:]]
    def gabarits(liste):
        if profondeur >= 4:
            return None
        for _, motif, en, _ in liste:
            m = motif.match(s)
            if m:
                try:
                    groupes = [message(g, profondeur + 1) for g in m.groups()]
                except Intraduisible:
                    continue
                r = en[0]
                for g, suite in zip(groupes, en[1:]):
                    r += g + suite
                if not marque(r):
                    return r
        return None

    r = gabarits(FORTS)  # un gabarit à texte fixe s'applique même sans marque (« Gemfile.lock ligne %d »)
    if r is not None:
        return r
    if not marque(s):
        return s
    r = s
    for fr, en in FRAGMENTS:
        r = r.replace(fr, en)
    if not marque(r):
        return r
    r = gabarits(FAIBLES)
    if r is not None:
        return r
    raise Intraduisible(s)


# valeurs de données (noms, versions, adresses, empreintes) : jamais traduites ; une propriété {name, value} l'est entière
BRUTES = {"name", "version", "url", "purl", "purls", "sha256", "commit", "path", "repo", "bom-ref", "hashes", "qualif", "chemin", "nom",
          "depot", "content"}


# constantes de l'outil rangées sous une clé de données (racine du SBOM, nom de l'outil, nom de projet par défaut)
CONSTANTES = {"racine", "fermeture", "projet"}


def objet(o, cles=None):
    """Traduit récursivement clés et valeurs textuelles d'un objet JSON de l'oracle."""
    cles = cles or {}
    if isinstance(o, dict):
        propriete = set(o) == {"name", "value"}
        r = {}
        for k, v in o.items():
            if k in BRUTES and not propriete:
                v2 = EXACT[v] if isinstance(v, str) and v in CONSTANTES else chemin(v) if k in ("path", "chemin") and isinstance(v, str) else v
                r[cles.get(k) or (EXACT[k] if k in EXACT else k)] = v2
                continue
            if k in cles:
                k2 = cles[k]
            elif k in EXACT and marque(k) or k in EXACT and k.isalpha() and k.islower():
                k2 = EXACT[k]
            elif marque(k):
                raise Intraduisible("clé " + k)
            else:
                k2 = k
            r[k2] = objet(v, cles)
        return r
    if isinstance(o, list):
        return [objet(x, cles) for x in o]
    return message(o)


CLES_REGLAGE = {"hotes": "hosts", "depots_maven": "maven_repositories", "roues": "wheels"}


def reglage(o):
    """Fichier de réglage de l'oracle, pour l'outil : clés renommées (contrat du passage en anglais), valeurs inchangées."""
    return {CLES_REGLAGE.get(k, k): v for k, v in o.items()}


def chemin(p):
    """Chemin sous deps/ : dossiers renommés par le passage en anglais."""
    for fr, en in (("fichiers/", "files/"), ("sans-depot/", "no-repository/")):
        if p.startswith(fr) or "/" + fr in p:
            p = p.replace(fr, en, 1)
    return p
