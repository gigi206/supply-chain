#!/usr/bin/env python3
# Jalon 1a, mesure demandée après la passe A : l'énoncé 0.1.0 de la capture a (resultats/provenance-captures-a.json, du
# 24/11) face à l'énoncé que l'attesteur actuel produit pour la même capture, sous la configuration de rejouer.sh.
# Compare une fois builder.version retiré des deux, comme invocation(). Sorties sous ~/.cache (rien dans resultats/).
import json, os, subprocess, pathlib, datetime
H = os.path.expanduser("~")
A = pathlib.Path("/home/gigi/Documents/" + "git/git" + "hub/gigi206/supply-chain-argo-l3/poc/benchmarks/argo")
C = pathlib.Path(f"{H}/.cache/supply-chain-argo-l3/mesure-1a"); C.mkdir(parents=True, exist_ok=True)
G = f"{H}/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64"
env = dict(os.environ, GOROOT=G, GOTOOLCHAIN="local", GOPROXY="off", GOCACHE=f"{H}/.cache/supply-chain-argo-l3/go-build",
           GOPATH=f"{H}/.cache/supply-chain-argo-l3/go", CGO_ENABLED="0")
print(datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
subprocess.run([f"{G}/bin/go", "build", "-trimpath", "-o", str(C / "attesteur"), "."], cwd=A / "attesteur", env=env, check=True)
O = A / "resultats/captures-a"
D = subprocess.run([str(C / "attesteur"), "digest", "-modele", str(O / "modele.json")], capture_output=True, text=True, check=True).stdout.strip()
conf = {"constructeur": "https://supply-chain.example/builders/argo-attesteur@v1", "typeConstruction": "https://supply-chain.example/buildtypes/argo-workflow/v1",
        "cluster": "argo-l3", "espace": "builds", "versionArgo": "v4.1.6", "compteBuild": "build",
        "imageExecuteur": "quay.io/argoproj/argoexec@sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00",
        "modeles": {"banc-v1": {"specSha256": D, "depotImage": "zot.registre.svc:5055/builds/banc", "publication": "publier", "source": {"depot": "depot", "commit": "commit"},
                                "parametres": {"depot": "https://forgejo\\.poc\\.test/workspace/[a-z0-9-]+\\.git", "commit": "[0-9a-f]{40}"},
                                "etapes": {"preparer": {}, "construire": {}, "publier": {}}}}}
(C / "config.json").write_text(json.dumps(conf))
S = C / "s"; S.mkdir(exist_ok=True)
r = subprocess.run([str(C / "attesteur"), "enonce", "-config", str(C / "config.json"), "-workflow", str(O / "workflow.json"), "-modele", str(O / "modele.json"),
                    "-pods", str(O / "pods.json"), "-sortie", str(S)], capture_output=True, text=True)
print("enonce : code", r.returncode, (r.stdout + r.stderr).strip()[:300])
ancien = json.load(open(A / "resultats/provenance-captures-a.json"))
nouveau = json.load(open(S / "provenance.json"))
def sans_version(e):
    e = json.loads(json.dumps(e)); e["predicate"]["runDetails"]["builder"].pop("version", None); return e
va, vn = ancien["predicate"]["runDetails"]["builder"].get("version"), nouveau["predicate"]["runDetails"]["builder"].get("version")
print("versions : ancien", va, "; nouveau", vn)
a, n = sans_version(ancien), sans_version(nouveau)
print("même invocation :", a["predicate"]["runDetails"]["metadata"]["invocationId"] == n["predicate"]["runDetails"]["metadata"]["invocationId"])
print("égaux sans builder.version :", json.dumps(a, sort_keys=True) == json.dumps(n, sort_keys=True))
def diff(x, y, chemin=""):
    if isinstance(x, dict) and isinstance(y, dict):
        for k in sorted(set(x) | set(y)):
            if k not in x or k not in y: print("   clé présente d'un seul côté :", chemin + "." + k, "(ancien)" if k in x else "(nouveau)")
            else: diff(x[k], y[k], chemin + "." + k)
    elif isinstance(x, list) and isinstance(y, list) and len(x) == len(y):
        for i, (u, v) in enumerate(zip(x, y)): diff(u, v, f"{chemin}[{i}]")
    elif x != y: print("   valeur différente :", chemin)
diff(a, n)
