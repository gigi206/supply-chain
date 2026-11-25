"""Essai dans un pod, à sec : couche de l'image (reproductible), ConfigMaps immuables et Job dérivé de celui en service (porte-job.yaml).
N'applique rien et ne touche à aucun cluster ni registre. Usage : /usr/bin/python3 -I pod.py <cache> <cosign> <dossier de sortie>
Le Job ne change que ce qui appelait ec : le conteneur d'initialisation porte (verdict dans /partage/ec.json, que horodatage.sh lit tel
quel), le conteneur scan, et un conteneur conclure (le Job échoue sur un refus ; aujourd'hui le succès d'ec se lit dans son journal)."""
import copy, hashlib, importlib.util, json, pathlib, re, sys, tarfile

ICI = pathlib.Path(__file__).resolve().parent
JOB = ICI.parents[1] / "bricks/08-trust-plane/politique/porte-job.yaml"
PLAFOND = 1 << 20   # ConfigMap : 1 Mio, clés et valeurs


def charger(nom):
    s = importlib.util.spec_from_file_location(nom, ICI / f"{nom}.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


def binaires(C, cosign):
    return {"porte": C / "bin/porte", "kyverno": C / "bin/kyverno-1.20.0", "cosign": pathlib.Path(cosign)}


def couche(C, cosign, f):
    """Une couche : trois binaires, propriétaire 0, dates nulles ; mêmes octets d'un assemblage à l'autre."""
    with tarfile.open(f, "w", format=tarfile.USTAR_FORMAT) as t:
        for n, b in sorted(binaires(C, cosign).items()):
            i = tarfile.TarInfo(n)
            i.size, i.mode = b.stat().st_size, 0o755
            with b.open("rb") as x:
                t.addfile(i, x)
    return "sha256:" + hashlib.sha256(pathlib.Path(f).read_bytes()).hexdigest()


def configmaps(T):
    """Politiques générées : {nom: {fichier: texte}}. Nom lié au contenu, immuable : rien ne change entre l'empreinte et le jugement."""
    g, r = charger("generer"), {}
    for quoi in ("image", "scan"):
        d = pathlib.Path(T) / f"politiques-{quoi}"
        g.generer(f"regles_{quoi}", d)
        x = {f.name: f.read_text() for f in sorted(d.iterdir())}
        assert all(re.fullmatch(r"[-._a-zA-Z0-9]+", n) for n in x)
        n = sum(len(a.encode()) + len(b.encode()) for a, b in x.items())
        assert n < PLAFOND, (quoi, n)
        r[quoi] = (f"porte-kyverno-{quoi}-{hashlib.sha256(json.dumps(x, sort_keys=True).encode()).hexdigest()[:10]}", x, n)
    return r


def manifestes(T, image, ref, nom="porte-kyverno-essai", source=None, espace="porte", outils="@OUTILS@", bundles="@BUNDLES@", cm="porte"):
    import yaml
    t = JOB.read_text()
    v = {"NOM": nom, "IMAGE": ref, "PORTE": image, "POLITIQUE": "policy.yaml", "CM": cm, "OUTILS": outils, "BUNDLES": bundles}
    t = re.sub(r'"@([A-Z]+)@"|@([A-Z]+)@', lambda m: json.dumps(v[m[1]]) if m[1] else json.dumps(v[m[2]]), re.sub(r"(?m)^#.*\n", "", t))
    j = yaml.safe_load(t)
    s = j["spec"]["template"]["spec"]
    c = configmaps(T)
    init, cont = {x["name"]: x for x in s["initContainers"]}, {x["name"]: x for x in s["containers"]}
    assert list(init) == ["porte", "scan-verifier"] and list(cont) == ["horodatage", "vsa", "scan"], "Job en service modifié : relire"
    assert init["porte"]["args"][:2] == ["validate", "image"] and cont["scan"]["args"][:2] == ["validate", "input"]
    env = [{"name": "HOME", "value": "/tmp"}, {"name": "TMPDIR", "value": "/tmp"}]
    base = ["juger", "-kyverno", "/kyverno"]
    p = init["porte"]
    p["args"] = [*base, "-politiques", "/politiques", "-image", ref, "-cosign", "/cosign", "-cle", "/etc/porte/chains.pub", "-ca", "/etc/porte/ca-poc.crt", "-a-conclure", "/partage/ec.json",
                 *(["-url", source["url"], "-revision", source["revision"]] if source else [])]
    p["env"] = env
    p["volumeMounts"].append({"name": "politiques", "mountPath": "/politiques", "readOnly": True})
    x = cont["scan"]
    x["args"] = [*base, "-politiques", "/politiques", "-image", ref, "-scan", "/partage/scan-entree.json"]
    x["env"] = copy.deepcopy(env)
    x["volumeMounts"] = [*[m for m in x["volumeMounts"] if m["name"] != "porte"], {"name": "politiques-scan", "mountPath": "/politiques", "readOnly": True}]
    y = copy.deepcopy(x)
    y["name"], y["args"] = "conclure", ["conclure", "-verdict", "/partage/ec.json", "-image", ref]
    y["volumeMounts"] = [m for m in y["volumeMounts"] if m["name"] == "partage"]
    y["resources"]["limits"]["memory"] = "64Mi"
    s["containers"].append(y)
    s["volumes"] += [{"name": "politiques", "configMap": {"name": c["image"][0]}}, {"name": "politiques-scan", "configMap": {"name": c["scan"][0]}}]
    for m in (*s["initContainers"], *s["containers"]):
        assert m["securityContext"] == {"allowPrivilegeEscalation": False, "readOnlyRootFilesystem": True, "capabilities": {"drop": ["ALL"]}}, m["name"]
    # Fichiers de la ConfigMap porte que plus rien ne lit
    v = next(v for v in s["volumes"] if v["name"] == "porte")
    inutiles = {"policy.yaml", "policy-trusted-task.yaml", "porte.rego", "taches.yml", "policy-scan.yaml", "scan.rego"}
    assert inutiles <= {i["key"] for i in v["configMap"]["items"]}
    v["configMap"]["items"] = [i for i in v["configMap"]["items"] if i["key"] not in inutiles]
    j["metadata"]["namespace"] = espace
    l = [{"apiVersion": "v1", "kind": "ConfigMap", "metadata": {"name": n, "namespace": espace}, "immutable": True, "data": d} for n, d, _ in c.values()]
    return l, j


if __name__ == "__main__":
    C, cosign, T = pathlib.Path(sys.argv[1]), sys.argv[2], pathlib.Path(sys.argv[3])
    T.mkdir(parents=True, exist_ok=True)
    import yaml
    a, b = couche(C, cosign, T / "couche.tar"), couche(C, cosign, T / "couche-2.tar")
    print(f"couche : {a[:19]}, {(T / 'couche.tar').stat().st_size / 1e6:.0f} Mo, deux assemblages {'identiques' if a == b else 'DIFFÉRENTS'}")
    (T / "couche-2.tar").unlink()
    l, j = manifestes(T, "@PORTE@", "@IMAGE@")
    for m in l:
        n = sum(len(x.encode()) + len(y.encode()) for x, y in m["data"].items())
        print(f"ConfigMap {m['metadata']['name']} : {len(m['data'])} fichiers, {n / 1024:.0f} Kio ({n * 100 // PLAFOND} % du plafond)")
    (T / "essai.yaml").write_text(yaml.safe_dump_all([*l, j], sort_keys=False, allow_unicode=True))
    print(f"manifeste : {T / 'essai.yaml'}, conteneurs {[c['name'] for c in j['spec']['template']['spec']['initContainers']]} puis {[c['name'] for c in j['spec']['template']['spec']['containers']]}")
