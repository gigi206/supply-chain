"""Candidat 1 : Syft sur la source, comme en service (D1 a de la 07a : `syft scan dir:source`), face aux scénarios de Hermeto.

Deux portées, sans réseau (unshare -rn) :
  entier : Syft sur tout in/, catalogueurs par défaut. C'est ce que fait scanner.sh en service.
  chemin : Syft sur chaque chemin donné à Hermeto, seulement les catalogueurs du type (TYPES). Même entrée que Hermeto.
La sortie syft-json sert aux empreintes (metadata) ; les PURL sont celles de Syft, inchangées.

Usage : syft_source.py <entier|chemin> [motif]    Cache : ~/.cache/supply-chain-argo-l3/fermetures
"""
import collections
import json
import os
import pathlib
import re
import subprocess
import sys

import comparer as C
import corpus

CACHE = pathlib.Path.home() / ".cache/supply-chain-argo-l3/fermetures"
TYPES = {"gomod": "go-module-file-cataloger", "npm": "javascript-lock-cataloger", "yarn": "javascript-lock-cataloger",
         "pnpm": "javascript-lock-cataloger", "pip": "python-package-cataloger", "x-uv": "python-package-cataloger",
         "bundler": "ruby-gemfile-cataloger", "cargo": "rust-cargo-lock-cataloger",
         "x-maven": "java-pom-cataloger", "generic": None}


def syft(dossier, catalogueurs=None):
    cmd = ["unshare", "-rn", "syft", "scan", f"dir:{dossier}", "-o", "syft-json", "-q"]
    if catalogueurs:
        cmd += ["--override-default-catalogers", ",".join(catalogueurs)]
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=300,
                       env={**os.environ, "SYFT_CHECK_FOR_APP_UPDATE": "false", "TMPDIR": str(CACHE / "tmp")})
    if p.returncode:
        raise RuntimeError(p.stderr[-400:])
    return json.loads(p.stdout)["artifacts"]


def empreintes(a):
    """Empreintes et commit lus dans les métadonnées de Syft, telles quelles."""
    m, h, com = a.get("metadata") or {}, {}, None
    if not isinstance(m, dict):
        return h, com
    for v in [m.get("integrity"), m.get("checksum"), m.get("resolved")]:
        if not isinstance(v, str):
            continue
        for x in v.split():
            try:
                alg, hx = C.empreinte(x)
                h[alg] = hx
            except ValueError:
                pass
    if isinstance(m.get("h1Digest"), str):
        h["h1"] = m["h1Digest"]
    for v in [m.get("resolved"), m.get("source"), m.get("vcs"), m.get("url")]:
        c = re.search(r"[#@]([0-9a-f]{40})$", v) if isinstance(v, str) else None
        com = c.group(1) if c else com
    return h, com


def composants(arts):
    r, sans = [], 0
    for a in arts:
        if not a.get("purl"):
            sans += 1
            continue
        h, com = empreintes(a)
        x = {"purl": a["purl"], "hashes": h, "props": []}
        if com:
            x["commit"] = com
        r.append(x)
    return r, sans


def portee(mode, d, p):
    if mode == "entier":
        return syft(d / "in")
    arts = []
    for pk in (p or {}).get("packages") or []:
        cat = TYPES.get(pk["type"])
        if cat:
            arts += syft((d / "in" / pk.get("path", ".")).resolve(), [cat])
    return arts


def ligne(fam, nom, r):
    n = {k: len(v) for k, v in r.items()}
    ko = [k for k in C.ELIMINATOIRES if n[k]]
    return "|".join([("KO" if ko else "OK"), fam, nom, f"identiques {n['IDENTIQUE']}", f"absents {n['ABSENT']}", f"en plus {n['EN_PLUS']}",
                     f"locaux {n['LOCAL_TROUVE']}/{n['LOCAL_TROUVE'] + n['LOCAL_ABSENT']}",
                     f"empreintes accord {n['ACCORD']} désaccord {n['DESACCORD']} hermeto seul {n['HERMETO_SEULE']} nous seuls {n['NOTRE_SEULE']} aucune {n['SANS_EMPREINTE']}",
                     f"propriétés {n['PROPRIETE']}"])


if __name__ == "__main__":
    mode, motif = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else ""
    assert mode in ("entier", "chemin")
    corpus.controler()
    (CACHE / "tmp").mkdir(parents=True, exist_ok=True)
    sortie = CACHE / f"syft-{mode}"
    sortie.mkdir(exist_ok=True)
    tot = collections.Counter()
    for fam, nom, d, p, bom in corpus.scenarios():
        if not bom or fam == "rpm" or motif not in nom:
            continue
        comps, _ = composants(portee(mode, d, p))
        (sortie / f"{nom}.json").write_text(json.dumps(comps, indent=1))
        r = C.comparer(bom, comps)
        print(ligne(fam, nom, r))
        for k in C.ELIMINATOIRES + ("EN_PLUS",):
            for x in r[k][:400]:
                print(f"  {k}|{nom}|{'|'.join(str(y) for y in x)}")
        tot["cas"] += 1
        tot["cas KO"] += any(r[k] for k in C.ELIMINATOIRES)
        for k in r:
            tot[k] += len(r[k])
    print("BILAN|" + json.dumps(tot, ensure_ascii=False))
