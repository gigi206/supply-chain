#!/usr/bin/env python3
"""Provenance d'un PipelineRun sample-app face à celle de référence (01/12/2026, Go 1.26.11) : seules les valeurs annoncées peuvent changer.
Usage : verifier_prov.py <référence.json> <attestations : un énoncé, ou la sortie de cosign> <valeurs.json>
valeurs : {"uid", "run", "signature" (de la pipeline), "remplacer": {ancien digest: neuf}}. Écrit « conforme », ou les écarts."""
import base64, json, sys
ref = json.load(open(sys.argv[1])); val = json.load(open(sys.argv[3])); E = []
enonces = []
for l in open(sys.argv[2]):
    if l.strip():
        o = json.loads(l); enonces.append(json.loads(base64.b64decode(o["payload"])) if "payload" in o else o)
inv = lambda x: x["predicate"]["runDetails"]["metadata"].get("invocationId") or x["predicate"]["runDetails"]["metadata"].get("invocationID")
e = [x for x in enonces if inv(x) == val["uid"]]
if len(e) != 1: print(f"énoncés du run : {len(e)}"); sys.exit(1)
e = e[0]
def neuf(o):
    s = json.dumps(o)
    for a, b in val["remplacer"].items(): s = s.replace(a, b)
    return json.loads(s)
def pareil(nom, a, b):
    if a != b: E.append(f"{nom} : {json.dumps(b, ensure_ascii=False)[:160]}")
for k in ("_type", "predicateType"): pareil(k, ref[k], e[k])
pareil("sujet", neuf(ref["subject"]), e["subject"])
R, X = ref["predicate"]["buildDefinition"], e["predicate"]["buildDefinition"]
pareil("buildType", R["buildType"], X["buildType"]); pareil("constructeur", ref["predicate"]["runDetails"]["builder"], e["predicate"]["runDetails"]["builder"])
pareil("paramètres externes", neuf(R["externalParameters"]), X["externalParameters"])
f = "tekton-pipelines-feature-flags"; pareil("réglages de Tekton", R["internalParameters"][f], X["internalParameters"].get(f))
pareil("signature de la pipeline", val["signature"], X["internalParameters"].get("annotations", {}).get("tekton.dev/signature"))
dep = lambda l: sorted((d.get("name") or "-", d.get("uri") or "-", json.dumps(d.get("digest"), sort_keys=True)) for d in l)
a, b = dep(neuf(R["resolvedDependencies"])), dep(X["resolvedDependencies"])
E += [f"dépendance en trop : {d}" for d in b if d not in a] + [f"dépendance absente : {d}" for d in a if d not in b]
if len(a) != len(b): E.append(f"{len(b)} dépendances, {len(a)} attendues")
def taches(l):
    r = {}
    for d in l:
        if not d.get("content"): continue
        t = json.loads(base64.b64decode(d["content"])); m = t["metadata"]["labels"]
        r[m["tekton.dev/pipelineTask"]] = {"tâche": m["tekton.dev/task"], "run": m["tekton.dev/pipelineRun"], "uid": m["tekton.dev/pipelineRunUID"], "nom": t["metadata"]["name"],
            "runtime": (t["spec"].get("podTemplate") or {}).get("runtimeClassName"), "conditions": sorted((c["type"], c["status"]) for c in t["status"]["conditions"])}
    return r
ru, ta = ref["predicate"]["runDetails"]["metadata"]["invocationId"], taches(R["resolvedDependencies"])
rn = next(iter(ta.values()))["run"]; ta = json.loads(json.dumps(ta).replace(ru, val["uid"]).replace(rn, val["run"])); tb = json.loads(json.dumps(taches(X["resolvedDependencies"])))
for n in sorted(set(ta) | set(tb)): pareil(f"TaskRun {n}", ta.get(n), tb.get(n))
print("conforme" if not E else " ; ".join(E)); sys.exit(bool(E))
