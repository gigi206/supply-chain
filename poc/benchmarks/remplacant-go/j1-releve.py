"""J1 du remplaçant de Hermeto : relevé à sec du corpus de Hermeto 0.64.0 et de ses backends, pour P2 à P8 et P16 à P25.

Lecture seule : aucun fichier du corpus n'est exécuté ni modifié, aucun gestionnaire de paquets n'est lancé, aucun réseau.
L'archive est contrôlée par corpus.py (sha256) avant toute lecture. Les verrous sont ceux des scénarios d'intégration
(src/tests/integration/*/scenarios/**, sans out/). Le YAML passe par yaml_strict.py du dépôt, le TOML par tomllib.

Usage : python3 -I j1-releve.py [racine]   (défaut : ~/.cache/supply-chain-argo-l3/hermeto)
"""
import collections
import json
import pathlib
import re
import sys
import tomllib

ICI = pathlib.Path(__file__).resolve().parent
sys.path[:0] = [str(ICI.parent / "fermetures"), str(ICI.parent / "fermetures" / "verrous")]
import corpus  # noqa: E402  (notre code : contrôle de l'archive)
import yaml_strict  # noqa: E402  (notre code)

RACINE = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else corpus.RACINE
SCEN = RACINE / "src/tests/integration"
HERMETO = RACINE / "src/hermeto/core/package_managers"


def verrous(nom):
    r = []
    for f in sorted(SCEN.glob(f"*/scenarios/**/{nom}")):
        if "out" in f.relative_to(SCEN).parts or "node_modules" in f.parts:
            continue
        r.append(f)
    return r


def court(f):
    return str(f.relative_to(SCEN))


def titre(t):
    print(f"\n## {t}")


# ---------- npm ----------
def npm():
    titre("npm : package-lock.json et npm-shrinkwrap.json (P2, P3, P5, P17)")
    tot = collections.Counter()
    for f in verrous("package-lock.json") + verrous("npm-shrinkwrap.json"):
        d = json.loads(f.read_text())
        v = d.get("lockfileVersion")
        p = d.get("packages")
        if p is None:
            print(f"{court(f)} : lockfileVersion {v}, sans 'packages' : hors de P2, P3, P5, P17")
            tot["sans packages"] += 1
            continue
        c = collections.Counter()
        for k, e in p.items():
            if k == "" or e.get("link"):
                c["racine ou lien"] += 1
                continue
            res = e.get("resolved")
            if res is None:
                genre = "sans resolved"
            elif res.startswith("https://registry.npmjs.org/"):
                genre = "registre npmjs"
            elif res.startswith(("git+", "git://", "github:")) or "codeload.github.com" in res:
                genre = "git"
            elif res.startswith("file:"):
                genre = "file"
            elif res.startswith("https://"):
                genre = "autre https"
            else:
                genre = "autre"
            integ = e.get("integrity")
            algo = integ.split("-", 1)[0] if integ else "aucune"
            c[f"{genre} / integrity {algo}"] += 1
            c["entrées"] += 1
            c["license"] += "license" in e
            for drap in ("dev", "optional", "devOptional", "peer"):
                c[f"drapeau {drap}"] += bool(e.get(drap))
            for k2 in e:
                if k2 not in ("version", "resolved", "integrity", "dependencies", "optionalDependencies", "peerDependencies",
                              "dev", "optional", "devOptional", "peer", "license", "engines", "bin", "funding", "os", "cpu",
                              "peerDependenciesMeta", "hasInstallScript", "deprecated", "name", "inBundle", "bundleDependencies",
                              "libc", "hasShrinkwrap", "extraneous", "devDependencies", "workspaces", "link"):
                    c[f"clé rare {k2}"] += 1
        tot.update(c)
        non = atteinte_npm(p)
        tot["non atteintes"] += len(non)
        print(f"{court(f)} : lockfileVersion {v} ; " + " ; ".join(f"{k} {n}" for k, n in sorted(c.items())))
        print(f"    non atteintes depuis la racine : {len(non)}" + (f" : {non[:6]}" if non else ""))
    print("TOTAL npm : " + " ; ".join(f"{k} {n}" for k, n in sorted(tot.items())))


def atteinte_npm(p):
    """Résolution de npm : un nom se cherche dans node_modules du paquet, puis en remontant."""
    def resoudre(chemin, nom):
        base = chemin
        while True:
            c = f"{base}/node_modules/{nom}" if base else f"node_modules/{nom}"
            if c in p:
                return c
            if not base:
                return None
            m = re.match(r"^(.*?)(?:/?node_modules/(?:@[^/]+/)?[^/]+)$", base)
            base = m.group(1) if m and m.group(1) != base else ""

    vus, pile = set(), [""] + [k for k, e in p.items() if "node_modules" not in k and k]
    while pile:
        k = pile.pop()
        if k in vus or k not in p:
            continue
        vus.add(k)
        e = p[k]
        if e.get("link") and e.get("resolved") in p:
            pile.append(e["resolved"])
        deps = {}
        for champ in ("dependencies", "optionalDependencies", "peerDependencies"):
            deps.update(e.get(champ) or {})
        if k == "" or "node_modules" not in k:
            deps.update(e.get("devDependencies") or {})
        for nom in deps:
            r = resoudre(k, nom)
            if r:
                pile.append(r)
    # journal 1 : un lien node_modules/x -> espace de travail est atteint par le champ « workspaces », pas par une dépendance
    vus |= {k for k, e in p.items() if e.get("link") and e.get("resolved") in vus}
    return sorted(k for k in p if k not in vus)


# ---------- pnpm ----------
def pnpm():
    titre("pnpm : pnpm-lock.yaml (P5, P18)")
    for f in verrous("pnpm-lock.yaml"):
        d = yaml_strict.lire(f.read_text())
        imp = d.get("importers") or {}
        print(f"{court(f)} : lockfileVersion {d.get('lockfileVersion')} ; importers {list(imp)}")
        for k, e in imp.items():
            print(f"    importer {k!r} : sections {sorted(e or {})}")
        cles_snap = collections.Counter(c for e in (d.get("snapshots") or {}).values() for c in (e or {}))
        cles_pkg = collections.Counter(c for e in (d.get("packages") or {}).values() for c in (e or {}))
        print(f"    clés des snapshots : {dict(cles_snap)}")
        print(f"    clés des packages : {dict(cles_pkg)}")
        snaps = d.get("snapshots") or {}

        def cle(nom, v):
            """Journal 1 : une version d'alias (« @jsr/x@1.0.0 ») est déjà la clé du snapshot."""
            v = v["version"] if isinstance(v, dict) else v
            return v if re.match(r"^@?[^@(]+@", v) else f"{nom}@{v}"
        vus, pile = set(), []
        for e in imp.values():
            for sec in ("dependencies", "devDependencies", "optionalDependencies"):
                for nom, v in ((e or {}).get(sec) or {}).items():
                    pile.append(cle(nom, v))
        while pile:
            k = pile.pop()
            if k in vus:
                continue
            vus.add(k)
            for sec in ("dependencies", "optionalDependencies"):
                for nom, v in ((snaps.get(k) or {}).get(sec) or {}).items():
                    pile.append(cle(nom, v))
        non = sorted(k for k in snaps if k not in vus)
        print(f"    snapshots non atteints depuis les importers : {len(non)} sur {len(snaps)}" + (f" : {non[:6]}" if non else ""))


# ---------- yarn ----------
def yarn1(texte):
    """{descripteur: entrée} d'un yarn.lock v1 : clés en colonne 0, champs à 2 espaces, dépendances à 4."""
    r, cles, e, sec = {}, [], None, None
    for s in texte.split("\n"):
        if not s.strip() or s.lstrip().startswith("#"):
            continue
        ind = len(s) - len(s.lstrip(" "))
        t = s.strip()
        if ind == 0:
            e = {"_champs": {}}
            cles = [c.strip().strip('"') for c in t.rstrip(":").split(",")]
            for c in cles:
                r[c] = e
            sec = None
        elif ind == 2:
            if t.endswith(":"):
                sec = t[:-1]
                e[sec] = {}
            else:
                k, _, v = t.partition(" ")
                e["_champs"][k] = v.strip('"')
                sec = None
        elif ind == 4 and sec:
            k, _, v = t.partition(" ")
            e[sec][k.strip('"')] = v.strip('"')
    return r


def racines_package_json(dossier):
    r = []
    for pj in sorted(dossier.rglob("package.json")):
        if "node_modules" in pj.parts:
            continue
        try:
            d = json.loads(pj.read_text())
        except (json.JSONDecodeError, UnicodeDecodeError):
            continue
        for sec in ("dependencies", "devDependencies", "optionalDependencies", "peerDependencies"):
            r += [(n, v) for n, v in (d.get(sec) or {}).items()]
    return r


def yarn():
    titre("yarn : yarn.lock v1 et berry (P5, P6, P19)")
    for f in verrous("yarn.lock"):
        texte = f.read_text()
        if "# yarn lockfile v1" in texte:
            ent = yarn1(texte)
            uniques = {id(e): e for e in ent.values()}
            sans = sum(1 for e in uniques.values() if "integrity" not in e["_champs"])
            fr = collections.Counter("sha1 #" if "#" in e["_champs"].get("resolved", "") else "sans #" for e in uniques.values())
            champs = collections.Counter(k for e in uniques.values() for k in e["_champs"])
            secs = collections.Counter(k for e in uniques.values() for k in e if k != "_champs")
            vus, pile = set(), [f"{n}@{v}" for n, v in racines_package_json(f.parent)]
            while pile:
                k = pile.pop()
                e = ent.get(k)
                if e is None or id(e) in vus:
                    continue
                vus.add(id(e))
                for sec in ("dependencies", "optionalDependencies"):
                    pile += [f"{n}@{v}" for n, v in (e.get(sec) or {}).items()]
            non = [k for k, e in ent.items() if id(e) not in vus]
            print(f"{court(f)} : v1 ; {len(uniques)} entrées ; sans integrity {sans} ; résolu {dict(fr)} ; champs {dict(champs)} ;"
                  f" sections {dict(secs)} ; non atteintes {len({id(ent[k]) for k in non})}" + (f" : {non[:4]}" if non else ""))
        else:
            try:
                d = yaml_strict.lire(texte)
            except Exception as x:  # noqa: BLE001  le lecteur refuse : on le dit
                print(f"{court(f)} : berry ? illisible par yaml_strict : {x}")
                continue
            meta = d.pop("__metadata", {})
            ent = {}
            for k, e in d.items():
                for c in k.split(","):
                    ent[c.strip()] = (k, e)
            pref = collections.Counter(("aucun" if not e.get("checksum") else e["checksum"].split("/")[0] + "/" if "/" in
                                        e["checksum"] else "hex nu") for e in d.values())
            sans = [k for k, e in d.items() if "checksum" not in e]
            genres_sans = collections.Counter(re.search(r"@([a-z]+):", e.get("resolution", "") or "@?:").group(1) if
                                              re.search(r"@([a-z]+):", e.get("resolution", "") or "") else "?" for k, e in
                                              d.items() if "checksum" not in e)
            champs = collections.Counter(c for e in d.values() for c in e)
            racines = [k for k, e in d.items() if "@workspace:" in (e.get("resolution") or "")]
            vus, pile = set(), list(racines)
            def lier(n, v):
                """Clé du verrou pour un descripteur. Journal 2 : link:, portal: et file: portent un suffixe
                « ::locator=… » dans la clé ; un patch: se compare par son début. Repli : premier descripteur qui commence pareil."""
                v2 = v if re.match(r"^[a-z]+:", v) else f"npm:{v}"
                for c in (f"{n}@{v2}", f"{n}@{v}"):
                    if c in ent:
                        return ent[c][0]
                for c, (k2, _) in ent.items():
                    if c.startswith(f"{n}@{v2}::") or c.startswith(f"{n}@{v2}#") or c.startswith(f"{n}@{v}::"):
                        return k2
                return None

            while pile:
                k = pile.pop()
                if k in vus or k not in d:
                    continue
                vus.add(k)
                for c in k.split(","):
                    m = re.match(r"^\s*(@?[^@]+)@patch:(@?[^@]+)@([^#]+)#", c.strip())
                    if m:  # un patch dépend du paquet qu'il modifie
                        cible = lier(m.group(2), m.group(3).replace("%3A", ":"))
                        if cible:
                            pile.append(cible)
                for sec in ("dependencies", "optionalDependencies"):
                    for n, v in (d[k].get(sec) or {}).items():
                        cible = lier(n, v)
                        if cible:
                            pile.append(cible)
            non = [k for k in d if k not in vus]
            print(f"{court(f)} : berry, __metadata {meta} ; {len(d)} entrées ; préfixes des checksum {dict(pref)} ;"
                  f" sans checksum {len(sans)} {dict(genres_sans)} ; champs {dict(champs)} ; racines {len(racines)} ;"
                  f" non atteintes {len(non)}" + (f" : {non[:4]}" if non else ""))


# ---------- cargo ----------
def cargo():
    titre("cargo : Cargo.lock (P5, P20)")
    for f in verrous("Cargo.lock"):
        d = tomllib.loads(f.read_text())
        pk = d.get("package", [])
        champs = collections.Counter(c for p in pk for c in p)
        sans = sum(1 for p in pk if "checksum" not in p and "source" in p)
        par_nom = collections.defaultdict(list)
        for i, p in enumerate(pk):
            par_nom[p["name"]].append(i)
        vus, pile = set(), [i for i, p in enumerate(pk) if "source" not in p]
        while pile:
            i = pile.pop()
            if i in vus:
                continue
            vus.add(i)
            for dep in pk[i].get("dependencies", []):
                m = dep.split(" ")
                cand = [j for j in par_nom.get(m[0], []) if len(m) < 2 or pk[j]["version"] == m[1]]
                pile += cand[:1]
        print(f"{court(f)} : version {d.get('version')} ; {len(pk)} paquets ; champs {dict(champs)} ; du dehors sans checksum {sans} ;"
              f" non atteints depuis les paquets sans source {len(pk) - len(vus)}")


# ---------- uv ----------
def uv():
    titre("uv : uv.lock (P5, P21)")
    for f in verrous("uv.lock"):
        d = tomllib.loads(f.read_text())
        pk = d.get("package", [])
        champs = collections.Counter(c for p in pk for c in p)
        sources = collections.Counter(next(iter(p.get("source", {"?": 0}))) for p in pk)
        par_nom = collections.defaultdict(list)
        for i, p in enumerate(pk):
            par_nom[p["name"]].append(i)

        def cibles(p):
            r = list(p.get("dependencies", []))
            for sec in ("optional-dependencies", "dev-dependencies"):
                for liste in (p.get(sec) or {}).values():
                    r += liste
            return r
        vus, pile = set(), [i for i, p in enumerate(pk) if set(p.get("source", {})) & {"editable", "virtual"}]
        while pile:
            i = pile.pop()
            if i in vus:
                continue
            vus.add(i)
            for dep in cibles(pk[i]):
                cand = [j for j in par_nom.get(dep["name"], []) if "version" not in dep or pk[j]["version"] == dep["version"]]
                pile += cand[:1]
        meta = {k: d.get(k) for k in ("version", "revision", "requires-python")}
        print(f"{court(f)} : {meta} ; {len(pk)} paquets ; sources {dict(sources)} ; champs {dict(champs)} ;"
              f" non atteints depuis les projets {len(pk) - len(vus)}")
        for p in pk:
            for sec in ("optional-dependencies", "dev-dependencies"):
                if p.get(sec):
                    print(f"    {p['name']} : {sec} {sorted(p[sec])}")
            if "metadata" in p:
                print(f"    {p['name']} : metadata, clés {sorted(p['metadata'])}")


# ---------- bundler ----------
def bundler():
    titre("bundler : Gemfile.lock (P4, P22)")
    for f in verrous("Gemfile.lock"):
        t = f.read_text()
        sections = re.findall(r"^([A-Z][A-Z ]+)$", t, re.M)
        groupes = [s.strip() for s in t.split("\n") if re.search(r"group", s, re.I)]
        print(f"{court(f)} : sections {sections} ; lignes contenant « group » {len(groupes)}" + (f" : {groupes[:3]}" if groupes else ""))


# ---------- go ----------
def gomod():
    titre("gomod : go.sum et go.mod (P7, P23)")
    z = m = 0
    plus = 0
    for f in verrous("go.sum"):
        lz = lm = 0
        for s in f.read_text().split("\n"):
            parts = s.split()
            if len(parts) == 3:
                if parts[1].endswith("/go.mod"):
                    lm += 1
                else:
                    lz += 1
        z, m = z + lz, m + lm
        plus += lm > lz
        print(f"{court(f)} : zip {lz} ; /go.mod {lm}")
    print(f"TOTAL go.sum : {len(verrous('go.sum'))} fichiers ; zip {z} ; /go.mod {m} ; fichiers où /go.mod > zip : {plus}")
    com = collections.Counter()
    for f in verrous("go.mod"):
        for s in f.read_text().split("\n"):
            if "//" in s and not s.strip().startswith("//"):
                com[s.split("//", 1)[1].strip()] += 1
            if re.match(r"^\s*(tool|toolchain|godebug)\b", s):
                com[f"directive {s.split()[0]}"] += 1
    print(f"commentaires et directives des go.mod (hors lignes de commentaire seules) : {dict(com)}")


# ---------- rpm ----------
def rpm():
    titre("rpm : rpms.lock.yaml (P8)")
    tot = collections.Counter()
    for f in verrous("rpms.lock.yaml"):
        try:
            d = yaml_strict.lire(f.read_text())
        except Exception as x:  # noqa: BLE001
            print(f"{court(f)} : illisible par yaml_strict : {x}")
            continue
        c = collections.Counter()
        for a in d.get("arches") or []:
            for sec, liste in a.items():
                if isinstance(liste, list):
                    for p in liste:
                        if isinstance(p, dict):
                            c[f"{sec} : " + ",".join(sorted(p))] += 1
        tot.update(c)
        print(f"{court(f)} : lockfileVersion {d.get('lockfileVersion')} ; {dict(c)}")
    print(f"TOTAL rpm : {dict(tot)}")


# ---------- maven ----------
def maven():
    titre("maven : lockfile.json (P24)")
    for f in verrous("lockfile.json"):
        d = json.loads(f.read_text())
        print(f"{court(f)} : clés de tête {sorted(d)}")
        cles, portees = collections.Counter(), collections.Counter()

        def marcher(o):
            if isinstance(o, dict):
                if "groupId" in o and "artifactId" in o:
                    cles.update(o.keys())
                    portees[str(o.get("scope"))] += 1
                for v in o.values():
                    marcher(v)
            elif isinstance(o, list):
                for v in o:
                    marcher(v)
        marcher(d)
        print(f"    clés des artefacts {dict(cles)} ; valeurs de scope {dict(portees)}")


# ---------- pip ----------
def pip():
    titre("pip : requirements*.txt (P25)")
    opts = collections.Counter()
    for f in verrous("requirements.txt") + verrous("requirements-build.txt"):
        lignes = [s for s in f.read_text().split("\n") if s.strip() and not s.strip().startswith("#")]
        for s in lignes:
            for o in re.findall(r"(--?[a-z][a-z-]*)", s):
                opts[o] += 1
        print(f"{court(f)} : {len(lignes)} lignes")
    print(f"options rencontrées : {dict(opts)}")


# ---------- Hermeto ----------
def hermeto():
    titre("Hermeto 0.64.0 : versions de verrou acceptées (P16) et requirements-build (P25), lignes relevées")
    motifs = re.compile(r"lockfile_?version|lockfileVersion|LOCKFILE|__metadata|SUPPORTED|supported|requirements-build|"
                        r"version.*(not supported|unsupported)|cacheKey|lock_version", re.I)
    for f in sorted(HERMETO.rglob("*.py")):
        rel = f.relative_to(HERMETO)
        if rel.parts[0] not in ("javascript", "cargo", "python"):
            continue
        for n, s in enumerate(f.read_text().split("\n"), 1):
            m = motifs.search(s)
            if m:  # fichier, ligne et mot relevé seulement : le code de Hermeto (GPL-3.0-only) n'est pas recopié
                print(f"{rel}:{n}: motif {m.group(0)!r}")


if __name__ == "__main__":
    corpus.controler(RACINE)
    print(f"# J1 : archive de Hermeto contrôlée ({corpus.ARCHIVE[:16]}…) ; racine {RACINE}")
    for f in (npm, pnpm, yarn, cargo, uv, bundler, gomod, rpm, maven, pip, hermeto):
        f()
