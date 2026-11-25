"""Sonde bornée, lecture seule : que permet un vrai conan.lock ? Aucune recette n'est exécutée, rien n'est construit.

Pour chaque entrée : fichiers de la recette à la révision du verrou (API publique de center2.conan.io), empreintes de conanmanifest.txt
recalculées, révision comparée au md5 du manifeste, et adresses de sources lisibles dans conandata.yml (sha256 ou non).

Usage : conan_sonde.py
"""
import collections
import hashlib
import json
import re
import subprocess
import urllib.request

import reel as R
from verrous import au_dela

CAS = [("xtr", "choll/xtr", "080c6fe7b91868781172f1dcaea5f8c615fa55ff", "conan.lock"), ("clio", "XRPLF/clio", None, "conan.lock")]


def get(u):
    try:
        return urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "fermeture"}), timeout=60).read()
    except Exception as e:
        return e


for nom, depot, commit, chemin in CAS:
    commit = commit or subprocess.run(["gh", "api", f"repos/{depot}/commits/HEAD", "--jq", ".sha"], capture_output=True, text=True, check=True).stdout.strip()
    src = R.sources("conan/" + nom, depot, commit)
    es = au_dela.LECTEURS["conan"](src, ".", {})
    brut = json.loads((src / chemin).read_text())
    tot = collections.Counter(entrees=len(es), adresses=sum(1 for e in es if e["url"]), empreintes=sum(1 for e in es if e["hashes"]))
    print(f"{nom}|{depot}@{commit[:12]}|{dict(tot)}|motifs {collections.Counter(e['motif'] for e in es)}", flush=True)
    for ref in [x for k in ("requires", "build_requires", "python_requires") for x in brut.get(k) or []]:
        m = re.fullmatch(r"([^/]+)/([^@#]+)(?:@([^#]+))?#([0-9a-f]{32})(?:%.*)?", ref)
        if not m or m.group(3):
            print(f"  {ref}|canal privé ou sans révision")
            tot["hors sonde"] += 1
            continue
        n, v, _, rev = m.groups()
        base = f"https://center2.conan.io/v2/conans/{n}/{v}/_/_/revisions/{rev}/files"
        l = get(base)
        if isinstance(l, Exception):
            print(f"  {n}/{v}|absent de center2 : {l}")
            tot["absents"] += 1
            continue
        fs = sorted(json.loads(l)["files"])
        man = get(f"{base}/conanmanifest.txt")
        attendu = dict(re.findall(r"^(\S+): ([0-9a-f]{32})$", man.decode(), re.M)) if isinstance(man, bytes) else {}
        conanfile = get(f"{base}/conanfile.py")
        ok = isinstance(conanfile, bytes) and hashlib.md5(conanfile).hexdigest() == attendu.get("conanfile.py")
        egal = hashlib.md5(man).hexdigest() == rev if isinstance(man, bytes) else None
        # la révision est le md5 du manifeste sans sa ligne d'heure
        corps = "\n".join(man.decode().split("\n")[1:]) if isinstance(man, bytes) else ""
        egal2 = [hashlib.md5(x.encode()).hexdigest() == rev for x in (corps, corps.rstrip("\n"), corps.rstrip("\n") + "\n")]
        tot["recettes"] += 1
        tot["conanfile conforme au manifeste (md5)"] += ok
        tot["révision = md5 du manifeste"] += bool(egal or any(egal2))
        code = conanfile.decode(errors="replace") if isinstance(conanfile, bytes) else ""
        tot["python_requires ou import du projet"] += "python_requires" in code
        tot["sources lues de conandata"] += "conan_data" in code
        print(f"  {n}/{v}|fichiers {fs}|conanfile conforme au manifeste {ok}|révision = md5 du manifeste {egal or any(egal2)}|conandata {'conan_data' in code}|export_sources {'conan_sources.tgz' in fs}", flush=True)
    print(f"{nom}|BILAN|{json.dumps(tot, ensure_ascii=False)}", flush=True)
