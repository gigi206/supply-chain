"""Sonde T3b : énoncés et TaskRuns décodés par l'enveloppe, accès par has() plutôt que par .?champ. Local, espace réseau vide.
Usage : unshare -rn /usr/bin/python3 -I sonde_taille.py <dossier du cache> <dossier de travail>"""
import base64, json, pathlib, subprocess, sys, time

C, t = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
t.mkdir(parents=True, exist_ok=True)
envs = []
for n in ("sample-app-3a7ca1b1", "sample-app-f5e6bcb0"):
    for l in (C / f"reel/{n}.att.jsonl").read_text().splitlines():
        s = json.loads(base64.b64decode(json.loads(l)["payload"]))
        ta = [json.loads(base64.b64decode(d["content"])) for d in s["predicate"]["buildDefinition"]["resolvedDependencies"]
              if d.get("name") == "pipelineTask" and d.get("content")]
        envs.append({"statement": s, "taches": ta})

APPR = "{" + ", ".join(f"'oci://zot/tekton/tasks/t{i}': ['sha256:{i}']" for i in range(20)) + "}"
COMMUN = [
    ("pr", "object.attestations.filter(a, a.statement.predicateType == 'https://slsa.dev/provenance/v1' && has(a.statement.predicate.buildDefinition.externalParameters.runSpec.pipelineRef))"),
    ("dates", "variables.pr.map(a, a.statement.predicate.runDetails.metadata.finishedOn)"),
    ("derniere", "variables.pr.filter(a, variables.dates.all(d, d <= a.statement.predicate.runDetails.metadata.finishedOn))"),
    ("t", "variables.derniere.map(a, a.taches).flatten()"),
    ("compactes", "variables.t.map(k, {'nom': dyn(k.metadata.labels['tekton.dev/task']), 'b': dyn(k.spec.taskRef.params.filter(p, p.name == 'bundle').map(p, p.value))})"),
    ("approuvees", APPR),
]
REGLES = {
    "has": "variables.t.all(k, has(k.spec.taskRef.resolver) && k.spec.taskRef.resolver == 'bundles')",
    "compactes": "size(variables.compactes) > 0 && variables.compactes.all(c, size(c.b) == 1 && c.b[0].contains('@sha256:'))",
    "optionnel": "variables.t.all(k, k.?spec.?taskRef.?resolver.orValue('') == 'bundles')",
    "statut": "variables.t.all(k, has(k.status.conditions) && k.status.conditions.exists(c, c.type == 'Succeeded' && c.status == 'True'))",
    "materiaux": "object.attestations.exists(a, a.statement.predicate.buildDefinition.resolvedDependencies.exists(d, has(d.uri) && d.uri.startsWith('git+') && has(d.digest.sha1)))",
    "approuvees": "variables.compactes.all(c, !(c.b[0].split('@')[0] in variables.approuvees))",
}


def politique(nom, regle):
    v = "".join(f"    - name: {n}\n      expression: >-\n        {e}\n" for n, e in COMMUN)
    return (f"apiVersion: policies.kyverno.io/v1\nkind: ValidatingPolicy\nmetadata:\n  name: {nom}\nspec:\n  evaluation:\n    mode: JSON\n"
            f"  variables:\n{v}  validations:\n    - expression: >-\n        {regle}\n      message: refus\n")


for v in ("1.19.2", "1.20.0"):
    for n in (4, 12, 18, 36):
        f = t / f"e{n}.json"
        f.write_text(json.dumps({"attestations": (envs * 4)[:n]}))
        ps = []
        for nom, r in REGLES.items():
            (t / f"{nom}.yaml").write_text(politique(nom, r))
            ps.append(str(t / f"{nom}.yaml"))
        for lot, l in [("ensemble", ps)] + [(pathlib.Path(p).stem, [p]) for p in ps]:
            d = time.monotonic()
            p = subprocess.run([str(C / f"bin/kyverno-{v}"), "apply", *l, "--json", str(f), "--policy-report", "--output-format", "json"],
                               capture_output=True, text=True, timeout=300, env={"PATH": "/usr/bin:/bin", "HOME": str(t), "KUBECONFIG": "/dev/null"})
            try:
                r = json.loads(p.stdout)
                res = {x["policy"]: x["result"] + ("" if x["result"] == "pass" else " : " + x["message"][:90]) for x in r["results"]}
            except ValueError:
                res = (p.stdout + p.stderr)[-200:].replace('\n', ' ')
            print(f"{v}|{n} enveloppes|{f.stat().st_size} octets|{lot}|code {p.returncode}|{time.monotonic() - d:.2f} s|{res}")
