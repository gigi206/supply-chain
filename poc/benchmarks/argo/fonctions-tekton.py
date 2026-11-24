"""Fonctions de Tekton utilisées par les pipelines et tâches de la plateforme (lecture seule, YAML analysé, pas de texte)."""
import pathlib, re, sys
import yaml

racine = pathlib.Path(sys.argv[1])
pip, tac = [], []
for f in sorted(racine.rglob("*.yaml")):
    if "/posture/cas/" in str(f) or "/resultats/" in str(f):
        continue
    try:
        docs = list(yaml.safe_load_all(re.sub(r"@[A-Z0-9_]+@", "x", f.read_text())))  # gabarits : @NOM@ remplacé
    except yaml.YAMLError as e:
        print("ILLISIBLE", f.relative_to(racine), type(e).__name__)
        continue
    for d in docs:
        if isinstance(d, dict) and str(d.get("apiVersion", "")).startswith("tekton.dev/"):
            if d.get("kind") == "Pipeline":
                pip.append((f, d["metadata"].get("name"), d["spec"]))
            elif d.get("kind") == "Task":
                tac.append((f, d["metadata"].get("name"), d["spec"]))
            elif d.get("kind") == "PipelineRun" and "pipelineSpec" in d["spec"]:
                pip.append((f, d["metadata"].get("name"), d["spec"]["pipelineSpec"]))
CLES = ["when", "retries", "matrix", "onError", "timeout", "runAfter"]
print("== pipelines :", len(pip))
for f, n, s in pip:
    t = s.get("tasks", [])
    u = {k: sum(k in x for x in t + s.get("finally", [])) for k in CLES}
    txt = yaml.safe_dump(s)
    res = sorted(set(re.findall(r"tasks\.([\w-]+)\.results\.([\w-]+)", yaml.safe_dump(t))))
    print(f"{f.relative_to(racine)}|{n}|taches {len(t)}|finally {len(s.get('finally', []))}|" +
          " ".join(f"{k}={v}" for k, v in u.items()) + f"|résultats passés entre tâches {res}|résultats de pipeline {[r['name'] for r in s.get('results', [])]}")
print("== tâches :", len(tac))
for f, n, s in tac:
    st = s.get("steps", [])
    print(f"{f.relative_to(racine)}|{n}|étapes {len(st)}|sidecars {len(s.get('sidecars', []))}|onError {sum('onError' in x for x in st)}|"
          f"résultats {[r['name'] for r in s.get('results', [])]}")
