"""Calibration de l'oracle des images sur les verdicts réels d'ec archivés (étape 6 et test 7 de la brique 08) : mêmes violations et mêmes
avertissements, terme compris, avant tout portage. Local. Usage : unshare -rn /usr/bin/python3 -I calibrer.py <cache>"""
import base64, concurrent.futures, hashlib, json, pathlib, subprocess, sys

ICI, C = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1])
BRIQUE = ICI.parents[1] / "bricks/08-trust-plane/politique/porte"
BIBLIO = C.parent / "conforma-policy/x/policy"


def enonces(f, signatures=None):
    """Énoncés des enveloppes ; avec signatures, celles que le verdict archivé d'ec dit avoir vérifiées."""
    l = [json.loads(x) for x in f.read_text().splitlines()]
    return [json.loads(base64.b64decode(e["payload"])) for e in l if signatures is None or e["signatures"][0]["sig"] in signatures]


def oracle(cas, travail):
    """Verdict de chaque cas. Un conflit de Rego (clé en double…) interrompt toute une évaluation : lots coupés en deux jusqu'au cas
    fautif, noté ERREUR-REGO (chez ec, une erreur d'évaluation est un échec, donc un refus)."""
    # Schémas embarqués dans ec 0.10.42, lus en amont ; json.match_schema ne connaît pas le brouillon 2020-12 : $schema et $id retirés
    sch = {}
    for n in ("v0.2", "v1"):
        x = json.loads((C.parent / f"lecture-ec/slsa_provenance_{n}.json").read_text())
        sch[f"https://slsa.dev/provenance/{n}"] = {a: b for a, b in x.items() if a not in ("$schema", "$id")}
    (travail / "schemas.json").write_text(json.dumps({"schemas": sch}))
    d = [x for g in (travail / "schemas.json", BIBLIO / "release", BIBLIO / "lib", BRIQUE / "porte.rego", BRIQUE / "taches.yml", ICI / "oracle_image.rego") for x in ("-d", str(g))]

    def lot(noms):
        f = travail / f"oracle-{hashlib.sha256(noms[0].encode()).hexdigest()[:12]}-{len(noms)}.json"
        f.write_text(json.dumps({"cas": {n: cas[n] for n in noms}}))
        p = subprocess.run([str(C / "bin/ec"), "opa", "eval", "-f", "json", "-i", str(f), *d, "data.oracle.verdicts"], capture_output=True, text=True,
                           timeout=1800, env={"PATH": "/usr/bin:/bin", "HOME": str(travail)})
        f.unlink()
        try:
            v = json.loads(p.stdout)
        except ValueError:
            sys.exit(f"oracle illisible : {(p.stdout + p.stderr)[-1500:]}")
        if "result" in v:
            return {n: {k: {(x[0], x[1] if isinstance(x[1], str) else json.dumps(x[1])) for x in l} for k, l in w.items()} for n, w in v["result"][0]["expressions"][0]["value"].items()}
        codes = {e.get("code") for e in v.get("errors", [])}
        if not codes or codes - {"eval_conflict_error", "eval_type_error", "eval_builtin_error"}:
            sys.exit(f"oracle en erreur : {p.stdout[-1500:]}")
        if len(noms) == 1:
            return {noms[0]: {"refus": {("ERREUR-REGO", v["errors"][0]["message"])}, "avertis": set()}}
        m = len(noms) // 2
        return lot(noms[:m]) | lot(noms[m:])

    noms, r = list(cas), {}
    with concurrent.futures.ThreadPoolExecutor(6) as ex:
        for v in ex.map(lot, [noms[i:i + 40] for i in range(0, len(noms), 40)]):
            r |= v
    return r


def entree(ref, source, attestations, fermetures, signatures=1):
    return {"attestations": [{"statement": s} for s in attestations],
            "image": {"ref": ref, "signatures": [{"keyid": "", "sig": "x"}] * signatures, "source": source},
            "snapshot": {"components": [{"containerImage": ref}]}, "fermetures": fermetures}


if __name__ == "__main__":
    t = C / "travail-calibrer"
    t.mkdir(exist_ok=True)
    g = enonces(C / "reel/fermeture-74c265e7.att.jsonl")
    ref_f = "sc-stockage.poc.test:5000/builds/fermetures/sample-app@sha256:" + g[0]["subject"][0]["digest"]["sha256"]
    ok, cas, attendu = True, {}, {}
    # Enveloppes de la même image, pas celles du verdict : 3a7ca1b1 vient d'un cluster d'avant le rejeu du 23/11 (autre clé de Chains) ;
    # f5e6bcb0, quatre des six ou huit jugées. Même pipeline, mêmes tâches : codes et termes comparés, pas les octets.
    for n, f in (("porte-c6-reelle", "3a7ca1b1"), ("porte-t7-mauvaise-revision", "3a7ca1b1"), ("porte-t7-mauvaise-url", "3a7ca1b1"),
                 ("porte-ba-webhook", "f5e6bcb0"), ("porte-ba-rattrapage", "f5e6bcb0")):
        c = json.loads((C / f"reel/{n}.json").read_text())["components"][0]
        a = enonces(C / f"reel/sample-app-{f}.att.jsonl")
        memes = len(enonces(C / f"reel/sample-app-{f}.att.jsonl", {s["sig"] for x in c["attestations"] for s in x["signatures"]}))
        print(f"# {n} : {len(c['attestations'])} attestations dans le verdict, {len(a)} en cache dont {memes} du verdict ;"
              f" {len(c['successes'])} succès, {len(c.get('warnings', []))} avertissements, {len(c.get('violations', []))} violations")
        cas[n] = entree(c["containerImage"], c["source"], a, {ref_f: g})
        # La bibliothèque rend un terme ; porte.rego n'en rend pas. Contrôles intégrés à ec hors de l'oracle.
        attendu[n] = {k: {(x["metadata"]["code"], x["metadata"].get("term", "")) for x in c.get(j, []) if not x["metadata"]["code"].startswith("builtin.")}
                      for k, j in (("refus", "violations"), ("avertis", "warnings"))}
    cas["temoin sans fermeture"] = {**cas["porte-c6-reelle"], "fermetures": {}}
    attendu["temoin sans fermeture"] = {"refus": {("porte.fermeture_plateforme", "")}, "avertis": attendu["porte-c6-reelle"]["avertis"]}
    cas["temoin sans signature"] = {**cas["porte-c6-reelle"], "image": {**cas["porte-c6-reelle"]["image"], "signatures": []}}
    attendu["temoin sans signature"] = {"refus": {("porte.image_signature", "")}, "avertis": attendu["porte-c6-reelle"]["avertis"]}
    v = oracle(cas, t)
    for n in cas:
        bon = v.get(n) == attendu[n]
        ok &= bon
        print(("OK   " if bon else "KO   ") + n, "" if bon else f"| attendu {attendu[n]} | obtenu {v.get(n)}", f"refus {sorted(x[0] for x in v[n]['refus'])}, {len(v[n]['avertis'])} avertissements" if bon else "")
    sys.exit(not ok)
