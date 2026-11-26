"""sample-app de bout en bout : fermeture Go et npm par fermer.py, construction hors réseau, puis les altérations du banc B.

Référence : banc B (poc/benchmarks/nix/resultats/reference-hermeto-laptop.log), Go 1.24.7, node 22.22.0, fermeture de Hermeto :
binaire 99ddc97c…, web/dist identique. Même commande de construction, mais npm lit un serveur local au lieu d'un verrou réécrit,
et Go lit notre GOPROXY. Deux dossiers différents. Altérations : zip Go, archive npm, fichier retiré, verrou Go changé.

Usage : sample_app.py
"""
import datetime
import hashlib
import pathlib
import shutil
import subprocess

import fermer as F
import hors_reseau as H
import reel as R
import syft_source as S

W = S.CACHE / "sample-app"
SOURCE = pathlib.Path(__file__).resolve().parents[2] / "sample-app"
PAQUETS = [{"type": "gomod", "path": "."}, {"type": "npm", "path": "web"}]
REF = {"sample-app": "99ddc97c9fa3ddb3e9e90e3330597e65ef6256b379bb37cd2f52d44bcf4c862b",
       "web/dist/index.html": "4edbd0c5062a0ca56bf30317e0a21df520e156682e104a95d220d453abe097d9",
       "web/dist/marked.umd.js": "aced561246e2cf95f6a7007310a73c2edfc86e2ee136ae0c11a59f9ac8fee097"}


def construire(nom, deps, modifier=None):
    t = W / nom
    shutil.rmtree(t, ignore_errors=True)
    (t / "maison").mkdir(parents=True)
    src = t / "src"
    shutil.copytree(SOURCE, src, ignore=shutil.ignore_patterns("node_modules", "dist", "sample-app"))
    if modifier:
        modifier(src)
    (t / "serveur.py").write_text(H.SERVEUR)
    go = R.GO / "go"
    code, sortie = H.lancer(src, f"{H.PY} -I {t}/serveur.py {deps}/npm 4873 {H.carte_npm(deps, t)} & sleep 1; cd web; npm ci --no-audit --no-fund --ignore-scripts --replace-registry-host=always "
                                 f"--registry=http://127.0.0.1:4873/ >/dev/null; npm run -s build; cd ..; "
                                 f"{go} build -trimpath -buildvcs=false -ldflags '-s -w -buildid= -X main.Version=1.0.0' -o sample-app .",
                            {"PATH": f"{H.NODE}:/usr/bin:/bin", "HOME": str(t / "maison"), "npm_config_cache": str(t / "cache"), "npm_config_update_notifier": "false", "npm_config_fetch_retries": "0",
                             "GOPATH": str(t / "gopath"), "GOMODCACHE": str(t / "mod"), "GOCACHE": str(t / "gocache"), "GOPROXY": f"file://{deps}/gomod/pkg/mod/cache/download", "GOSUMDB": "off", "GOTOOLCHAIN": "local",
                             "GOFLAGS": "-mod=readonly", "CGO_ENABLED": "0"})
    return code, sortie, {f: hashlib.sha256((src / f).read_bytes()).hexdigest() for f in REF if (src / f).is_file()}


def copie(nom):
    d = W / nom / "deps"
    shutil.rmtree(W / nom, ignore_errors=True)
    shutil.copytree(W / "fermeture/deps", d)
    H.ORIGINE[d] = W / "fermeture/deps"  # carte du serveur npm : celle de la fermeture d'origine (correction 15)
    return d


def refus(nom, deps, motif, modifier=None):
    import re
    code, sortie, _ = construire("essai-" + re.sub(r"[^a-z]", "-", nom.lower()), deps, modifier)
    ok = code != 0 and re.search(motif, sortie) is not None
    l = next((x.strip() for x in sortie.splitlines() if re.search(motif, x)), sortie.strip()[-160:])
    print(f"{'OK' if ok else 'KO'}|{nom}|code {code}|{l[:190]}")
    return ok


print(datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
W.mkdir(parents=True, exist_ok=True)
for x in W.iterdir():
    subprocess.run(["chmod", "-R", "u+w", str(x)])
    shutil.rmtree(x) if x.is_dir() else x.unlink()
src = W / "src"
shutil.copytree(SOURCE, src, ignore=shutil.ignore_patterns("node_modules", "dist", "sample-app"))
f, faits, bom = F.fermer(src, W / "fermeture", PAQUETS)
print(f"fermeture : {len(f.fichiers)} fichiers, {len(f.refus)} refus ; SBOM {[c['purl'] for c in bom['components']]}")
f2, _, bom2 = F.fermer(src, W / "fermeture-2", PAQUETS)
idem = {x["chemin"]: x["sha256"] for x in f.fichiers} == {x["chemin"]: x["sha256"] for x in f2.fichiers} and bom == bom2
print(f"{'OK' if idem else 'KO'}|deux fermetures du même commit : {'identiques, SBOM compris' if idem else 'DIFFÉRENTES'}")
ok = [idem]
deps = W / "fermeture/deps"
for nom in ("un", "autre/chemin"):
    code, sortie, h = construire(nom, deps)
    juste = code == 0 and h == REF
    ok.append(juste)
    print(f"{'OK' if juste else 'KO'}|{nom}|code {code}|{ {k: v[:8] for k, v in h.items()} }|{'' if juste else sortie.strip()[-200:]}")

d = copie("alt-go")
z = next(p for p in d.rglob("*.zip") if "chi" in p.as_posix())
z.write_bytes(H.modifier_valide(z.read_bytes(), z.name))
ok.append(refus("zip Go valide mais modifié", d, "checksum mismatch"))
d = copie("alt-mod")
m = next(p for p in d.rglob("*.mod"))
m.write_bytes(m.read_bytes() + b"// ajout\n")
ok.append(refus("go.mod d'un module modifié", d, "checksum mismatch"))
d = copie("alt-npm")
p = next(d.rglob("marked-*.tgz"))
p.write_bytes(H.modifier_valide(p.read_bytes(), p.name))
ok.append(refus("archive npm modifiée", d, "EINTEGRITY"))
d = copie("alt-absent")
next(d.rglob("marked-*.tgz")).unlink()
ok.append(refus("archive npm retirée", d, "404|E404"))
d = copie("alt-absent-go")
next(p for p in d.rglob("*.zip") if "chi" in p.as_posix()).unlink()
ok.append(refus("zip Go retiré", d, "no such file|not found"))


def somme(src):
    g = src / "go.sum"
    l = g.read_text().split("\n")
    i = next(i for i, x in enumerate(l) if x and "/go.mod" not in x)
    tete, h = l[i].split("h1:")
    l[i] = tete + "h1:" + ("B" if h[0] == "A" else "A") + h[1:]
    g.write_text("\n".join(l))


ok.append(refus("go.sum modifié dans les sources", deps, "checksum mismatch|malformed|invalid", somme))
print(f"BILAN|{sum(ok)} sur {len(ok)}")
