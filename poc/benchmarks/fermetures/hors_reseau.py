"""Construction hors réseau depuis notre fermeture, sources inchangées, puis fermeture altérée (une archive
valide au contenu changé ; refus attendu).

Chaque commande tourne dans unshare -rnmp, sans réseau (seule la boucle locale), avec HOME et caches vierges. Pour npm et pnpm, un
petit serveur de fichiers sur la boucle locale sert deps/npm : le verrou n'est pas réécrit. Les sources sont comparées avant et
après (fichiers suivis : verrous et manifestes) ; un écart est un échec.

Usage : hors_reseau.py [motif]
"""
import hashlib
import io
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tarfile
import urllib.parse
import zipfile

import reel as R

HOME = pathlib.Path.home()
NODE = HOME / ".local/share/mise/installs/node/22.22.0/bin"
PY = HOME / ".local/share/mise/installs/python/3.13.12/bin/python3"
TC = HOME / ".cache/supply-chain-poc/outils/gomodcache/golang.org"
ICI = pathlib.Path(__file__).resolve().parent
T = R.W / "hors-reseau"

SERVEUR = r"""
import http.server, json, os, sys, urllib.parse
racine, port = sys.argv[1], int(sys.argv[2])
carte = json.load(open(sys.argv[3])) if len(sys.argv) > 3 else None
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        c = urllib.parse.unquote(urllib.parse.urlsplit(self.path).path)
        if carte is not None:
            p = carte.get(c, "/absent")
            ok = os.path.isfile(p)
        else:
            p = os.path.realpath(os.path.join(racine, c.lstrip("/")))
            ok = p.startswith(os.path.realpath(racine) + os.sep) and os.path.isfile(p)
        self.send_response(200 if ok else 404)
        b = open(p, "rb").read() if ok else b""
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)
    def log_message(self, *a):
        pass
http.server.ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
"""


ORIGINE = {}  # copie altérée de deps/ -> deps/ d'origine, dont fermeture.json donne la carte (aucun fermeture.json hors d'une vraie fermeture)


def carte_npm(deps, tmp):
    """Correction 15 : chemin d'adresse du registre -> archive de deps/, lu dans le fermeture.json de la fermeture (d'origine pour une copie
    altérée). Le serveur ne suppose plus que l'arborescence recopie les adresses du registre (à plat pour un package-lock, comme chez Hermeto)."""
    fs = json.loads((ORIGINE.get(deps, deps).parent / "fermeture.json").read_text())["fichiers"]
    c = {urllib.parse.unquote(urllib.parse.urlsplit(f["url"]).path): str(deps / f["chemin"]) for f in fs if f["chemin"].startswith("npm/")}
    (tmp / "carte.json").write_text(json.dumps(c, sort_keys=True))
    return tmp / "carte.json"


def empreinte_sources(d):
    s = hashlib.sha256()
    for f in sorted(d.rglob("*")):
        rel = f.relative_to(d)
        if f.is_file() and not f.is_symlink() and not set(rel.parts) & {"node_modules", "target", "dist", ".git", "sortie"}:
            s.update(f"{rel} {hashlib.sha256(f.read_bytes()).hexdigest()}\n".encode())
    return s.hexdigest()


def lancer(src, script, env, delai=900):
    """Script shell dans src, sans réseau."""
    p = subprocess.run(["/usr/bin/unshare", "-rnmp", "--fork", "--mount-proc", "/bin/sh", "-euc", "/usr/sbin/ip link set lo up; " + script],
                       cwd=src, env={"LC_ALL": "C.UTF-8", "TERM": "dumb", **env}, capture_output=True, text=True, timeout=delai)
    return p.returncode, (p.stdout + p.stderr)


def npm(src, deps, tmp, outil):
    (tmp / "serveur.py").write_text(SERVEUR)
    commande = {"npm": "npm ci --ignore-scripts --no-audit --no-fund --replace-registry-host=always --registry=http://127.0.0.1:4873/",
                "pnpm": f"node {HOME}/.local/share/mise/installs/pnpm/11.0.9/pnpm install --frozen-lockfile --ignore-scripts --config.trustPolicy=off --config.minimumReleaseAge=0 --registry=http://127.0.0.1:4873/"}[outil]
    if outil == "pnpm":
        x = HOME / ".local/share/mise/installs/pnpm/11.0.9"
        commande = commande.replace(f"node {x}/pnpm", str(next(p for p in (x / "pnpm", x / "bin/pnpm") if p.exists())))
    return lancer(src, f"{PY} -I {tmp}/serveur.py {deps}/npm 4873 {carte_npm(deps, tmp)} & sleep 1; {commande}; find node_modules -name package.json | wc -l",
                  {"PATH": f"{NODE}:/usr/bin:/bin", "HOME": str(tmp / "maison"), "npm_config_cache": str(tmp / "cache"), "npm_config_update_notifier": "false",
                   "XDG_DATA_HOME": str(tmp / "data"), "XDG_CACHE_HOME": str(tmp / "xcache"), "XDG_STATE_HOME": str(tmp / "etat"), "npm_config_fetch_retries": "0",
                   "npm_config_manage_package_manager_versions": "false", "pnpm_config_pm_on_fail": "ignore", "pnpm_config_trust_policy": "off", "pnpm_config_minimum_release_age": "0", "npm_config_pm_on_fail": "ignore", "CI": "1"})


def yarn(src, deps, tmp, _):
    """yarn convertit lui-même les .tgz servis par la boucle locale et contrôle le checksum de yarn.lock : la preuve différée."""
    (tmp / "serveur.py").write_text(SERVEUR)
    return lancer(src, f"{PY} -I {tmp}/serveur.py {deps}/npm 4873 {carte_npm(deps, tmp)} & sleep 1; node {R.YARN} install --immutable --mode=skip-build; find node_modules -name package.json | wc -l",
                  {"PATH": f"{NODE}:/usr/bin:/bin", "HOME": str(tmp / "maison"), "YARN_NPM_REGISTRY_SERVER": "http://127.0.0.1:4873", "YARN_UNSAFE_HTTP_WHITELIST": "127.0.0.1",
                   "YARN_ENABLE_GLOBAL_CACHE": "false", "YARN_CACHE_FOLDER": str(tmp / "cache"), "YARN_GLOBAL_FOLDER": str(tmp / "global"), "YARN_INSTALL_STATE_PATH": str(tmp / "etat.gz"),
                   "YARN_ENABLE_TELEMETRY": "0", "YARN_HTTP_RETRY": "0", "YARN_COMPRESSION_LEVEL": "0"})


def go(src, deps, tmp, version):
    g = {"1.24.7": R.GO / "go"}.get(version) or TC / f"toolchain@v0.0.1-go{version}.linux-amd64/bin/go"
    return lancer(src, f"{g} version; {g} build -trimpath -buildvcs=false -o {tmp}/sortie/ ./... && sha256sum {tmp}/sortie/* | cut -c1-16",
                  {"PATH": "/usr/bin:/bin", "HOME": str(tmp / "maison"), "GOPATH": str(tmp / "gopath"), "GOMODCACHE": str(tmp / "mod"), "GOCACHE": str(tmp / "cache"),
                   "GOPROXY": f"file://{deps}/gomod/pkg/mod/cache/download", "GOSUMDB": "off", "GOTOOLCHAIN": "local", "GOFLAGS": "-mod=readonly", "CGO_ENABLED": "0"})


def cargo(src, deps, tmp, _):
    """Les .crate sont étendus en source « directory » de cargo, avec l'empreinte de chaque fichier."""
    v = tmp / "vendor"
    for c in sorted((deps / "cargo").glob("*.crate")):
        with tarfile.open(c) as t:
            t.extractall(v, filter="data")
        d = v / c.name.removesuffix(".crate")
        fs = {f.relative_to(d).as_posix(): hashlib.sha256(f.read_bytes()).hexdigest() for f in sorted(d.rglob("*")) if f.is_file()}
        (d / ".cargo-checksum.json").write_text(json.dumps({"files": fs, "package": hashlib.sha256(c.read_bytes()).hexdigest()}))
    (tmp / "cargo").mkdir(parents=True)
    (tmp / "cargo/config.toml").write_text(f'[source.crates-io]\nreplace-with = "fermeture"\n[source.fermeture]\ndirectory = "{v}"\n')
    return lancer(src, f"cargo build --locked --offline --target-dir {tmp}/target -j 4 && ls {tmp}/target/debug | head -3",
                  {"PATH": f"{R.CARGO}:/usr/bin:/bin", "HOME": str(tmp / "maison"), "CARGO_HOME": str(tmp / "cargo"), "CARGO_TERM_COLOR": "never"})


def pip(src, deps, tmp, _):
    return lancer(src, f"{PY} -m venv --without-pip {tmp}/v; {PY} -m pip --python {tmp}/v/bin/python install -q --no-index --find-links {deps}/pip --require-hashes --only-binary :all: --no-cache-dir "
                       f"-r requirements.txt && {PY} -m pip --python {tmp}/v/bin/python list | wc -l",
                  {"PATH": "/usr/bin:/bin", "HOME": str(tmp / "maison"), "PIP_DISABLE_PIP_VERSION_CHECK": "1", "TMPDIR": str(tmp)})


CAS = [("npm-setup-node", "", npm, "npm", "npm/*.tgz", "EINTEGRITY"), ("npm-cache", "", npm, "npm", "npm/*.tgz", "EINTEGRITY"),
       ("pnpm-ni", "", npm, "pnpm", "npm/*/-/*.tgz", "TARBALL_INTEGRITY|integrity"), ("pnpm-defu", "", npm, "pnpm", "npm/*/-/*.tgz", "TARBALL_INTEGRITY|integrity"),
       ("yarn-traefik", "webui", yarn, None, "npm/typescript/-/*.tgz", "YN0018"),
       ("go-oras", "", go, "1.27.3", "gomod/pkg/mod/cache/download/**/*.zip", "checksum mismatch"),
       ("go-yq", "", go, "1.27.3", "gomod/pkg/mod/cache/download/**/*.zip", "checksum mismatch"),
       ("cargo-ripgrep", "", cargo, None, "cargo/*.crate", "checksum"), ("cargo-fd", "", cargo, None, "cargo/*.crate", "checksum"),
       ("pip-sigstore", "install", pip, None, "pip/*-py3-none-any.whl", "hash")]


def modifier_valide(b, nom):
    """Archive valide, un fichier changé : le refus doit venir de l'empreinte, pas d'une archive cassée."""
    s = io.BytesIO()
    if nom.endswith((".zip", ".whl")):
        with zipfile.ZipFile(io.BytesIO(b)) as a, zipfile.ZipFile(s, "w", zipfile.ZIP_DEFLATED) as n:
            change = False
            for i in a.infolist():
                c = a.read(i)
                if not change and c and i.filename.endswith((".go", ".py", ".txt", ".md")):
                    c, change = c + b"\n", True
                n.writestr(i.filename, c)
    else:
        with tarfile.open(fileobj=io.BytesIO(b), mode="r:gz") as a, tarfile.open(fileobj=s, mode="w:gz") as n:
            change = False
            for m in a:
                c = a.extractfile(m).read() if m.isreg() else None
                if c and not change and m.name.endswith((".js", ".rs", ".md", ".mjs", ".ts", ".txt", "LICENSE")):
                    c, change = c + b"\n", True
                    m.size = len(c)
                n.addfile(m, io.BytesIO(c) if c is not None else None)
    assert change, nom
    return s.getvalue()


def alterer(deps, motif):
    """Copie par liens, une archive réécrite, valide, un fichier changé : la plus grosse, donc sûrement utile."""
    d = deps.parent.parent / "altere"
    if d.exists():
        shutil.rmtree(d)
    shutil.copytree(deps, d / "deps", copy_function=os.link)
    ORIGINE[d / "deps"] = deps  # carte du serveur npm : celle de la fermeture d'origine (correction 15)
    f = max((d / "deps").glob(motif), key=lambda p: p.stat().st_size)
    b = modifier_valide(f.read_bytes(), f.name)
    f.unlink()
    f.write_bytes(b)
    return d / "deps", f.name


if __name__ == "__main__":
    import re
    motif = sys.argv[1] if len(sys.argv) > 1 else ""
    n = {"construits": 0, "altérés refusés": 0, "KO": 0}
    for nom, sous, fct, arg, m, attendu in CAS:
        if motif not in nom:
            continue
        base = R.W / nom
        deps = base / "nous/deps"
        if not deps.is_dir():
            print(f"{nom}|sans fermeture")
            continue
        if fct is pip:
            # les roues ne sont pas dans la fermeture par défaut (archives source) : fermeture à part, avec roues
            import fermer as F
            if not (base / "nous-roues").exists():
                F.fermer(base / "src", base / "nous-roues", [{"type": "pip", "path": sous}], roues=True)
            deps = base / "nous-roues/deps"
        for genre in ("saine", "altérée"):
            t = T / f"{nom}-{genre}"
            if t.exists():
                subprocess.run(["chmod", "-R", "u+w", str(t)])
                shutil.rmtree(t)
            (t / "maison").mkdir(parents=True)
            (t / "sortie").mkdir()
            src = t / "src"
            shutil.copytree(base / "src", src, symlinks=True)
            avant = empreinte_sources(src)
            d, quoi = (deps, "") if genre == "saine" else alterer(deps, m)
            code, sortie = fct(src / sous, d, t, arg)
            meme = empreinte_sources(src) == avant
            fin = " / ".join(x.strip() for x in sortie.strip().splitlines()[-3:])[-220:]
            if genre == "saine":
                ok = code == 0 and meme
                n["construits"] += ok
                print(f"{'OK' if ok else 'KO'}|{nom}|saine|code {code}|sources {'inchangées' if meme else 'MODIFIÉES'}|{fin}")
            else:
                ok = code != 0 and re.search(attendu, sortie, re.I) is not None
                n["altérés refusés"] += ok
                l = next((x.strip() for x in sortie.splitlines() if re.search(attendu, x, re.I)), fin)
                print(f"{'OK' if ok else 'KO'}|{nom}|altérée ({quoi})|code {code}|{l[:200]}")
            n["KO"] += not ok
            sys.stdout.flush()
            subprocess.run(["chmod", "-R", "u+w", str(t)])
            shutil.rmtree(t)
    print("BILAN|" + json.dumps(n, ensure_ascii=False))
