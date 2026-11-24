"""Appel du CLI de Kyverno et lecture stricte de son rapport. Le code de sortie ne suffit pas (politique absente : code 0) :
chaque politique attendue doit avoir un résultat, un seul, et lui seul. Tout le reste est une panne, donc un refus."""
import json, os, pathlib, subprocess

ATTENDUS = {"pass", "fail"}


class Panne(Exception):
    pass


def juger(kyverno, dossier, entree, maison):
    """Rend (codes en violation, codes en erreur d'évaluation). Lève Panne si le rapport n'est pas exactement celui attendu."""
    d = pathlib.Path(dossier)
    codes = json.loads((d / "codes.json").read_text())
    fichiers = [d / f"{n}.yaml" for n in sorted(codes)]
    manquants = [f.name for f in fichiers if not f.is_file()]
    if manquants:
        raise Panne(f"politiques absentes : {manquants}")
    p = subprocess.run([str(kyverno), "apply", *map(str, fichiers), "--json", str(entree), "--policy-report", "--output-format", "json"],
                       capture_output=True, text=True, timeout=120, env={"PATH": "/usr/bin:/bin", "HOME": str(maison), "KUBECONFIG": os.devnull})
    try:
        r = json.loads(p.stdout)
        resultats, bilan = r["results"], r["summary"]
    except (ValueError, KeyError, TypeError):
        raise Panne(f"rapport illisible, code {p.returncode} : {(p.stdout + p.stderr).strip()[-200:]}") from None
    vus = {}
    for x in resultats:
        n = x.get("policy")
        if n not in codes or n in vus or x.get("result") not in {"pass", "fail", "error"}:
            raise Panne(f"résultat inattendu : {n} {x.get('result')}")
        vus[n] = x["result"]
    if set(vus) != set(codes):
        raise Panne(f"résultats manquants : {sorted(set(codes) - set(vus))}")
    compte = {k: sum(v == k for v in vus.values()) for k in ("pass", "fail", "error")}
    if any(bilan.get(k) != compte[k] for k in compte) or bilan.get("skip") != 0 or bilan.get("warn") != 0:
        raise Panne(f"bilan {bilan} différent des résultats {compte}")
    if (p.returncode == 0) != (compte["fail"] == 0 and compte["error"] == 0):
        raise Panne(f"code {p.returncode} incompatible avec {compte}")
    return {codes[n] for n, v in vus.items() if v == "fail"}, {codes[n] for n, v in vus.items() if v == "error"}
