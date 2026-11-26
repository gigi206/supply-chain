"""C et C++ par CMake FetchContent : construction hors réseau depuis notre fermeture, CMakeLists.txt inchangé, puis archive altérée.

Trois voies : a FETCHCONTENT_SOURCE_DIR_<NOM> (archive étendue par nous) ; b archive déposée d'avance dans le dossier de téléchargement
de CMake ; c FetchContent_Declare posé d'avance (la première déclaration gagne), adresse locale et empreinte du verrou.
Les paquets du système sont écartés (CMAKE_DISABLE_FIND_PACKAGE_*), sinon CMake les prend sans rien dire.

Usage : hors_reseau_cmake.py [motif]
"""
import io
import json
import pathlib
import re
import shutil
import subprocess
import sys
import tarfile

import fermer as F
import hors_reseau as H
import hors_reseau_git as G
import reel as R
from verrous import au_dela
from verrous import commun as X

T = R.W / "cmake"
CAS = [("ninja", ("ninja-build/ninja", "a00b184d0cc3658ce2f5d2a81c7d86569d950b57"), ["-DBUILD_TESTING=ON"], ["GTest"]),
       ("spz", ("nianticlabs/spz", "d5abdee9b37c426a0b66b961c3d43b5857a24f4f"), [], ["ZLIB", "zstd"]),
       ("hexi", ("EmberEmu/Hexi", "6f59be4223dd33c5ff0758f1268b1dc98392228f"), ["-DENABLE_TESTING=ON"], [])]
TEMOIN = ("postsrsd", ("roehling/postsrsd", "1143443152cf0f2b1db5b822e0029700b8af184c"))


def modifier(b):
    s = io.BytesIO()
    with tarfile.open(fileobj=io.BytesIO(b), mode="r:gz") as a, tarfile.open(fileobj=s, mode="w:gz") as n:
        ms = a.getmembers()
        gros = max((m for m in ms if m.isreg() and m.name.endswith((".cc", ".c"))), key=lambda m: m.size)
        for m in ms:
            x = a.extractfile(m).read() if m.isreg() else None
            if m is gros:
                x += b"\n/* altere */\n"
                m.size = len(x)
            n.addfile(m, io.BytesIO(x) if x is not None else None)
    return s.getvalue()


def construire(src, t, es, fs, voie, opts, ecartes):
    b = t / "build"
    o = list(opts) + [f"-DCMAKE_DISABLE_FIND_PACKAGE_{x}=ON" for x in ecartes]
    declarations = "include(FetchContent)\n"
    for e in es:
        f = fs[e["url"]]
        bas, nom = e["nom"].lower(), pathlib.PurePosixPath(e["url"]).name
        if voie == "a":
            d = t / "etendu" / bas
            d.mkdir(parents=True)
            with tarfile.open(f) as a:
                a.extractall(d, filter="data")
            o.append(f"-DFETCHCONTENT_SOURCE_DIR_{e['nom'].upper()}={next(d.iterdir())}")
        elif voie == "b":
            for d in (b / f"_deps/{bas}-subbuild/{bas}-populate-prefix/src", b / f"_deps/{bas}-tmp"):
                d.mkdir(parents=True)
                shutil.copyfile(f, d / nom)
        else:
            alg, h = next((a, h) for a, h in sorted(e["hashes"].items(), reverse=True))
            declarations += f"FetchContent_Declare({e['nom']} URL {f} URL_HASH {alg.upper()}={h})\n"
    if voie == "c":
        (t / "declarations.cmake").write_text(declarations)
        o.append(f"-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES={t}/declarations.cmake")
    return H.lancer(src, f"cmake -S . -B {b} -G 'Unix Makefiles' -DCMAKE_BUILD_TYPE=Debug " + " ".join(o) + f" && cmake --build {b} -j 6 && echo BINAIRES $(find {b} -type f -executable -not -path '*/CMakeFiles/*' -newer {t}/maison | wc -l)",
                    {"PATH": "/usr/bin:/bin", "HOME": str(t / "maison")}, delai=1500)


if __name__ == "__main__":
    print(subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip())
    motif = sys.argv[1] if len(sys.argv) > 1 else ""
    if motif in TEMOIN[0]:
        src = R.sources("cmake/postsrsd", *TEMOIN[1])
        try:
            es = au_dela.LECTEURS["cmake"](src, ".", {})
            print("postsrsd|lu", len(es), [(e["nom"], sorted(e["hashes"]), e["url"], e["motif"]) for e in es])
            G.vider(T / "postsrsd-nous")
            # réglage du projet (décision du propriétaire, 26/11/2026) : sqlite.org, écrit hors des sources et relu
            (T / "postsrsd-reglage.json").write_text(json.dumps({"hotes": ["sqlite.org"]}))
            f, _, _ = F.fermer(src, T / "postsrsd-nous", [{"type": "cmake"}], reglage=F.lire_reglage(T / "postsrsd-reglage.json", src))
            print("postsrsd|fermeture", [(x["chemin"], x["preuve"]) for x in f.fichiers], [(x["purl"], x["raison"][:100]) for x in f.refus], flush=True)
            G.vider(T / "postsrsd-nous")
        except X.Refus as e:
            print("postsrsd|REFUS :", e)
    for nom, ou, opts, ecartes in CAS:
        if motif.removesuffix("-systeme") not in nom:
            continue
        base = T / nom
        src0 = R.sources("cmake/" + nom, *ou)
        es = [e for e in X.fusion(au_dela.LECTEURS["cmake"](src0, ".", {})) if e["source"] == "url"]
        # réglage relu, hors des sources ; le même posé dans les sources est refusé
        base.mkdir(parents=True, exist_ok=True)
        (base / "reglage.json").write_text(json.dumps({"hotes": ["zlib.net"]}))
        G.vider(base / "dans-src")
        shutil.copytree(src0, base / "dans-src", symlinks=True)
        (base / "dans-src/reglage.json").write_text(json.dumps({"hotes": ["zlib.net"]}))
        try:
            F.lire_reglage(base / "dans-src/reglage.json", base / "dans-src")
            print(f"{nom}|réglage dans les sources|ACCEPTÉ", flush=True)
        except X.Refus as e:
            print(f"{nom}|réglage dans les sources|refusé : {e}", flush=True)
        G.vider(base / "dans-src")
        for essai in ("liste d'hôtes du code", "avec le réglage relu (zlib.net)"):
            G.vider(base / "nous")
            f, _, _ = F.fermer(src0, base / "nous", [{"type": "cmake"}], reglage=F.lire_reglage(base / "reglage.json", src0) if "réglage" in essai else None)
            print(f"{nom}|fermeture, {essai}|{len(f.fichiers)} fichiers|{len(f.refus)} refus", [(x["purl"], x["raison"][:80]) for x in f.refus[:3]], flush=True)
            if not f.refus:
                break
        fs = {x["url"]: base / "nous/deps" / x["chemin"] for x in f.fichiers}
        (base / "nous/fichiers.json").write_text(json.dumps(sorted((x["url"], x["sha256"]) for x in f.fichiers), indent=1))
        for opt, ec in (("paquets du système écartés", ecartes), ("paquets du système permis", [])):
            t = base / "t"
            G.vider(t)
            (t / "maison").mkdir(parents=True)
            shutil.copytree(src0, t / "src", symlinks=True)
            code, sortie = construire(t / "src", t, [], fs, "b", opts, ec)
            vus = sorted(set(re.findall(r"Found (\w+): (\S+)", sortie)))
            print(f"{nom}|rien déposé, {opt}|code {code}|trouvés sur le poste {vus}|{[x.strip() for x in sortie.splitlines() if 'not found' in x][:3]}", flush=True)
            G.vider(t)
        if motif == "spz-systeme":
            continue
        for voie in "abc":
            for genre in ("rien déposé", "saine", "altérée") if voie == "b" else ("saine", "altérée"):
                t = base / "t"
                G.vider(t)
                (t / "maison").mkdir(parents=True)
                src = t / "src"
                shutil.copytree(src0, src, symlinks=True)
                avant = H.empreinte_sources(src)
                fs2 = dict(fs)
                if genre == "altérée":
                    u = max(fs, key=lambda u: fs[u].stat().st_size)
                    (t / "alt").mkdir()
                    fs2[u] = t / "alt" / pathlib.PurePosixPath(u).name
                    fs2[u].write_bytes(modifier(fs[u].read_bytes()))
                code, sortie = construire(src, t, [] if genre == "rien déposé" else es, fs2, voie, opts, ecartes)
                meme = H.empreinte_sources(src) == avant
                l = [x.strip() for x in sortie.splitlines() if x.strip()]
                err = [x for x in l if re.search(r"error|mismatch|hash|BINAIRES|could not|not found", x, re.I)]
                print(f"{nom}|{voie}|{genre}|code {code}|sources {'inchangées' if meme else 'MODIFIÉES'}|{' / '.join((err or l[-3:])[:3] + l[-1:])[:330]}", flush=True)
                (base / f"sortie-{voie}-{genre.replace(' ', '-')}.txt").write_text(sortie)
                G.vider(t)
