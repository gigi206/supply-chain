"""Contrôle 7 (scan) en CEL : portage de 07a-sbom-grype/politique/porte/scan.rego, une règle par code.

Entrée, écrite par l'enveloppe après vérification des signatures par cosign : trois clés distinctes.
  appelant.digest  hexadécimal du digest jugé (pas fourni par le registre)
  horloge          heure RFC 3339 UTC de l'enveloppe
  statements       énoncés vérifiés par la clé du scanner
Les seuils sont dans la politique générée : les essais « seuil absent » de scan_test.rego n'ont plus d'objet.

Un champ absent est une erreur en CEL, pas un silence comme en Rego : chaque accès est gardé par un test de type.
"""

TYPE = "https://supply-chain.example/scan/v1"
SEUILS = {"scan_age_max_jours": 7, "base_age_max_jours": 3, "vex_age_max_jours": 30, "vex_statuts_acceptes": ["not_affected"]}
DERIVE = "duration('5m')"


def jours(n):
    return f"duration('{n * 24}h')"


# Date lisible : forme stricte de RFC 3339, date réelle (format du CEL de Kubernetes), années 1900 à 2199.
DATE = (r"^(19|20|21)[0-9]{2}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,9})?"
        r"(Z|[+-]([01][0-9]|2[0-3]):[0-5][0-9])$")
# Décision de conception (conseiller, 24/11/2026) : ne pas imiter l'analyseur de dates de Go. Tout énoncé du bon type et du bon sujet
# doit avoir une date strictement lisible, sinon refus : ignorer un énoncé ferait juger un scan plus ancien. Prix : un énoncé signé
# par le scanner mais mal daté bloque l'image jusqu'à sa purge.


def date(x):
    return f"(type({x}) == string && {x}.matches('{DATE}') && !format.datetime().validate({x}).hasValue())"


def genre(parent, champ, t):
    return f"(type({parent}) == map && has({parent}.{champ}) && type({parent}.{champ}) == {t})"


VARIABLES = [
    ("horloge", "timestamp(object.horloge)"),
    ("sha", f"{genre('object', 'appelant', 'map')} && {genre('object.appelant', 'digest', 'string')}"
     " && object.appelant.digest.matches('^[0-9a-f]{64}$') ? object.appelant.digest : 'absent'"),
    # Candidats : énoncés du bon type, sujet égal au digest jugé
    ("candidats", f"({genre('object', 'statements', 'list')} ? object.statements : []).filter(e, variables.sha != 'absent'"
     " && type(e) == map && has(e.predicateType) && e.predicateType == '" + TYPE + "'"
     " && has(e.subject) && type(e.subject) == list && e.subject.exists(s, type(s) == map && has(s.digest) && type(s.digest) == map"
     " && has(s.digest.sha256) && s.digest.sha256 == variables.sha)"
     ")"),
    ("recevables", f"variables.candidats.filter(e, {genre('e', 'predicate', 'map')} && has(e.predicate.scannedAt) && {date('e.predicate.scannedAt')})"),
    ("retenus", "variables.recevables.filter(e, variables.recevables.all(x, timestamp(x.predicate.scannedAt) <= timestamp(e.predicate.scannedAt)))"
     ".map(e, e.predicate)"),
]


def vulns(p):
    """Vulnérabilités d'un prédicat : liste, ou valeurs d'un objet (que scan.forme refuse, mais que l'oracle parcourt)."""
    return (f"({genre(p, 'vulnerabilities', 'list')} ? {p}.vulnerabilities"
            f" : {genre(p, 'vulnerabilities', 'map')} ? {p}.vulnerabilities.map(c, {p}.vulnerabilities[c]) : [])")


def vex_lisible(v):
    return (f"(type({v}) != map || !has({v}.vex) || (type({v}.vex) == map && has({v}.vex.status) && type({v}.vex.status) == string"
            f" && has({v}.vex.timestamp) && {date(v + '.vex.timestamp')}))")


STATUTS = "[" + ", ".join(f"'{s}'" for s in SEUILS["vex_statuts_acceptes"]) + "]"
BASE = "(type(p) == map && has(p.scanner) && type(p.scanner) == map && has(p.scanner.db) && type(p.scanner.db) == map && has(p.scanner.db.built) && " + date("p.scanner.db.built") + ")"
KEV_LISIBLE = "(type(v) == map && has(v.kev) && type(v.kev) == bool)"
VEX_VALIDE = (f"(has(v.vex) && type(v.vex) == map && has(v.vex.status) && v.vex.status in {STATUTS} && has(v.vex.timestamp) && {date('v.vex.timestamp')}"
              f" && timestamp(v.vex.timestamp) <= timestamp(p.scannedAt) + {DERIVE}"
              f" && variables.horloge - timestamp(v.vex.timestamp) <= {jours(SEUILS['vex_age_max_jours'])})")



def si(condition, terme="'-'"):
    """Règle sans terme : respectée, ou violée une fois."""
    return f"(({condition}) ? [] : [{terme}])"


def texte(parent, champ):
    """Terme lisible ; « - » si le champ n'est pas un texte (la violation, elle, ne dépend jamais de lui)."""
    return f"({genre(parent, champ, 'string')} ? {parent}.{champ} : '-')"


# code : (liste des termes en violation, métadonnées). Vide : règle respectée.
# Intouchables par défaut : la présence et la forme du scan ; les KEV, que seul un VEX signé peut écarter (07b, choix 3 et 5) ; les
# paquets malveillants. Les réglages ne doivent pas devenir un second chemin, non signé, vers la même exemption.
REGLES = {
    "scan.scan_present": (si("size(variables.recevables) > 0 && size(variables.recevables) == size(variables.candidats)"),
                          {"intouchable": True}),
    "scan.forme": (si(f"variables.retenus.all(p, {genre('p', 'vulnerabilities', 'list')} && {genre('p', 'malicious', 'list')} && {BASE}"
                      f" && {vulns('p')}.all(v, {KEV_LISIBLE}) && {vulns('p')}.all(v, {vex_lisible('v')}))"), {"intouchable": True}),
    "scan.scan_recent": (si("variables.retenus.all(p, variables.horloge - timestamp(p.scannedAt) >= duration('-5m')"
                            f" && variables.horloge - timestamp(p.scannedAt) <= {jours(SEUILS['scan_age_max_jours'])})"), {}),
    "scan.base_recente": (si(f"variables.retenus.all(p, !{BASE} || timestamp(p.scannedAt) - timestamp(p.scanner.db.built) <= {jours(SEUILS['base_age_max_jours'])})"), {}),
    "scan.kev_without_vex": (f"variables.retenus.map(p, {vulns('p')}.filter(v, {KEV_LISIBLE} && v.kev && !{VEX_VALIDE}).map(v, {texte('v', 'id')})).flatten()", {"intouchable": True}),
    "scan.malicious": (f"variables.retenus.map(p, {genre('p', 'malicious', 'list')} ? p.malicious.map(m, type(m) == string ? m : '-')"
                       f" : {genre('p', 'malicious', 'map')} ? p.malicious.map(c, type(p.malicious[c]) == string ? p.malicious[c] : '-') : []).flatten()", {"intouchable": True}),
}
COLLECTIONS = {"scan": list(REGLES)}
