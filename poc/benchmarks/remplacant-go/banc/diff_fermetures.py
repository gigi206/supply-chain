"""Banc différentiel de la pièce R : « fermeture fermer » (Go) face à fermer.py (gelé), sur les projets déjà fermés par les bancs de fermetures/.

Familles : les 13 vrais projets de reel.py (npm, pnpm, pip, uv, cargo, gomod, yarn 4) ; bundler (hors_reseau_ruby.py) ; dépendances git
cargo et npm (hors_reseau_git.py) ; pip à dépendance git et roues (hors_reseau_pip_git.py) ; vendor/ de Go (vendor_go.py) ; partie B
légère (partie_b_fermer.py : meson, CMake, composer, Pipfile, poetry, NuGet, Gradle, conan), avec ses réglages et compléments figés ;
scénarios du corpus de Hermeto pour generic, Maven (maven-lockfile) et yarn 1.

Cache, en lecture seule, donné aux deux côtés : fait des fichiers que fermer.py a déjà reçus (<cas>/nous/fermeture.json, ou le proxy de
vendor_go.py relu par empreinte d'adresse). Partie B et corpus : l'oracle télécharge d'abord (cache vide), puis ses fichiers, relus de sa sortie,
forment le cache du Go ; le Go les contrôle comme des fichiers reçus. Ce qui manque au cache vient du réseau.
Comparé : code de sortie ; deps/ (chemin et sha256 de chaque fichier) ; fermeture.json octet pour octet ; bom.json octet pour octet une
fois ôtés les ajouts de la pièce S (scope et licenses des composants, dependencies). Les ajouts sont comptés à part.

Usage : python3 -I diff_fermetures.py <binaire fermeture> <dossier de travail> <journal> [famille ou cas …]
"""
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time
import urllib.parse

ICI = pathlib.Path(__file__).resolve().parent
F = pathlib.Path.home() / ".cache/supply-chain-argo-l3/fermetures"
REEL, PB = F / "reel", F / "partie-b"


def cas():
    """[(famille, nom, sources, paquets, options)] ; options : cache (dossier nous ou « proxy-vendor » ou « oracle »), reglage, complement, roues."""
    r = []
    for nom, p in [("npm-setup-node", [{"type": "npm"}]), ("npm-cache", [{"type": "npm"}]), ("pnpm-ni", [{"type": "pnpm"}]),
                   ("pnpm-defu", [{"type": "pnpm"}]), ("pip-sigstore", [{"type": "pip", "path": "install"}]),
                   ("pip-certbot", [{"type": "pip", "path": "tools"}]), ("uv-sigstore", [{"type": "x-uv"}]), ("uv-docker", [{"type": "x-uv"}]),
                   ("cargo-ripgrep", [{"type": "cargo"}]), ("cargo-fd", [{"type": "cargo"}]), ("go-oras", [{"type": "gomod"}]),
                   ("go-yq", [{"type": "gomod"}]), ("yarn-traefik", [{"type": "yarn", "path": "webui"}])]:
        c = REEL / nom
        r.append(("reel", nom, c / "src", [{"path": ".", **x} for x in p], {"cache": c / "nous", "complement": c / "complement.json"}))
    for nom in ("arturo", "gemspec", "kamal", "propshaft"):
        c = REEL / "ruby" / nom
        r.append(("ruby", nom, c / "src", [{"type": "bundler"}], {"cache": c / "nous"}))
    for nom in ("cargo-rand", "cargo-randr", "cargo-uuid", "cargo-yazi", "npm-chalk", "npm-fecha", "npm-positif"):
        c = REEL / "git" / nom
        r.append(("git", nom, c / "src", [{"type": nom.split("-")[0]}], {"cache": c / "nous"}))
    r.append(("pip-git", "pip-git", REEL / "pip-git/src",
              [{"type": "pip", "requirements_files": ["requirements.txt"], "requirements_build_files": ["requirements-build.txt"]}],
              {"cache": REEL / "pip-git/nous", "roues": True}))
    for nom in ("ggcr", "chains"):
        r.append(("vendor", nom, REEL / "vendor" / nom / "src", [{"type": "gomod"}], {"cache": "proxy-vendor"}))
    for nom, genre in [("c-glib", "meson"), ("cpp-sfml", "cmake"), ("php-composer", "composer"), ("php-symfony-demo", "composer"),
                       ("py-pipenv", "pipfile"), ("py-poetry", "poetry"), ("dotnet-bitwarden", "nuget"), ("java-gradle", "gradle"),
                       ("cpp-openvino", "conan")]:
        r.append(("partie-b", nom, PB / nom, [{"type": genre}],
                  {"cache": "oracle", "reglage": F / "partie-b-fermer" / f"{nom}.reglage.json", "complement": F / "partie-b-fermer" / f"{nom}.complement.json"}))
    hi = pathlib.Path.home() / ".cache/supply-chain-argo-l3/hermeto/src/tests/integration"
    for genre, dossier, scenario in [("generic", "generic", "generic_e2e"), ("generic", "generic", "generic_e2e_maven"),
                                     ("generic", "generic", "generic_file_not_reachable"), ("maven", "maven", "maven_e2e"),
                                     ("yarn", "yarn_classic", "yarn_classic_e2e"), ("yarn", "yarn_classic", "yarn_classic_corepack_ignored"),
                                     ("yarn", "yarn_classic", "yarn_classic_lifecycle_scripts")]:
        r.append(("corpus", scenario, hi / dossier / "scenarios" / scenario / "in", [{"type": genre}], {"cache": "oracle"}))
    return r


def lier(url, fichier, d):
    p = urllib.parse.urlsplit(url)
    if p.query or p.fragment or not p.path or ".." in p.path.split("/"):
        return
    f = d / p.hostname / p.path.lstrip("/")
    f.parent.mkdir(parents=True, exist_ok=True)
    if not f.exists() and not f.is_symlink():
        os.symlink(fichier, f)


def cache_de_sortie(sortie, d):
    """Cache fait des fichiers d'une fermeture déjà écrite (dépôts git exclus)."""
    d.mkdir(parents=True, exist_ok=True)
    fj = sortie / "fermeture.json"
    if fj.exists():
        for x in json.loads(fj.read_text())["fichiers"]:
            if not x["chemin"].startswith("git/"):
                lier(x["url"], sortie / "deps" / x["chemin"], d)
    return d


def cache_vendor(src, d):
    """Cache du proxy de vendor_go.py (fichiers nommés par le sha256 de l'adresse), relu depuis go.sum."""
    d.mkdir(parents=True, exist_ok=True)
    proxy = REEL / "vendor/proxy"
    echappe = lambda x: "".join("!" + c.lower() if c.isupper() else c for c in x)  # noqa: E731
    for l in (src / "go.sum").read_text().splitlines():
        m, v, _ = (l.split() + ["", "", ""])[:3]
        if not m:
            continue
        for suffixe in ((".mod",) if v.endswith("/go.mod") else (".zip",)):
            u = f"https://proxy.golang.org/{echappe(m)}/@v/{echappe(v.removesuffix('/go.mod'))}{suffixe}"
            p = proxy / hashlib.sha256(u.encode()).hexdigest()
            if p.exists():
                lier(u, p, d)
    return d


def deps(d):
    r = {}
    for f in sorted((d / "deps").rglob("*")) if (d / "deps").exists() else []:
        if f.is_file():
            r[f.relative_to(d).as_posix()] = hashlib.sha256(f.read_bytes()).hexdigest()
    return r


def sans_ajouts(bom):
    b = json.loads(bom)
    a = {"dependencies": len(b.pop("dependencies", []))}
    for c in b["components"]:
        for k in ("scope", "licenses"):
            if k in c:
                a[k] = a.get(k, 0) + 1
                c.pop(k)
    return json.dumps(b, indent=1, ensure_ascii=False) + "\n", a


def lancer(cote, binaire, src, sortie, paquets, cache, o):
    shutil.rmtree(sortie, ignore_errors=True)
    opt = []
    if o.get("complement") and o["complement"].exists():
        opt += ["--complement", str(o["complement"])]
    if o.get("reglage") and o["reglage"].exists():
        opt += ["--reglage", str(o["reglage"])]
    if o.get("roues"):
        opt += ["--roues"]
    if cote == "oracle":
        cmd = [sys.executable, "-I", str(ICI / "oracle_cache.py"), str(cache), str(src), str(sortie), json.dumps(paquets)] + opt
    else:
        cmd = [str(binaire), "fermer", str(src), str(sortie), json.dumps(paquets), "--cache", str(cache)] + opt
    t = time.time()
    p = subprocess.run(cmd, capture_output=True, text=True)
    sortie_txt = (p.stdout.strip() or p.stderr.strip()).splitlines()
    return p.returncode, time.time() - t, sortie_txt[0][:200] if sortie_txt else ""


if __name__ == "__main__":
    binaire, travail, journal = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
    choisis = set(sys.argv[4:])
    travail.mkdir(parents=True, exist_ok=True)
    lignes, bilan = [], []
    for famille, nom, src, paquets, o in cas():
        if choisis and nom not in choisis and famille not in choisis:
            continue
        if not src.exists():
            lignes.append(f"== {famille}/{nom} : sources absentes, non joué")
            print(lignes[-1], flush=True)
            continue
        oc, gc = travail / f"oracle-{famille}-{nom}", travail / f"go-{famille}-{nom}"
        c = travail / f"cache-{famille}-{nom}"
        shutil.rmtree(c, ignore_errors=True)
        if o["cache"] == "proxy-vendor":
            cache_vendor(src, c)
        elif o["cache"] == "oracle":
            c.mkdir(parents=True)
        else:
            cache_de_sortie(o["cache"], c)
        ro = lancer("oracle", binaire, src, oc, paquets, c, o)
        if o["cache"] == "oracle":
            cache_de_sortie(oc, c)
        rg = lancer("go", binaire, src, gc, paquets, c, o)
        r = [f"== {famille}/{nom} : oracle code {ro[0]} en {ro[1]:.1f} s ({ro[2]}) ; go code {rg[0]} en {rg[1]:.1f} s ({rg[2]})"]
        ok = ro[0] == rg[0]
        if not ok:
            r.append("  ÉCART code de sortie")
        do, dg = deps(oc), deps(gc)
        if do != dg:
            ok = False
            r.append(f"  ÉCART deps/ : {len(do)} oracle, {len(dg)} go ; en moins {sorted(set(do) - set(dg))[:3]} ; en plus {sorted(set(dg) - set(do))[:3]} ; "
                     f"différents {[k for k in do if k in dg and do[k] != dg[k]][:3]}")
        else:
            r.append(f"  deps/ égaux : {len(do)} fichiers")
        a, b = oc / "fermeture.json", gc / "fermeture.json"
        if a.exists() != b.exists() or a.exists() and a.read_bytes() != b.read_bytes():
            ok = False
            r.append("  ÉCART fermeture.json")
        elif a.exists():
            r.append("  fermeture.json égal octet pour octet")
        if (oc / "bom.json").exists() and (gc / "bom.json").exists():
            sg, aj = sans_ajouts((gc / "bom.json").read_text())
            if sg != (oc / "bom.json").read_text():
                ok = False
                r.append("  ÉCART bom.json (hors ajouts)")
            else:
                r.append(f"  bom.json égal hors ajouts ; ajouts : {aj}")
        bilan.append((f"{famille}/{nom}", ok))
        lignes += r
        print("\n".join(r), flush=True)
        if famille in ("partie-b", "corpus"):  # gros, non relus ensuite : les deux deps/ sont effacés, le cache aussi
            for x in (oc / "deps", gc / "deps", c):
                shutil.rmtree(x, ignore_errors=True)
    lignes.append(f"bilan : {sum(ok for _, ok in bilan)} cas égaux sur {len(bilan)} ; écarts : {[n for n, ok in bilan if not ok]}")
    print(lignes[-1])
    journal.write_text("\n".join(lignes) + "\n")
