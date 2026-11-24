"""Sonde : le CLI de Kyverno juge-t-il, en mode JSON, plusieurs provenances déjà vérifiées ? Local, sans réseau ni cluster.
Usage : unshare -rn /usr/bin/python3 -I sonde.py <kyverno> <dossier de travail>"""
import base64, json, os, pathlib, subprocess, sys

kyverno, t = sys.argv[1], pathlib.Path(sys.argv[2])
ici = pathlib.Path(__file__).resolve().parent
t.mkdir(parents=True, exist_ok=True)
SHA = "ab" * 32


def tache(bundle):
    tr = {"spec": {"taskRef": {"bundle": bundle}}}
    return {"name": "pipelineTask", "uri": bundle, "content": base64.b64encode(json.dumps(tr).encode()).decode()}


def prov(source="git+https://forgejo/app.git", commit="c0ffee", bundle="zot/tekton/tasks/construire@sha256:aaaa", sha=SHA,
         builder="https://supply-chain.example/builders/tekton-chains@v1", pipeline=True):
    e = {"_type": "https://in-toto.io/Statement/v1", "predicateType": "https://slsa.dev/provenance/v1",
         "subject": [{"name": "zot/builds/app", "digest": {"sha256": sha}}],
         "predicate": {"buildDefinition": {
             "externalParameters": {"runSpec": {"pipelineRef": {"resolver": "bundles"}} if pipeline else {"taskRef": {}}},
             "resolvedDependencies": [{"uri": source, "digest": {"gitCommit": commit}}, tache(bundle)]},
             "runDetails": {"builder": {"id": builder}}}}
    if builder is None:
        del e["predicate"]["runDetails"]["builder"]
    return e


def entree(*enonces, signatures=1):
    return {"digest": "sha256:" + SHA, "signatures": signatures, "enonces": list(enonces)}


BON = prov()
CAS = {  # nom : (contenu, verdict attendu de la porte)
    "integre": (entree(BON, prov(pipeline=False)), "admis"),
    "trois-provenances": (entree(prov(commit="autre"), BON, prov(bundle="zot/x@sha256:bbbb")), "admis"),
    "deux-moities": (entree(prov(bundle="zot/x@sha256:bbbb"), prov(source="git+https://pirate/app.git")), "refus"),
    "vide": (entree(), "refus"),
    "sans-signature": (entree(BON, signatures=0), "refus"),
    "autre-digest": (entree(prov(sha="cd" * 32)), "refus"),
    "autre-builder": (entree(prov(builder="https://pirate")), "refus"),
    "builder-absent": (entree(prov(builder=None)), "refus"),
    "tache-illisible": (entree({**BON, "predicate": {**BON["predicate"], "buildDefinition": {**BON["predicate"]["buildDefinition"],
                        "resolvedDependencies": [{"name": "pipelineTask", "content": "%%%"}, {"uri": "git+https://forgejo/app.git",
                        "digest": {"gitCommit": "c0ffee"}}]}}}), "refus"),
    "objet-vide": ({}, "refus"),
    "enonces-absents": ({"digest": "sha256:" + SHA, "signatures": 1}, "refus"),
    "json-invalide": ("{ pas du json", "refus"),
    "fichier-vide": ("", "refus"),
    "fichier-absent": (None, "refus"),
}


def lancer(politique, fichier):
    p = subprocess.run([kyverno, "apply", str(politique), "--json", str(fichier)], capture_output=True, text=True, timeout=120,
                       env={"PATH": "/usr/bin:/bin", "HOME": str(t), "KUBECONFIG": "/dev/null"})
    bilan = [l.strip() for l in p.stdout.splitlines() if l.strip().startswith("pass:")]
    msg = [l.strip() for l in (p.stdout + p.stderr).splitlines() if "failed" in l.lower() or "error" in l.lower()]
    return p.returncode, (bilan or ["aucun bilan"])[-1], (msg or [""])[-1][:150]


print("#", subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip(),
      subprocess.run([kyverno, "version"], capture_output=True, text=True, env={"HOME": str(t), "PATH": "/usr/bin:/bin"}).stdout.split()[1])
for politique in ("politique.yaml", "cassee", "absente"):
    if politique == "cassee":
        p = t / "cassee.yaml"
        p.write_text((ici / "politique.yaml").read_text().replace("object.signatures > 0", "object.signatures >"))
    else:
        p = ici / politique
    for nom, (contenu, attendu) in CAS.items():
        if politique != "politique.yaml" and nom != "integre":
            continue
        f = t / f"{nom}.json"
        if contenu is None:
            f.unlink(missing_ok=True)
        else:
            f.write_text(contenu if isinstance(contenu, str) else json.dumps(contenu))
        code, bilan, msg = lancer(p, f)
        admis_code = code == 0
        admis_strict = code == 0 and bilan.startswith("pass: 1, fail: 0, warn: 0, error: 0, skip: 0")
        att = attendu if politique == "politique.yaml" else "refus"
        print(f"{politique}|{nom}|attendu {att}|code {code}|{bilan}|par code : {'OK' if admis_code == (att == 'admis') else 'ECART'}"
              f"|strict : {'OK' if admis_strict == (att == 'admis') else 'ECART'}|{msg}")
