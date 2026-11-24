"""Parité Kyverno / oracle Rego, en ensembles de codes. Local, espace réseau vide.
Usage : unshare -rn /usr/bin/python3 -I parite.py <scan|image> <dossier du cache> <version de Kyverno> [détail]"""
import collections, concurrent.futures, importlib.util, json, pathlib, subprocess, sys

ICI = pathlib.Path(__file__).resolve().parent


def charger(nom):
    s = importlib.util.spec_from_file_location(nom, ICI / f"{nom}.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


def oracle(C, t, quoi, cas):
    f = t / "oracle-entree.json"
    f.write_text(json.dumps({"cas": cas}))
    fichiers = {"scan": [ICI.parents[1] / "bricks/07a-sbom-grype/politique/porte/scan.rego", ICI / "oracle_scan.rego"],
                "image": [C / "biblio", ICI.parents[1] / "bricks/08-trust-plane/politique/porte/porte.rego",
                          ICI.parents[1] / "bricks/08-trust-plane/politique/porte/taches.yml", ICI / "oracle_image.rego"]}[quoi]
    d = [x for g in fichiers for x in ("-d", str(g))]
    p = subprocess.run([str(C / "bin/ec"), "opa", "eval", "-f", "json", "-i", str(f), *d, "data.oracle.verdicts"], capture_output=True, text=True,
                       timeout=900, env={"PATH": "/usr/bin:/bin", "HOME": str(t)})
    try:
        v = json.loads(p.stdout)["result"][0]["expressions"][0]["value"]
    except (ValueError, KeyError, IndexError):
        sys.exit(f"oracle illisible : {(p.stdout + p.stderr)[-1500:]}")
    return {n: set(c) for n, c in v.items()}


def juger(C, t, v, f, e, *opts):
    """Appel de l'enveloppe. Rend (codes en violation, avertis, exemptés, exclus, panne)."""
    a = e.get("appelant") if isinstance(e.get("appelant"), dict) else {}
    g = a.get("digest") if isinstance(a.get("digest"), str) else ""
    p = subprocess.run([str(C / "bin/porte"), "juger", "-kyverno", str(C / f"bin/kyverno-{v}"), "-politiques", str(t / "politiques"), "-entree", str(f),
                        "-image", f"reg/builds/app@sha256:{g}", "-heure", e["horloge"] if isinstance(e.get("horloge"), str) else "absente", *opts],
                       capture_output=True, text=True, timeout=180, env={"PATH": "/usr/bin:/bin", "HOME": str(t), "TMPDIR": str(t)})
    try:
        r = json.loads(p.stdout)
        if {"admis": 0, "refus": 1, "panne": 3}[r["verdict"]] != p.returncode:
            return set(), set(), set(), set(), f"code {p.returncode} pour {r['verdict']}", {}
        if r["verdict"] == "panne":
            return set(), set(), set(), set(), r["motif"], r
        return *({x["code"] for x in r[k]} for k in ("violations", "avertissements", "exemptees", "exclues")), "", r
    except (ValueError, KeyError) as x:
        return set(), set(), set(), set(), f"verdict illisible : {x} {(p.stdout + p.stderr)[-200:]}", {}


def classer(o, viol, err, panne):
    refus = bool(viol or err or panne)
    if not panne and not err and viol == o:
        return "IDENTIQUE"
    if o and not refus:
        return "PERMISSIF"
    if not o:
        return "ERREUR-FERMEE-ADMIS" if (err or panne) and not viol else "PLUS-STRICT"
    return "ERREUR-FERMEE-REFUS" if err or panne else "AUTRES-CODES"


def main():
    quoi, C, v = sys.argv[1], pathlib.Path(sys.argv[2]), sys.argv[3]
    t = C / (f"travail-parite-{quoi}-{v}" + ("-ech" if "echantillon" in sys.argv else ""))
    t.mkdir(exist_ok=True)
    g, k = charger("generer"), charger(f"cas_{quoi}")
    g.generer(f"regles_{quoi}", t / "politiques")
    cas = k.cas(C / f"reel-{quoi}")
    if "echantillon" in sys.argv:   # pour les mutations : cas écrits, contrat, et un abîme « seul » sur trois
        seuls = [n for n in cas if n.startswith("seul:")]
        cas = {n: c for n, c in cas.items() if ":" not in n or n.startswith(("contrat:", "reel:")) or n in set(seuls[::3])}
    o = oracle(C, t, quoi, cas)

    def un(n):
        f = t / f"e-{abs(hash(n))}.json"
        f.write_text(json.dumps(cas[n]))
        try:
            viol, _, _, _, panne, _ = juger(C, t, v, f, cas[n])
            return n, viol, set(), panne
        finally:
            f.unlink()

    classes, lignes, ecarts = collections.Counter(), [], {}
    with concurrent.futures.ThreadPoolExecutor(8) as ex:
        for n, viol, err, panne in ex.map(un, cas):
            if n.startswith("contrat:"):
                c, oc = "CONTRAT-REFUSE" if viol or err or panne else "CONTRAT-ADMIS", None
            elif n not in o:
                c, oc = "SANS-ORACLE" if viol or err or panne else "SANS-ORACLE-ADMIS", None
            else:
                oc = o[n]
                c = classer(oc, viol, err, panne)
            x = "" if c in ("IDENTIQUE", "CONTRAT-REFUSE") else k.raison(n, c)
            if x is None:
                c = "KO " + c
            if x:
                ecarts[n] = [c, sorted(viol), sorted(oc)]
            classes[c] += 1
            if x != "" or "detail" in sys.argv:
                lignes.append(f"{c}|{n}|{x}|oracle {sorted(oc) if oc is not None else 'aucun'}|kyverno {sorted(viol)}|erreurs {sorted(err)}|{panne[:160]}")
    h = subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip()
    print(f"# {quoi}, Kyverno {v}, {h} ; {len(cas)} cas, oracle : {sum(1 for x in o.values() if not x)} admis, {sum(1 for x in o.values() if x)} refusés")
    print("\n".join(sorted(lignes)))
    # Écarts figés : même nom, même classe, mêmes codes. Les motifs disent la raison, le fichier empêche la dérive.
    fige = ICI / f"ecarts-{quoi}.json"
    if "figer" in sys.argv:
        fige.write_text(json.dumps(ecarts, indent=0, sort_keys=True, ensure_ascii=False) + "\n")
    else:
        ref = json.loads(fige.read_text())
        for n in sorted(set(ecarts) | (set(ref) & set(cas))):
            if ecarts.get(n) != ref.get(n):
                classes["KO DERIVE"] += 1
                print(f"KO DERIVE|{n}|figé {ref.get(n)}|obtenu {ecarts.get(n)}")
    print("BILAN|" + "|".join(f"{a} {b}" for a, b in sorted(classes.items())))
    sys.exit(any(a.startswith("KO") for a in classes))


if __name__ == "__main__":
    main()
