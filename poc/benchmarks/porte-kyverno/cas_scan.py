"""Cas du contrôle 7 : ceux de scan_test.rego (entrées seules, l'attendu vient de l'oracle), prédicats réels, et abîmes
systématiques (chaque champ d'un énoncé complet retiré, ou remplacé par une valeur d'un autre type)."""
import copy, json, pathlib

D, A = "3a7ca1b14dbf13c6655c500fee01460937c2bee4473e32073459e713707923b5", "1" * 64
TYPE, H = "https://supply-chain.example/scan/v1", "2026-11-10T12:00:00Z"
VULNS = [{"id": "GHSA-j6qf-3m9c-vwj3", "kev": False, "kevCves": []}]
KEV = [{"id": "GHSA-jfh8-c2jp-5v3q", "kev": True, "kevCves": ["CVE-2021-44228"]}]


def predicat(date="2026-11-09T20:40:09Z", base="2026-11-09T06:20:59Z", vulns=VULNS, mal=()):
    return {"malicious": list(mal), "scannedAt": date, "scanner": {"db": {"built": base, "schema": "v6.1.10"}, "id": "grype", "version": "0.104.1"},
            "vulnerabilities": copy.deepcopy(vulns)}


def enonce(p, digest=D, **k):
    return {"_type": "https://in-toto.io/Statement/v0.1", "subject": [{"name": "sample-app", "digest": {"sha256": digest}}], "predicateType": TYPE,
            "predicate": p, **k}


def entree(*e, horloge=H, digest=D):
    return {"appelant": {"digest": digest}, "horloge": horloge, "statements": list(e)}


def sans(d, k):
    return {a: b for a, b in d.items() if a != k}


PROPRE = predicat("2026-11-09T20:40:09.254165787Z")


def kev_vex(vex):
    return [{**KEV[0], "vex": vex}]


def avec_vex(statut="not_affected", date="2026-11-01T00:00:00Z"):
    return entree(enonce(predicat(vulns=kev_vex({"status": statut, "timestamp": date}))))


def ecrits():
    c = {"reel_admis": entree(enonce(PROPRE)), "aucun_enonce": entree(), "autre_digest": entree(enonce(PROPRE, A)),
         "autre_type": entree(enonce(PROPRE, predicateType="https://slsa.dev/provenance/v1")),
         "date_illisible": entree(enonce({**PROPRE, "scannedAt": "hier"})), "kev": entree(enonce(predicat(vulns=KEV))),
         "vex_valide": avec_vex(), "vex_30_jours": avec_vex(date="2026-10-11T12:00:00Z"), "vex_trop_vieux": avec_vex(date="2026-10-11T11:59:59Z"),
         "vex_horloge_toleree": avec_vex(date="2026-11-09T20:45:09Z"), "vex_posterieur": avec_vex(date="2026-11-09T20:45:10Z"),
         "vex_fixed": avec_vex("fixed"), "vex_enquete": avec_vex("under_investigation"),
         "vex_sans_date": entree(enonce(predicat(vulns=kev_vex({"status": "not_affected"})))),
         "vex_date_illisible": avec_vex(date="hier"), "vex_sans_statut": entree(enonce(predicat(vulns=kev_vex({"timestamp": "2026-11-01T00:00:00Z"})))),
         "vex_ancienne_forme": entree(enonce(predicat(vulns=kev_vex({"status": "not_affected", "expires": "2099-01-01T00:00:00Z"})))),
         "vex_illisible_hors_kev": entree(enonce(predicat(vulns=[{**VULNS[0], "vex": {"status": "not_affected", "timestamp": "hier"}}]))),
         "vex_hors_kev": entree(enonce(predicat(vulns=[{**VULNS[0], "vex": {"status": "not_affected", "timestamp": "2026-11-01T00:00:00Z"}}]))),
         "bloc_vex": entree(enonce({**PROPRE, "vex": {"documents": [{"sha256": A, "timestamp": "2026-11-01T00:00:00Z"}], "rejetes": 1}})),
         "malveillant": entree(enonce(predicat(mal=["MAL-2026-1"]))), "scan_7_jours": entree(enonce(predicat("2026-11-03T12:00:00Z", "2026-11-03T06:00:00Z"))),
         "scan_trop_vieux": entree(enonce(predicat("2026-11-03T11:59:59Z", "2026-11-03T06:00:00Z"))),
         "scan_du_futur": entree(enonce(predicat("2026-11-10T12:05:01Z", "2026-11-10T06:00:00Z"))),
         "horloge_toleree": entree(enonce(predicat("2026-11-10T12:05:00Z", "2026-11-10T06:00:00Z"))),
         "base_3_jours": entree(enonce(predicat("2026-11-09T12:00:00Z", "2026-11-06T12:00:00Z"))),
         "base_trop_vieille": entree(enonce(predicat("2026-11-09T12:00:00Z", "2026-11-06T11:59:59Z"))),
         "base_apres_le_scan": entree(enonce(predicat("2026-11-09T12:00:00Z", "2026-11-10T11:59:59Z"))),
         "recent_propre_masque_kev": entree(enonce(predicat("2026-11-08T12:00:00Z", "2026-11-08T06:00:00Z", KEV)), enonce(PROPRE)),
         "recent_kev": entree(enonce(PROPRE), enonce(predicat("2026-11-10T06:00:00Z", "2026-11-10T01:00:00Z", KEV))),
         "memes_dates": entree(enonce(PROPRE), enonce(predicat(PROPRE["scannedAt"], vulns=KEV))),
         "autre_digest_ne_masque_pas": entree(enonce(predicat("2026-11-10T06:00:00Z", "2026-11-10T01:00:00Z"), A), enonce(predicat("2026-11-09T06:00:00Z", "2026-11-09T01:00:00Z", KEV))),
         "deux_sujets": entree({**enonce(PROPRE), "subject": [{"name": "x", "digest": {"sha256": A}}, {"name": "y", "digest": {"sha256": D}}]}),
         "vulns_objet": entree(enonce({**PROPRE, "vulnerabilities": {"a": {"id": "CVE-X", "kev": False}}})),
         "vulns_objet_kev": entree(enonce({**PROPRE, "vulnerabilities": {"a": KEV[0]}})),
         "malicious_objet": entree(enonce({**PROPRE, "malicious": {"a": "MAL-1"}})),
         "kev_absent": entree(enonce(predicat(vulns=[{"id": "CVE-X"}]))), "kev_texte": entree(enonce(predicat(vulns=[{"id": "CVE-X", "kev": "true"}]))),
         "repli": entree(enonce({**PROPRE, "vex": {"documents": [], "rejetes": 0, "ecarteesSansExemption": 0, "repli": 1}})),
         "repli_kev": entree(enonce({**predicat(vulns=KEV), "vex": {"documents": [], "rejetes": 0, "repli": 1}})),
         "deux_vulns_une_kev": entree(enonce(predicat(vulns=VULNS + KEV))), "kev_vex_et_kev_nue": entree(enonce(predicat(vulns=kev_vex({"status": "not_affected", "timestamp": "2026-11-01T00:00:00Z"}) + KEV))),
         "statements_absent": sans(entree(), "statements"), "statements_objet": {**entree(), "statements": {"a": enonce(PROPRE)}},
         "statements_null": {**entree(), "statements": None}, "enonce_texte": entree("texte", enonce(PROPRE)), "enonce_null": entree(None, enonce(predicat(vulns=KEV))),
         "kev_sans_id": entree(enonce(predicat(vulns=[{"kev": True}]))), "contrat:digest_vide": entree(enonce(PROPRE), digest="")}
    # Contrat de l'enveloppe : appelant et horloge n'existent pas chez l'oracle (digest à la racine, heure du système). Attendu : refus.
    for n, v in VALEURS.items():
        for k in ("appelant", "horloge"):
            e = entree(enonce(PROPRE))
            e[k] = copy.deepcopy(v)
            c[f"contrat:{k}:{n}"] = sans(e, k) if n == "retire" else e
        e = entree(enonce(PROPRE))
        e["appelant"]["digest"] = copy.deepcopy(v)
        c[f"contrat:appelant.digest:{n}"] = {**e, "appelant": {}} if n == "retire" else e
    c["contrat:horloge:hier"] = entree(enonce(PROPRE), horloge="hier")
    # Dates aux bords
    for n, d in {"jour_impossible": "2026-02-30T00:00:00Z", "minuscules": "2026-11-09t20:40:09z", "sans_fuseau": "2026-11-09T20:40:09", "virgule": "2026-11-09T20:40:09,5Z",
                 "espace": "2026-11-09 20:40:09Z", "decalage": "2026-11-09T22:40:09+02:00", "an_9999": "9999-01-01T00:00:00Z", "an_2262_fin": "2262-12-31T00:00:00Z",
                 "an_2262_debut": "2262-01-01T00:00:00Z", "an_1600": "1600-01-01T00:00:00Z", "an_1690": "1690-01-01T00:00:00Z", "nano": "2026-11-09T20:40:09.999999999Z",
                 "dix_decimales": "2026-11-09T20:40:09.9999999999Z", "seconde_60": "2026-11-09T20:40:60Z", "heure_24": "2026-11-09T24:00:00Z", "vide": "", "nombre": 12,
                 "heure_un_chiffre": "2026-11-09T9:40:09Z", "fuseau_hors_bornes": "2026-11-09T20:40:09+25:00", "an_1677": "1677-12-01T00:00:00Z", "an_2261": "2261-12-01T00:00:00Z"}.items():
        c[f"date_scan_{n}"] = entree(enonce({**PROPRE, "scannedAt": d}))
        c[f"date_scan_{n}_et_ancien_kev"] = entree(enonce({**PROPRE, "scannedAt": d}), enonce(predicat("2026-11-08T06:00:00Z", "2026-11-08T01:00:00Z", KEV)))
        c[f"date_scan_{n}_et_ancien_propre"] = entree(enonce({**predicat(vulns=KEV), "scannedAt": d}), enonce(predicat("2026-11-08T06:00:00Z", "2026-11-08T01:00:00Z")))
        c[f"date_base_{n}"] = entree(enonce(predicat(base=d)))
        c[f"date_vex_{n}"] = avec_vex(date=d)
    return c


VALEURS = {"retire": None, "null": None, "texte": "x", "nombre": 7, "vrai": True, "faux": False, "liste": [], "objet": {}, "liste1": ["x"], "objet1": {"a": 1}}


def chemins(v, p=()):
    if isinstance(v, dict):
        for k, w in v.items():
            yield p + (k,)
            yield from chemins(w, p + (k,))
    elif isinstance(v, list):
        for i, w in enumerate(v):
            yield p + (i,)
            yield from chemins(w, p + (i,))


def abimes(base, prefixe):
    for ch in chemins(base):
        for nom, val in VALEURS.items():
            e = copy.deepcopy(base)
            o = e
            for k in ch[:-1]:
                o = o[k]
            if nom == "retire":
                del o[ch[-1]]
            else:
                o[ch[-1]] = copy.deepcopy(val)
            yield f"{prefixe}:{'/'.join(map(str, ch))}:{nom}", e


def cas(reels):
    c = ecrits()
    complet = enonce(predicat(vulns=kev_vex({"status": "not_affected", "timestamp": "2026-11-01T00:00:00Z"}) + VULNS))
    ancien_kev = enonce(predicat("2026-11-08T06:00:00Z", "2026-11-08T01:00:00Z", KEV))
    ancien_propre = enonce(predicat("2026-11-08T06:00:00Z", "2026-11-08T01:00:00Z"))
    kev_nue = enonce(predicat(vulns=KEV, mal=["MAL-1"]))
    for nom, e in abimes({"statements": [complet]}, "seul"):
        c[nom] = {**entree(), **{"statements": None}, **e} if "statements" in e else sans(entree(), "statements")
    for nom, e in abimes(complet, "devant-ancien-propre"):     # un énoncé abîmé ne doit pas laisser passer ce que l'oracle refuse
        c[nom] = entree(e, ancien_propre)
    for nom, e in abimes(kev_nue, "kev-devant-ancien-propre"):
        c[nom] = entree(e, ancien_propre)
    for nom, e in abimes(complet, "devant-ancien-kev"):
        c[nom] = entree(e, ancien_kev)
    for f in sorted(pathlib.Path(reels).glob("*.json")):
        p = json.loads(f.read_text())
        if not isinstance(p, dict) or "scannedAt" not in p:
            continue
        for h in (p["scannedAt"], "2026-11-30T00:00:00Z", "2027-01-01T00:00:00Z"):
            c[f"reel:{f.stem}:{h}"] = entree(enonce(p), horloge=h if isinstance(h, str) else H)
    return c


# Écarts attendus, prédits avant le passage 3 : motif de nom -> (classes admises, raison). Un écart sans motif vaut KO.
import re  # noqa: E402

ECARTS = [
    (r"^date_(scan|base|vex)_(an_|jour_impossible|minuscules|sans_fuseau|virgule|espace|dix_decimales|seconde_60|heure_|fuseau|vide|nombre)", {"PLUS-STRICT", "AUTRES-CODES"},
     "durcissement : date non strictement lisible"),
    (r"predicate/scannedAt:", {"PLUS-STRICT", "AUTRES-CODES"}, "durcissement : énoncé candidat sans date lisible"),
    (r"^(devant|kev-devant).*:predicate:", {"PLUS-STRICT", "AUTRES-CODES"}, "durcissement : énoncé candidat sans prédicat lisible"),
    (r"^seul:statements(:|/0:)|^statements_(absent|null|objet)$", {"PLUS-STRICT", "AUTRES-CODES"}, "échec ouvert de l'oracle : count(input.statements) indéfini ; objet : durcissement"),
    (r"^kev_sans_id$|vulnerabilities/0/id:retire$", {"PLUS-STRICT", "AUTRES-CODES"}, "échec ouvert de l'oracle : KEV sans id, message indéfini"),
]


def raison(nom, classe):
    for m, c, x in ECARTS:
        if re.search(m, nom) and classe in c:
            return x
    return None
