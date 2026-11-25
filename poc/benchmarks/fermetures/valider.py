"""Les SBOM écrits sont-ils conformes au schéma CycloneDX 1.6, et relus par Syft ? (jsonschema du système : témoin seulement)

Schéma : CycloneDX/specification, tag 1.6, pris une fois dans le cache. Contrôles en plus : bom-ref unique, PURL unique, au plus une
empreinte par algorithme et par composant.

Usage : /usr/bin/python3 valider.py <bom.json ou dossier>…
"""
import collections
import json
import pathlib
import subprocess
import sys

import jsonschema
import referencing

import syft_source as S

D = S.CACHE / "schema"
NOMS = ["bom-1.6.schema.json", "spdx.schema.json", "jsf-0.82.schema.json"]


def schema():
    D.mkdir(parents=True, exist_ok=True)
    r = {}
    for n in NOMS:
        p = D / n
        if not p.exists():
            p.write_bytes(subprocess.run(["gh", "api", "-H", "Accept: application/vnd.github.raw+json", f"repos/CycloneDX/specification/contents/schema/{n}?ref=1.6"], capture_output=True, check=True).stdout)
        r[n] = json.loads(p.read_text())
    reg = referencing.Registry().with_resources([(s["$id"], referencing.Resource.from_contents(s)) for s in r.values()])
    return jsonschema.Draft7Validator(r[NOMS[0]], registry=reg)


def verifier(v, b):
    ko = [f"schéma : {e.json_path} {e.message[:120]}" for e in v.iter_errors(b)]
    for champ in ("bom-ref", "purl"):
        c = collections.Counter(x.get(champ) for x in b["components"])
        ko += [f"{champ} en double : {k}" for k, n in c.items() if n > 1 and k]
    for x in b["components"]:
        c = collections.Counter(h["alg"] for h in x.get("hashes", []))
        ko += [f"{a} en double : {x['purl']}" for a, n in c.items() if n > 1]
    return ko


if __name__ == "__main__":
    v = schema()
    # témoin : un document faux doit être refusé
    faux = {"bomFormat": "CycloneDX", "specVersion": "1.6", "version": 1, "components": [{"type": "bibliothèque", "name": "x"}]}
    assert verifier(v, faux), "le témoin faux est accepté"
    n = k = comps = relus = 0
    for a in sys.argv[1:]:
        p = pathlib.Path(a)
        for f in sorted(p.rglob("*.json")) if p.is_dir() else [p]:
            if p.is_dir() and f.name in ("fermeture.json",):
                continue
            b = json.loads(f.read_text())
            if b.get("bomFormat") != "CycloneDX":
                continue
            n += 1
            comps += len(b["components"])
            ko = verifier(v, b)
            k += bool(ko)
            for x in ko[:5]:
                print(f"KO|{f.name}|{x}")
            r = subprocess.run([S.chemin_syft(), "convert", str(f), "-o", "syft-json", "-q"], capture_output=True, text=True, env={"HOME": str(S.CACHE), "PATH": "/nonexistent", "SYFT_CHECK_FOR_APP_UPDATE": "false"})
            lus = len(json.loads(r.stdout)["artifacts"]) - 1 if r.returncode == 0 else -1  # Syft compte aussi metadata.component
            relus += lus == len(b["components"])
            if lus != len(b["components"]):
                print(f"SYFT|{f.name}|{lus} relus sur {len(b['components'])}|{r.stderr[:100]}")
    print(f"BILAN|{n} SBOM, {comps} composants, {k} non conformes, {relus} relus en entier par Syft")
