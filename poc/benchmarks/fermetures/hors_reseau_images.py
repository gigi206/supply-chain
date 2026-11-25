"""Constructions hors réseau dans les images de conteneurs.py : PHP, Java, uv, yarn 1, pnpm 11.20.0, Ruby 4, meson. Verrou intact, puis
archive valide au contenu changé, choisie parmi celles que le passage sain a consommées.

Usage : hors_reseau_images.py <php|java|uv|yarn|pnpm|ruby|meson> [motif]
"""
import datetime
import hashlib
import io
import json
import os
import pathlib
import re
import shutil
import sys
import urllib.request
import zipfile

import conteneurs as K
import corpus
import fermer as F
import hors_reseau as H
import hors_reseau_git as G
import hors_reseau_ruby as RB
import reel as R
import verrous
from verrous import au_dela
from verrous import commun as X

T = R.W / "img"


def suivis(d):
    return {f.relative_to(d).as_posix(): hashlib.sha256(f.read_bytes()).hexdigest() for f in sorted(d.rglob("*")) if f.is_file() and not f.is_symlink()}


def inchanges(src, avant):
    """Les fichiers d'origine (verrous et manifestes compris) sont-ils tous intacts ? Les fichiers nouveaux ne comptent pas."""
    return all((src / c).is_file() and hashlib.sha256((src / c).read_bytes()).hexdigest() == h for c, h in avant.items())


def neuf(base, src0):
    t = base / "t"
    G.vider(t)
    (t / "maison").mkdir(parents=True)
    shutil.copytree(src0, t / "src", symlinks=True)
    return t, suivis(t / "src")


def dire(nom, genre, code, sortie, t, avant, plus="", motif=r"error|fail|mismatch|integrity|checksum|hash|not found|404|could not|ERR_"):
    tem = re.search(r"TEMOIN (.*)", sortie)
    l = [x.strip() for x in sortie.splitlines() if x.strip() and not x.startswith(("REJEU", "TEMOIN"))]
    err = [x for x in l if re.search(motif, x, re.I)] if code else l[-2:]
    print(f"{nom}|{genre}|{tem.group(1).strip() if tem else 'SANS TEMOIN'}|code {code}|sources {'inchangées' if inchanges(t / 'src', avant) else 'MODIFIÉES'}|{plus}|{' / '.join((err or l[-3:])[:4])[:420]}", flush=True)
    (t.parent / f"sortie-{re.sub('[^a-z0-9é]+', '-', genre.lower())}.txt").write_text(sortie)


def fermeture(base, es, hotes=(), complement=None):
    """Formats de la partie B : entrées lues, puis Fermeture, sans fermer.py en ligne de commande."""
    G.vider(base / "nous")
    (base / "nous").mkdir(parents=True)
    F.HOTES.update(hotes)
    f = F.Fermeture(base / "nous", complement or {}, False)
    faits = f.lancer(es)
    F.HOTES.difference_update(hotes)
    (base / "nous/fermeture.json").write_text(json.dumps({"fichiers": f.fichiers, "refus": f.refus}, indent=1))
    print(f"{base.name}|fermeture|{len(f.fichiers)} fichiers|{len(f.refus)} refus", [(x["purl"], x["raison"][:80]) for x in f.refus[:3]], flush=True)
    return faits


def fermer(base, src, paquets, roues=False, complement=None):
    if not (base / "nous/bom.json").exists():
        G.vider(base / "nous")
        f, faits, b = F.fermer(src, base / "nous", paquets, roues=roues, complement=complement)
        print(f"{base.name}|fermeture|{len(f.fichiers)} fichiers, {sum(x['taille'] for x in f.fichiers)} octets|{len(f.refus)} refus", [(x["purl"], x["raison"][:80]) for x in f.refus[:3]], flush=True)
    return json.loads((base / "nous/fermeture.json").read_text())["fichiers"]


def sources(nom, depot, commit):
    """Arbre complet du commit (git), pas l'archive de GitHub, qui perd les fichiers export-ignore du projet lui-même."""
    d = T / nom / "src"
    if not d.exists():
        d.mkdir(parents=True)
        G.git(d, "init", "-q")
        G.git(d, "fetch", "-q", "--depth", "1", f"https://github.com/{depot}", commit)
        G.git(d, "checkout", "-q", commit)
        shutil.rmtree(d / ".git")
    return d


OPTIONNEL = re.compile(r"linux|darwin|win32|binding")


def alterer(base, t, fs, cles, optionnel=False):
    """Copie par liens de la fermeture où la plus grosse archive réellement demandée (parmi cles) est changée. optionnel : prendre un paquet
    de plateforme (npm les déclare optionnels), sinon les écarter."""
    d = t / "alt"
    shutil.copytree(base / "nous/deps", d, copy_function=os.link)
    f = max((f for f in fs if f["url"].partition("#")[0] in cles and (not f["chemin"].startswith("npm") or bool(OPTIONNEL.search(f["chemin"])) == optionnel)), key=lambda f: f["taille"])
    p = d / f["chemin"]
    b = H.modifier_valide(p.read_bytes(), p.name)
    p.unlink()
    p.write_bytes(b)
    return d, p.name


# --- PHP ---

def php(motif):
    for nom, depot, commit, preuve in (("composer", "composer/composer", "c4899ab08f9e05c3a2d99843221704fcc71739b2", "php bin/composer --version"),
                                       ("phpunit", "sebastianbergmann/phpunit", "a816bd15cfdaae6df35524a89738ea25eb919fb0", "php ./phpunit --version")):
        if motif not in nom:
            continue
        base = T / ("php-" + nom)
        src0 = sources("php-" + nom, depot, commit)
        tous = [e for e in X.fusion(au_dela.LECTEURS["composer"](src0, ".", {})) if e["source"] in ("git", "url")]
        fermeture(base, tous)  # sans complément : un paquet sans source ni empreinte est refusé
        # complément au premier relevé pour les paquets livrés par une adresse seule (ni commit contrôlable ni empreinte)
        comp = {F.cle_complement(e): {"sha256": hashlib.sha256(F.get(e["url"])).hexdigest()} for e in tous if e["source"] == "url"}
        if comp:
            fermeture(base, tous, complement=comp)
        es = [e for e in tous if e["source"] == "git"]
        fs = {f["url"]: f for f in json.loads((base / "nous/fermeture.json").read_text())["fichiers"]}
        lock = json.loads((src0 / "composer.lock").read_text())
        paquets = lock["packages"] + (lock.get("packages-dev") or [])
        adr = {p["name"]: (p["dist"]["url"], p["source"]["reference"]) for p in paquets if "source" in p}
        seuls = {p["dist"]["url"]: fs[p["dist"]["url"]] for p in paquets if "source" not in p}
        ts = G.tars(base / "nous/deps")
        arbres = {}
        G.vider(base / "depots")
        ds = G.depots(src0, es, base / "depots", False)

        def zips(t, change=None):
            (t / "zips").mkdir()
            carte = {}
            for n, (u, com) in adr.items():
                f = t / "zips" / (com + ".zip")
                gros = max((c for c in ts[com] if c.endswith(".php")), key=lambda c: len(ts[com][c]), default=None)
                with zipfile.ZipFile(f, "w", zipfile.ZIP_DEFLATED) as z:
                    for c, x in sorted(ts[com].items()):
                        z.writestr(zipfile.ZipInfo(f"{n.replace('/', '-')}-{com[:7]}/{c}", (1980, 1, 1, 0, 0, 0)), x + (b"\n// altere\n" if n == change and c == gros else b""))
                carte[u] = f"/t/zips/{com}.zip"
            for k, (u, f) in enumerate(seuls.items()):
                shutil.copy(base / "nous/deps" / f["chemin"], t / f"zips/seul-{k}.zip")
                carte[u] = f"/t/zips/seul-{k}.zip"
            return carte

        def installes(src, forme):
            """Chaque fichier installé est-il celui du tar (dist) ou du commit (source) ?"""
            n = [0, 0, 0]
            for p, (u, com) in adr.items():
                d = src / "vendor" / p
                for c, x in ts[com].items():
                    f = d / c
                    n[0 if f.is_file() and f.read_bytes() == x else 1 if f.is_file() else 2] += 1
            return n

        env = {"HOME": "/t/maison", "COMPOSER_HOME": "/t/ch", "COMPOSER_CACHE_DIR": "/t/cc", "COMPOSER_ALLOW_SUPERUSER": "1", "COMPOSER_NO_AUDIT": "1", "COMPOSER_NO_INTERACTION": "1", "COMPOSER_PROCESS_TIMEOUT": "120"}
        gros = max(adr, key=lambda n: sum(len(x) for x in ts[adr[n][1]].values()))
        cmd = f"composer --version | head -1; composer install --no-scripts --no-plugins --no-progress --prefer-dist 2>&1 && {preuve}"
        for genre, change in (("dist par rejeu, saine", None), ("dist par rejeu, rien servi", 0), (f"dist par rejeu, zip changé ({gros})", gros)):
            t, avant = neuf(base, src0)
            carte = {u: "/absent" for u, _ in adr.values()} if change == 0 else zips(t, change)
            code, s = K.lancer("composer", t, cmd, env, carte=carte)
            n = installes(t / "src", "dist") if code == 0 else ""
            dire("php-" + nom, genre, code, s, t, avant, f"fichiers identiques, différents, absents : {n}")
        cmd = cmd.replace("--prefer-dist", "--prefer-source")
        G.vider(base / "depots-C")
        dc = G.depots(src0, es, base / "depots-C", True)
        print(f"php-{nom}|dépôts|B {sum(f.stat().st_size for f in (base / 'depots').rglob('*') if f.is_file())} octets, C {sum(f.stat().st_size for f in (base / 'depots-C').rglob('*') if f.is_file())} octets")
        for genre, d2, cache in (("source, dépôt superficiel", ds, "/t/cc"), ("source, dépôt superficiel, cache de composer coupé", ds, "/dev/null"), ("source, historique entier", dc, "/t/cc"),
                                 ("source, autre commit, cache coupé", None, "/dev/null"), ("source, autre commit, cache", None, "/t/cc")):
            t, avant = neuf(base, src0)
            env["COMPOSER_CACHE_DIR"] = cache
            if d2 is None:
                (t / "dep").mkdir()
                d2 = G.autre_commit({u: g for u, g in ds.items() if u == G.https(next(e for e in es if e["nom"] == gros)["depot"])}, [e for e in es if e["nom"] == gros], t / "dep")
                d2 = {**ds, **d2}
            G.reglage(t, {u: pathlib.Path("/" + g.relative_to(t).as_posix()) if t in g.parents else pathlib.Path("/depots-C" if "depots-C" in g.parts else "/depots") / g.name for u, g in d2.items()})
            x = (t / "gitconfig").read_text().replace('file:///dep/', 'file:///t/dep/')
            (t / "gitconfig").write_text(x)
            carte = {}
            (t / "zips").mkdir()
            for k, (u, f) in enumerate(seuls.items()):
                shutil.copy(base / "nous/deps" / f["chemin"], t / f"zips/seul-{k}.zip")
                carte[u] = f"/t/zips/seul-{k}.zip"
            code, s = K.lancer("composer", t, cmd, {**env, "GIT_CONFIG_GLOBAL": "/t/gitconfig", "GIT_CONFIG_NOSYSTEM": "1", "GIT_TERMINAL_PROMPT": "0"}, montages=[f"{base}/depots:/depots:ro", f"{base}/depots-C:/depots-C:ro"], carte=carte or None)
            n = installes(t / "src", "source") if code == 0 else ""
            dire("php-" + nom, genre, code, s, t, avant, f"fichiers identiques, différents, absents : {n}", r"fatal|not our ref|reference is not|unable to read|RuntimeException|shallow|scan for")
        G.vider(base / "t")


# --- Java ---

def poms(base, fs):
    """Le verrou de maven-lockfile n'a pas le .pom de chaque jar (Hermeto les télécharge sans empreinte). Complément au premier relevé :
    {adresse: sha256}, écrit à part ; les fichiers vont à côté des jars."""
    f = base / "poms.json"
    d = base / "poms"
    if not f.exists():
        import concurrent.futures
        a = {x["chemin"] for x in fs}
        voulus = {}
        for x in fs:
            if x["chemin"].endswith(".jar"):
                g = x["chemin"].split("/")
                nom = f"{g[-3]}-{g[-2]}.pom"
                rel = "/".join([*g[:-1], nom])
                if rel not in a:
                    voulus[rel] = x["url"].rsplit("/", 1)[0] + "/" + nom

        def un(i):
            try:
                return i[0], i[1], F.get(i[1])
            except Exception as e:
                return i[0], i[1], None
        r = {}
        with concurrent.futures.ThreadPoolExecutor(8) as pool:
            for rel, u, b in pool.map(un, sorted(voulus.items())):
                if b is not None:
                    (d / rel).parent.mkdir(parents=True, exist_ok=True)
                    (d / rel).write_bytes(b)
                    r[u] = {"chemin": rel, "sha256": hashlib.sha256(b).hexdigest()}
        f.write_text(json.dumps(r, indent=1, sort_keys=True))
        print(f"{base.name}|complément : {len(r)} .pom relevés sur {len(voulus)} voulus, aucun n'a d'empreinte dans le verrou", flush=True)
    return json.loads(f.read_text())


def java(motif):
    for nom, src, opts in (("e2e", ("maven", "maven_e2e"), "-Dmaven.test.skip=true"), ("maven-lockfile", ("chains-project/maven-lockfile", "7cac3db05cd8861984af463613976297d08ac240"), "-Dmaven.test.skip=true")):
        if motif not in nom:
            continue
        base = T / ("java-" + nom)
        src0 = R.sources("img/java-" + nom, *src) if "/" in src[0] else corpus.arbre(next(x for x in corpus.scenarios() if x[0] == src[0] and x[1] == src[1])[2], base / "src")
        fs = fermer(base, src0, [{"type": "maven"}])
        comp = poms(base, fs)
        env = {"HOME": "/t/maison", "MAVEN_CONFIG": "/t/maison/.m2", "MAVEN_OPTS": "-Duser.home=/t/maison"}
        mvn = f"mvn -v | head -1; mvn -o -B -ntp -Dmaven.repo.local=/t/m2 {opts} "
        sommes = ("-Daether.artifactResolver.postProcessor.trustedChecksums=true -Daether.artifactResolver.postProcessor.trustedChecksums.checksumAlgorithms=SHA-256 "
                  "-Daether.artifactResolver.postProcessor.trustedChecksums.failIfMissing=true -Daether.trustedChecksumsSource.summaryFile=true -Daether.trustedChecksumsSource.summaryFile.basedir=/t/sommes "
                  "-Daether.trustedChecksumsSource.summaryFile.originAware=false ")
        cible = None
        for genre in ("verrou seul", "saine", "sommes de confiance, saine", "jar changé, sans réglage", "jar changé, sommes de confiance", "pom changé, sans réglage", "pom changé, sommes de confiance"):
            t, avant = neuf(base, src0)
            shutil.copytree(base / "nous/deps/maven", t / "m2")
            if genre != "verrou seul":
                shutil.copytree(base / "poms/maven", t / "m2", dirs_exist_ok=True)
            (t / "sommes").mkdir()
            (t / "sommes/checksums.sha256").write_text("".join(f"{x['sha256']}  {x['chemin'].removeprefix('maven/')}\n" for x in [*fs, *comp.values()]))
            quoi = ""
            if genre.startswith("jar changé"):
                if not cible:
                    break
                with zipfile.ZipFile(t / "m2" / cible, "a") as z:
                    z.writestr("ALTERE.txt", "altere")
                quoi = f" ({pathlib.Path(cible).name})"
            elif genre.startswith("pom changé"):
                if not cible:
                    break
                q = t / "m2" / (cible.rsplit("/", 1)[0] + "/" + "-".join(cible.split("/")[-3:-1]) + ".pom")
                q.write_bytes(q.read_bytes() + b"\n<!-- altere -->\n")
                quoi = f" ({q.name})"
            code, s = K.lancer("maven", t, mvn + (sommes if "sommes" in genre else "") + "package", env)
            jars = sorted((t / "src").rglob("target/*.jar"), key=lambda p: -p.stat().st_size)
            plus = f"{len(jars)} jar, plus gros {jars[0].stat().st_size if jars else 0}"
            if genre == "saine" and code == 0:
                # jar consommé : présent à l'identique dans l'archive produite, sinon le plus gros jar lu par javac (-X non demandé)
                dedans = {}
                for j in jars:
                    with zipfile.ZipFile(j) as z:
                        dedans |= {pathlib.PurePosixPath(i.filename).name: hashlib.sha256(z.read(i)).hexdigest() for i in z.infolist() if i.filename.endswith(".jar")}
                c = [f for f in fs if dedans.get(pathlib.PurePosixPath(f["chemin"]).name) == f["sha256"]]
                cible = max(c, key=lambda f: f["taille"])["chemin"].removeprefix("maven/") if c else None
                plus += f", {len(c)} jars de la fermeture retrouvés dans l'archive"
                if not cible:
                    cible = JAR_JAVAC.get(nom)
            if genre.startswith("jar changé") and code == 0:
                h = hashlib.sha256((t / "m2" / cible).read_bytes()).hexdigest()
                plus += ", jar changé dans l'archive : " + str(any(hashlib.sha256(z.read(i)).hexdigest() == h for j in jars for z in [zipfile.ZipFile(j)] for i in z.infolist() if i.filename.endswith(".jar")))
            dire("java-" + nom, genre + quoi, code, s, t, avant, plus, r"ERROR|checksum|not found|Could not")
            if genre == "saine" and code:
                break
        G.vider(base / "t")


JAR_JAVAC = {}


# --- Python : uv ---

def uv(motif):
    for nom, depot, commit in (("docker", "astral-sh/uv-docker-example", "694c26ad90e4cee1d42f4575dc850a4ae056828b"), ("sigstore", "sigstore/sigstore-python", "cee376355556d4624da1e426598e174f305141a7")):
        if motif not in nom:
            continue
        base = T / ("uv-" + nom)
        src0 = R.sources("img/uv-" + nom, depot, commit)
        fs = fermer(base, src0, [{"type": "x-uv"}], roues=True)
        env = {"HOME": "/t/maison", "UV_CACHE_DIR": "/t/uvc", "UV_PYTHON_DOWNLOADS": "never", "UV_LINK_MODE": "copy", "UV_HTTP_RETRIES": "0", "UV_PROJECT_ENVIRONMENT": "/t/venv"}
        cles = set()
        for genre, cmd in (("--frozen --no-install-project", "--frozen --no-install-project"), ("--locked --no-install-project", "--locked --no-install-project"), ("--frozen complet", "--frozen"),
                           ("roue changée", "--frozen --no-install-project"), ("rien servi", "--frozen --no-install-project")):
            t, avant = neuf(base, src0)
            d, quoi = (base / "nous/deps", "") if genre != "roue changée" else alterer(base, t, fs, cles)
            carte = {f["url"].partition("#")[0]: "/absent" if genre == "rien servi" else "/deps/" + f["chemin"] for f in fs if f["chemin"].startswith("pip/")}
            code, s = K.lancer("uv", t, f"uv --version; uv sync {cmd} 2>&1 && ls /t/venv/lib/python3*/site-packages | grep -c dist-info", env, montages=[f"{d}:/deps:ro"], carte=carte)
            dem = K.demandes(s)
            if genre.startswith("--frozen --no"):
                cles = {f"https://{h}{c}" for k, h, c in dem if k == "200" and h != "None"}
            dire("uv-" + nom, genre + (f" ({quoi})" if quoi else ""), code, s, t, avant, f"rejeu : {sum(k == '200' and h != 'None' for k, h, _ in dem)} servies, {sorted({c for k, h, c in dem if k == '404'})[:4]} refusées", r"error|hash|expected|failed|not found|×|├|╰")
        G.vider(base / "t")


# --- yarn 1 et pnpm ---

def _npm(base, src0, fs, image, cmd, env, noms, attendu):
    cles = set()
    for genre in ("saine", "archive changée", "archive optionnelle changée", "rien servi"):
        t, avant = neuf(base, src0)
        d, quoi = (base / "nous/deps", "") if "changée" not in genre else alterer(base, t, fs, cles, "optionnelle" in genre)
        carte = {f["url"].partition("#")[0]: "/absent" if genre == "rien servi" else "/deps/" + f["chemin"] for f in fs if f["chemin"].startswith(("npm/", "npm-url/"))}
        code, s = K.lancer(image, t, cmd + " && find node_modules -name package.json | wc -l", env, montages=[f"{d}:/deps:ro"], carte=carte)
        dem = K.demandes(s)
        if genre == "saine":
            cles = {f"https://{h}{c}" for k, h, c in dem if k == "200" and h != "None"}
        pose = ""
        if quoi:
            import tarfile
            with tarfile.open(next(x for x in d.rglob(quoi) if x.stat().st_nlink == 1)) as a:
                neufs = {hashlib.sha256(a.extractfile(m).read()).hexdigest() for m in a if m.isreg() and m.size}
            with tarfile.open(next(x for x in (base / "nous/deps").rglob(quoi) if not (x.stat().st_ino == 0))) as a:
                neufs -= {hashlib.sha256(a.extractfile(m).read()).hexdigest() for m in a if m.isreg() and m.size}
            pose = f"fichier altéré installé : {any(hashlib.sha256(x.read_bytes()).hexdigest() in neufs for x in (t / 'src/node_modules').rglob('*') if x.is_file() and not x.is_symlink())}, "
        dire(noms, genre + (f" ({quoi})" if quoi else ""), code, s, t, avant, pose + f"rejeu : {sum(k == '200' and h != 'None' for k, h, _ in dem)} servies, {len({c for k, h, c in dem if k == '404'})} refusées {sorted({c for k, h, c in dem if k == '404'})[:3]}", attendu)
        if genre == "saine" and code:
            return False
    return True


def yarn(motif):
    for nom, depot, commit in (("loader-utils", "webpack/loader-utils", "06fcc0aac9928779d5e2e0fdc58dddd5d4c49ea3"), ("webpack", "webpack/webpack", "9f41e754710a005b5416628ba64c65be55b4dfa3")):
        if motif not in nom:
            continue
        base = T / ("yarn1-" + nom)
        src0 = R.sources("img/yarn1-" + nom, depot, commit)
        fs = fermer(base, src0, [{"type": "yarn"}])
        _npm(base, src0, fs, "node", "yarn -v; yarn install --frozen-lockfile --ignore-scripts --non-interactive --no-progress 2>&1",
             {"HOME": "/t/maison", "YARN_CACHE_FOLDER": "/t/yc", "COREPACK_ENABLE_NETWORK": "0", "YARN_NETWORK_TIMEOUT": "20000"}, "yarn1-" + nom, r"error|integrity|failed")
        G.vider(base / "t")


def pnpm(motif):
    base = T / "pnpm-ni"
    src0 = R.sources("img/pnpm-ni", "antfu/ni", "40124c2053a6d9c5cf1543803ae774b033bb099a")
    fs = fermer(base, src0, [{"type": "pnpm"}])
    env = {"HOME": "/t/maison", "XDG_DATA_HOME": "/t/data", "XDG_CACHE_HOME": "/t/xcache", "XDG_STATE_HOME": "/t/etat", "CI": "1", "npm_config_fetch_retries": "0", "pnpm_config_fetch_retries": "0"}
    for genre, o in [x for x in (("sans surcharge", ""), ("trustPolicy=off", "--config.trustPolicy=off"), ("minimumReleaseAge=0", "--config.minimumReleaseAge=0"), ("les deux", "--config.trustPolicy=off --config.minimumReleaseAge=0"), ("trustLockfile=true", "--config.trustLockfile=true")) if motif in x[0]]:
        ok = _npm(base, src0, fs, "pnpm", f"pnpm -v; pnpm install --frozen-lockfile --ignore-scripts {o} 2>&1", env, "pnpm-ni " + genre, r"ERR_PNPM|error|integrity|404")
        if ok:
            break
    G.vider(base / "t")


# --- Ruby 4 ---

def ruby(motif):
    for nom, depot, commit in (("propshaft", "rails/propshaft", "d5083ece1220dde351908c21970d43087abed2f6"), ("arturo", "zendesk/arturo", "099f6e83e25ca958cfd15f4936d63a8da6cfb411")):
        if motif not in nom:
            continue
        base = T / ("ruby-" + nom)
        src0 = R.sources("img/ruby-" + nom, depot, commit)
        fermer(base, src0, [{"type": "bundler"}])
        env = {"HOME": "/t/maison", "TAR_OPTIONS": "--no-same-owner", "BUNDLE_APP_CONFIG": "/t/config", "BUNDLE_CACHE_PATH": "/deps/gem", "BUNDLE_FROZEN": "true", "BUNDLE_PATH": "/t/gems", "BUNDLE_USER_HOME": "/t/uh", "GEM_SPEC_CACHE": "/t/specs", "BUNDLE_JOBS": "6",
               "BUNDLE_ALLOW_OFFLINE_INSTALL": "true", "BUNDLE_RETRY": "0", "BUNDLE_SILENCE_ROOT_WARNING": "true"}
        noms = None
        for genre, plus in (("sans réglage de version", {}), ("BUNDLE_VERSION=system", {"BUNDLE_VERSION": "system"}), ("gem altéré", {"BUNDLE_VERSION": "system"}), ("gem altéré, contrôle coupé (témoin)", {"BUNDLE_VERSION": "system", "BUNDLE_DISABLE_CHECKSUM_VALIDATION": "true"})):
            t, avant = neuf(base, src0)
            d, quoi = base / "nous/deps", ""
            if genre.startswith("gem altéré"):
                d = t / "alt"
                shutil.copytree(base / "nous/deps", d, copy_function=os.link)
                g = max((f for f in (d / "gem").glob("*.gem") if re.fullmatch(r".*-[0-9][0-9.]*\.gem", f.name) and f.name.removesuffix(".gem") in noms), key=lambda f: f.stat().st_size)
                b = RB.modifier_gem(g.read_bytes())
                g.unlink()
                g.write_bytes(b)
                quoi = f" ({g.name})"
            code, s = K.lancer("ruby", t, "ruby -v; bundle -v; bundle install 2>&1 && bundle check", {**env, **plus}, montages=[f"{d}:/deps:ro"])
            specs = {f.stem for f in (t / "gems").rglob("specifications/*.gemspec")}
            if genre == "BUNDLE_VERSION=system":
                noms = specs
            alt = sum(1 for f in (t / "gems").rglob("*.rb") if b"# altere" in f.read_bytes()) if quoi else ""
            dire("ruby-" + nom, genre + quoi, code, s, t, avant, f"{len(specs)} gems installés{f', fichiers altérés installés {alt}' if quoi else ''}", r"error|mismatch|could not|failed|network|version")
            if genre == "BUNDLE_VERSION=system" and code:
                break
        G.vider(base / "t")


# --- meson ---

OUTILS = {"meson": None, "ninja": None}


def outils():
    """meson et ninja : roues de PyPI, version et empreinte relevées puis contrôlées ; étendues hors du système, montées en lecture seule."""
    d = T / "outils"
    r = {}
    for n, filtre in (("meson", "py3-none-any"), ("ninja", "manylinux")):
        j = json.loads(urllib.request.urlopen(f"https://pypi.org/pypi/{n}/json", timeout=60).read())
        u = next(x for x in j["urls"] if x["packagetype"] == "bdist_wheel" and filtre in x["filename"] and ("x86_64" in x["filename"] or n == "meson"))
        p = d / u["filename"]
        if not p.exists():
            d.mkdir(parents=True, exist_ok=True)
            p.write_bytes(urllib.request.urlopen(u["url"], timeout=120).read())
        h = hashlib.sha256(p.read_bytes()).hexdigest()
        if h != u["digests"]["sha256"]:
            raise SystemExit(f"{p.name} : empreinte fausse")
        with zipfile.ZipFile(p) as z:
            z.extractall(d / n)
        r[n] = f"{u['filename']} sha256:{h[:16]}…"
    b = next(x for x in (d / "ninja").rglob("ninja") if x.is_file())
    b.chmod(0o755)
    return d, b.relative_to(d).as_posix(), r


def meson(motif):
    d, ninja, v = outils()
    print("outils|", v)
    for nom, depot, commit, opts in (("sqlitecpp", "SRombauts/SQLiteCpp", "7302cd30b853e2d3d4f2ae1456b01180d068681e", "-DSQLITECPP_BUILD_TESTS=true"), ("cli11", "CLIUtils/CLI11", "e0081476ab5ce61a4efc2d8e7f3196a9cb3f137f", "-Dtests=enabled")):
        if motif not in nom:
            continue
        base = T / ("meson-" + nom)
        src0 = R.sources("img/meson-" + nom, depot, commit)
        es = [e for e in X.fusion(au_dela.LECTEURS["meson"](src0, ".", {}))]
        print("meson-" + nom, "|", [(e["nom"], e["source"], (e["url"] or e.get("depot") or "").split("/")[2] if (e["url"] or e.get("depot")) else None, sorted(e["hashes"])) for e in es])
        fermeture(base, es, {"wrapdb.mesonbuild.com", "sqlite.org", "www.sqlite.org"})
        fs = json.loads((base / "nous/fermeture.json").read_text())["fichiers"]
        env = {"HOME": "/t/maison", "PYTHONPATH": "/outils/meson", "NINJA": "/outils/" + ninja, "PYTHONDONTWRITEBYTECODE": "1", "MESON_PACKAGE_CACHE_DIR": "/deps/fichiers"}
        m = "python3 -m mesonbuild.mesonmain"
        for genre in ("saine", "rien déposé", "archive changée"):
            t, avant = neuf(base, src0)
            x, quoi = base / "nous/deps", ""
            if genre == "archive changée":
                x = t / "alt"
                shutil.copytree(base / "nous/deps", x, copy_function=os.link)
                a = max((f for f in fs if f["chemin"].endswith((".zip", ".tar.gz", ".tgz", ".tar.xz"))), key=lambda f: f["taille"])
                p = x / a["chemin"]
                b = changer(p.read_bytes(), p.name)
                p.unlink()
                p.write_bytes(b)
                quoi = f" ({p.name})"
            elif genre == "rien déposé":
                x = t / "vide"
                (x / "fichiers").mkdir(parents=True)
            code, s = K.lancer("node", t, f"{m} --version; {m} setup /t/build /src --wrap-mode=forcefallback {opts} 2>&1 && $NINJA -C /t/build 2>&1 | tail -3", env, montages=[f"{x}:/deps:ro", f"{d}:/outils:ro"])
            dire("meson-" + nom, genre + quoi, code, s, t, avant, "", r"ERROR|hash|mismatch|Incorrect|failed|download")
            if genre == "saine" and code:
                break
        G.vider(base / "t")


def changer(b, nom):
    import tarfile
    s = io.BytesIO()
    if nom.endswith(".zip"):
        with zipfile.ZipFile(io.BytesIO(b)) as a, zipfile.ZipFile(s, "w", zipfile.ZIP_DEFLATED) as n:
            g = max((i for i in a.infolist() if i.filename.endswith((".c", ".cc", ".cpp", ".h", ".hpp"))), key=lambda i: i.file_size)
            for i in a.infolist():
                n.writestr(i, a.read(i) + (b"\n/* altere */\n" if i is g else b""))
    else:
        mode = "xz" if nom.endswith("xz") else "gz"
        with tarfile.open(fileobj=io.BytesIO(b), mode="r:" + mode) as a, tarfile.open(fileobj=s, mode="w:" + mode) as n:
            ms = a.getmembers()
            g = max((m for m in ms if m.isreg() and m.name.endswith((".c", ".cc", ".cpp", ".h", ".hpp"))), key=lambda m: m.size)
            for m in ms:
                x = a.extractfile(m).read() if m.isreg() else None
                if m is g:
                    x += b"\n/* altere */\n"
                    m.size = len(x)
                n.addfile(m, io.BytesIO(x) if x is not None else None)
    return s.getvalue()


if __name__ == "__main__":
    print(datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
    {"php": php, "java": java, "uv": uv, "yarn": yarn, "pnpm": pnpm, "ruby": ruby, "meson": meson}[sys.argv[1]](sys.argv[2] if len(sys.argv) > 2 else "")
