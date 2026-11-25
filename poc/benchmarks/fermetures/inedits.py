"""Verrous réels jamais vus, pour les formats dont l'outil manque sur le poste (bundler, yarn) : nos lecteurs face à une extraction
indépendante, écrite ici par expressions régulières, et face à Syft. Aucun téléchargement de dépendance.

Usage : inedits.py
"""
import collections
import json
import re
import subprocess

import syft_source as S
import verrous
from verrous import commun as X
from verrous import yaml_strict

W = S.CACHE / "inedits"
CAS = [("Homebrew/brew", "1b0fd4321231b833a99185f30fe90672ed3a4269", "Library/Homebrew", ["Gemfile", "Gemfile.lock"], "bundler"),
       ("mastodon/mastodon", "81cf028f123807f2c970249145e31632717f4f19", "", ["Gemfile", "Gemfile.lock"], "bundler"),
       ("traefik/traefik", "1267c74a119e2117c8a950b360503983ec8fed8a", "webui", ["package.json", "yarn.lock", ".yarnrc.yml"], "yarn"),
       ("facebook/react", "01c059f4c983000021c8b152ac040ea6b5989834", "", ["package.json", "yarn.lock"], "yarn")]


def prendre(depot, commit, sous, f):
    d = W / depot.replace("/", "_")
    d.mkdir(parents=True, exist_ok=True)
    p = d / f
    if not p.exists():
        r = subprocess.run(["gh", "api", "-H", "Accept: application/vnd.github.raw+json", f"repos/{depot}/contents/{sous + '/' if sous else ''}{f}?ref={commit}"],
                           capture_output=True)
        if r.returncode:
            return d
        p.write_bytes(r.stdout)
    return d


def independant(d, genre):
    if genre == "bundler":
        t = (d / "Gemfile.lock").read_text()
        r = set()
        for bloc in re.split(r"\n(?=[A-Z])", t):
            if bloc.startswith(("GEM", "GIT")):
                r |= {(n, v.split("-")[0] if bloc.startswith("GEM") else v) for n, v in re.findall(r"^    ([^\s(]+) \(([^)]+)\)$", bloc, re.M)}
        return r
    t = (d / "yarn.lock").read_text()
    if "__metadata" in t:
        return set(re.findall(r'^  resolution: "((?:@[^/"]+/)?[^@"]+)@npm:([^":]+)(?:::[^"]*)?"$', t, re.M))
    r = set()
    for bloc in t.split("\n\n"):
        m = re.search(r'^"?((?:@[^/]+/)?[^@"\s]+)@(?:npm:((?:@[^/]+/)?[^@"\s]+)@)?', bloc.strip(), re.M)
        v = re.search(r'^  version "([^"]+)"', bloc, re.M)
        if m and v:
            r.add((m.group(2) or m.group(1), v.group(1)))
    return r


tot = collections.Counter()
for depot, commit, sous, fs, genre in CAS:
    for f in fs:
        d = prendre(depot, commit, sous, f)
    try:
        es = X.fusion(verrous.LECTEURS[genre](d, ".", {}))
    except (X.Refus, yaml_strict.Illisible) as e:
        print(f"{depot}|{genre}|REFUS : {e}")
        tot["refus"] += 1
        continue
    nous = {(e["nom"], e["version"]) for e in es if e["source"] != "local"}
    reg = {(e["nom"], e["version"]) for e in es if e["source"] in ("registre", "git", "url")}
    ind = independant(d, genre)
    syft = {(a["name"], a["version"].split("-")[0] if genre == "bundler" else a["version"]) for a in S.syft(d, [S.TYPES[genre]])}
    h = sum(1 for e in es if e["hashes"])
    print(f"{depot}|{genre}|nous {len(nous)}|indépendant {len(ind)}|absents chez nous {len(ind - nous)} {sorted(ind - nous)[:4]}|en plus {len(reg - ind)} {sorted(reg - ind)[:4]}"
          f"|Syft {len(syft)}, absents chez Syft {len(reg - syft)} {sorted(reg - syft)[:3]}|avec empreinte {h} sur {len(es)}|à compléter {sum(1 for e in es if e['motif'])}")
    tot["absents"] += len(ind - nous)
    tot["en plus"] += len(reg - ind)
print("BILAN|" + json.dumps(tot, ensure_ascii=False))
