"""Échecs ouverts supposés des règles de Conforma, à mesurer sur l'oracle avant le portage : provenance réelle de f5e6bcb0 (énoncés non
signés à nouveau, l'oracle ne vérifie pas les signatures), une tâche non approuvée ajoutée, puis cachée de plusieurs façons.
Local. Usage : unshare -rn /usr/bin/python3 -I sonde_conforma.py <cache>"""
import base64, copy, importlib.util, json, pathlib, sys

ICI, C = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1])
s = importlib.util.spec_from_file_location("calibrer", ICI / "calibrer.py")
k = importlib.util.module_from_spec(s)
s.loader.exec_module(k)

REG = "sc-stockage.poc.test:5000"
REF = f"{REG}/builds/sample-app@sha256:f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7"
t = C / "travail-calibrer"
t.mkdir(exist_ok=True)
a, g = k.enonces(C / "reel/sample-app-f5e6bcb0.att.jsonl"), k.enonces(C / "reel/fermeture-74c265e7.att.jsonl")
source = json.loads((C / "reel/porte-ba-webhook.json").read_text())["components"][0]["source"]


def contenu(d):
    return json.loads(base64.b64decode(d["content"]))


def coder(x):
    return base64.b64encode(json.dumps(x).encode()).decode()


def avec(*taches, f=None):
    """Toutes les provenances de PipelineRun reçoivent les tâches données ; f modifie chaque tâche d'origine."""
    l = copy.deepcopy(a)
    for e in l:
        r = e["predicate"]["buildDefinition"]["resolvedDependencies"]
        for d in r:
            if d.get("name") == "pipelineTask" and f:
                d["content"] = coder(f(contenu(d)))
        if any(d.get("name") == "pipelineTask" for d in r):
            r += [{"name": "pipelineTask", "uri": "oci://x", "content": coder(x)} for x in taches]
    return k.entree(REF, source, l, {f"{REG}/builds/fermetures/sample-app@sha256:" + g[0]["subject"][0]["digest"]["sha256"]: g})


def intruse(genre="task", etiquette=True, resultats=None, statut="True"):
    x = {"metadata": {"name": "j7-intruse", "labels": {"tekton.dev/task": "intruse", **({"tekton.dev/pipelineTask": "intruse"} if etiquette else {})}},
         "spec": {"taskRef": {"resolver": "bundles", "params": [{"name": "bundle", "value": f"{REG}/tekton/tasks/intruse@sha256:" + "1" * 64},
                                                               {"name": "name", "value": "intruse"}, {"name": "kind", "value": genre}]}},
         "status": {"conditions": [{"type": "Succeeded", "status": statut}], "steps": [{"name": "x"}], "taskSpec": {"steps": [{"name": "x"}]}}}
    if resultats is not None:
        x["status"]["results"] = resultats
    return x


ta = [{"name": "X_ARTIFACT", "type": "string", "value": "oci:reg/x@sha256:" + "2" * 64}]


def sans_etapes(x):
    x["status"].pop("steps", None)
    x["status"].get("taskSpec", {}).pop("steps", None)
    return x


def sans_etiquette(x):
    x["metadata"]["labels"].pop("tekton.dev/pipelineTask")
    return x


def echec(x):
    for c in x["status"]["conditions"]:
        c["status"] = "False"
    return x


cas = {"temoin : provenance réelle": avec(), "temoin : tâche non approuvée, visible": avec(intruse()),
       "tâche non approuvée sans étiquette pipelineTask": avec(intruse(etiquette=False)),
       "tâche non approuvée qui émet un résultat X_ARTIFACT": avec(intruse(resultats=ta)),
       "tâche non approuvée de genre « stepaction »": avec(intruse(genre="stepaction")),
       "tâche non approuvée, genre « Pipeline »": avec(intruse(genre="Pipeline")),
       "temoin : tâche en échec, visible": avec(f=echec), "tâches en échec sans étiquette pipelineTask": avec(f=lambda x: sans_etiquette(echec(x))),
       "tâches de construction sans aucune étape": avec(f=sans_etapes)}
for n, v in k.oracle(cas, t).items():
    print(f"{n} : {'ADMIS' if not v['refus'] else 'refusé ' + str(sorted({x[0] for x in v['refus']}))}, {len(v['avertis'])} avertissement(s)")
