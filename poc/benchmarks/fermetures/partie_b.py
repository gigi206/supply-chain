"""Partie B (hors de Hermeto) : vrais verrous à un commit fixé, nos lecteurs face à une extraction indépendante (expressions régulières)
et face à Syft quand il lit le format. Aucun téléchargement de dépendance. Mesure aussi ce que le format épingle vraiment.

Usage : partie_b.py [motif]
"""
import collections
import json
import re
import subprocess
import sys

import syft_source as S
from verrous import au_dela as B
from verrous import commun as X

W = S.CACHE / "partie-b"
CAS = [("php-composer", "composer/composer", "052cdd24fc97592f866c8f495c16b379a2c83966", "", ["composer.lock"], "composer", "php-composer-lock-cataloger"),
       ("php-symfony-demo", "symfony/demo", "cfe7523175fae67ded49c5d90ed5f23a73364b4f", "", ["composer.lock"], "composer", "php-composer-lock-cataloger"),
       ("php-bagisto", "bagisto/bagisto", "ab8a4bc79411a255130e07fd382f43be43af554d", "", ["composer.lock"], "composer", "php-composer-lock-cataloger"),
       ("cpp-rippled", "XRPLF/rippled", "8c9cccd49afca0c40fd9bf274f0017cc2aab8348", "", ["conan.lock"], "conan", "conan-cataloger"),
       ("cpp-openvino", "openvinotoolkit/openvino", "fffd1fa927e394a98d2718379ce8f39c080a4d62", "", ["conan.lock"], "conan", "conan-cataloger"),
       ("cpp-memgraph", "memgraph/memgraph", "646e0c6c408fea3dd2238e38c10c5497fade0f34", "", ["conan.lock"], "conan", "conan-cataloger"),
       ("c-glib", "GNOME/glib", "471db242c1de4c4d34d890ce512c5f08fe268204", "", ["subprojects/*.wrap"], "meson", None),
       ("cpp-sfml", "SFML/SFML", "410ffbcf74be904c27d77f7fbb2aa9af21a89788", "", ["CMakeLists.txt", "cmake/*.cmake", "src/SFML/*/CMakeLists.txt"], "cmake", None),
       ("cpp-grpc", "grpc/grpc", "d2f1023a4c202551c8bafb33e81063cd184f9db7", "", [".gitmodules"], "sousmodules", None),
       ("py-poetry", "python-poetry/poetry", "64b38a9fd3a8e54c0159219a5ce381b258f06374", "", ["poetry.lock"], "poetry", "python-package-cataloger"),
       ("py-pipenv", "pypa/pipenv", "be4321dc3ba915e11f67a365725f00386714afb2", "", ["Pipfile.lock"], "pipfile", "python-package-cataloger"),
       ("java-gradle", "gradle/gradle", "f8cb8af0c5a4d1f6ddc6db67f5334c79f2e7de80", "", ["gradle/verification-metadata.xml"], "gradle", None),
       ("java-signal", "signalapp/Signal-Android", "ecd94cd18400891aa56f31df2c5b9274125604c5", "", ["gradle/verification-metadata.xml"], "gradle", None),
       ("dotnet-bitwarden", "bitwarden/server", "0db6e88067ff5afe92a2f15074ae59a0203f4f1c", "src/Api", ["packages.lock.json"], "nuget", "dotnet-packages-lock-cataloger")]


def api(*a):
    p = subprocess.run(["gh", "api", *a], capture_output=True)
    if p.returncode:
        raise RuntimeError(p.stderr.decode()[-200:])
    return p.stdout


def prendre(nom, depot, commit, sous, fs):
    d = W / nom
    for f in fs:
        noms = [f]
        if "*" in f:
            arbre = json.loads(api(f"repos/{depot}/git/trees/{commit}?recursive=1"))["tree"]
            rx = re.compile(re.escape(f).replace(r"\*", "[^/]*") + "$")
            noms = [x["path"] for x in arbre if x["type"] == "blob" and rx.match(x["path"])]
        for n in noms:
            p = d / n
            if not p.exists():
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_bytes(api("-H", "Accept: application/vnd.github.raw+json", f"repos/{depot}/contents/{sous + '/' if sous else ''}{n}?ref={commit}"))
    return d


def arbre_sousmodules(depot, commit):
    t = json.loads(api(f"repos/{depot}/git/trees/{commit}?recursive=1"))
    return {x["path"]: x["sha"] for x in t["tree"] if x["type"] == "commit"}


def independant(d, genre):
    tout = "\n".join(p.read_text(errors="replace") for p in sorted(d.rglob("*")) if p.is_file())
    if genre == "composer":
        return set(re.findall(r'^        \{\n            "name": "([^"]+)",\n            "version": "([^"]+)"', tout, re.M))
    if genre == "conan":
        return set(re.findall(r'"([a-z0-9_.+-]+)/([^@#%"\s]+)(?:@[^"]*)?(?:#[^"]*)?"', tout))
    if genre == "meson":
        return {(x.strip(), None) for x in re.findall(r"^(?:source|patch)_filename\s*=\s*(.+)$", tout, re.M)} | \
               {(p.stem, (re.search(r"^revision\s*=\s*(\S+)", p.read_text(), re.M) or [0, None])[1]) for p in d.rglob("*.wrap") if "[wrap-git]" in p.read_text()}
    if genre == "cmake":
        return {(x, None) for x in re.findall(r"(?:FetchContent_Declare|ExternalProject_Add)\s*\(\s*([A-Za-z0-9_.-]+)", re.sub(r"(?m)#.*$", "", tout))}
    if genre == "sousmodules":
        return {(x.strip(), None) for x in re.findall(r"^\s*path = (.+)$", tout, re.M)}
    if genre == "poetry":
        return {(X.nom_pypi(n), v) for n, v in re.findall(r'^\[\[package\]\]\nname = "([^"]+)"\nversion = "([^"]+)"', tout, re.M)}
    if genre == "pipfile":
        j = json.loads(tout)
        return {(X.nom_pypi(n), p.get("version", "==")[2:] or None) for k in ("default", "develop") for n, p in j[k].items()}
    if genre == "gradle":
        return {(f"{g}/{n}", v) for g, n, v in re.findall(r'<component group="([^"]+)" name="([^"]+)" version="([^"]+)"', tout)}
    j = json.loads(tout)
    return {(n, p["resolved"]) for c in j["dependencies"].values() for n, p in c.items() if p["type"] != "Project"}


if __name__ == "__main__":
    tot = collections.Counter()
    for nom, depot, commit, sous, fs, genre, cat in CAS:
        if (sys.argv[1] if len(sys.argv) > 1 else "") not in nom:
            continue
        d = prendre(nom, depot, commit, sous, fs)
        opt = {"arbre": arbre_sousmodules(depot, commit)} if genre == "sousmodules" else {}
        try:
            es = X.fusion(B.LECTEURS[genre](d, ".", opt))
        except X.Refus as e:
            print(f"{nom}|{genre}|REFUS : {e}")
            tot["refus"] += 1
            continue
        sans_ver = genre in ("cmake", "sousmodules")
        nous = {(e["nom"], None if sans_ver else e["version"]) for e in es if e["source"] != "local" or genre == "composer"}
        ind = independant(d, genre)
        syft = {(a["name"], a["version"]) for a in S.syft(d, [cat])} if cat else None
        g = collections.Counter("commit" if e["commit"] else "+".join(sorted(e["hashes"])) or "rien" for e in es if e["source"] != "local")
        s = f"Syft {len(syft)}, nous sans Syft {len(nous - syft)} {sorted(nous - syft, key=str)[:3]}, Syft sans nous {len(syft - nous)} {sorted(syft - nous, key=str)[:3]}" if syft is not None else "Syft : format non lu"
        print(f"{nom}|{genre}|nous {len(nous)}|indépendant {len(ind)}|absents chez nous {len(ind - nous)} {sorted(ind - nous, key=str)[:4]}|en plus {len(nous - ind)} {sorted(nous - ind, key=str)[:4]}|{s}"
              f"|épinglé par {dict(g)}|à compléter {sum(1 for e in es if e['motif'])} sur {len(es)} {sorted({e['motif'] for e in es if e['motif']})[:3]}")
        tot["cas"] += 1
        tot["absents"] += len(ind - nous)
        tot["en plus"] += len(nous - ind)
    print("BILAN|" + json.dumps(tot, ensure_ascii=False))
