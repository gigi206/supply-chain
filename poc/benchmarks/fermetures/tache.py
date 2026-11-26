"""Tâche Tekton prefetch-gomod (tache/fermer-gomod.yaml : nom gardé, décision du 26/11), À SEC : rendu, ConfigMap du code, répétition sans cluster.
Rien n'est appliqué : ni cluster, ni Zot, ni script de brique. Racine : l'image d'outils du prefetch (68e0ae70, déjà dans la liste revue),
prise dans son layout OCI local (~/.cache/supply-chain-poc/03/f2/outils-a.tar, lu seulement), blobs vérifiés. Un pas se lance comme
kubelet et Tekton le feraient : racine en lecture seule, ConfigMaps en liens ..data, /tmp et workspace inscriptibles, utilisateur 65532
sans entrée passwd, variables de l'image puis du pas, script extrait de la tâche rendue avec ses substitutions Tekton.
Seuls ajouts du banc : le dépôt Forgejo est un dépôt nu local (GIT_CONFIG_COUNT, url.<file>.insteadOf), et /etc/resolv.conf, /etc/hosts,
/dev et /proc sont ceux du poste (kubelet les fournit au pod).

Usage : par tache.sh (espaces de noms) ; sous-commandes : rendre, racine, passage <n>, cas, comparer <n> <n>, consommer, essais,
comparer_rendus <rendu a> <rendu b> (ConfigMap et tâche de deux rendus : chemins des champs qui diffèrent),
passage_forgejo <n> (le pas sur un miroir nu de Forgejo au commit des prefetch en service : prédiction du pod d'essai),
pod (ConfigMap, PVC et pod d'essai rendus, comparés au pod en service ; lancés par pod.sh, sur accord),
repetition_pod <n> (les conteneurs du pod rendu rejoués comme le pas, volumes partagés).
"""
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tarfile

ICI = pathlib.Path(__file__).resolve().parent
POC = ICI.parents[1]
C = pathlib.Path.home() / ".cache/supply-chain-argo-l3/tache"
LAYOUT = pathlib.Path.home() / ".cache/supply-chain-poc/03/f2/outils-a.tar"
HERMETO_F = pathlib.Path.home() / ".cache/supply-chain-poc/03/f2/f-1"
CORPUS = pathlib.Path.home() / ".cache/supply-chain-argo-l3/hermeto"
MODELE = ICI / "tache/fermer-gomod.yaml"
SERVICE = POC / "bricks/08-trust-plane/politique/taches/prefetch-gomod.yaml"
CONSTRUIRE = POC / "bricks/08-trust-plane/politique/taches/construire-image.signee.yaml"
BUILDER = POC / "bricks/04-hermetic-repro/Dockerfile.builder"
WEB_DIST_SOURCE = pathlib.Path.home() / ".cache/supply-chain-argo-l3/fermetures/sample-app/un/src/web/dist"
WEB_DIST = {"index.html": "4edbd0c5062a0ca56bf30317e0a21df520e156682e104a95d220d453abe097d9",      # sample_app.REF
            "marked.umd.js": "aced561246e2cf95f6a7007310a73c2edfc86e2ee136ae0c11a59f9ac8fee097"}
DEPOT = "https://sc-stockage.poc.test:3000/workspace/sample-app.git"
CODE = ["fermer.py", "verrous/__init__.py", "verrous/au_dela.py", "verrous/autres.py", "verrous/commun.py", "verrous/javascript.py",
        "verrous/python.py", "verrous/yaml_strict.py"]
ORDRE = ["fermer.py", "verrous/au_dela.py", "verrous/autres.py", "verrous/commun.py", "verrous/__init__.py", "verrous/javascript.py",
         "verrous/python.py", "verrous/yaml_strict.py"]   # ordre de « cat fermer.py verrous/*.py » sous fr_FR.UTF-8
GIT_NIX = "/nix/store/2bjyma6xy55jnvh5jnvnli6g0vha01sv-git-minimal-2.51.2/bin/git"
PY_NIX = "/nix/store/vm6nxpp97fxgczw00bwkxdqdm2an3n95-python3-3.13.12/bin/python3"
POINTS = ["etc/ca-poc", "etc/fermer", "workspace/sortie", "tekton/results", "tekton/scripts", "depots", "proc", "banc", "src", "out", "deps"]
UNSHARE = "/usr/bin/unshare"
FICHIERS_POINTS = ["etc/resolv.conf", "etc/hosts", "dev/null", "dev/zero", "dev/random", "dev/urandom", "usr/bin/git"]


def sha(b):
    return hashlib.sha256(b).hexdigest()


def lance(*a):
    subprocess.run(a, check=True)


def prefetch_digest():
    t = (POC / "bricks/03-deps-closure/prefetch.sh").read_text()
    return re.search(r"^PREFETCH_DIGEST=(sha256:[0-9a-f]{64})", t, re.M).group(1)


# --- rendu ---

def configmap():
    data = {c.replace("/", "."): (ICI / c).read_text() for c in CODE}
    e = sha(b"".join((ICI / c).read_bytes() for c in ORDRE))
    nom = f"fermer-{sha(json.dumps(data, sort_keys=True).encode())[:10]}"
    return {"apiVersion": "v1", "kind": "ConfigMap", "metadata": {"name": nom, "namespace": "builds"}, "immutable": True, "data": data}, e


def rendre():
    import yaml
    cm, e = configmap()
    image = f"sc-stockage.poc.test:5000/plateforme/outils-prefetch@{prefetch_digest()}"   # comme prefetch.sh taches : $REG/$DEPOT_OUTILS@…
    t = MODELE.read_text().replace("@CODE@", cm["metadata"]["name"]).replace("@PREFETCH@", image)
    tache = yaml.safe_load(t)
    return cm, tache, e


def comparer_service(tache):
    """Champs de la tâche face à prefetch-gomod : ce qui change, et rien d'autre."""
    import yaml
    s = yaml.safe_load(SERVICE.read_text().replace("@PREFETCH@", "IMAGE"))
    a_, b_ = s["metadata"]["name"], tache["metadata"]["name"]
    r = [f"nom : {a_} -> {b_} ({'égal' if a_ == b_ else 'DIFFÉRENT'})"]
    for k in ("params", "workspaces", "results"):
        r.append(f"{k} : {'égaux' if s['spec'][k] == tache['spec'][k] else 'DIFFÉRENTS'}")
    a, b = s["spec"]["stepTemplate"], tache["spec"]["stepTemplate"]
    r.append(f"stepTemplate.securityContext : {'égal' if a['securityContext'] == b['securityContext'] else 'DIFFÉRENT'}")
    r.append(f"stepTemplate.volumeMounts : en plus {[m for m in b['volumeMounts'] if m not in a['volumeMounts']]}, en moins {[m for m in a['volumeMounts'] if m not in b['volumeMounts']]}")
    r.append(f"volumes : en plus {[v['name'] for v in tache['spec']['volumes'] if v not in s['spec']['volumes']]}, en moins {[v['name'] for v in s['spec']['volumes'] if v not in tache['spec']['volumes']]}")
    x, y = s["spec"]["steps"][0], tache["spec"]["steps"][0]
    r.append(f"pas : nom {x['name']} -> {y['name']} ; env en moins {[v['name'] for v in x['env'] if v not in y['env']]}, en plus {[v['name'] for v in y['env'] if v not in x['env']]}")
    lx, ly = x["script"].split("\n"), y["script"].split("\n")
    r.append(f"script : {len([l for l in lx if l not in ly])} lignes ôtées : {[l for l in lx if l not in ly]}")
    r.append(f"script : {len([l for l in ly if l not in lx])} lignes ajoutées : {[l[:90] for l in ly if l not in lx]}")
    return r


def comparer_rendus(a, b):
    """Deux rendus de tache.sh rendre (ConfigMap, puis tâche) : chaque champ qui diffère, par son chemin, avec ses deux valeurs."""
    import yaml
    da, db = (list(yaml.safe_load_all(pathlib.Path(x).read_text())) for x in (a, b))
    print(f"rendus : {a} sha256 {sha(pathlib.Path(a).read_bytes())[:16]} ; {b} sha256 {sha(pathlib.Path(b).read_bytes())[:16]}")

    def ecarts(x, y, ch=""):
        if type(x) is not type(y):
            return [(ch, x, y)]
        if isinstance(x, dict):
            return [e for k in sorted(set(x) | set(y)) for e in ecarts(x.get(k, "<absent>"), y.get(k, "<absent>"), f"{ch}.{k}")]
        if isinstance(x, list):
            if len(x) != len(y):
                return [(f"{ch} (longueur)", len(x), len(y))]
            return [e for i, (u, v) in enumerate(zip(x, y)) for e in ecarts(u, v, f"{ch}[{i}]")]
        return [] if x == y else [(ch, x, y)]

    for x, y in zip(da, db):
        e = ecarts(x, y)
        print(f"{x['kind']} {x['metadata']['name']} / {y['kind']} {y['metadata']['name']} : {len(e)} écart(s)")
        for ch, u, v in e:
            print(f"  {ch} : {str(u)[:120]!r} -> {str(v)[:120]!r}")
    sa, sb = (d[1]["spec"]["steps"][0]["script"] for d in (da, db))
    print(f"script de l'étape : {'identique' if sa == sb else 'DIFFÉRENT'} (sha256 {sha(sa.encode())[:16]} et {sha(sb.encode())[:16]})")


# --- racine de l'image ---

def racine():
    """Racine de l'image depuis le layout local : index et manifeste au digest épinglé par prefetch.sh, chaque blob vérifié."""
    R = C / "racine"
    if R.exists():
        subprocess.run(["chmod", "-R", "u+w", str(R)], check=True)
        shutil.rmtree(R)
    R.mkdir(parents=True)
    with tarfile.open(LAYOUT) as t:
        def blob(d):
            b = t.extractfile(f"blobs/sha256/{d.split(':')[1]}").read()
            assert "sha256:" + sha(b) == d, f"blob altéré : {d}"
            return b
        idx = json.loads(t.extractfile("index.json").read())
        assert len(idx["manifests"]) == 1
        d = idx["manifests"][0]["digest"]
        assert d == prefetch_digest(), (d, prefetch_digest())
        m = json.loads(blob(d))
        cfg = json.loads(blob(m["config"]["digest"]))
        (C / "racine-config.json").write_text(json.dumps(cfg["config"], indent=1))
        liens, n = set(), 0
        for c in m["layers"]:
            import gzip, io
            with tarfile.open(fileobj=io.BytesIO(gzip.decompress(blob(c["digest"])))) as l:
                ms = l.getmembers()
                for x in ms:
                    p = x.name.removeprefix("./")
                    pp = pathlib.PurePosixPath(p)
                    assert not x.name.startswith("/") and ".." not in pp.parts, x.name
                    assert not any(s.startswith(".wh.") for s in pp.parts), f"effacement de couche non prévu : {p}"
                    assert not any(str(a) in liens for a in pp.parents), f"chemin sous un lien : {p}"
                    if x.issym() or x.islnk():
                        liens.add(p)
                l.extractall(R, filter="tar")
                n += len(ms)

    def inscriptible(p):
        for a in [*reversed(p.relative_to(R).parents)][1:]:
            if (R / a).is_dir() and not (R / a).is_symlink():
                (R / a).chmod((R / a).stat().st_mode | 0o200)
    for p in POINTS:
        inscriptible(R / p / "x")
        (R / p).mkdir(parents=True, exist_ok=True)
    for p in FICHIERS_POINTS:
        inscriptible(R / p)
        (R / p).parent.mkdir(parents=True, exist_ok=True)
        (R / p).touch()
    print(f"racine : {d[:19]}, {len(m['layers'])} couches, {n} entrées, {len(liens)} liens ; points de montage ajoutés (vides) : {POINTS + FICHIERS_POINTS}")
    print(f"variables de l'image : {cfg['config'].get('Env')} ; utilisateur {cfg['config'].get('User')}")
    for p in (PY_NIX, GIT_NIX, "/usr/local/go/bin/go"):
        print(f"{p} : {'présent' if (R / p.lstrip('/')).exists() else 'ABSENT'}")
    print(f"/usr/bin/git dans l'image : {'non (point de montage du banc seulement)' if (R / 'usr/bin/git').stat().st_size == 0 else 'oui'}")


# --- noeud : montages comme kubelet ---

class Noeud:
    def __init__(self, nom, reseau=True):
        self.R, self.T, self.montes = C / "racine", C / nom, []
        if self.T.exists():
            shutil.rmtree(self.T)
        self.T.mkdir(parents=True)
        self.reseau = reseau
        lance("mount", "--bind", str(self.R), str(self.R))
        lance("mount", "-o", "remount,bind,ro", str(self.R))
        for f in ("etc/resolv.conf", "etc/hosts", "dev/null", "dev/zero", "dev/random", "dev/urandom"):
            self.lier("/" + f, f, ro=f.startswith("etc"))
        lance("mount", "-t", "proc", "proc", str(self.R / "proc"))

    def lier(self, source, cible, ro=False):
        p = self.R / cible
        lance("mount", "--bind", str(source), str(p))
        if ro:
            lance("mount", "-o", "remount,bind,ro", str(p))
        self.montes.append(p)

    def configmap(self, nom, items):
        """ConfigMap comme kubelet : ..<date>/<chemin>, lien ..data, un lien par premier composant de chemin."""
        d = self.T / "v" / nom
        (d / "..2026_11_26").mkdir(parents=True)
        (d / "..data").symlink_to("..2026_11_26")
        for chemin, texte in items.items():
            f = d / "..2026_11_26" / chemin
            f.parent.mkdir(parents=True, exist_ok=True)
            f.write_bytes(texte if isinstance(texte, bytes) else texte.encode())
            f.chmod(0o644)
        for premier in sorted({c.split("/")[0] for c in items}):
            (d / premier).symlink_to(f"..data/{premier}")
        return d

    def vide(self, nom):
        d = self.T / "v" / nom
        d.mkdir(parents=True)
        d.chmod(0o777)
        return d

    def lancer(self, argv, env, wd="/", timeout=900):
        a = [UNSHARE, "--map-user=65532", "--map-group=65532", f"--root={self.R}", f"--wd={wd}", *argv]
        return subprocess.run(a, capture_output=True, timeout=timeout, env=env)

    def fin(self):
        for p in reversed(self.montes):
            subprocess.run(["umount", str(p)], capture_output=True)
        subprocess.run(["umount", str(self.R / "proc")], capture_output=True)
        subprocess.run(["umount", str(self.R)], capture_output=True)


def env_image():
    cfg = json.loads((C / "racine-config.json").read_text())
    return dict(e.split("=", 1) for e in cfg["Env"])


# --- dépôt Forgejo local ---

def git_hote(d, *a, **k):
    env = {"HOME": str(C / "githome"), "GIT_CONFIG_NOSYSTEM": "1", "PATH": "/usr/bin:/bin", "GIT_AUTHOR_NAME": "banc", "GIT_AUTHOR_EMAIL": "banc@poc.test",
           "GIT_COMMITTER_NAME": "banc", "GIT_COMMITTER_EMAIL": "banc@poc.test", "GIT_AUTHOR_DATE": "2026-11-26T00:00:00Z", "GIT_COMMITTER_DATE": "2026-11-26T00:00:00Z"}
    (C / "githome").mkdir(parents=True, exist_ok=True)
    return subprocess.run(["/usr/bin/git", "-C", str(d), *a], env=env, check=True, capture_output=True, text=True, **k).stdout.strip()


def depot():
    """Dépôt nu de sample-app (fichiers de poc/sample-app), deux commits : 1 tel quel, 2 avec l'empreinte h1 du zip de chi changée dans go.sum."""
    w, nu = C / "depots/travail", C / "depots/sample-app.git"
    for x in (w, nu):
        if x.exists():
            shutil.rmtree(x)
    shutil.copytree(POC / "sample-app", w)
    git_hote(w, "init", "-q", "-b", "main")
    git_hote(w, "add", "-A")
    git_hote(w, "commit", "-q", "-m", "sample-app")
    c1 = git_hote(w, "rev-parse", "HEAD")
    s = (w / "go.sum").read_text()
    assert s.count(" h1:WQIt9uxdsAbgIYgid+BpYc+liqQZGMHRaUwp0JUcvdE=") == 1
    (w / "go.sum").write_text(s.replace(" h1:WQIt9uxdsAbgIYgid+BpYc+liqQZGMHRaUwp0JUcvdE=", " h1:AAAt9uxdsAbgIYgid+BpYc+liqQZGMHRaUwp0JUcvdE="))
    git_hote(w, "commit", "-q", "-am", "go.sum altéré")
    c2 = git_hote(w, "rev-parse", "HEAD")
    subprocess.run(["/usr/bin/git", "clone", "-q", "--bare", str(w), str(nu)], check=True, env={"HOME": str(C / "githome"), "GIT_CONFIG_NOSYSTEM": "1", "PATH": "/usr/bin:/bin"})
    return c1, c2


# --- le pas « fermer » ---

def script_tekton(tache):
    s = tache["spec"]["steps"][0]["script"]
    s = s.replace("$(workspaces.sortie.path)", "/workspace/sortie")
    for r in tache["spec"]["results"]:
        s = s.replace(f"$(results.{r['name']}.path)", f"/tekton/results/{r['name']}")
    assert not re.search(r"\$\((params|workspaces|results|context|steps)\.", s), "substitution Tekton manquante"
    return s


DEMANDE = """'[{"type": "gomod", "path": "."}]'"""


def demande_s4b():
    """La demande de la version 2 de prefetch-gomod (06, s4b.sh l. 43) : Go et npm (web)."""
    t = (POC / "bricks/06-deb-sbuild/s4b.sh").read_text()
    return re.search(r"^PAQUETS='(\[.*\])'$", t, re.M).group(1)


def pas(nom, commit, depot_=DEPOT, cm_items=None, avant=None, reseau=True, paquets=None, depots=None):
    """Le pas tel que Tekton le lancerait. Rend (code, sortie, erreur, résultats, dossier de sortie, /tmp).
    paquets (ajout du banc, correction 15) : remplace la demande Go seule du script, comme le paramètre paquets de la version 2 (06).
    depots (pod d'essai) : dossier monté sur /depots à la place des dépôts du banc (miroir de Forgejo)."""
    cm, tache, _ = rendre()
    n = Noeud(nom, reseau)
    try:
        items = cm_items or {i["path"]: cm["data"][i["key"]] for i in next(v for v in tache["spec"]["volumes"] if v["name"] == "code")["configMap"]["items"]}
        n.lier(n.configmap("code", items), "etc/fermer", ro=True)
        n.lier(n.configmap("ca-poc", {"ca.crt": "répétition : non lu (dépôt nu local, file://)\n"}), "etc/ca-poc", ro=True)
        tmp, sortie, res, scr = n.vide("tmp"), n.vide("sortie"), n.vide("results"), n.vide("scripts")
        if avant:
            avant(sortie)
        s = script_tekton(tache)
        if paquets:
            assert s.count(DEMANDE) == 1, "demande du script introuvable"
            s = s.replace(DEMANDE, f"'{paquets}'")
        (scr / "script-0").write_text(s)
        (scr / "script-0").chmod(0o755)
        n.lier(tmp, "tmp")
        n.lier(sortie, "workspace/sortie")
        n.lier(res, "tekton/results")
        n.lier(scr, "tekton/scripts", ro=True)
        n.lier(depots or C / "depots", "depots", ro=True)
        p = tache["spec"]["steps"][0]
        env = env_image() | {v["name"]: v["value"].replace("$(params.depot)", depot_).replace("$(params.commit)", commit) for v in p["env"]}
        env |= {"GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "url.file:///depots/sample-app.git.insteadOf", "GIT_CONFIG_VALUE_0": DEPOT}
        q = n.lancer(["/tekton/scripts/script-0"], env)
        resultats = {f.name: f.read_text() for f in sorted(res.iterdir())}
        return q.returncode, q.stdout.decode(), q.stderr.decode(), resultats, sortie, tmp
    finally:
        n.fin()


def arbre(d):
    r = {}
    for f in sorted(d.rglob("*")):
        rel = f.relative_to(d).as_posix()
        if f.is_symlink():
            r[rel] = "lien " + os.readlink(f)
        elif f.is_file():
            r[rel] = sha(f.read_bytes())
    return r


def rapport(titre, c1, code, out, err, res, sortie, entier=False):
    print(f"commit {c1} ; code {code}")
    for l in (out + err).strip().split("\n"):
        print("  |", l)
    print(f"résultats : {res}")
    print(f"résultats attendus : {res == {'CHAINS-GIT_URL': DEPOT, 'CHAINS-GIT_COMMIT': c1}}")
    a = arbre(sortie / "fermeture")
    for p, h in a.items():
        print(f"  {p} {h if entier else h[:16]}")
    print(f"BILAN|{titre}|code {code}|{len(a)} fichiers|empreinte de l'arbre {sha(json.dumps(a, sort_keys=True).encode())[:16]}")


def passage(k):
    c1, _ = depot()
    code, out, err, res, sortie, tmp = pas(f"passage-{k}", c1)
    rapport(f"passage {k}", c1, code, out, err, res, sortie)


# --- pod d'essai (prédiction et rendu ; le pod lui-même est lancé par pod.sh, sur accord) ---

TETE = "6391fd437f26696847041be3226bbbf633f55a2f"   # bricks/03-deps-closure/prefetch.sh TETE_J2 : commit des 4 TaskRuns de prefetch-gomod en service
MIROIR = C / "forgejo"                              # miroir nu de workspace/sample-app (pod.sh miroir), monté en lecture seule sur /depots
NOM_POD = "essai-prefetch-gomod"                    # aucun objet de ce nom au relevé (pod-releve-1)
NOM_PVC = "essai-prefetch-gomod-sortie"
RESSOURCES = {"requests": {"cpu": "50m", "memory": "64Mi"}, "limits": {"cpu": "1", "memory": "512Mi"}}   # config-defaults en service (pod-releve-1)
PVC_TAILLE = "1Gi"                                  # volumeClaimTemplate du PipelineRun de prefetch.sh (pr_f2)


def passage_forgejo(k):
    """Le pas sur le vrai dépôt (miroir nu de Forgejo) au commit des prefetch en service : la prédiction du pod d'essai, empreintes entières."""
    assert (MIROIR / "sample-app.git").is_dir(), "miroir absent : pod.sh miroir"
    code, out, err, res, sortie, tmp = pas(f"passage-forgejo-{k}", TETE, depots=MIROIR)
    rapport(f"passage forgejo {k}", TETE, code, out, err, res, sortie, entier=True)


BILAN_POD = '''"""Bilan du pod d'essai, après le script inchangé de la tâche : empreintes de la fermeture comme arbre() de tache.py, résultats, mémoire."""
import hashlib, json, os, pathlib, sys
d = pathlib.Path("/workspace/sortie/fermeture")
a = {}
for f in sorted(d.rglob("*")) if d.is_dir() else []:
    rel = f.relative_to(d).as_posix()
    if f.is_symlink():
        a[rel] = "lien " + os.readlink(f)
    elif f.is_file():
        a[rel] = hashlib.sha256(f.read_bytes()).hexdigest()
for p, h in a.items():
    print(f"  {p} {h}")
print("bom.json : " + ("présent" if "bom.json" in a else "ABSENT"))
r = pathlib.Path("/tekton/results")
print("résultats : " + json.dumps({f.name: f.read_text() for f in sorted(r.iterdir())}, sort_keys=True))
for m in ("memory.peak", "memory.max"):
    p = pathlib.Path("/sys/fs/cgroup") / m
    print(f"{m} : {p.read_text().strip() if p.exists() else 'illisible'}")
print(f"BILAN|pod|code {sys.argv[1]}|{len(a)} fichiers|empreinte de l'arbre {hashlib.sha256(json.dumps(a, sort_keys=True).encode()).hexdigest()[:16]}")
'''


def pod():
    """ConfigMap du code, PVC du workspace et pod d'essai, rendus depuis la tâche (même script que le banc, mêmes montages).
    Un pod nu, car tekton-references (Deny) n'admet que des bundles signés : il fournit lui-même ce que Tekton ajouterait (script placé
    par un conteneur d'initialisation, /tekton/results, /workspace/sortie). Écrit dans ~/.cache/supply-chain-argo-l3/tache/pod."""
    import base64
    cm, tache, _ = rendre()
    s = script_tekton(tache)
    p = tache["spec"]["steps"][0]
    gt = tache["spec"]["stepTemplate"]
    env = [{"name": v["name"], "value": v["value"].replace("$(params.depot)", DEPOT).replace("$(params.commit)", TETE)} for v in p["env"]]
    assert not any("$(" in v["value"] for v in env)
    sc = gt["securityContext"]
    montages = gt["volumeMounts"] + [{"name": "sortie", "mountPath": "/workspace/sortie"}, {"name": "resultats", "mountPath": "/tekton/results"},
                                     {"name": "scripts", "mountPath": "/tekton/scripts", "readOnly": True}]
    volumes = tache["spec"]["volumes"] + [{"name": "sortie", "persistentVolumeClaim": {"claimName": NOM_PVC}},
                                          {"name": "resultats", "emptyDir": {}}, {"name": "scripts", "emptyDir": {}}]
    placer = ('echo "$SCRIPT" | base64 -d > /tekton/scripts/script-0 && echo "$BILAN" | base64 -d > /tekton/scripts/bilan.py'
              ' && chmod 555 /tekton/scripts/script-0 && sha256sum /tekton/scripts/script-0 /tekton/scripts/bilan.py')
    lancer = f"/tekton/scripts/script-0; c=$?; {PY_NIX} -I -B /tekton/scripts/bilan.py $c; exit $c"
    for x in (placer, lancer):
        assert "$(" not in x, "substitution de kubelet possible"
    pod_ = {"apiVersion": "v1", "kind": "Pod",
            "metadata": {"name": NOM_POD, "namespace": "builds", "labels": {"tekton.dev/task": "prefetch-gomod"}},
            "spec": {"restartPolicy": "Never", "serviceAccountName": "build", "activeDeadlineSeconds": 900,
                     "nodeSelector": {"zone": "build"},
                     "tolerations": [{"effect": "NoSchedule", "key": "zone", "operator": "Equal", "value": "build"}],
                     "securityContext": {"runAsNonRoot": True, "runAsUser": 65532, "seccompProfile": {"type": "RuntimeDefault"}},
                     "initContainers": [{"name": "placer", "image": p["image"], "command": ["/bin/sh", "-c", placer],
                                         "env": [{"name": "SCRIPT", "value": base64.b64encode(s.encode()).decode()},
                                                 {"name": "BILAN", "value": base64.b64encode(BILAN_POD.encode()).decode()}],
                                         "resources": RESSOURCES, "securityContext": sc,
                                         "volumeMounts": [{"name": "scripts", "mountPath": "/tekton/scripts"}]}],
                     "containers": [{"name": "step-" + p["name"], "image": p["image"], "command": ["/bin/sh", "-c", lancer],
                                     "env": env, "resources": RESSOURCES, "securityContext": sc, "volumeMounts": montages}],
                     "volumes": volumes}}
    pvc = {"apiVersion": "v1", "kind": "PersistentVolumeClaim", "metadata": {"name": NOM_PVC, "namespace": "builds"},
           "spec": {"accessModes": ["ReadWriteOnce"], "resources": {"requests": {"storage": PVC_TAILLE}}}}
    o = C / "pod"
    o.mkdir(parents=True, exist_ok=True)
    for n, x in (("configmap", cm), ("pvc", pvc), ("pod", pod_)):
        (o / f"{n}.json").write_text(json.dumps(x, indent=1, ensure_ascii=False) + "\n")
        print(f"{n}.json : {x['kind']} {x['metadata']['name']}, sha256 {sha((o / f'{n}.json').read_bytes())[:16]}")
    print(f"script placé (script_tekton de la tâche rendue) : sha256 {sha(s.encode())}")
    print(f"bilan.py : sha256 {sha(BILAN_POD.encode())}")
    print(f"env du pas : {json.dumps(env, ensure_ascii=False)}")
    for l in comparer_pod(pod_):
        print(" ", l)


def repetition_pod(k):
    """Les conteneurs du pod rendu (pod/pod.json) rejoués l'un après l'autre comme le pas : mêmes commandes, variables et montages,
    volumes non ConfigMap partagés entre eux comme dans le pod (PVC compris). Seuls ajouts du banc : ceux de pas() (miroir de Forgejo
    par insteadOf, monté sur /depots) ; /sys n'est pas monté (memory.peak illisible ici, lu dans le pod)."""
    pd = json.loads((C / "pod/pod.json").read_text())
    cm = json.loads((C / "pod/configmap.json").read_text())
    assert (MIROIR / "sample-app.git").is_dir(), "miroir absent : pod.sh miroir"
    base = C / f"repetition-{k}"
    if base.exists():
        shutil.rmtree(base)
    vols = {}
    for v in pd["spec"]["volumes"]:
        if "configMap" not in v:
            assert set(v) - {"name"} <= {"emptyDir", "persistentVolumeClaim"}, v
            vols[v["name"]] = base / v["name"]
            vols[v["name"]].mkdir(parents=True)
            vols[v["name"]].chmod(0o777)

    def items(v):
        if v["configMap"]["name"] == "ca-poc":
            assert "items" not in v["configMap"]
            return {"ca.crt": (pathlib.Path.home() / ".cache/supply-chain-poc/08/pki/ca-poc.crt").read_bytes()}
        assert v["configMap"]["name"] == cm["metadata"]["name"], v
        return {i["path"]: cm["data"][i["key"]] for i in v["configMap"]["items"]}
    for c in pd["spec"]["initContainers"] + pd["spec"]["containers"]:
        n = Noeud(f"repetition-{k}-{c['name']}")
        try:
            for m in c["volumeMounts"]:
                v = next(x for x in pd["spec"]["volumes"] if x["name"] == m["name"])
                n.lier(n.configmap(m["name"], items(v)) if "configMap" in v else vols[m["name"]], m["mountPath"].lstrip("/"), ro=m.get("readOnly", False))
            env = env_image() | {e["name"]: e["value"] for e in c.get("env", [])}
            if c["name"].startswith("step-"):
                n.lier(MIROIR, "depots", ro=True)
                env |= {"GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "url.file:///depots/sample-app.git.insteadOf", "GIT_CONFIG_VALUE_0": DEPOT}
            q = n.lancer(c["command"], env)
            print(f"## {c['name']} : code {q.returncode}")
            for l in (q.stdout + q.stderr).decode().strip().split("\n"):
                print("  |", l)
        finally:
            n.fin()


def comparer_pod(pod_):
    """Champs du pod d'essai face au pod de la version 1 en service (f2-prefetch-1-prefetch-pod, copie de pod-releve-1)."""
    s = json.loads((C / "pod/service-pod.json").read_text())
    e, t = pod_["spec"], s["spec"]
    pas_ = next(c for c in t["containers"] if c["name"] == "step-prefetch")
    mien = e["containers"][0]
    r = []
    for k in ("serviceAccountName", "nodeSelector", "tolerations", "securityContext", "runtimeClassName", "hostNetwork", "hostPID", "hostIPC",
              "automountServiceAccountToken", "restartPolicy", "activeDeadlineSeconds", "affinity"):
        a, b = e.get(k), t.get(k)
        if k == "tolerations":
            b = [x for x in b if x.get("key") == "zone"]
        r.append(f"spec.{k} : {'égal' if a == b else f'essai {json.dumps(a)} ; service {json.dumps(b)}'}")
    for k in ("image", "securityContext", "workingDir"):
        a, b = mien.get(k), pas_.get(k)
        r.append(f"pas.{k} : {'égal' if a == b else f'essai {json.dumps(a)} ; service {json.dumps(b)}'}")
    noms = lambda c: sorted(v["name"] for v in c.get("env", []))
    r.append(f"pas.env (noms) : essai {noms(mien)} ; service {noms(pas_)}")
    m = lambda c: sorted((v["mountPath"], bool(v.get("readOnly"))) for v in c["volumeMounts"])
    r.append(f"pas.volumeMounts absents de l'essai : {sorted(set(m(pas_)) - set(m(mien)))}")
    r.append(f"pas.volumeMounts ajoutés par l'essai : {sorted(set(m(mien)) - set(m(pas_)))}")
    r.append(f"pas.resources : essai {json.dumps(mien['resources'])} ; service {json.dumps(pas_.get('resources'))}")
    r.append(f"images du pod : essai {sorted({c['image'] for c in e['initContainers'] + e['containers']})}")
    r.append(f"labels : essai {pod_['metadata']['labels']} ; service tekton.dev/task={s['metadata']['labels'].get('tekton.dev/task')}")
    return r


# --- second pod d'essai : publier-fermeture (variante qui garde bom.json) ; lit le PVC du premier, écrit dans Zot (pod.sh, sur accord) ---

VARIANTE_PUBLIER = ICI / "tache/publier-fermeture.yaml"
SIGNEE_PUBLIER = POC / "bricks/08-trust-plane/politique/taches/publier-fermeture.signee.yaml"
NOM_POD2 = "essai-publier-fermeture"                              # absent au relevé (pod-releve-publier-1)
DEPOT_ESSAI = "sc-stockage.poc.test:5000/builds/fermetures/essai"   # dépôt d'essai de la brique 03 (prefetch.sh compte) : 1 tag (chains) au relevé
IMAGE_PLACE = ("sc-stockage.poc.test:5000/amont/rancher/mirrored-library-busybox"   # place-scripts du pod de référence (pod-releve-publier-1)
               "@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f")

BILAN_POD2 = r'''# Bilan du second pod d'essai, avant puis après le script inchangé de la variante. Dans /etc/zot, seuls les noms sont lus.
f=/workspace/sortie/fermeture
case $1 in
avant)
  echo "avant : montage de /workspace/sortie : $(grep ' /workspace/sortie ' /proc/self/mounts | cut -d' ' -f4 | cut -d, -f1)"
  echo "avant : fichiers de la fermeture (sha256) :"
  cd "$f" || exit 1
  find . -type f | sed 's#^\./##' | LC_ALL=C sort | while read -r p; do echo "  $p $(sha256sum < "$p" | cut -c1-64)"; done
  echo "avant : /etc/zot : $(ls /etc/zot | tr '\n' ' '); /layout : $(ls -A /layout | wc -l) entrée(s) ; /tekton/results : $(ls -A /tekton/results | wc -l) fichier(s)"
  ;;
apres)
  for r in IMAGE_URL IMAGE_DIGEST; do echo "après : résultat $r : $(cat /tekton/results/$r 2>/dev/null || echo absent)"; done
  echo "après : index du layout local : $(cat /layout/f/index.json 2>/dev/null || echo absent)"
  for m in memory.peak memory.max; do echo "après : $m : $(cat /sys/fs/cgroup/$m 2>/dev/null || echo illisible)"; done
  echo "BILAN|pod2|code $2"
  ;;
esac
'''


def tache_publier():
    """La variante, @OUTILS@ remplacé par l'image de la tâche signée du service (une seule référence)."""
    import yaml
    img = sorted(set(re.findall(r"sc-stockage\.poc\.test:5000/plateforme/outils-horodatage@sha256:[0-9a-f]{64}", SIGNEE_PUBLIER.read_text())))
    assert len(img) == 1, img
    t = yaml.safe_load(VARIANTE_PUBLIER.read_text().replace("@OUTILS@", img[0]))
    assert [p["name"] for p in t["spec"]["steps"]] == ["publier"]
    return t


def pod_publier():
    """Second pod d'essai, rendu depuis la variante comme le premier depuis sa tâche : script placé par un conteneur d'initialisation
    (image de place-scripts du service), /tekton/results, PVC du premier pod en lecture seule sur /workspace/sortie (workspace
    readOnly de la tâche), secret zot-fermetures et ca-poc comme la tâche. Écrit dans ~/.cache/supply-chain-argo-l3/tache/pod2."""
    import base64
    t = tache_publier()
    s = script_tekton(t)
    p, gt = t["spec"]["steps"][0], t["spec"]["stepTemplate"]
    env = [{"name": v["name"], "value": v["value"].replace("$(params.depot)", DEPOT_ESSAI)} for v in p["env"]]
    assert not any("$(" in v["value"] for v in env) and [v["name"] for v in env] == ["DEPOT"]
    montages = p["volumeMounts"] + [{"name": "sortie", "mountPath": "/workspace/sortie", "readOnly": True},
                                    {"name": "resultats", "mountPath": "/tekton/results"},
                                    {"name": "scripts", "mountPath": "/tekton/scripts", "readOnly": True}]
    volumes = t["spec"]["volumes"] + [{"name": "sortie", "persistentVolumeClaim": {"claimName": NOM_PVC, "readOnly": True}},
                                      {"name": "resultats", "emptyDir": {}}, {"name": "scripts", "emptyDir": {}}]
    placer = ('echo "$SCRIPT" | base64 -d > /tekton/scripts/script-0 && echo "$BILAN" | base64 -d > /tekton/scripts/bilan.sh'
              ' && chmod 555 /tekton/scripts/script-0 && sha256sum /tekton/scripts/script-0 /tekton/scripts/bilan.sh')
    lancer = "/busybox/sh /tekton/scripts/bilan.sh avant; /tekton/scripts/script-0; c=$?; /busybox/sh /tekton/scripts/bilan.sh apres $c; exit $c"
    for x in (placer, lancer):
        assert "$(" not in x, "substitution de kubelet possible"
    sc_place = {"allowPrivilegeEscalation": False, "capabilities": {"drop": ["ALL"]}, "runAsNonRoot": True, "seccompProfile": {"type": "RuntimeDefault"}}
    pod_ = {"apiVersion": "v1", "kind": "Pod",
            "metadata": {"name": NOM_POD2, "namespace": "builds", "labels": {"tekton.dev/task": "publier-fermeture"}},
            "spec": {"restartPolicy": "Never", "serviceAccountName": "build", "activeDeadlineSeconds": 900,
                     "nodeSelector": {"zone": "build"},
                     "tolerations": [{"effect": "NoSchedule", "key": "zone", "operator": "Equal", "value": "build"}],
                     "securityContext": {"runAsNonRoot": True, "runAsUser": 65532, "seccompProfile": {"type": "RuntimeDefault"}},
                     "initContainers": [{"name": "placer", "image": IMAGE_PLACE, "command": ["sh", "-c", placer],
                                         "env": [{"name": "SCRIPT", "value": base64.b64encode(s.encode()).decode()},
                                                 {"name": "BILAN", "value": base64.b64encode(BILAN_POD2.encode()).decode()}],
                                         "resources": RESSOURCES, "securityContext": sc_place,
                                         "volumeMounts": [{"name": "scripts", "mountPath": "/tekton/scripts"}]}],
                     "containers": [{"name": "step-" + p["name"], "image": p["image"], "command": ["/busybox/sh", "-c", lancer],
                                     "env": env, "resources": RESSOURCES, "securityContext": gt["securityContext"], "volumeMounts": montages}],
                     "volumes": volumes}}
    o = C / "pod2"
    o.mkdir(parents=True, exist_ok=True)
    (o / "pod.json").write_text(json.dumps(pod_, indent=1, ensure_ascii=False) + "\n")
    print(f"pod.json : Pod {NOM_POD2}, sha256 {sha((o / 'pod.json').read_bytes())[:16]}")
    print(f"variante : {VARIANTE_PUBLIER.relative_to(POC.parent)}, sha256 {sha(VARIANTE_PUBLIER.read_bytes())[:16]} ; image {p['image']}")
    print(f"script placé (script_tekton de la variante) : sha256 {sha(s.encode())}")
    print(f"bilan.sh : sha256 {sha(BILAN_POD2.encode())}")
    print(f"env du pas : {json.dumps(env, ensure_ascii=False)}")
    for l in comparer_pod_publier(pod_):
        print(" ", l)


def comparer_pod_publier(pod_):
    """Champs du second pod face au pod de publier-fermeture en service (f2-prefetch-1-publier-pod, copie de pod-releve-publier-1)."""
    s = json.loads((C / "pod2/service-pod.json").read_text())
    e, t = pod_["spec"], s["spec"]
    pas_ = next(c for c in t["containers"] if c["name"] == "step-publier")
    place = next(c for c in t["initContainers"] if c["name"] == "place-scripts")
    mien, pl = e["containers"][0], e["initContainers"][0]
    r = []
    for k in ("serviceAccountName", "nodeSelector", "tolerations", "securityContext", "runtimeClassName", "hostNetwork", "hostPID", "hostIPC",
              "automountServiceAccountToken", "restartPolicy", "activeDeadlineSeconds", "affinity", "hostAliases", "dnsPolicy"):
        a, b = e.get(k), t.get(k)
        if k == "tolerations":
            b = [x for x in b if x.get("key") == "zone"]
        r.append(f"spec.{k} : {'égal' if a == b else f'essai {json.dumps(a)} ; service {json.dumps(b)}'}")
    for k in ("image", "securityContext", "workingDir"):
        a, b = mien.get(k), pas_.get(k)
        r.append(f"pas.{k} : {'égal' if a == b else f'essai {json.dumps(a)} ; service {json.dumps(b)}'}")
    r.append(f"placer face à place-scripts : image {'égale' if pl['image'] == place['image'] else 'DIFFÉRENTE'} ; securityContext "
             f"{'égal' if pl['securityContext'] == place.get('securityContext') else 'DIFFÉRENT'}")
    r.append(f"pas.env : essai {[(v['name'], v['value']) for v in mien['env']]} ; service {[(v['name'], v.get('value')) for v in pas_.get('env', [])]}")
    m = lambda c: sorted((v["mountPath"], bool(v.get("readOnly"))) for v in c["volumeMounts"])
    r.append(f"pas.volumeMounts absents de l'essai : {sorted(set(m(pas_)) - set(m(mien)))}")
    r.append(f"pas.volumeMounts ajoutés par l'essai : {sorted(set(m(mien)) - set(m(pas_)))}")
    src = lambda v: {k: x for k, x in v.items() if k != "name"}
    vs, ve = {v["name"]: src(v) for v in t["volumes"]}, {v["name"]: src(v) for v in e["volumes"]}
    for n in ("ca-poc", "zot", "layout"):
        r.append(f"volume {n} : {'égal' if vs.get(n) == ve.get(n) else f'essai {json.dumps(ve.get(n))} ; service {json.dumps(vs.get(n))}'}")
    ws = next(v for v in t["volumes"] if "persistentVolumeClaim" in v)
    r.append(f"workspace sortie : essai PVC {NOM_PVC} (readOnly {ve['sortie']['persistentVolumeClaim'].get('readOnly')}) ; service PVC "
             f"{ws['persistentVolumeClaim']['claimName']} (readOnly {ws['persistentVolumeClaim'].get('readOnly')}), montage du pas en lecture seule "
             f"{next(x.get('readOnly') for x in pas_['volumeMounts'] if x['mountPath'] == '/workspace/sortie')}")
    r.append(f"pas.resources : essai {json.dumps(mien['resources'])} ; service {json.dumps(pas_.get('resources'))}")
    r.append(f"labels : essai {pod_['metadata']['labels']} ; service tekton.dev/task={s['metadata']['labels'].get('tekton.dev/task')}")
    return r


# --- signature locale des deux tâches (signature.sh : répétition à clé jetable, puis clé des tâches sur accord) ---

def a_signer(dossier):
    """Les deux objets à signer, rendus comme pour les pods d'essai : prefetch-gomod (rendre()) et la variante de publier-fermeture
    (tache_publier()), un fichier YAML chacun ; la ConfigMap du code à côté (JSON). Imprime l'empreinte de chaque fichier."""
    import yaml
    d = pathlib.Path(dossier)
    d.mkdir(parents=True, exist_ok=True)
    cm, t1, _ = rendre()
    for n, t in (("prefetch-gomod", t1), ("publier-fermeture", tache_publier())):
        assert t["metadata"]["name"] == n and len(t["spec"]["steps"]) == 1
        f = d / f"{n}.yaml"
        f.write_text(yaml.safe_dump(t, sort_keys=False, allow_unicode=True))
        print(f"RENDU|{n}|{sha(f.read_bytes())}")
    (d / "configmap.json").write_text(json.dumps(cm, ensure_ascii=False, indent=1) + "\n")
    print(f"CONFIGMAP|{cm['metadata']['name']}|{len(cm['data'])} fichiers")


def cm_egale(deploye, rendu):
    """ConfigMap lue dans le cluster (kubectl -o json) face au rendu : nom, immuable, données à l'octet."""
    a, b = (json.loads(pathlib.Path(x).read_text()) for x in (deploye, rendu))
    print(f"CM|{a['metadata']['name']}|nom {'égal' if a['metadata']['name'] == b['metadata']['name'] else 'DIFFÉRENT'}"
          f"|immuable {a.get('immutable')}|données {'égales' if a.get('data') == b['data'] else 'DIFFÉRENTES'}")


def normaliser(t):
    """Tâche sans sa signature, ni les champs vides que tkn écrit (« resources: {} », « description: "" », annotations vides :
    normaliser() de m1b-signature.sh, mesuré au banc du 18/11) ; rend aussi la liste des chemins retirés."""
    retires = []

    def net(x, ch=""):
        if isinstance(x, dict):
            r = {}
            for k, v in x.items():
                if (k == "resources" and v == {}) or (k == "description" and v == ""):
                    retires.append(f"{ch}.{k}")
                    continue
                r[k] = net(v, f"{ch}.{k}")
            return r
        if isinstance(x, list):
            return [net(v, f"{ch}[{i}]") for i, v in enumerate(x)]
        return x

    t = json.loads(json.dumps(t))
    a = t["metadata"].get("annotations", {})
    if a.pop("tekton.dev/signature", None) is not None:
        retires.append(".metadata.annotations.tekton.dev/signature")
    if "annotations" in t["metadata"] and not a:
        del t["metadata"]["annotations"]
        retires.append(".metadata.annotations")
    return net(t), retires


def ecarts(x, y, ch=""):
    if type(x) is not type(y):
        return [(ch, x, y)]
    if isinstance(x, dict):
        return [e for k in sorted(set(x) | set(y)) for e in ecarts(x.get(k, "<absent>"), y.get(k, "<absent>"), f"{ch}.{k}")]
    if isinstance(x, list):
        if len(x) != len(y):
            return [(f"{ch} (longueur)", len(x), len(y))]
        return [e for i, (u, v) in enumerate(zip(x, y)) for e in ecarts(u, v, f"{ch}[{i}]")]
    return [] if x == y else [(ch, x, y)]


def egale_signee(signee, rendu):
    """Tâche signée par tkn face au fichier rendu qu'il a reçu : égales une fois normalisées (signature et champs vides retirés)."""
    import yaml
    (a, ra), (b, rb) = (normaliser(yaml.safe_load(pathlib.Path(x).read_text())) for x in (signee, rendu))
    e = ecarts(a, b)
    print(f"EGALE|{a['metadata']['name']}|{'égale' if not e else f'{len(e)} écart(s)'}|retirés de la signée {ra}|retirés du rendu {rb}")
    for ch, u, v in e[:20]:
        print(f"  {ch} : {str(u)[:100]!r} -> {str(v)[:100]!r}")


def ecarts_taches(a_, b_):
    """Deux tâches (version en service signée, puis la nouvelle) : chaque champ qui diffère une fois normalisées, par son chemin."""
    import yaml
    (a, _), (b, _) = (normaliser(yaml.safe_load(pathlib.Path(x).read_text())) for x in (a_, b_))
    e = ecarts(a, b)
    print(f"ECARTS|{b['metadata']['name']}|{len(e)}")
    for ch, u, v in e:
        if ch.endswith(".script"):
            lu, lv = u.split("\n"), v.split("\n")
            print(f"  {ch} : {len([l for l in lu if l not in lv])} ligne(s) ôtée(s), {len([l for l in lv if l not in lu])} ajoutée(s)")
            for l in [l for l in lu if l not in lv]:
                print(f"    - {l[:140]}")
            for l in [l for l in lv if l not in lu]:
                print(f"    + {l[:140]}")
        else:
            print(f"  {ch} : {json.dumps(u, ensure_ascii=False)[:140]} -> {json.dumps(v, ensure_ascii=False)[:140]}")


def scripts(*fichiers):
    """Pour chaque tâche : nom, script du pas (brut, puis placé comme dans les pods d'essai : script_tekton), image, ConfigMaps montées."""
    import yaml
    for f in fichiers:
        t = yaml.safe_load(pathlib.Path(f).read_text())
        assert len(t["spec"]["steps"]) == 1
        p = t["spec"]["steps"][0]
        cms = sorted(v["configMap"]["name"] for v in t["spec"].get("volumes", []) if "configMap" in v)
        print(f"SCRIPT|{t['metadata']['name']}|brut {sha(p['script'].encode())}|placé {sha(script_tekton(t).encode())}|image {p['image']}"
              f"|configmaps {','.join(cms)}")


# --- refus attendus ---

def cas():
    c1, c2 = depot()
    cm, tache, _ = rendre()
    items = {i["path"]: cm["data"][i["key"]] for i in next(v for v in tache["spec"]["volumes"] if v["name"] == "code")["configMap"]["items"]}
    altere = dict(items)
    altere["verrous/commun.py"] = altere["verrous/commun.py"] + "\n"
    L = [("commit court", "abc", DEPOT, None, None, False),
         ("commit non hexadécimal", "g" * 40, DEPOT, None, None, False),
         ("dépôt hors de Forgejo", c1, "https://github.com/go-chi/chi.git", None, None, False),
         ("dépôt Forgejo sans .git", c1, "https://sc-stockage.poc.test:3000/workspace/sample-app", None, None, False),
         ("workspace déjà rempli", c1, DEPOT, None, lambda s: (s / "fermeture").mkdir(), False),
         ("dépôt au nom vide (ajout de la correction 15)", c1, "https://sc-stockage.poc.test:3000/.git", None, None, False),
         ("code altéré d'un octet", c1, DEPOT, altere, None, False),
         ("commit absent du dépôt", "0" * 40, DEPOT, None, None, False),
         ("go.sum altéré (h1 du zip)", c2, DEPOT, None, None, True)]
    for i, (quoi, commit, dep, it, avant, reseau) in enumerate(L):
        code, out, err, res, sortie, tmp = pas(f"cas-{i}", commit, dep, it, avant, reseau)
        clone = (tmp / "depot").exists() or (tmp / "src").exists()   # /tmp/depot jusqu'à la correction 15, /tmp/src/<nom> ensuite
        f = sortie / "fermeture"
        ecrits = sorted(p.relative_to(f).as_posix() for p in f.rglob("*") if p.is_file()) if f.exists() else []
        der = [l for l in (out + err).strip().split("\n") if l][-3:]
        print(f"CAS|{quoi}|code {code}|cloné {'oui' if clone else 'non'}|résultats {sorted(res)}|écrits {len(ecrits)}|{' / '.join(der)[:300]}")


# --- comparaison de deux passages, digest comme publier-fermeture ---

def digest_publie(f, oras, layout):
    """Commande de publier-fermeture : un fichier par couche, triés (LC_ALL=C), bom.json hors des couches, date fixe, layout OCI local."""
    fs = sorted((p.relative_to(f).as_posix() for p in f.rglob("*") if p.is_file() and p.name != "bom.json"), key=lambda s: s.encode())
    a = [oras, "push", "--no-tty", "--oci-layout", "--format", "go-template={{.digest}}", "--artifact-type", "application/vnd.supply-chain.deps-closure.v1",
         "--annotation", "org.opencontainers.image.created=1970-01-01T00:00:00Z", f"{layout}:fermeture", *[f"{x}:application/vnd.supply-chain.deps-closure.file.v1" for x in fs]]
    return subprocess.run(a, cwd=f, check=True, capture_output=True, text=True, env={"HOME": str(C / "githome"), "PATH": "/usr/bin:/bin"}).stdout.strip(), fs


def comparer(a, b):
    oras = os.environ["TACHE_ORAS"]
    fa, fb = C / f"passage-{a}/v/sortie/fermeture", C / f"passage-{b}/v/sortie/fermeture"
    x, y = arbre(fa), arbre(fb)
    print(f"arbres : {len(x)} et {len(y)} fichiers, {'ÉGAUX' if x == y else 'DIFFÉRENTS'} ; différents : {sorted(k for k in set(x) | set(y) if x.get(k) != y.get(k))}")
    for k, f in ((a, fa), (b, fb)):
        lay = C / f"layout-{k}"
        if lay.exists():
            shutil.rmtree(lay)
        d, fs = digest_publie(f, oras, lay)
        print(f"digest publié ({k}) : {d} ; {len(fs)} couches : {fs}")
    print(f"oras : {subprocess.run([oras, 'version'], capture_output=True, text=True).stdout.split(chr(10))[0]}")
    j = json.loads((fa / "fermeture.json").read_text())
    print(f"fermeture.json : clés {sorted(j)} ; adresses {sorted({x['url'] for x in j['fichiers']})} ; refus {j['refus']}")


# --- consommateur : construire-image, hors réseau ---

def dockerfile():
    import yaml
    t = yaml.safe_load(CONSTRUIRE.read_text().replace("@OUTILS@", "x").replace("@BUILDKIT@", "x"))
    s = next(p for p in t["spec"]["steps"] if "cat > /tmp/df/Dockerfile" in p["script"])["script"]
    d = s.split("cat > /tmp/df/Dockerfile <<'FIN'\n", 1)[1].split("\nFIN\n", 1)[0] + "\n"
    assert sha(d.encode()) == "d56985c19fe26f361b824ac7de71b88590310356fcbba0bc4842323c200b0619", "Dockerfile différent de celui que la tâche contrôle"
    run = re.search(r"RUN --network=none --mount=type=bind,from=deps,target=/deps \\\n\s+(.*?)\n\n", d, re.S).group(1)
    return " ".join(l.strip().rstrip("\\").strip() for l in run.split("\n"))


def env_builder():
    t = BUILDER.read_text()
    bloc = t.split("ENV ", 1)[1]
    return dict(re.findall(r"([A-Z_]+)=(\S+)", bloc))


def construire(nom, fermeture, commande, c1, bom=False):
    """bom : fermeture comme oras la tire sous la forme A du SBOM signé (26/11), bom.json compris à la racine de /deps."""
    n = Noeud(nom, reseau=False)
    try:
        deps = n.T / "deps"
        for p in fermeture.rglob("*"):
            if p.is_file() and (bom or p.name != "bom.json"):
                q = deps / p.relative_to(fermeture)
                q.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(p, q)
        src = n.T / "src"
        src.mkdir()
        subprocess.run(f"/usr/bin/git --git-dir={C / 'depots/sample-app.git'} archive {c1} | tar -x -C {src}", shell=True, check=True,
                       env={"HOME": str(C / "githome"), "GIT_CONFIG_NOSYSTEM": "1", "PATH": "/usr/bin:/bin"})
        # Correction du banc après le passage consommer-1 (T4) : en service, web/dist vient d'un autre artefact (preparer-entrees le tire
        # de Zot) et main.go l'embarque. Ici : le web/dist construit par sample_app.py, contrôlé par ses empreintes de référence (REF).
        (src / "web/dist").mkdir(parents=True)
        for nom, h in WEB_DIST.items():
            b = (WEB_DIST_SOURCE / nom).read_bytes()
            assert sha(b) == h, f"web/dist/{nom} : {sha(b)}"
            (src / "web/dist" / nom).write_bytes(b)
        tmp, out = n.vide("tmp"), n.vide("out")
        n.lier(deps, "deps", ro=True)
        n.lier(src, "src", ro=True)
        n.lier(tmp, "tmp")
        n.lier(out, "out")
        q = n.lancer(["/bin/sh", "-c", commande], env_builder(), wd="/src")
        b = out / "sample-app"
        return q.returncode, (q.stdout + q.stderr).decode(), sha(b.read_bytes()) if b.exists() else None
    finally:
        n.fin()


def consommer(ref="passage-1", bom=""):
    assert bom in ("", "avec-bom"), bom
    print(f"/deps : {'bom.json COMPRIS (forme A : couche de la fermeture)' if bom else 'sans bom.json (publier-fermeture du service)'}")
    c1, _ = depot()
    cmd = dockerfile()
    print(f"commande du Dockerfile (sha256 d56985c1 contrôlé) : {cmd}")
    print(f"variables de l'image de build (Dockerfile.builder de cette branche) : {env_builder()}")
    notre = C / ref / "v/sortie/fermeture"
    gp = "GOPROXY=file:///deps/deps/gomod/pkg/mod/cache/download"
    assert cmd.count(gp) == 1
    hermeto = (notre / "deps/gomod").is_dir()   # correction 15 : arborescence de Hermeto, commande sans retouche
    nous = cmd if hermeto else cmd.replace(gp, "GOPROXY=file:///deps/deps/go")
    print(f"notre fermeture : {ref}, {'arborescence de Hermeto, commande sans retouche' if hermeto else 'deps/go, GOPROXY retouché'}")
    alt = C / "fermeture-alteree"
    if alt.exists():
        shutil.rmtree(alt)
    shutil.copytree(notre, alt, symlinks=True)
    z = next(alt.rglob("*.zip"))
    b = bytearray(z.read_bytes())
    b[len(b) // 2] ^= 1
    z.write_bytes(bytes(b))
    # Ajout après consommer-1 : un zip valide au contenu changé (un octet ajouté à un .go), que seul go.sum peut refuser.
    import io, zipfile
    val = C / "fermeture-zip-valide"
    if val.exists():
        shutil.rmtree(val)
    shutil.copytree(notre, val, symlinks=True)
    z = next(val.rglob("*.zip"))
    s, d = zipfile.ZipFile(io.BytesIO(z.read_bytes())), io.BytesIO()
    with zipfile.ZipFile(d, "w", zipfile.ZIP_DEFLATED) as w:
        change = None
        for i in s.infolist():
            x = s.read(i)
            if change is None and i.filename.endswith(".go"):
                change, x = i.filename, x + b"\n"
            w.writestr(i, x)
    z.write_bytes(d.getvalue())
    print(f"zip valide changé : {change}")
    for quoi, f, c in (("Hermeto (f-1 du service, 23/11 ; « 03/11 » dans consommer-1 et -2 : erreur d'étiquette)", HERMETO_F, cmd), (f"fermer.py ({ref})", notre, nous), ("fermer.py, zip altéré d'un bit", alt, nous),
                       ("fermer.py, zip valide au contenu changé", val, nous)):
        code, sortie, h = construire("consommer", f, c, c1, bom=bool(bom))
        print(f"CONSTRUCTION|{quoi}|code {code}|binaire {h}|{' / '.join(l for l in sortie.strip().split(chr(10)) if l)[-300:]}")
    zh = {p.relative_to(HERMETO_F / "deps/gomod/pkg/mod/cache/download").as_posix(): sha(p.read_bytes()) for p in HERMETO_F.rglob("*") if p.is_file() and p.suffix in (".zip", ".mod")}
    zn = {p.relative_to(notre / ("deps/gomod/pkg/mod/cache/download" if hermeto else "deps/go")).as_posix(): sha(p.read_bytes()) for p in notre.rglob("*") if p.is_file() and p.suffix in (".zip", ".mod")}
    print(f"zip et mod : Hermeto {zh} ; nous {zn} ; {'ÉGAUX' if zh == zn else 'DIFFÉRENTS'}")


# --- proxy fichier au chemin de Hermeto, commande sans retouche (ajouté après cachemod-1, T7) ---

def chemin():
    c1, _ = depot()
    cmd = dockerfile()
    notre = C / "passage-1/v/sortie/fermeture"
    h = C / "fermeture-chemin-hermeto"
    if h.exists():
        shutil.rmtree(h)
    (h / "deps/gomod/pkg/mod/cache").mkdir(parents=True)
    shutil.copytree(notre / "deps/go", h / "deps/gomod/pkg/mod/cache/download")
    shutil.copy2(notre / "fermeture.json", h / "fermeture.json")
    print(f"fichiers : {sorted(p.relative_to(h).as_posix() for p in h.rglob('*') if p.is_file())}")
    code, sortie, b = construire("consommer", h, cmd, c1)
    print(f"CONSTRUCTION|fermer.py au chemin de Hermeto, commande du Dockerfile sans retouche|code {code}|binaire {b}|"
          f"{' / '.join(l for l in sortie.strip().split(chr(10)) if l)[-300:]}")
    # npm : octets de marked chez Hermeto (f-hote) et chez nous (fermeture sample-app en cache, faite par un code antérieur à 304aea5b)
    a = HERMETO_F.parent / "f-hote/deps/npm/marked-16.4.1.tgz"
    n = pathlib.Path.home() / ".cache/supply-chain-argo-l3/fermetures/sample-app/fermeture/deps/npm/marked/-/marked-16.4.1.tgz"
    print(f"npm marked : Hermeto {a.relative_to(HERMETO_F.parent)} {sha(a.read_bytes())[:16]} ; nous deps/npm/marked/-/marked-16.4.1.tgz {sha(n.read_bytes())[:16]} ; "
          f"{'mêmes octets' if a.read_bytes() == n.read_bytes() else 'DIFFÉRENTS'}")


# --- second mode : cache de modules (preparer-deb, preparer-rpm), ajouté après consommer-2 ---

DEB = POC / "bricks/06-deb-sbuild/deb/preparer-deb.yaml"
RPM = POC / "bricks/05-rpm-mock/construction/preparer-rpm.yaml"


def lignes_assemblage(f):
    """Les lignes Go de l'étape assemblage, de l'export à l'écho du nombre de fichiers de vendor/, telles que dans le YAML."""
    import yaml
    t = yaml.safe_load(f.read_text().replace("@PREFETCH@", "x").replace("@OUTILS@", "x"))
    s = next(p for p in t["spec"]["steps"] if p["name"] == "assemblage")["script"].split("\n")
    i = next(k for k, l in enumerate(s) if l.startswith("export HOME=/tmp GOTOOLCHAIN=local GOPROXY=off"))
    j = next(k for k, l in enumerate(s) if l.startswith('echo "$(go version) : vendor/ reconstitué'))
    assert s[1] == "set -eu" and s[2] == "e=$(workspaces.sortie.path)/entrees" and i == 3, s[:4]
    return [s[1], s[2]] + s[i:j + 1]   # set -eu ; e=… ; export… … echo


def cachemod(ref="passage-1"):
    c1, _ = depot()
    a, b = lignes_assemblage(DEB), lignes_assemblage(RPM)
    print(f"lignes de preparer-deb et de preparer-rpm : {'identiques' if a == b else 'DIFFÉRENTES'}")
    script = "#!/bin/sh\n" + "\n".join(a).replace("$(workspaces.sortie.path)", "/workspace/sortie") + "\n"
    assert "$(" not in script.replace("$(go version)", "").replace("$(find ", ""), script
    print(script)
    f = C / ref / "v/sortie/fermeture"
    if (f / "deps/gomod").is_dir():   # correction 15 : copie telle quelle, aucun rangement du banc
        nous = (f"fermer.py ({ref}), deps/gomod/pkg/mod tel quel", lambda d: shutil.copytree(f / "deps/gomod/pkg/mod", d))
    else:
        nous = ("fermer.py au chemin de Hermeto (deps/go/* sous cache/download)", lambda d: shutil.copytree(f / "deps/go", d / "cache/download"))
    for quoi, remplir in (("Hermeto (f-1 du service, 23/11)", lambda d: shutil.copytree(HERMETO_F / "deps/gomod/pkg/mod", d)), nous):
        n = Noeud("cachemod", reseau=False)
        try:
            sortie = n.vide("sortie")
            e = sortie / "entrees"
            remplir(e / "sources/deps/gomod/pkg/mod")
            src = e / "src"
            src.mkdir(parents=True)
            subprocess.run(f"/usr/bin/git --git-dir={C / 'depots/sample-app.git'} archive {c1} | tar -x -C {src}", shell=True, check=True,
                           env={"HOME": str(C / "githome"), "GIT_CONFIG_NOSYSTEM": "1", "PATH": "/usr/bin:/bin"})
            subprocess.run(["chmod", "-R", "a+rwX", str(sortie)], check=True)
            scr = n.vide("scripts")
            (scr / "script-0").write_text(script)
            (scr / "script-0").chmod(0o755)
            n.lier(n.vide("tmp"), "tmp")
            n.lier(sortie, "workspace/sortie")
            n.lier(scr, "tekton/scripts", ro=True)
            q = n.lancer(["/tekton/scripts/script-0"], env_image())
            v = src / "vendor"
            arb = arbre(v) if v.exists() else {}
            print(f"CACHEMOD|{quoi}|code {q.returncode}|vendor/ {len(arb)} fichiers, empreinte {sha(json.dumps(arb, sort_keys=True).encode())[:16]}|"
                  f"{' / '.join(l for l in (q.stdout + q.stderr).decode().strip().split(chr(10)) if l)[-300:]}")
        finally:
            n.fin()


def verif(*noms):
    """Lectures des sorties déjà produites (par défaut passage 1 et cas 7), journalisées au lieu d'être faites à la main."""
    for nom in noms or ("passage-1", "cas-7"):
        f = C / nom / "v/sortie/fermeture"
        b = json.loads((f / "bom.json").read_text())
        j = json.loads((f / "fermeture.json").read_text())
        print(f"{nom} : fichiers {sorted(p.relative_to(f).as_posix() for p in f.rglob('*') if p.is_file())}")
        print(f"{nom} : metadata.component {json.dumps(b['metadata'].get('component'), ensure_ascii=False)}")
        print(f"{nom} : propriétés de metadata {json.dumps(b['metadata'].get('properties'), ensure_ascii=False)}")
        print(f"{nom} : composants {[(c.get('purl'), [p['value'][:90] for p in c.get('properties', [])]) for c in b['components']]}")
        print(f"{nom} : refus de fermeture.json {j['refus']}")


# --- après la correction 15 : demande de s4b (Go et npm), et l'étape assemblage de deb entière ---

PACKAGING = POC / "packaging"
HERMETO_HOTE = HERMETO_F.parent / "f-hote"   # Hermeto sur l'hôte, gomod et npm (service, 23/11)


def passage_s4b(k):
    c1, _ = depot()
    q = demande_s4b()
    code, out, err, res, sortie, tmp = pas(f"passage-s4b-{k}", c1, paquets=q)
    print(f"demande : {q} ; commit {c1} ; code {code}")
    for l in (out + err).strip().split("\n"):
        print("  |", l)
    print(f"résultats attendus : {res == {'CHAINS-GIT_URL': DEPOT, 'CHAINS-GIT_COMMIT': c1}}")
    a = arbre(sortie / "fermeture")
    for p, h in a.items():
        print(f"  {p} {h[:16]}")
    print(f"BILAN|passage s4b {k}|code {code}|{len(a)} fichiers|empreinte de l'arbre {sha(json.dumps(a, sort_keys=True).encode())[:16]}")


def assemblage(ref="passage-s4b-1", bom=""):
    """L'étape assemblage de preparer-deb, entière (script du YAML, substitution Tekton), dans la racine de l'image @PREFETCH@, hors réseau,
    utilisateur 65532. Entrées : sources = la fermeture comme oras la tire (tous ses fichiers sauf bom.json), src = commit c1 du dépôt local,
    packaging = poc/packaging (debian/ et verrou-deb.txt). Une fois avec la fermeture de Hermeto (f-hote), une fois avec la nôtre.
    bom = « avec-bom » (forme A du SBOM signé, 26/11) : notre fermeture telle qu'oras la tire alors, bom.json compris."""
    import yaml
    assert bom in ("", "avec-bom"), bom
    print(f"notre fermeture : {ref}, {'bom.json COMPRIS (forme A : couche de la fermeture)' if bom else 'sans bom.json (publier-fermeture du service)'}")
    c1, _ = depot()
    t = yaml.safe_load(DEB.read_text().replace("@PREFETCH@", "x").replace("@OUTILS@", "x"))
    s = next(p for p in t["spec"]["steps"] if p["name"] == "assemblage")["script"].replace("$(workspaces.sortie.path)", "/workspace/sortie")
    assert not re.search(r"\$\((params|workspaces|results|context|steps)\.", s), "substitution Tekton manquante"
    print(f"étape assemblage de preparer-deb : {len(s.splitlines())} lignes, sha256 {sha(s.encode())[:16]}")
    for quoi, f in (("Hermeto (f-hote du service, 23/11, gomod et npm)", HERMETO_HOTE), (f"fermer.py ({ref})", C / ref / "v/sortie/fermeture")):
        n = Noeud("assemblage", reseau=False)
        try:
            sortie = n.vide("sortie")
            e = sortie / "entrees"
            for p in sorted(f.rglob("*")):
                if p.is_file() and (p.name != "bom.json" or (bom and f != HERMETO_HOTE)):
                    q = e / "sources" / p.relative_to(f)
                    q.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(p, q)
            src = e / "src"
            src.mkdir(parents=True)
            subprocess.run(f"/usr/bin/git --git-dir={C / 'depots/sample-app.git'} archive {c1} | tar -x -C {src}", shell=True, check=True,
                           env={"HOME": str(C / "githome"), "GIT_CONFIG_NOSYSTEM": "1", "PATH": "/usr/bin:/bin"})
            shutil.copytree(PACKAGING / "debian", e / "packaging/debian")
            shutil.copy2(PACKAGING / "verrou-deb.txt", e / "packaging/verrou-deb.txt")
            subprocess.run(["chmod", "-R", "a+rwX", str(sortie)], check=True)
            scr = n.vide("scripts")
            (scr / "script-0").write_text(s)
            (scr / "script-0").chmod(0o755)
            n.lier(n.vide("tmp"), "tmp")
            n.lier(sortie, "workspace/sortie")
            n.lier(scr, "tekton/scripts", ro=True)
            q = n.lancer(["/tekton/scripts/script-0"], env_image())
            arb = arbre(e)
            fin = " / ".join(l for l in (q.stdout + q.stderr).decode().strip().split("\n") if l)[-400:]
            print(f"ASSEMBLAGE|{quoi}|code {q.returncode}|entrées après l'étape : {len(arb)} fichiers, empreinte {sha(json.dumps(arb, sort_keys=True).encode())[:16]}|"
                  f"sources/ {'retiré' if not (e / 'sources').exists() else 'PRÉSENT'}|{fin}")
        finally:
            n.fin()


# --- essais dans l'image ---

def essais():
    n = Noeud("essais", reseau=False)
    try:
        tmp = n.vide("tmp")
        (tmp / ".cache/supply-chain-argo-l3/fermetures").mkdir(parents=True)
        (tmp / ".cache/supply-chain-argo-l3/hermeto").mkdir(parents=True)
        n.lier(tmp, "tmp")
        n.lier(CORPUS, "tmp/.cache/supply-chain-argo-l3/hermeto", ro=True)
        n.lier(ICI, "banc", ro=True)
        env = env_image() | {"HOME": "/tmp", "PYTHONDONTWRITEBYTECODE": "1"}
        if "FERMER_GIT" in (ICI / "fermer.py").read_text():
            env["FERMER_GIT"] = GIT_NIX   # correction 15 : le git de l'image, nommé ; plus de /usr/bin/git monté par le banc
            print(f"git : FERMER_GIT={GIT_NIX} ; /usr/bin/git non monté")
        else:
            n.lier(n.R / GIT_NIX.lstrip("/"), "usr/bin/git", ro=True)
        for e in ("essai_fermer.py", "essai_lecteurs.py", "mutations.py"):
            q = n.lancer([PY_NIX, "-E", "-s", "-B", e], env, wd="/banc", timeout=7200)
            s = (q.stdout + q.stderr).decode().strip().split("\n")
            print(f"ESSAI|{e}|code {q.returncode}|{' / '.join(s[-4:])[:400]}")
            if q.returncode and e != "mutations.py":
                print("\n".join(s[-60:]))
    finally:
        n.fin()


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[0] == "rendre":
        cm, tache, e = rendre()
        import yaml
        o = C / "rendu"
        o.mkdir(parents=True, exist_ok=True)
        (o / "fermer-gomod.yaml").write_text(yaml.safe_dump_all([cm, tache], sort_keys=False, allow_unicode=True))
        taille = sum(len(k.encode()) + len(v.encode()) for k, v in cm["data"].items())
        print(f"ConfigMap {cm['metadata']['name']} : {len(cm['data'])} fichiers, {taille} octets ({taille * 100 // (1 << 20)} % du plafond)")
        print(f"empreinte du code (ordre fr_FR) : {e} ; dans le script : {'oui' if e in tache['spec']['steps'][0]['script'] else 'NON'}")
        print(f"image : {tache['spec']['steps'][0]['image']}")
        print(f"script de l'étape : sha256 {sha(tache['spec']['steps'][0]['script'].encode())[:16]}")
        for l in comparer_service(tache):
            print(" ", l)
        print(f"rendu : {o / 'fermer-gomod.yaml'}")
    elif a[0] == "racine":
        racine()
    elif a[0] == "passage":
        passage(a[1])
    elif a[0] == "passage_forgejo":
        passage_forgejo(a[1])
    elif a[0] == "pod":
        pod()
    elif a[0] == "pod_publier":
        pod_publier()
    elif a[0] == "repetition_pod":
        repetition_pod(a[1])
    elif a[0] == "cas":
        cas()
    elif a[0] == "comparer":
        comparer(a[1], a[2])
    elif a[0] == "consommer":
        consommer(*a[1:])
    elif a[0] == "essais":
        essais()
    elif a[0] == "cachemod":
        cachemod(*a[1:])
    elif a[0] == "chemin":
        chemin()
    elif a[0] == "passage_s4b":
        passage_s4b(a[1])
    elif a[0] == "assemblage":
        assemblage(*a[1:])
    elif a[0] == "verif":
        verif(*a[1:])
    elif a[0] == "comparer_rendus":
        comparer_rendus(a[1], a[2])
    elif a[0] == "a_signer":
        a_signer(a[1])
    elif a[0] == "cm_egale":
        cm_egale(a[1], a[2])
    elif a[0] == "egale_signee":
        egale_signee(a[1], a[2])
    elif a[0] == "ecarts_taches":
        ecarts_taches(a[1], a[2])
    elif a[0] == "scripts":
        scripts(*a[1:])
