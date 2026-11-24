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


# Date lisible : forme stricte de RFC 3339, date réelle (format du CEL de Kubernetes), années que Rego sait compter en entier.
DATE = (r"^(167[89]|16[89][0-9]|1[7-9][0-9]{2}|2[01][0-9]{2}|22[0-5][0-9]|226[01])-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,9})?"
        r"(Z|[+-][0-9]{2}:[0-9]{2})$")
# Ce que Go (donc Rego) lit en plus : heure à un chiffre, virgule, plus de neuf décimales, fuseau hors bornes, autres années. Rego
# garde ces scans ; les ignorer ferait juger un scan plus ancien. Un tel énoncé fait donc refuser (durcissement voulu).
LACHE = r"^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{1,2}:[0-9]{2}:[0-9]{2}([.,][0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})$"


def date(x):
    return f"(type({x}) == string && {x}.matches('{DATE}') && !format.datetime().validate({x}).hasValue())"


def genre(parent, champ, t):
    return f"(type({parent}) == map && has({parent}.{champ}) && type({parent}.{champ}) == {t})"


VARIABLES = [
    ("horloge", "timestamp(object.horloge)"),
    ("sha", f"{genre('object', 'appelant', 'map')} && {genre('object.appelant', 'digest', 'string')}"
     " && object.appelant.digest.matches('^[0-9a-f]{64}$') ? object.appelant.digest : 'absent'"),
    # Candidats : énoncés du bon type, sujet égal au digest jugé, date de scan au moins lâche
    ("candidats", f"({genre('object', 'statements', 'list')} ? object.statements : []).filter(e, variables.sha != 'absent'"
     " && type(e) == map && has(e.predicateType) && e.predicateType == '" + TYPE + "'"
     " && has(e.subject) && type(e.subject) == list && e.subject.exists(s, type(s) == map && has(s.digest) && type(s.digest) == map"
     " && has(s.digest.sha256) && s.digest.sha256 == variables.sha)"
     f" && {genre('e', 'predicate', 'map')} && {genre('e.predicate', 'scannedAt', 'string')} && e.predicate.scannedAt.matches('{LACHE}'))"),
    ("recevables", f"variables.candidats.filter(e, {date('e.predicate.scannedAt')})"),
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

REGLES = {  # code : expression vraie si la règle est respectée
    "scan.scan_present": "size(variables.recevables) > 0 && size(variables.recevables) == size(variables.candidats)",
    "scan.forme": f"variables.retenus.all(p, {genre('p', 'vulnerabilities', 'list')} && {genre('p', 'malicious', 'list')} && {BASE}"
                  f" && {vulns('p')}.all(v, {KEV_LISIBLE}) && {vulns('p')}.all(v, {vex_lisible('v')}))",
    "scan.scan_recent": f"variables.retenus.all(p, variables.horloge - timestamp(p.scannedAt) >= duration('-5m')"
                        f" && variables.horloge - timestamp(p.scannedAt) <= {jours(SEUILS['scan_age_max_jours'])})",
    "scan.base_recente": f"variables.retenus.all(p, !{BASE} || timestamp(p.scannedAt) - timestamp(p.scanner.db.built) <= {jours(SEUILS['base_age_max_jours'])})",
    "scan.kev_without_vex": f"variables.retenus.all(p, {vulns('p')}.all(v, !({KEV_LISIBLE} && v.kev) || {VEX_VALIDE}))",
    "scan.malicious": f"variables.retenus.all(p, !({genre('p', 'malicious', 'list')} || {genre('p', 'malicious', 'map')}) || size(p.malicious) == 0)",
}
