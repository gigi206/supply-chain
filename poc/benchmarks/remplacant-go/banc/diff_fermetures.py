"""Banc différentiel de la pièce R : « closure fetch » (Go) face à fermer.py (gelé), sur les projets déjà fermés par les bancs de fermetures/.

Familles : les 13 vrais projets de reel.py (npm, pnpm, pip, uv, cargo, gomod, yarn 4) ; bundler (hors_reseau_ruby.py) ; dépendances git
cargo et npm (hors_reseau_git.py) ; pip à dépendance git et roues (hors_reseau_pip_git.py) ; vendor/ de Go (vendor_go.py) ; partie B
légère (partie_b_fermer.py : meson, CMake, composer, Pipfile, poetry, NuGet, Gradle, conan), avec ses réglages et compléments figés ;
scénarios du corpus de Hermeto pour generic, Maven (maven-lockfile) et yarn 1.

Cache, en lecture seule, donné aux deux côtés : fait des fichiers que fermer.py a déjà reçus (<cas>/nous/fermeture.json, ou le proxy de
vendor_go.py relu par empreinte d'adresse). Partie B et corpus : l'oracle télécharge d'abord (cache vide), puis ses fichiers, relus de sa sortie,
forment le cache du Go ; le Go les contrôle comme des fichiers reçus. Ce qui manque au cache vient du réseau.
Comparé : code de sortie ; deps/ (chemin et sha256 de chaque fichier) ; fermeture.json octet pour octet ; bom.json octet pour octet une
fois ôtés les ajouts de la pièce S (scope et licenses des composants, dependencies). Les ajouts sont comptés à part.
Depuis le passage du code en anglais : les sorties de l'oracle sont traduites par traduction.py (table tirée du code, stricte) puis
réécrites comme json.dumps ; closure.json de l'outil est comparé octet pour octet à fermeture.json ainsi traduit, la liste des refus
retriée par la même règle (repr de {'purl', 'reason'}). Chemins de deps/ : fichiers/ devient files/. Réglages : clés traduites.

Chapitre gomod par le vrai go (cadrage-gomod-binaire.md, « go décide », voie médiane, 06-07/12/2026) : go-oras et go-yq ne sont
plus comparés à l'oracle mais à la sortie de Hermeto 0.64.0 (<cas>/hermeto) : noms et octets des .zip, .mod et .info de
gomod/pkg/mod/cache/download, code 0 et aucun refus. Les cas vendor/ gardent la comparaison à l'oracle (go ne fait que nourrir la
comparaison de vendor/). Le cache donné n'est plus lu pour gomod : go télécharge (PATH de l'appelant).

Chapitre yarn 2+ par le vrai registre (cadrage-yarn-registre.md, « Comme gomod », 07/12/2026) : yarn-traefik n'est plus comparé à
l'oracle mais aux zips de la sortie de Hermeto 0.64.0 (<cas>/hermeto/deps/yarn/cache, noms et octets), code 0 et aucun refus ;
closure fetch reçoit corepack et node du banc (yarn 4.18.0 en cache, COREPACK_ENABLE_NETWORK=0), et le cache donné n'est pas lu.

Chapitre npm par le vrai npm (cadrage-npm-binaire.md, 07/12/2026) : les package-locks sont téléchargés par npm (node du banc en tête du
PATH), le cache donné n'est pas lu pour eux ; deps/npm, deps/npm-url et deps/git restent comparés à l'oracle.

Chapitre pnpm par le vrai pnpm (cadrage-pnpm-binaire.md, 10/12/2026) : pnpm-ni et pnpm-defu ne sont plus comparés à l'oracle mais
au verrou (la fermeture est le magasin de pnpm, deps/pnpm/store) : code 0, aucun refus, rien hors du magasin, clés de
v11/index.db (lues par le sqlite3 de Python, immutable=1) égales aux integrity du verrou, sha512 de chaque fichier de v11/files égal
à son nom (suffixe -exec admis), closure.json égal au disque ; bom.json face à l'oracle hors ajouts, une fois retirés les SHA-256
des composants npm de l'oracle (perte acceptée, « Accepter, nommé »), le nombre retiré étant affiché. pnpm vient du PATH.

Usage : python3 -I diff_fermetures.py <binaire closure> <dossier de travail> <journal> [famille ou cas …]
"""
import hashlib
import json
import os
import pathlib
import re
import shutil
import sqlite3
import subprocess
import sys
import time
import urllib.parse

ICI = pathlib.Path(__file__).resolve().parent
CP = pathlib.Path.home() / ".cache/supply-chain-poc/outils/corepack"  # corepack du banc (yarn 4.18.0 en cache)
NODE = pathlib.Path.home() / ".local/share/mise/installs/node/22.22.0/bin"
MVN = pathlib.Path.home() / ".local/share/mise/installs/aqua-apache-maven/3.10.2/apache-maven-3.10.2/bin"  # Maven par le vrai mvn
JAVA_HOME = pathlib.Path("/home/linuxbrew/.linuxbrew/Cellar/openjdk/27.0.1.1/libexec")
GREFFON = pathlib.Path.home() / ".cache/supply-chain-argo-l3/remplacant-go/maven-greffon/depot"
sys.path.insert(0, str(ICI))
import traduction  # noqa: E402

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
        o = {"cache": c / "nous", "complement": c / "complement.json"}
        if nom.startswith("go-"):
            o["reference"] = c / "hermeto/deps/gomod/pkg/mod/cache/download"
        if nom == "yarn-traefik":
            o["reference_yarn"] = c / "hermeto/deps/yarn/cache"
        if nom.startswith("pnpm-"):
            o["reference_pnpm"] = c / "src/pnpm-lock.yaml"
        r.append(("reel", nom, c / "src", [{"path": ".", **x} for x in p], o))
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
        o = {"cache": "oracle"}
        if scenario == "yarn_classic_e2e":
            # yarn 1 par le vrai yarn (cadrage-yarn1-binaire.md) : une entrée à sha1 seul sans complément fait refuser tout le
            # paquet avant yarn ; le complément relu de l'URL camelcase, donné aux deux côtés, garde la comparaison
            o["complement"] = ICI / "yarn1-complement.json"
        if scenario == "maven_e2e":
            # Maven par le vrai mvn (cadrage-maven-binaire.md) : tout ou rien par paquet ; sans complément, les .pom dérivés font
            # refuser tout le paquet avant mvn. Le complément relu de java-e2e (372 .pom), donné aux deux côtés, garde la comparaison
            o["complement"] = REEL / "img/java-e2e/complement.json"
        r.append(("corpus", scenario, hi / dossier / "scenarios" / scenario / "in", [{"type": genre}], o))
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
    for nom, fichiers, chemin in (("fermeture.json", "fichiers", "chemin"), ("closure.json", "files", "path")):
        fj = sortie / nom
        if fj.exists():
            for x in json.loads(fj.read_text())[fichiers]:
                if not x[chemin].startswith("git/"):
                    lier(x["url"], sortie / "deps" / x[chemin], d)
    return d


def bom_traduit(texte):
    """bom.json de l'oracle, traduit ; les listes que l'outil trie sur du texte sont retriées par la même règle (model.go :
    composants par bom-ref, propriétés par (nom, valeur), tête : deux premières fixes, puis « missing » par valeur, puis le reste)."""
    b = traduction.objet(json.loads(texte))
    cle = lambda p: (p["name"], p["value"])  # noqa: E731
    for c in b.get("components", []):
        if "properties" in c:
            c["properties"].sort(key=cle)
    b.get("components", []).sort(key=lambda c: c["bom-ref"])
    t = b.get("metadata", {}).get("properties")
    if t:
        m = sorted((p for p in t[2:] if p["name"] == "supply-chain:missing"), key=lambda p: p["value"])
        b["metadata"]["properties"] = t[:2] + m + sorted((p for p in t[2:] if p["name"] != "supply-chain:missing"), key=cle)
    return json.dumps(b, indent=1, ensure_ascii=False) + "\n"


def fermeture_traduite(a):
    """fermeture.json de l'oracle, traduit et réécrit comme l'outil l'écrit."""
    o = traduction.objet(json.loads(a.read_text()), traduction.CLES_FERMETURE)
    if "refused" in o:
        o["refused"].sort(key=lambda r: "{'purl': " + repr(r["purl"]) + ", 'reason': " + repr(r["reason"]) + "}")
    return json.dumps(o, indent=1, ensure_ascii=False) + "\n"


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
    anglais = {"--complement": "--supplement", "--reglage": "--settings", "--roues": "--wheels"}
    if o.get("complement") and o["complement"].exists():
        opt += ["--complement", str(o["complement"])]
    if o.get("reglage") and o["reglage"].exists():
        r = o["reglage"]
        if cote == "go":  # clés du réglage traduites, copie à côté de la sortie
            r = sortie.parent / (sortie.name + "-settings.json")
            r.write_text(json.dumps(traduction.reglage(json.loads(o["reglage"].read_text())), ensure_ascii=False))
        opt += ["--reglage", str(r)]
    if o.get("roues"):
        opt += ["--roues"]
    if cote == "oracle":
        cmd = [sys.executable, "-I", str(ICI / "oracle_cache.py"), str(cache), str(src), str(sortie), json.dumps(paquets)] + opt
    else:
        opt = [anglais.get(x, x) for x in opt]
        paquets = [{("tree" if k == "arbre" else k): ("git-submodules" if v == "sousmodules" else v) for k, v in x.items()} for x in paquets]
        cmd = [str(binaire), "fetch", str(src), str(sortie), json.dumps(paquets), "--cache", str(cache)] + opt
    env = None
    if cote == "go" and any(x.get("type") == "yarn" for x in paquets):
        # yarn 2+ par le vrai yarn (cadrage-yarn-registre.md) : corepack et node du banc, yarn 4.18.0 déjà dans son cache
        env = dict(os.environ, PATH=f"{CP}/bin:{NODE}:{os.environ.get('PATH', '/usr/bin:/bin')}", COREPACK_HOME=str(CP), COREPACK_ENABLE_NETWORK="0")
    elif cote == "go" and any(x.get("type") == "maven" for x in paquets):
        # Maven par le vrai mvn (cadrage-maven-binaire.md) : mvn 3.10.2 en tête du PATH, Java de JAVA_HOME, greffon épinglé
        env = dict(os.environ, PATH=f"{MVN}:{os.environ.get('PATH', '/usr/bin:/bin')}", JAVA_HOME=str(JAVA_HOME),
                   CLOSURE_MAVEN_PLUGINS=str(GREFFON))
    elif cote == "go" and any(x.get("type") == "npm" for x in paquets):
        # npm par le vrai npm (cadrage-npm-binaire.md) : le node du banc en tête du PATH (FindNode refuse la cale de mise)
        env = dict(os.environ, PATH=f"{NODE}:{os.environ.get('PATH', '/usr/bin:/bin')}")
    t = time.time()
    p = subprocess.run(cmd, capture_output=True, text=True, env=env)
    sortie_txt = (p.stdout.strip() or p.stderr.strip()).splitlines()
    return p.returncode, time.time() - t, sortie_txt[0][:200] if sortie_txt else ""


def face_a_hermeto(gc, ref, code):
    """gomod par le vrai go : la sortie de closure face à celle de Hermeto (noms et octets des .zip, .mod et .info)."""
    a, b = gc / "deps/gomod/pkg/mod/cache/download", pathlib.Path(ref)
    refus = len(json.loads((gc / "closure.json").read_text())["refused"]) if (gc / "closure.json").exists() else -1
    hors = [p for p in deps(gc) if not p.startswith("deps/gomod/pkg/mod/cache/download/")]
    ok, parts = code == 0 and refus == 0 and not hors, []
    for ext in ("zip", "mod", "info"):
        x = {p.relative_to(a).as_posix() for p in a.rglob("*." + ext)} if a.is_dir() else set()
        y = {p.relative_to(b).as_posix() for p in b.rglob("*." + ext) if not p.relative_to(b).as_posix().startswith("sumdb/")}
        eg = x == y and all((a / n).read_bytes() == (b / n).read_bytes() for n in x)
        ok &= eg
        parts.append(f".{ext} {len(x)} ({'mêmes noms et octets' if eg else f'ÉCART : Hermeto {len(y)}'})")
    return ok, (f"  référence Hermeto (go décide, voie médiane) : {', '.join(parts)} ; refus {refus} ; fichiers hors de gomod/ {len(hors)}"
                + ("" if ok else " ; ÉCART"))


def face_a_hermeto_yarn(gc, ref, code):
    """yarn 2+ par le vrai yarn : les zips de closure face à ceux de Hermeto (noms et octets), code 0, aucun refus, rien hors de yarn/."""
    a, b = gc / "deps/yarn/cache", pathlib.Path(ref)
    refus = len(json.loads((gc / "closure.json").read_text())["refused"]) if (gc / "closure.json").exists() else -1
    hors = [p for p in deps(gc) if not p.startswith("deps/yarn/cache/")]
    x = {p.name for p in a.glob("*.zip")} if a.is_dir() else set()
    y = {p.name for p in b.glob("*.zip")}
    eg = x == y and all((a / n).read_bytes() == (b / n).read_bytes() for n in x)
    ok = code == 0 and refus == 0 and not hors and eg
    return ok, (f"  référence Hermeto (yarn 2+ par le vrai yarn) : .zip {len(x)} ({'mêmes noms et octets' if eg else f'ÉCART : Hermeto {len(y)}'}) ; "
                f"refus {refus} ; fichiers hors de yarn/ {len(hors)}" + ("" if ok else " ; ÉCART"))


def face_au_verrou_pnpm(gc, oc, verrou, code):
    """pnpm par le vrai pnpm : le magasin de closure face au verrou ; bom.json face à l'oracle hors ajouts et hors SHA-256 npm."""
    refus = len(json.loads((gc / "closure.json").read_text())["refused"]) if (gc / "closure.json").exists() else -1
    d = deps(gc)
    hors = [p for p in d if not p.startswith("deps/pnpm/store/")]
    files = [p for p in d if p.startswith("deps/pnpm/store/v11/files/")]
    mal = 0
    for p in files:
        x = p.split("/")
        if hashlib.sha512((gc / p).read_bytes()).hexdigest() != x[-2] + x[-1].removesuffix("-exec"):
            mal += 1
    idx = gc / "deps/pnpm/store/v11/index.db"
    cles = set()
    if idx.exists():
        c = sqlite3.connect(f"file:{idx}?mode=ro&immutable=1", uri=True)
        cles = {k.split("\t")[0] for (k,) in c.execute("select key from package_index")}
        c.close()
    t = pathlib.Path(verrou).read_text().split("\npackages:\n", 1)[1].split("\nsnapshots:\n", 1)[0]
    integ = set(re.findall(r"integrity: (sha\d+-[A-Za-z0-9+/=]+)", t))
    listes = sorted("deps/" + x["path"] for x in json.loads((gc / "closure.json").read_text())["files"]) if (gc / "closure.json").exists() else []
    ok = code == 0 and refus == 0 and not hors and mal == 0 and cles == integ and listes == sorted(d) and idx.exists()
    r = [f"  référence : le verrou (pnpm par le vrai pnpm) : refus {refus} ; fichiers {len(d)} ({len(files)} sous v11/files, sha512 ≠ nom : {mal}) ; "
         f"hors du magasin {len(hors)} ; clés de l'index {len(cles)} = integrity du verrou ({len(integ)}) : {cles == integ} ; closure.json = disque : {listes == sorted(d)}"]
    if (oc / "bom.json").exists() and (gc / "bom.json").exists():
        sg, aj = sans_ajouts((gc / "bom.json").read_text())
        try:
            b = json.loads(bom_traduit((oc / "bom.json").read_text()))
            n = 0
            for comp in b.get("components", []):
                if comp.get("purl", "").startswith("pkg:npm/") and "hashes" in comp:
                    h = [x for x in comp["hashes"] if x.get("alg") != "SHA-256"]
                    n += len(comp["hashes"]) - len(h)
                    comp["hashes"] = h
            so = json.dumps(b, indent=1, ensure_ascii=False) + "\n"
        except traduction.Intraduisible as e:
            so, n = f"intraduisible : {e}", 0
        if sg != so:
            ok = False
            r.append(f"  ÉCART bom.json face à l'oracle (hors ajouts, {n} SHA-256 npm de l'oracle retirés)")
        else:
            r.append(f"  bom.json égal à l'oracle hors ajouts et hors SHA-256 des archives ({n} retirés, perte acceptée) ; ajouts : {aj}")
    return ok, "\n".join(r) + ("" if ok else " ; ÉCART")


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
        if o.get("reference_pnpm"):
            ok, ligne = face_au_verrou_pnpm(gc, oc, o["reference_pnpm"], rg[0])
            r.append(ligne)
            bilan.append((f"{famille}/{nom}", ok))
            lignes += r
            print("\n".join(r), flush=True)
            continue
        if o.get("reference") or o.get("reference_yarn"):
            ok, ligne = face_a_hermeto(gc, o["reference"], rg[0]) if o.get("reference") else face_a_hermeto_yarn(gc, o["reference_yarn"], rg[0])
            r.append(ligne)
            bilan.append((f"{famille}/{nom}", ok))
            lignes += r
            print("\n".join(r), flush=True)
            continue
        ok = ro[0] == rg[0]
        if not ok:
            r.append("  ÉCART code de sortie")
        do, dg = {traduction.chemin(k): v for k, v in deps(oc).items()}, deps(gc)
        if do != dg:
            ok = False
            r.append(f"  ÉCART deps/ : {len(do)} oracle, {len(dg)} go ; en moins {sorted(set(do) - set(dg))[:3]} ; en plus {sorted(set(dg) - set(do))[:3]} ; "
                     f"différents {[k for k in do if k in dg and do[k] != dg[k]][:3]}")
        else:
            r.append(f"  deps/ égaux : {len(do)} fichiers")
        a, b = oc / "fermeture.json", gc / "closure.json"
        try:
            ta = fermeture_traduite(a) if a.exists() else None
        except traduction.Intraduisible as e:
            ta = f"intraduisible : {e}"
        if a.exists() != b.exists() or a.exists() and ta != b.read_text():
            ok = False
            r.append(f"  ÉCART closure.json face à fermeture.json traduit{' (' + ta[:200] + ')' if ta and ta.startswith('intraduisible') else ''}")
        elif a.exists():
            r.append("  closure.json égal octet pour octet à fermeture.json traduit")
        if (oc / "bom.json").exists() and (gc / "bom.json").exists():
            sg, aj = sans_ajouts((gc / "bom.json").read_text())
            try:
                so = bom_traduit((oc / "bom.json").read_text())
            except traduction.Intraduisible as e:
                so = f"intraduisible : {e}"
            if sg != so:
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
