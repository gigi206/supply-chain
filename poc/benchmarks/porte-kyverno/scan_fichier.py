"""Contrôle 7 sur le fichier que scan-verifier.sh écrit ({digest, statements}) : vrai ec validate input face à « porte juger -scan », le même
fichier pour les deux. Cas de cas_scan.py, dates décalées à l'heure du passage (60 s d'avance : aucun cas limite ne bascule entre les deux
appels), et fichiers bruts (clés en double, textes malformés, YAML). Local, sans réseau.
Usage : unshare -rn /usr/bin/python3 -I scan_fichier.py <cache> [motif]   (PORTE_BIN)"""
import collections, concurrent.futures, datetime, importlib.util, json, os, pathlib, re, shutil, subprocess, sys

ICI, C = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1])
MOTIF, BIN, V = (sys.argv[2:] or [""])[0], os.environ.get("PORTE_BIN") or str(C / "bin/porte"), "1.20.0"
R = ICI.parents[1] / "bricks/07a-sbom-grype/politique/porte"
T = C / "travail-scan-fichier"
shutil.rmtree(T, ignore_errors=True)
(T / "regles").mkdir(parents=True)


def charger(nom):
    s = importlib.util.spec_from_file_location(nom, ICI / f"{nom}.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


cas, g = charger("cas_scan"), charger("generer")
g.generer("regles_scan", T / "politiques")
shutil.copy(R / "scan.rego", T / "regles/scan.rego")
p = (R / "policy-scan.yaml").read_text()
assert p.count("/etc/porte/regles-scan") == 2   # en-tête et source
(T / "policy-scan.yaml").write_text(p.replace("/etc/porte/regles-scan", str(T / "regles")))
DATE = re.compile(r"20\d\d-\d\d-\d\dT\d\d:\d\d:\d\d")
H = datetime.datetime.strptime(cas.H, "%Y-%m-%dT%H:%M:%SZ")


def decaler(x, d):
    if isinstance(x, dict):
        return {k: decaler(v, d) for k, v in x.items()}
    if isinstance(x, list):
        return [decaler(v, d) for v in x]
    if isinstance(x, str):
        def un(m):
            try:
                return (datetime.datetime.strptime(m[0], "%Y-%m-%dT%H:%M:%S") + d).strftime("%Y-%m-%dT%H:%M:%S")
            except (ValueError, OverflowError):
                return m[0]
        return DATE.sub(un, x)
    return x


def fichier(c):
    e = {k: v for k, v in c.items() if k == "statements"}
    return json.dumps({"digest": c["appelant"]["digest"], **e}).encode()


def bruts():
    """Textes que scan-verifier.sh n'écrit pas, ou n'écrirait que d'un énoncé signé sous cette forme."""
    bon, kev = cas.entree(cas.enonce(cas.PROPRE)), cas.entree(cas.enonce(cas.predicat(vulns=cas.KEV)))
    b, k = fichier(bon).decode(), fichier(kev).decode()
    d, autre = f'"digest": "{cas.D}"', f'"digest": "{cas.A}"'
    t = f'"predicateType": "{cas.TYPE}"'
    e = json.dumps(cas.enonce(cas.PROPRE))
    c = {"bon": b, "kev": k, "cle_racine_double_bonne": b.replace(d, autre + ", " + d, 1), "cle_racine_double_autre": b.replace(d, d + ", " + autre, 1),
         "statements_double_bon": k[:-1] + f', "statements": [{e}]}}', "statements_double_kev": b[:-1] + ', "statements": ' + json.dumps(kev["statements"]) + "}",
         "kev_double_faux": k.replace('"kev": true', '"kev": true, "kev": false'), "kev_double_vrai": k.replace('"kev": true', '"kev": false, "kev": true'),
         "kev_casse": k.replace('"kev": true', '"KEV": true, "kev": false'), "type_double_bon": b.replace(t, '"predicateType": "x", ' + t), "type_double_autre": b.replace(t, t + ', "predicateType": "x"'),
         "vulnerabilites_double_vides": k.replace('"vulnerabilities":', '"vulnerabilities": [], "vulnerabilities":'), "vulnerabilites_double_apres": re.sub(r'("vulnerabilities": \[.*?\]\}\])', r'\1, "vulnerabilities": []', k),
         "malveillant_double": b.replace('"malicious": []', '"malicious": ["M"], "malicious": []'), "sujet_double": b.replace(f'"sha256": "{cas.D}"', f'"sha256": "{cas.A}", "sha256": "{cas.D}"'),
         "cle_digest_majuscule": b.replace('"digest": "' + cas.D, '"Digest": "' + cas.D, 1), "cles_deux_casses": b.replace(d, d + ', "Digest": "x"', 1),
         "cle_racine_en_plus": b[:-1] + ', "autre": 1}', "cle_racine_en_plus_appelant": b[:-1] + ', "appelant": {"digest": "x"}, "horloge": "2026-11-10T12:00:00Z"}',
         "vide": "", "blanc": " \n", "null": "null", "liste": "[" + b + "]", "texte": '"x"', "nombre": "3", "objet_vide": "{}", "deux_valeurs": b + b, "deux_valeurs_kev": b + "\n" + k, "deux_documents": b + "\n---\n" + k,
         "deux_documents_kev_devant": k + "\n---\n" + b, "suite": b + " x", "suite_commentaire": b + " # x", "bom": "\ufeff" + b, "tronque": b[:-20], "virgule": b[:-1] + ",}", "apostrophes": b.replace('"', "'"), "saut_dans_texte": b.replace("sample-app", "sample\napp"),
         "nan": b.replace('"malicious": []', '"malicious": [], "n": NaN'), "grand_nombre": b.replace('"malicious": []', '"malicious": [], "n": 1e400'), "grand_entier": b.replace('"malicious": []', '"malicious": [], "n": 123456789012345678901234567890'),
         "kev_nombre": k.replace('"kev": true', '"kev": 1'), "demi_codet": b.replace("sample-app", "\\ud800"), "nul": b.replace("sample-app", "\\u0000"), "profond": b.replace('"malicious": []', '"malicious": [], "n": ' + "[" * 3000 + "]" * 3000),
         "tres_profond": b.replace('"malicious": []', '"malicious": [], "n": ' + "[" * 12000 + "]" * 12000), "gros": b.replace("sample-app", "a" * 3_000_000), "ancre": b.replace("sample-app", "a&b*c"),
         "enonces_colles": b.replace("[{", "[{", 1).replace(e, e + e), "enonce_virgule_vide": b.replace(e, e + ","), "enonce_texte_de_json": json.dumps({"digest": cas.D, "statements": [e]}),
         "yaml": f"digest: {cas.D}\nstatements:\n- " + e + "\n", "yaml_doublon": f"digest: {cas.D}\ndigest: {cas.A}\nstatements:\n- " + e + "\n", "yaml_ancres": f"digest: {cas.D}\nstatements:\n- &a " + e + "\n- *a\n", "yaml_etiquette": "!!map " + b,
         "digest_vide": '{"digest":"","statements":[]}', "digest_majuscule": b.replace(cas.D, cas.D.upper(), 1), "digest_prefixe": b.replace(d, f'"digest": "sha256:{cas.D}"', 1), "digest_nombre": b.replace(d, '"digest": 3', 1), "digest_liste": b.replace(d, f'"digest": ["{cas.D}"]', 1)}
    r = {"brut:" + n: x.encode() for n, x in c.items()}
    r["brut:octets_invalides"] = b.encode().replace(b"sample-app", b"\xff\xfe")
    r["brut:utf16"] = b.encode("utf-16")
    return r


def toutes():
    t = {}
    for n, c in cas.cas(C / "reel-scan").items():
        if isinstance(c.get("appelant"), dict) and isinstance(c["appelant"].get("digest"), str) and not n.startswith("contrat:"):
            t[n] = fichier(c)
    return {n: b for n, b in {**t, **bruts()}.items() if re.search(MOTIF, n)}


def lancer(*a, d):
    return subprocess.run(a, capture_output=True, text=True, timeout=180, env={"PATH": "/usr/bin:/bin", "HOME": str(d), "TMPDIR": str(d)})


def un(x):
    i, (n, b) = x
    d = T / f"c{i}"
    d.mkdir()
    f = d / "scan-entree.json"
    m = datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None, microsecond=0) + datetime.timedelta(seconds=60)
    delta = m - H
    s = DATE.sub(lambda z: (datetime.datetime.strptime(z[0], "%Y-%m-%dT%H:%M:%S") + delta).strftime("%Y-%m-%dT%H:%M:%S") if valide(z[0]) else z[0], b.decode("latin-1"))
    f.write_bytes(s.encode("latin-1"))
    q = lancer(str(C / "bin/ec"), "validate", "input", "--file", str(f), "--policy", str(T / "policy-scan.yaml"), "--info", "--show-successes", "--output", "json", d=d)
    try:
        y = json.loads(q.stdout)["filepaths"][0]
        ec = ("admis" if y["success"] and q.returncode == 0 else "refus", sorted({v["metadata"]["code"] for v in y.get("violations") or [] if "code" in v.get("metadata", {})}), "")
    except (ValueError, KeyError, IndexError, TypeError) as z:
        ec = ("panne", [], f"{z} {(q.stdout + q.stderr).strip()[-160:]!r}")
    p = lancer(BIN, "juger", "-kyverno", str(C / f"bin/kyverno-{V}"), "-politiques", str(T / "politiques"), "-image", f"reg/builds/app@sha256:{cas.D}", "-scan", str(f), d=d)
    try:
        v = json.loads(p.stdout)
        bon = p.returncode == {"admis": 0, "refus": 1, "panne": 3}[v["verdict"]]
        po = (v["verdict"] if bon else "panne", sorted({y["code"] for y in v["violations"] or []}), v.get("motif", "") if bon else f"code {p.returncode}")
    except (ValueError, KeyError) as z:
        po = ("panne", [], f"illisible {z} {(p.stdout + p.stderr)[-160:]}")
    shutil.rmtree(d)
    if po[0] == "admis":
        c = "IDENTIQUE" if ec[0] == "admis" else "PERMISSIF"
    elif ec[0] == "admis":
        c = "PLUS-STRICT"
    elif "panne" in (ec[0], po[0]):
        c = "REFUS-" + "-".join((ec[0], po[0]))
    else:
        c = "IDENTIQUE" if ec[1] == po[1] else "AUTRES-CODES"
    return n, c, ec, po


def valide(x):
    try:
        datetime.datetime.strptime(x, "%Y-%m-%dT%H:%M:%S")
        return True
    except ValueError:
        return False


def main():
    t = toutes()
    e = subprocess.run(["sha256sum", BIN], capture_output=True, text=True).stdout[:16]
    print("#", subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip(), f"; {len(t)} fichiers, enveloppe {e}", flush=True)
    n = collections.Counter()
    with concurrent.futures.ThreadPoolExecutor(8) as ex:
        for nom, c, ec, po in ex.map(un, enumerate(t.items())):
            n[c.split("-")[0] if not MOTIF and c == "IDENTIQUE" else c] += 1
            if c != "IDENTIQUE" or nom.startswith("brut:"):
                print(f"{c}|{nom}|ec {ec[0]} {ec[1]} {ec[2][:170]}|porte {po[0]} {po[1]} {po[2][:150]}", flush=True)
    print("BILAN|" + "|".join(f"{a} {b}" for a, b in sorted(n.items())))
    sys.exit(n["PERMISSIF"] > 0)


main()
