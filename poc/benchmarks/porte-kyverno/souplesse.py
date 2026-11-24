"""Souplesse : réglages de l'enveloppe face à ceux de Conforma, par ec validate input sur les vraies règles de scan.rego.
Comparés : include et exclude (toutes les paires d'une liste), volatileConfig (avant, pendant, après), effective_on (avertissement
puis refus). Local, espace réseau vide. Usage : unshare -rn /usr/bin/python3 -I souplesse.py <dossier du cache>"""
import datetime, importlib.util, itertools, json, pathlib, shutil, subprocess, sys

ICI = pathlib.Path(__file__).resolve().parent
C = pathlib.Path(sys.argv[1])
t = C / "travail-souplesse"
shutil.rmtree(t, ignore_errors=True)
t.mkdir()


def charger(nom):
    s = importlib.util.spec_from_file_location(nom, ICI / f"{nom}.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


cas, g, parite = charger("cas_scan"), charger("generer"), charger("parite")
g.generer("regles_scan", t / "politiques")
shutil.copytree(t / "politiques", t / "gardees")
j = t / "politiques/codes.json"
libres = {n: {**x, "intouchable": False} for n, x in json.loads(j.read_text()).items()}   # comparaison de sémantique : sans la garde
j.write_text(json.dumps(libres))

maintenant = datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0)
iso = lambda d: d.strftime("%Y-%m-%dT%H:%M:%SZ")
J = datetime.timedelta(days=1)
scan = maintenant - 10 * J
ENTREE = cas.entree(cas.enonce(cas.predicat(iso(scan), iso(scan - 5 * J), cas.KEV, ["MAL-1"])), horloge=iso(maintenant))
f, fe = t / "entree.json", t / "entree-ec.json"
f.write_text(json.dumps(ENTREE))
fe.write_text(json.dumps({"digest": ENTREE["appelant"]["digest"], "statements": ENTREE["statements"]}))
(t / "regles").mkdir()
shutil.copy(ICI.parents[1] / "bricks/07a-sbom-grype/politique/porte/scan.rego", t / "regles/scan.rego")
SEUILS = {"scan_age_max_jours": 7, "base_age_max_jours": 3, "vex_age_max_jours": 30, "vex_statuts_acceptes": ["not_affected"]}


def ec(config=None, volatile=None, heure="now", regles="regles"):
    src = {"name": "s", "policy": [str(t / regles)], "ruleData": SEUILS}
    if config is not None:
        src["config"] = config
    if volatile:
        src["volatileConfig"] = volatile
    p = t / "politique.json"
    p.write_text(json.dumps({"sources": [src]}))
    r = subprocess.run([str(C / "bin/ec"), "validate", "input", "--file", str(fe), "--policy", str(p), "--info", "--output", "json", "--effective-time", heure],
                       capture_output=True, text=True, timeout=120, env={"PATH": "/usr/bin:/bin", "HOME": str(t), "TMPDIR": str(t)})
    try:
        x = json.loads(r.stdout)["filepaths"][0]
        c = lambda k: {v["metadata"]["code"] for v in x.get(k) or []}
        return c("violations"), c("warnings"), x["success"]
    except (ValueError, KeyError, IndexError):
        return f"ILLISIBLE {(r.stdout + r.stderr).strip()[-300:]}"


def porte(reglages, heure=None, dossier="politiques"):
    rg = t / "reglages.json"
    rg.write_text(json.dumps(reglages))
    e = {**ENTREE, "horloge": heure or ENTREE["horloge"]}
    f.write_text(json.dumps(e))
    v, a, x, o, panne, r = parite.juger(C, t, "1.20.0", f, e, "-reglages", str(rg), "-politiques", str(t / dossier))
    return f"PANNE {panne}" if panne else (v, a, r["verdict"] == "admis", x, o)


ok = ko = 0


def comparer(nom, attendu, obtenu):
    global ok, ko
    if isinstance(attendu, str) and "no successes, warnings, or failures" in attendu:
        bon = isinstance(obtenu, str) and "aucune règle jugée" in obtenu          # les deux échouent : rien n'est jugé
    else:
        bon = not isinstance(attendu, str) and not isinstance(obtenu, str) and attendu == obtenu[:3]
    if nom.startswith("volatileConfig à l'échéance"):   # écart attendu : à l'instant exact, ec exempte encore, l'enveloppe non
        bon = not bon and obtenu[0] - attendu[0] == {nom.rsplit(" ", 1)[1]}
    ok, ko = ok + bon, ko + (not bon)
    if not bon or "detail" in sys.argv:
        print(f"{'OK  ' if bon else 'KO  '}{nom}\n     ec    {attendu}\n     porte {obtenu}")


m = lambda l: [{"valeur": x, "motif": "essai"} for x in l]
print("#", iso(maintenant), "; témoin :", ec(), porte({}))
INC = [[], ["*"], ["scan"], ["scan.*"], ["scan.kev_without_vex"], ["scan.kev_without_vex", "scan.malicious"], ["*", "scan.base_recente"]]
EXC = [[], ["*"], ["scan"], ["scan.*"], ["scan.kev_without_vex"], ["scan.malicious", "scan.scan_recent"], ["scan.kev_without_vex", "scan.*"]]
for i, e in itertools.product(INC, EXC):
    c = ({"include": i} if i else {}) | ({"exclude": e} if e else {})
    comparer(f"include {i}, exclude {e}", ec(c or None), porte(({"inclure": m(i)} if i else {}) | ({"exclure": m(e)} if e else {})))
print("include/exclude :", ok, "identiques,", ko, "écarts")
o1, k1 = ok, ko
DEPOT = {"depot": "reg/builds/app"}
for nom, deb, fin, h in (("pendant", 1, 30, 10), ("avant", 20, 30, 10), ("après", 1, 5, 10), ("à l'échéance", 1, 10, 10), ("au début", 10, 30, 10)):
    for valeur in ("scan.kev_without_vex", "scan.malicious", "scan.base_recente"):
        a, b, x = iso(maintenant + deb * J), iso(maintenant + fin * J), iso(maintenant + h * J)
        o = ec(None, {"exclude": [{"value": valeur, "effectiveOn": a, "effectiveUntil": b, "reference": "essai"}]}, x)
        p = porte({"exceptions": [{"valeur": valeur, **DEPOT, "aPartirDe": a, "jusquA": b, "motif": "essai", "reference": "essai"}]}, x)
        # L'horloge avancée rend le scan plus vieux pour porte seulement (ec garde l'heure du système) : mêmes codes ici, déjà en violation
        comparer(f"volatileConfig {nom}, {valeur}", o, p)
print("volatileConfig :", ok - o1, "identiques,", ko - k1, "écarts")
for valeur in ("scan", "scan.*", "*", "scan.forme", "scan.scan_present", "@scan", "scan.forme:x",
               "scan.kev_without_vex", "scan.kev_without_vex:GHSA-jfh8-c2jp-5v3q", "scan.malicious", "scan.malicious:MAL-1"):     # avec la garde : réglages refusés, jamais admis
    for genre in ({"exceptions": [{"valeur": valeur, **DEPOT, "jusquA": iso(maintenant + J), "motif": "essai", "reference": "essai"}]},
                  {"exclure": m([valeur])}, {"adoucir": [{"valeur": valeur, "jusquA": iso(maintenant + J), "motif": "essai"}]}):
        p = porte(genre, None, "gardees")
        bon = isinstance(p, str) and "intouchable" in p
        ok, ko = ok + bon, ko + (not bon)
        if not bon:
            print("KO  garde", valeur, list(genre), p)
print("garde :", ok - o1, "cumulés (volatileConfig et garde)")
(t / "regles-futur").mkdir()
(t / "regles-futur/r.rego").write_text("""package futur
import rego.v1
# METADATA
# title: Règle future
# custom:
#   short_name: neuve
#   effective_on: 2030-01-01T00:00:00Z
deny contains {"code": "futur.neuve", "msg": "x", "effective_on": "2030-01-01T00:00:00Z"} if true
""")
for h in ("2029-12-31T23:59:59Z", "2030-01-01T00:00:01Z"):
    x = ec(None, None, h, "regles-futur")
    e = [{"valeur": "scan.malicious", "jusquA": "2030-01-01T00:00:00Z", "motif": "essai"}]
    p = porte({"adoucir": e}, h)
    print(f"effective_on à {h} : ec violation={'futur.neuve' in x[0]} avertissement={'futur.neuve' in x[1]} | porte (adoucir) violation={'scan.malicious' in p[0]} avertissement={'scan.malicious' in p[1]}")
print("au-delà de ec, un terme : ", porte({"exceptions": [{"valeur": "scan.kev_without_vex:GHSA-jfh8-c2jp-5v3q", **DEPOT, "jusquA": iso(maintenant + J), "motif": "essai", "reference": "essai"}]}))
print("BILAN|identiques", ok, "|écarts", ko)
sys.exit(ko > 0)
