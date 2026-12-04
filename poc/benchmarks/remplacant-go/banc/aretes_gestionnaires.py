"""Arêtes du SBOM de l'outil (bom.json, CycloneDX) face au graphe que donne le gestionnaire lui-même, hors réseau, au banc seulement :
  npm     : npm ls --all --package-lock-only --json (npm de mise) ;
  cargo   : cargo metadata --locked --all-features (cargo 1.99.1), sans réseau, sur le vendor et les dépôts git de « closure env » ;
  gomod   : go mod graph, ramené aux versions retenues par go list -m all (go 1.27.3 du cache de modules), GOPROXY = la fermeture ;
  bundler : Bundler::LockfileParser de Ruby (bundler de l'hôte), dépendances de chaque spec ramenées aux specs du verrou.
Arêtes comparées comme paires « nom@version -> nom@version », hors racine du SBOM. Un écart est rapporté tel quel (prédictions A1-A3).

Usage : python3 -I aretes_gestionnaires.py <dossier des sorties de diff_fermetures (go-<famille>-<cas>)> <dossier de travail> <journal>
"""
import json
import os
import pathlib
import shutil
import subprocess
import sys
import urllib.parse

ICI = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(ICI))
import diff_fermetures as D  # noqa: E402

sorties, travail, journal = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
travail.mkdir(parents=True, exist_ok=True)
CLOSURE = pathlib.Path(os.path.expanduser("~/.cache/supply-chain-argo-l3/remplacant-go/bin/closure-c"))
MISE = pathlib.Path.home() / ".local/share/mise/installs"
NPM = MISE / "node/22.22.0/bin/npm"
# go mod graph exige la version de go du go.mod (oras : 1.26.7) : chaîne déjà dans le cache de modules, vérifiée par go à son tirage
GO = pathlib.Path(os.environ.get("GO_BANC", pathlib.Path.home() / "go/pkg/mod/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64/bin/go"))
CARGO = pathlib.Path.home() / ".rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin/cargo"


def noeud(purl):
    """pkg:<type>/<espace>/<nom>@<version>?… -> (type, « espace/nom@version »)."""
    p = purl.split("?")[0][4:]
    t, reste = p.split("/", 1)
    if "@" not in reste:  # module principal (sans version)
        return t, urllib.parse.unquote(reste) + "@"
    nom, _, version = reste.rpartition("@")
    return t, urllib.parse.unquote(nom) + "@" + urllib.parse.unquote(version)


def composants(sortie, genre):
    """Nœuds « nom@version » du SBOM de l'outil pour un type, module principal compris."""
    b = json.loads((sortie / "bom.json").read_text())
    r = {noeud(c["purl"])[1] for c in b["components"] if c.get("purl", "").startswith(f"pkg:{genre}/")}
    for d in b.get("dependencies", []):
        if d["ref"].startswith(f"pkg:{genre}/"):
            r.add(noeud(d["ref"])[1])
    return r


def aretes_outil(sortie, genre):
    b = json.loads((sortie / "bom.json").read_text())
    r = set()
    for d in b.get("dependencies", []):
        if d["ref"] == "root" or not d["ref"].startswith("pkg:"):
            continue
        t, de = noeud(d["ref"])
        for x in d.get("dependsOn", []):
            if x.startswith("pkg:") and noeud(x)[0] == genre == t:
                r.add((de, noeud(x)[1]))
    return r


def npm(src):
    p = subprocess.run([str(NPM), "ls", "--all", "--package-lock-only", "--json"], cwd=src, capture_output=True, text=True,
                       env={**os.environ, "PATH": f"{NPM.parent}:/usr/bin:/bin", "npm_config_update_notifier": "false"})
    arbre, r = json.loads(p.stdout), set()

    def vrai_nom(c, x):
        """Un alias (« string-width-cjs »: « npm:string-width@4.2.3 ») est nommé par npm ls d'après la clé ; le paquet est celui de
        l'adresse resolved (…/<nom>/-/<fichier>.tgz). L'outil nomme le paquet, pas l'alias."""
        u = urllib.parse.urlsplit(x.get("resolved") or "")
        if u.scheme == "https" and "/-/" in u.path:
            return urllib.parse.unquote(u.path.split("/-/")[0].lstrip("/"))
        return c

    def parcourir(n, nom):
        for c, x in (n.get("dependencies") or {}).items():
            if x.get("version"):
                cible = f"{vrai_nom(c, x)}@{x['version']}"
                if nom:
                    r.add((nom, cible))
                parcourir(x, cible)
    parcourir(arbre, f"{arbre.get('name')}@{arbre.get('version')}" if arbre.get("version") else None)
    return r


def env_de(sortie, dossier):
    """Variables de « closure env » pour la fermeture, écrites dans un dossier de travail neuf."""
    if dossier.exists():
        subprocess.run(["chmod", "-R", "u+w", str(dossier)])
        shutil.rmtree(dossier)
    p = subprocess.run([str(CLOSURE), "env", str(sortie), str(dossier), "--format", "json"], check=True, capture_output=True, text=True)
    return json.loads(p.stdout)["variables"]


def cargo(src, sortie):
    v = env_de(sortie, travail / "env-cargo")
    # --all-features : Cargo.lock porte les arêtes de toutes les fonctionnalités ; sans elle, cargo ne montre que celles par défaut
    # sans réseau (unshare -rn) : registre = vendor de closure env, dépôts git = ceux de la fermeture (git, insteadOf)
    p = subprocess.run(["unshare", "-rn", str(CARGO), "metadata", "--locked", "--all-features", "--format-version", "1"], cwd=src,
                       capture_output=True, text=True, env={**os.environ, **v, "PATH": f"{CARGO.parent}:/usr/bin:/bin"})
    if p.returncode:
        return None, p.stderr.strip()[-300:]
    m = json.loads(p.stdout)
    ids = {x["id"]: f"{x['name']}@{x['version']}" for x in m["packages"]}
    return {(ids[n["id"]], ids[d["pkg"]]) for n in m["resolve"]["nodes"] for d in n["deps"]}, ""


def semver(v):
    """Clé d'ordre semver de Go (golang.org/x/mod/semver) : v1.2.3 < v1.2.3-pre ; +build ignoré."""
    v = v.split("+")[0].lstrip("v")
    noyau, _, pre = v.partition("-")
    n = [int(x) for x in (noyau.split(".") + ["0", "0"])[:3]]
    if not pre:
        return (n, 1, [])
    return (n, 0, [(0, int(x), "") if x.isdigit() else (1, 0, x) for x in pre.split(".")])


def gomod(src, sortie):
    """go mod graph seul (go list -m all exigerait les .info, que la fermeture ne porte pas : go build n'en a pas besoin) ;
    sélection MVS refaite ici : pour chaque module atteint depuis le module principal, la plus haute version du graphe."""
    v = env_de(sortie, travail / "env-go")
    e = {**os.environ, **v, "PATH": f"{GO.parent}:/usr/bin:/bin"}
    g = subprocess.run([str(GO), "mod", "graph"], cwd=src, capture_output=True, text=True, env=e)
    if g.returncode:
        return None, g.stderr.strip()[-300:]
    succ, principal = {}, None
    for x in g.stdout.splitlines():
        a, b = x.split()
        if "@" not in a:
            principal = a
        succ.setdefault(a, []).append(b)
    vu, pile = set(), [principal]
    while pile:
        for b in succ.get(pile.pop(), []):
            if b not in vu:
                vu.add(b)
                pile.append(b)
    choisi = {}
    for n in vu:
        m, ver = n.split("@")
        if m in ("go", "toolchain"):
            continue
        if m not in choisi or semver(ver) > semver(choisi[m]):
            choisi[m] = ver
    r = set()
    for a, bs in succ.items():
        if "@" in a:
            ma, va = a.split("@")
            if choisi.get(ma) != va:
                continue
        else:
            a = a + "@"
        for b in bs:
            mb = b.split("@")[0]
            if mb not in ("go", "toolchain"):  # version du langage, pas un module
                r.add((a, f"{mb}@{choisi[mb]}"))
    return r, ""


def bundler(src):
    code = ('require "bundler"; p = Bundler::LockfileParser.new(File.read("Gemfile.lock")); v = {}; '
            'p.specs.each { |s| v[s.name] = s.version.to_s }; '
            'p.specs.each { |s| s.dependencies.each { |d| puts "#{s.name}@#{s.version} #{d.name}@#{v[d.name]}" if v[d.name] } }')
    p = subprocess.run(["ruby", "-e", code], cwd=src, capture_output=True, text=True)
    if p.returncode:
        return None, p.stderr.strip()[-300:]
    return {tuple(x.split()) for x in p.stdout.splitlines()}, ""


lignes = []
for famille, nom, src, paquets, o in D.cas():
    sortie = sorties / f"go-{famille}-{nom}"
    if not (sortie / "bom.json").exists():
        continue
    for pq in paquets:
        t = pq.get("type")
        rep = src / pq.get("path", ".")
        if t == "npm":
            ref, err, outil = npm(rep), "", aretes_outil(sortie, "npm")
        elif t == "cargo":
            (ref, err), outil = cargo(rep, sortie), aretes_outil(sortie, "cargo")
        elif t == "gomod":
            (ref, err), outil = gomod(rep, sortie), aretes_outil(sortie, "golang")
            if ref is not None:  # seuls les modules dont le code est dans la fermeture sont des composants (les autres : go.mod seul)
                c = composants(sortie, "golang")
                ref = {(a, b) for a, b in ref if a in c and b in c}
        elif t == "bundler":
            (ref, err), outil = bundler(rep), aretes_outil(sortie, "gem")
        else:
            continue
        if ref is None:
            lignes.append(f"{famille}/{nom} {t} : référence en échec ({err})")
            continue
        commun, seul_ref, seul_outil = ref & outil, ref - outil, outil - ref
        lignes.append(f"{famille}/{nom} {t} : référence {len(ref)}, outil {len(outil)}, communes {len(commun)} ; "
                      f"référence seule {len(seul_ref)} {sorted(seul_ref)[:3]} ; outil seul {len(seul_outil)} {sorted(seul_outil)[:3]}")
        print(lignes[-1], flush=True)
journal.write_text("\n".join(lignes) + "\n")
