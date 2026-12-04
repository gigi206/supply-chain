#!/usr/bin/env python3
"""Jalon 1a de l'ADR 0008, fin de la passe B (PB8) : captures a et b rejouées par la CLI, hors cluster, avec deux attesteurs.

- l'attesteur de la base de la passe B (0.2.0, d052e2aa, extrait par git archive) et l'attesteur courant (0.3.0) ;
- configuration de rejouer.sh (cluster argo-l3, dépôt zot.registre.svc:5055/builds/banc, banc-v1 sans entrée ni Secret) ;
- énoncés écrits dans des fichiers neufs, resultats/provenance-captures-<x>-<version>.json : rejouer.sh écrit
  provenance-captures-<x>.json (énoncés 0.1.0 du 24/11), jamais écrasés ici ;
- différences 0.2.0 → 0.3.0 listées chemin par chemin.
Usage : rejeu-1a.py. Binaires et sorties de travail sous ~/.cache/supply-chain-argo-l3/rejeu-1a (effacé à la fin).
"""
import io
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tarfile

H = os.path.expanduser("~")
A = pathlib.Path(__file__).resolve().parent
R = A.parent.parent.parent
C = pathlib.Path(f"{H}/.cache/supply-chain-argo-l3/rejeu-1a")
G = f"{H}/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64"
env = dict(os.environ, GOROOT=G, GOTOOLCHAIN="local", GOPROXY="off", GOFLAGS="-mod=readonly", CGO_ENABLED="0",
           GOCACHE=f"{H}/.cache/supply-chain-argo-l3/go-build", GOPATH=f"{H}/.cache/supply-chain-argo-l3/go")
heure = lambda: subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True, check=True).stdout.strip()
ko = 0


def verdict(ok, msg):
    global ko
    ko += not ok
    print(("OK   " if ok else "KO   ") + msg, flush=True)


print(heure(), "rejeu-1a.py", flush=True)
if C.exists():
    sys.exit(f"KO   dossier de travail déjà présent : {C}")
C.mkdir(parents=True)
try:
    base = "d052e2aa"
    t = subprocess.run(["git", "-C", str(R), "archive", "--format=tar", base, "poc/benchmarks/argo/attesteur"], capture_output=True, check=True).stdout
    with tarfile.open(fileobj=io.BytesIO(t)) as tf:
        tf.extractall(C / "base", filter="data")
    binaires = {}
    for nom, src in (("0.2.0", C / "base/poc/benchmarks/argo/attesteur"), ("0.3.0", A / "attesteur")):
        subprocess.run([f"{G}/bin/go", "build", "-trimpath", "-o", str(C / nom), "."], cwd=src, env=env, check=True)
        binaires[nom] = C / nom
    print(f"attesteurs : 0.2.0 construit depuis {base} (git archive), 0.3.0 depuis l'arbre courant", flush=True)
    for x in ("a", "b"):
        O = A / f"resultats/captures-{x}"
        enonces = {}
        for v, b in binaires.items():
            D = subprocess.run([str(b), "digest", "-modele", str(O / "modele.json")], capture_output=True, text=True, check=True).stdout.strip()
            conf = {"constructeur": "https://supply-chain.example/builders/argo-attesteur@v1",
                    "typeConstruction": "https://supply-chain.example/buildtypes/argo-workflow/v1",
                    "cluster": "argo-l3", "espace": "builds", "versionArgo": "v4.1.6", "compteBuild": "build",
                    "imageExecuteur": "quay.io/argoproj/argoexec@sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00",
                    "modeles": {"banc-v1": {"specSha256": D, "depotImage": "zot.registre.svc:5055/builds/banc", "publication": "publier",
                                            "source": {"depot": "depot", "commit": "commit"},
                                            "parametres": {"depot": "https://forgejo\\.poc\\.test/workspace/[a-z0-9-]+\\.git", "commit": "[0-9a-f]{40}"},
                                            "etapes": {"preparer": {}, "construire": {}, "publier": {}}}}}
            cf = C / f"config-{x}-{v}.json"
            cf.write_text(json.dumps(conf))
            r = subprocess.run([str(b), "relire", "-config", str(cf), "-modele", str(O / "modele.json")], capture_output=True, text=True)
            verdict(r.returncode == 0, f"capture {x}, attesteur {v} : relire, code {r.returncode} {(r.stdout + r.stderr).strip()[:200]}")
            S = C / f"s-{x}-{v}"
            S.mkdir()
            r = subprocess.run([str(b), "enonce", "-config", str(cf), "-workflow", str(O / "workflow.json"), "-modele", str(O / "modele.json"),
                                "-pods", str(O / "pods.json"), "-sortie", str(S)], capture_output=True, text=True)
            verdict(r.returncode == 0 and (S / "provenance.json").is_file(), f"capture {x}, attesteur {v} : enonce, code {r.returncode}")
            enonces[v] = json.load(open(S / "provenance.json"))
            f = A / f"resultats/provenance-captures-{x}-{v}.json"
            if f.exists():
                verdict(False, f"{f.name} existe déjà : jamais écrasé")
            else:
                f.write_text(json.dumps(enonces[v], indent=2, ensure_ascii=False) + "\n")
                print(f"     écrit : resultats/{f.name}", flush=True)
        diffs = []

        def diff(a, b, chemin=""):
            if isinstance(a, dict) and isinstance(b, dict):
                for k in sorted(set(a) | set(b)):
                    if k not in a or k not in b:
                        diffs.append(f"{chemin}.{k} d'un seul côté")
                    else:
                        diff(a[k], b[k], f"{chemin}.{k}")
            elif isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
                for i, (u, w) in enumerate(zip(a, b)):
                    diff(u, w, f"{chemin}[{i}]")
            elif a != b:
                diffs.append(f"{chemin} : {json.dumps(a)} → {json.dumps(b)}")

        diff(enonces["0.2.0"], enonces["0.3.0"])
        for d in diffs:
            print("     différence 0.2.0 → 0.3.0 :", d, flush=True)
        verdict(diffs == [".predicate.runDetails.builder.version.attesteur : \"0.2.0\" → \"0.3.0\""],
                f"capture {x} : 0.2.0 et 0.3.0 ne diffèrent que par la version de l'attesteur ({len(diffs)} différence(s))")
        sujets = {v: e["subject"] for v, e in enonces.items()}
        verdict(sujets["0.2.0"] == sujets["0.3.0"], f"capture {x} : même sujet {sujets['0.3.0'][0]['name']}@sha256:{sujets['0.3.0'][0]['digest']['sha256'][:12]}…")
finally:
    shutil.rmtree(C)
print(heure(), f"bilan : {ko} KO", flush=True)
sys.exit(1 if ko else 0)
