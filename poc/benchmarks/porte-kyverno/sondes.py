"""Sondes préalables T1 (codes), T2 (horloge), T3 (taille). Local, espace réseau vide.
Usage : unshare -rn /usr/bin/python3 -I sondes.py <dossier du cache> <dossier de travail>"""
import json, pathlib, subprocess, sys, time

C, t = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
t.mkdir(parents=True, exist_ok=True)


def politique(nom, validations, variables=()):
    v = "".join(f"    - name: {n}\n      expression: >-\n        {e}\n" for n, e in variables)
    r = "".join(f"    - expression: >-\n        {e}\n      messageExpression: >-\n        {m}\n" for e, m in validations)
    return (f"apiVersion: policies.kyverno.io/v1\nkind: ValidatingPolicy\nmetadata:\n  name: {nom}\nspec:\n  evaluation:\n    mode: JSON\n"
            + (f"  variables:\n{v}" if v else "") + f"  validations:\n{r}")


def lancer(v, fichiers, entree, *opts):
    d = time.monotonic()
    p = subprocess.run([str(C / f"bin/kyverno-{v}"), "apply", *map(str, fichiers), "--json", str(entree), *opts], capture_output=True, text=True,
                       timeout=300, env={"PATH": "/usr/bin:/bin", "HOME": str(t), "KUBECONFIG": "/dev/null"})
    return p, time.monotonic() - d


def ecrire(nom, texte):
    (t / nom).write_text(texte)
    return t / nom


e = ecrire("e.json", json.dumps({"a": 1}))
for v in ("1.19.2", "1.20.0"):
    print("## version", v)
    p1 = ecrire("p1.yaml", politique("code-un", [("object.a == 2", "'code.un vaut ' + string(object.a)"), ("object.a == 3", "'code.deux vaut ' + string(object.a)")]))
    p2 = ecrire("p2.yaml", politique("code-trois", [("object.a == 1", "'code.trois'")]))
    p3 = ecrire("p3.yaml", politique("code-erreur", [("object.absent == 1", "'jamais'")]))
    for opts in ((), ("--detailed-results",), ("--policy-report",), ("--policy-report", "--output-format", "json")):
        p, d = lancer(v, [p1, p2, p3], e, *opts)
        print(f"-- options {opts} : code {p.returncode}, {d:.2f} s")
        print(p.stdout[:3500])
        print("stderr:", p.stderr[:600])
    for nom, x in (("time.now", "time.now() > timestamp('2026-01-01T00:00:00Z')"), ("now", "now() > timestamp('2026-01-01T00:00:00Z')"),
                   ("timestamp", "timestamp('2026-11-09T20:40:09.254165787Z') < timestamp('2026-11-10T00:00:00Z')"),
                   ("duree", "timestamp('2026-11-10T00:00:00Z') - timestamp('2026-11-09T00:00:00Z') <= duration('24h')")):
        p, d = lancer(v, [ecrire("h.yaml", politique("horloge", [(x, "'refus'")]))], e)
        print(f"-- horloge {nom} : code {p.returncode} ; {(p.stdout + p.stderr).strip().splitlines()[-1][:200]}")
    envs = [json.loads(l) for l in (C / "reel/sample-app-3a7ca1b1.att.jsonl").read_text().splitlines()]
    envs += [json.loads(l) for l in (C / "reel/sample-app-f5e6bcb0.att.jsonl").read_text().splitlines()]
    for n in (4, 12, 18):
        l = (envs * 3)[:n]
        f = ecrire(f"g{n}.json", json.dumps({"charges": [x["payload"] for x in l]}))
        g = ecrire("t.yaml", politique("taille", [("size(variables.t) > 0 && variables.t.all(x, x.spec.taskRef.resolver == 'bundles')", "'refus ' + string(size(variables.t))")], [
            ("enonces", "object.charges.map(c, json.unmarshal(string(base64.decode(c))))"),
            ("t", "variables.enonces.map(s, s.predicate.buildDefinition.resolvedDependencies.filter(d, d.?name.orValue('') == 'pipelineTask' && has(d.content)).map(d, json.unmarshal(string(base64.decode(d.content))))).flatten()")]))
        p, d = lancer(v, [g], f)
        print(f"-- taille {n} enveloppes, {f.stat().st_size} octets : code {p.returncode}, {d:.2f} s ; {(p.stdout + p.stderr).strip().splitlines()[-1][:200]}")
