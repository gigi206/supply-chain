"""Ruby (bundler 2.5.22 et ruby 3.3.8 du système) : installation hors réseau depuis notre fermeture, verrou gelé, puis gem altéré.

Le gem altéré est valide : un fichier .rb changé, ses sommes internes (checksums.yaml.gz) refaites. Seule une empreinte venue de
l'extérieur du gem (CHECKSUMS du verrou) peut le voir. Rien n'est installé dans le système (BUNDLE_PATH, HOME et caches jetables).

Usage : hors_reseau_ruby.py [motif]
"""
import gzip
import hashlib
import io
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tarfile

import corpus
import fermer as F
import hors_reseau as H
import hors_reseau_git as G
import reel as R
import verrous
from verrous import commun as X

T = R.W / "ruby"
CAS = [("propshaft", ("rails/propshaft", "d5083ece1220dde351908c21970d43087abed2f6")), ("arturo", ("zendesk/arturo", "099f6e83e25ca958cfd15f4936d63a8da6cfb411")),
       ("kamal", ("basecamp/kamal", "e3ec7b625399c1262865d5c63fd0be671eb6904e")), ("gemspec", ("bundler", "bundler_e2e_missing_gemspec"))]


def modifier_gem(b):
    def tar(x, mode):
        with tarfile.open(fileobj=io.BytesIO(x), mode=mode) as t:
            return [(m, t.extractfile(m).read() if m.isreg() else None) for m in t]

    def ecrire(l, mode):
        s = io.BytesIO()
        with tarfile.open(fileobj=s, mode=mode, format=tarfile.USTAR_FORMAT) as t:
            for m, x in l:
                if x is not None:
                    m.size = len(x)
                t.addfile(m, io.BytesIO(x) if x is not None else None)
        return s.getvalue()

    haut = tar(b, "r:")
    data = tar(next(x for m, x in haut if m.name == "data.tar.gz"), "r:gz")
    i = max((i for i, (m, x) in enumerate(data) if x and m.name.endswith(".rb")), key=lambda i: len(data[i][1]))
    data[i] = (data[i][0], data[i][1] + b"\n# altere\n")
    neuf = {m.name: x for m, x in haut} | {"data.tar.gz": ecrire(data, "w:gz")}
    y = "---\n" + "".join(f"{a}:\n" + "".join(f"  {n}: {h(neuf[n]).hexdigest()}\n" for n in ("metadata.gz", "data.tar.gz")) for a, h in (("SHA256", hashlib.sha256), ("SHA512", hashlib.sha512)))
    neuf["checksums.yaml.gz"] = gzip.compress(y.encode())
    return ecrire([(m, neuf[m.name]) for m, _ in haut], "w:")


def bundler(src, deps, tmp, envg, local):
    env = {"PATH": "/usr/bin:/bin", "HOME": str(tmp / "maison"), "BUNDLE_APP_CONFIG": str(tmp / "config"), "BUNDLE_CACHE_PATH": str(deps / "gem"), "BUNDLE_FROZEN": "true",
           "BUNDLE_PATH": str(tmp / "gems"), "BUNDLE_USER_HOME": str(tmp / "uh"), "BUNDLER_VERSION": "2.5.22", "GEM_SPEC_CACHE": str(tmp / "specs"), "BUNDLE_JOBS": "6",
           "BUNDLE_ALLOW_OFFLINE_INSTALL": "true", "BUNDLE_RETRY": "0", "BUNDLE_SILENCE_ROOT_WARNING": "true", "TMPDIR": str(tmp), **envg}
    return H.lancer(src, f"/usr/bin/bundle3.3 install {'--local ' if local else ''}&& /usr/bin/bundle3.3 check && echo GEMS $(/usr/bin/bundle3.3 list --name-only 2>/dev/null | wc -l) "
                         f"INSTALLES $(find {tmp}/gems -path '*/specifications/*.gemspec' | wc -l)", env, delai=1500)


if __name__ == "__main__":
    print(subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip())
    motif = sys.argv[1] if len(sys.argv) > 1 else ""
    P = [{"type": "bundler"}]
    for nom, ou in CAS:
        if motif not in nom:
            continue
        base = T / nom
        if not (base / "nous").exists():
            G.vider(base)
            base.mkdir(parents=True)
            if "/" in ou[0]:
                src0 = R.sources("ruby/" + nom, *ou)
            else:
                src0 = corpus.arbre(next(x for x in corpus.scenarios() if x[0] == ou[0] and x[1] == ou[1])[2], base / "src")
            comp, _ = F.proposer(src0, P)
            f, faits, b = F.fermer(src0, base / "nous", P, complement=comp)
            print(f"{nom}|fermeture|{len(f.fichiers)} fichiers|complément {len(comp)}|{len(f.refus)} refus", [(x["purl"], x["raison"][:80]) for x in f.refus[:3]], flush=True)
        src0, deps = base / "src", base / "nous/deps"
        verrou = (src0 / "Gemfile.lock").read_text()
        es = [e for e in X.fusion(verrous.LECTEURS["bundler"](src0, ".", {})) if e["source"] == "git"]
        ds, envg = {}, {}
        if es:
            cfg, ds = G.depots_outil(base / "nous", base / "depots")
            envg = G.env_outil(cfg)
        print(f"{nom}|verrou|bundler {re.findall(r'BUNDLED WITH' + chr(10) + r' +(.*)', verrou)}|CHECKSUMS {'oui' if 'CHECKSUMS' in verrou else 'non'}|{len(es)} par git")
        noms = None
        for genre in ("saine", "saine, --local", "gem altéré", "autre commit"):
            if genre == "autre commit" and not es:
                continue
            t = base / "t"
            G.vider(t)
            (t / "maison").mkdir(parents=True)
            src = t / "src"
            shutil.copytree(src0, src, symlinks=True)
            avant = H.empreinte_sources(src)
            d, envg2, quoi = deps, envg, ""
            if genre == "gem altéré":
                shutil.copytree(deps, t / "deps", copy_function=os.link)
                d = t / "deps"
                g = max((f for f in (d / "gem").glob("*.gem") if re.fullmatch(r".*-[0-9][0-9.]*\.gem", f.name) and f.name.removesuffix(".gem") in noms), key=lambda f: f.stat().st_size)
                b = modifier_gem(g.read_bytes())
                g.unlink()
                g.write_bytes(b)
                quoi = f" ({g.name})"
            elif genre == "autre commit":
                (t / "dep").mkdir()
                envg2 = G.reglage(t, G.autre_commit(ds, es, t / "dep"))
            code, sortie = bundler(src, d, t, envg2, genre == "saine, --local")
            meme = H.empreinte_sources(src) == avant
            specs = {f.stem for f in (t / "gems").rglob("specifications/*.gemspec")}
            if genre == "saine":
                noms = specs
            alt = sum(1 for f in (t / "gems").rglob("*.rb") if b"# altere" in f.read_bytes()) if genre == "gem altéré" else ""
            l = [x.strip() for x in sortie.splitlines() if x.strip()]
            err = [x for x in l if re.search(r"mismatch|error|fatal|not found|could not|failed|GEMS", x, re.I)]
            print(f"{nom}|{genre}{quoi}|code {code}|sources {'inchangées' if meme else 'MODIFIÉES'}|{len(specs)} gems installés|{f'fichiers altérés installés : {alt}|' if alt != '' else ''}{' / '.join((err or l[-3:])[:4])[:360]}", flush=True)
            (base / f"sortie-{re.sub('[^a-zé]+', '-', genre)}.txt").write_text(sortie)
            G.vider(t)
            if genre == "saine" and code != 0:
                break
