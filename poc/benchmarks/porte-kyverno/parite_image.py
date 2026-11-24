"""Parité du jugement des images : enveloppe et Kyverno face aux vraies règles, en ensembles de codes, avertissements et termes compris.
Local, espace réseau vide. Usage : unshare -rn /usr/bin/python3 -I parite_image.py <cache> <version> [figer|detail|ecrits|echantillon]"""
import collections, concurrent.futures, hashlib, importlib.util, json, pathlib, subprocess, sys

ICI, C, V = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1]), sys.argv[2]
OPTS = sys.argv[3:]


def charger(nom):
    s = importlib.util.spec_from_file_location(nom, ICI / f"{nom}.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


cal, k, gen = charger("calibrer"), charger("cas_image"), charger("generer")
# Codes dont la bibliothèque rend un terme : comparés eux aussi
TERMES = {"slsa_source_correlated.expected_source_code_reference", "tasks.successful_pipeline_tasks", "trusted_task.trusted", "trusted_task.tagged", "trusted_task.pinned",
          "trusted_task.valid_trusted_artifact_inputs"}


def juger(t, n, c):
    """Enveloppe, entrée brute. Rend (codes refusés, avertis, {code: termes}, panne)."""
    f = t / f"b-{hashlib.sha256(n.encode()).hexdigest()[:16]}.json"
    f.write_text(json.dumps(k.entree_brute(c)))
    try:
        p = subprocess.run([str(C / "bin/porte"), "juger", "-kyverno", str(C / f"bin/kyverno-{V}"), "-politiques", str(t / "politiques"), "-brut", str(f)],
                           capture_output=True, text=True, timeout=240, env={"PATH": "/usr/bin:/bin", "HOME": str(t), "TMPDIR": str(t)})
    finally:
        f.unlink()
    try:
        r = json.loads(p.stdout)
        if {"admis": 0, "refus": 1, "panne": 3}[r["verdict"]] != p.returncode:
            return set(), set(), {}, f"code {p.returncode} pour {r['verdict']}"
        if r["verdict"] == "panne":
            return set(), set(), {}, r["motif"] or "panne"
        termes = collections.defaultdict(set)
        for j in ("violations", "avertissements"):
            for x in r[j]:
                termes[x["code"]].add(x.get("terme", ""))
        return {x["code"] for x in r["violations"]}, {x["code"] for x in r["avertissements"]}, termes, ""
    except (ValueError, KeyError) as x:
        return set(), set(), {}, f"verdict illisible : {x} {(p.stdout + p.stderr)[-200:]}"


def classer(o, viol, avertis, termes, panne):
    ref = {x[0] for x in o["refus"]}
    if panne:
        return "PANNE-REFUS" if ref else "PANNE-ADMIS"
    if ref and not viol:
        return "PERMISSIF"
    if viol == {"image.forme"}:
        return "FORME-REFUS" if ref else "FORME-ADMIS"
    if viol != ref:
        return "AUTRES-CODES" if ref else "PLUS-STRICT"
    if avertis != {x[0] for x in o["avertis"]}:
        return "AVERTIS"
    for code in TERMES & (viol | avertis):
        if termes[code] != {x[1] for x in o["refus"] | o["avertis"] if x[0] == code}:
            return "TERMES"
    return "IDENTIQUE"


def main():
    t = C / f"travail-image-{V}{'-ech' if 'echantillon' in OPTS else ''}"
    t.mkdir(exist_ok=True)
    gen.generer("regles_image", t / "politiques")
    cas = k.tous(C, cal.enonces, abime="ecrits" not in OPTS)
    if "compte" in OPTS:
        sys.exit(print(len(cas), collections.Counter(n.split(":")[0] if ":" in n else "ecrits" for n in cas)))
    if "echantillon" in OPTS:
        s = [n for n in cas if n.startswith(("seule:", "devant:", "intruse:", "fermeture:"))]
        cas = {n: c for n, c in cas.items() if n not in set(s)} | {n: cas[n] for n in s[::7]}
    o = cal.oracle({n: k.entree_oracle(c) for n, c in cas.items()}, t)
    ecarts, classes, lignes = {}, collections.Counter(), []
    with concurrent.futures.ThreadPoolExecutor(8) as ex:
        for n, r in zip(cas, ex.map(lambda n: juger(t, n, cas[n]), cas)):
            viol, avertis, termes, panne = r
            if n not in o:
                c = "SANS-ORACLE" if viol or panne else "SANS-ORACLE-ADMIS"
            else:
                c = classer(o[n], *r)
            if n in k.REELS and sorted(x[0] for x in o.get(n, {"refus": []})["refus"]) != k.REELS[n]:
                lignes.append(f"KO REEL|{n}|oracle {sorted(x[0] for x in o[n]['refus'])}|verdict archivé {k.REELS[n]}")
                classes["KO REEL"] += 1
            if c != "IDENTIQUE":
                ecarts[n] = [c, sorted(viol) or panne[:60], sorted({x[0] for x in o[n]["refus"]}) if n in o else None]
                lignes.append(f"{c}|{n}|oracle {ecarts[n][2]}|ici {sorted(viol)}|avertis oracle {sorted(o[n]['avertis']) if n in o else None}|ici {sorted(avertis)}|{panne[:200]}")
            classes[c] += 1
    h = subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip()
    print(f"# image, Kyverno {V}, {h} ; {len(cas)} cas, oracle : {sum(1 for x in o.values() if not x['refus'])} admis, {sum(1 for x in o.values() if x['refus'])} refusés")
    print("\n".join(sorted(lignes)))
    fige = ICI / "ecarts-image.json"
    if "figer" in OPTS:
        fige.write_text(json.dumps(ecarts, indent=0, sort_keys=True, ensure_ascii=False) + "\n")
    elif fige.exists() and "detail" not in OPTS:
        ref = json.loads(fige.read_text())
        for n in sorted(set(ecarts) | (set(ref) & set(cas))):
            if ecarts.get(n) != ref.get(n):
                classes["KO DERIVE"] += 1
                print(f"KO DERIVE|{n}|figé {ref.get(n)}|obtenu {ecarts.get(n)}")
    print("BILAN|" + "|".join(f"{a} {b}" for a, b in sorted(classes.items())))
    sys.exit(any(a.startswith("KO") or a in ("PERMISSIF", "SANS-ORACLE-ADMIS") for a in classes))


if __name__ == "__main__":
    main()
