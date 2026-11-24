"""Sonde de souplesse : ce que Kyverno sait faire en natif, en mode JSON, pour ignorer, dater, borner ou adoucir une règle.
Usage : unshare -rn /usr/bin/python3 -I sonde_souplesse.py <dossier du cache> <dossier de travail>"""
import json, pathlib, subprocess, sys

C, t = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
t.mkdir(parents=True, exist_ok=True)
P = "apiVersion: policies.kyverno.io/v1\nkind: ValidatingPolicy\nmetadata:\n  name: {nom}\n  labels:\n    paquet: scan\nspec:\n{plus}  evaluation:\n    mode: JSON\n  validations:\n    - expression: >-\n        {regle}\n      message: refus\n"
X = "apiVersion: policies.kyverno.io/{v}\nkind: PolicyException\nmetadata:\n  name: ex\n  namespace: default\nspec:\n  policyRefs:\n    - name: {ref}\n      kind: ValidatingPolicy\n{plus}"
E = {"digest": "sha256:aaaa", "depot": "reg/builds/app", "n": 1}


def ecrire(n, s):
    (t / n).write_text(s)
    return str(t / n)


def lancer(v, politiques, *opts, entree=E):
    f = ecrire("e.json", json.dumps(entree))
    p = subprocess.run([str(C / f"bin/kyverno-{v}"), "apply", *politiques, "--json", f, "--policy-report", "--output-format", "json", *opts],
                       capture_output=True, text=True, timeout=120, env={"PATH": "/usr/bin:/bin", "HOME": str(t), "KUBECONFIG": "/dev/null"})
    try:
        r = json.loads(p.stdout)
        return f"code {p.returncode} {({k: n for k, n in r['summary'].items() if n})} {[(x['policy'], x['result'], x.get('message', '')[:60], x.get('properties', {}).get('exceptions', '')) for x in r['results']]}"
    except (ValueError, KeyError):
        return f"code {p.returncode} ILLISIBLE {(p.stdout + p.stderr).strip()[-260:]}"


for v in ("1.19.2", "1.20.0"):
    ko = ecrire("ko.yaml", P.format(nom="regle-ko", plus="", regle="object.n == 2"))
    ok = ecrire("ok.yaml", P.format(nom="regle-ok", plus="", regle="object.n == 1"))
    print(f"## {v}")
    print("témoin, sans exception            :", lancer(v, [ko, ok]))
    for ver in ("v1", "v1beta1", "v1alpha1"):
        print(f"exception {ver:<8}, sans condition  :", lancer(v, [ko, ok], "--exception", ecrire("x.yaml", X.format(v=ver, ref="regle-ko", plus=""))))
    conds = {"bon digest": "object.digest == 'sha256:aaaa'", "autre digest": "object.digest == 'sha256:bbbb'",
             "pas encore échue": "time.now() < timestamp('2099-01-01T00:00:00Z')", "échue": "time.now() < timestamp('2020-01-01T00:00:00Z')",
             "condition en erreur": "object.absent == 1"}
    for n, c in conds.items():
        x = ecrire("x.yaml", X.format(v="v1", ref="regle-ko", plus=f"  matchConditions:\n    - name: portee\n      expression: \"{c}\"\n"))
        print(f"exception v1, {n:<20}:", lancer(v, [ko, ok], "--exception", x))
    x = ecrire("x.yaml", X.format(v="v1", ref="regle-ko", plus="  reportResult: pass\n"))
    print("exception v1, reportResult: pass  :", lancer(v, [ko, ok], "--exception", x))
    x = ecrire("x.yaml", X.format(v="v1", ref="regle-inconnue", plus=""))
    print("exception d'une règle inconnue    :", lancer(v, [ko, ok], "--exception", x))
    for a in ("Warn", "Audit", "Deny"):
        k = ecrire("a.yaml", P.format(nom="regle-ko", plus=f"  validationActions: [{a}]\n", regle="object.n == 2"))
        print(f"validationActions [{a}]".ljust(34) + ":", lancer(v, [k, ok]), "| --audit-warn", lancer(v, [k, ok], "--audit-warn"))
    for n, c in (("vraie", "object.n == 1"), ("fausse", "object.n == 2"), ("en erreur", "object.absent == 1")):
        k = ecrire("m.yaml", P.format(nom="regle-ko", plus=f"  matchConditions:\n    - name: portee\n      expression: \"{c}\"\n", regle="object.n == 2"))
        print(f"matchConditions {n}".ljust(34) + ":", lancer(v, [k, ok]))
    k = ecrire("msg.yaml", P.format(nom="regle-ko", plus="", regle="size(['a','b'].filter(x, !(x in ['a']))) == 0").replace("message: refus", "messageExpression: \"['a','b'].filter(x, !(x in ['a'])).join(',')\""))
    print("termes en message, un exempté     :", lancer(v, [k, ok]))
