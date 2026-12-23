#!/usr/bin/python3 -I
"""Rendu du pod d'essai de prefetch-gomod par closure (cadrage-pod-closure.md), depuis pod/prefetch-gomod.closure.yaml.
Pod nu : tekton-references (Deny) n'admet que des bundles signés. Même forme que le pod d'essai du 26/11/2026
(poc/benchmarks/fermetures/tache.py, pod()) : script placé par un conteneur d'initialisation, puis lancé inchangé, puis bilan.
Usage : pod_closure.py <tâche> <image@digest> <dépôt> <commit> <paquets> <dossier de sortie>"""
import base64, hashlib, json, pathlib, sys
import yaml

NOM = "essai-prefetch-closure"
BILAN = r'''
import hashlib, os, pathlib, sys
def sha(b): return hashlib.sha256(b).hexdigest()
f = pathlib.Path("/workspace/sortie/fermeture")
def arbre(r):   # mêmes lignes que arbre() de image_prefetch.sh : « chemin sha256 », ordre des octets
    l = sorted((str(p.relative_to(r)) for p in r.rglob("*") if p.is_file() or p.is_symlink()), key=os.fsencode)
    return l, sha("".join(f"{x} {sha((r / x).read_bytes())}\n" for x in l).encode())[:16]
print("bilan : code du script", sys.argv[1])
if f.is_dir():
    for n, r in (("fermeture", f), ("deps", f / "deps")):
        if r.is_dir():
            l, h = arbre(r); print(f"bilan : {n} : {len(l)} fichiers, arbre {h}")
    for p in sorted(f.iterdir()):
        if p.is_file(): print(f"bilan : {p.name} {sha(p.read_bytes())}")
for p in sorted(pathlib.Path("/tekton/results").iterdir()):
    print(f"bilan : résultat {p.name} = {p.read_text()}")
m = pathlib.Path("/sys/fs/cgroup")
for n in ("memory.peak", "memory.max", "memory.events", "cpu.max"):
    if (m / n).exists(): print(f"bilan : {n} :", " ".join((m / n).read_text().split()))
'''


def main():
    tache, image, depot, commit, paquets, sortie = sys.argv[1:]
    brut = open(tache, encoding="utf-8").read()
    assert brut.count("image: @PREFETCH@") == 1 and "@sha256:" in image
    t = yaml.safe_load(brut.replace("image: @PREFETCH@", "image: " + image))
    p, gt = t["spec"]["steps"][0], t["spec"]["stepTemplate"]
    assert len(t["spec"]["steps"]) == 1 and p["image"] == image
    s = p["script"]
    for a, b in [("$(workspaces.sortie.path)", "/workspace/sortie")] + [(f"$(results.{r['name']}.path)", f"/tekton/results/{r['name']}")
                                                                      for r in t["spec"]["results"]]:
        assert a in s, a
        s = s.replace(a, b)
    assert not any(x in s for x in ("$(params.", "$(workspaces.", "$(results.", "$(context.")), "variable de Tekton restante"
    val = {"$(params.depot)": depot, "$(params.commit)": commit, "$(params.paquets)": paquets}
    env = [{"name": v["name"], "value": val[v["value"]]} for v in p["env"]]
    res = {"requests": {"cpu": "50m", "memory": "64Mi"}, "limits": {"cpu": "1", "memory": "512Mi"}}   # 08c, tekton-defauts.yaml
    sc = gt["securityContext"]
    b64 = lambda x: base64.b64encode(x.encode()).decode()
    placer = ('echo "$SCRIPT" | base64 -d > /tekton/scripts/script-0 && echo "$BILAN" | base64 -d > /tekton/scripts/bilan.py'
              " && chmod 555 /tekton/scripts/script-0 && sha256sum /tekton/scripts/script-0 /tekton/scripts/bilan.py")
    lancer = "/tekton/scripts/script-0; c=$?; python3 -I -B /tekton/scripts/bilan.py $c; exit $c"
    pod = {"apiVersion": "v1", "kind": "Pod",
           "metadata": {"name": NOM, "namespace": "builds", "labels": {"tekton.dev/task": t["metadata"]["name"]}},
           "spec": {"restartPolicy": "Never", "serviceAccountName": "build", "automountServiceAccountToken": False, "activeDeadlineSeconds": 900,
                    "nodeSelector": {"zone": "build"},
                    "tolerations": [{"effect": "NoSchedule", "key": "zone", "operator": "Equal", "value": "build"}],
                    "securityContext": {"runAsNonRoot": True, "runAsUser": 65532, "seccompProfile": {"type": "RuntimeDefault"}},
                    "initContainers": [{"name": "placer", "image": image, "command": ["/bin/sh", "-c", placer],
                                        "env": [{"name": "SCRIPT", "value": b64(s)}, {"name": "BILAN", "value": b64(BILAN)}],
                                        "resources": res, "securityContext": sc, "volumeMounts": [{"name": "scripts", "mountPath": "/tekton/scripts"}]}],
                    "containers": [{"name": "step-" + p["name"], "image": image, "command": ["/bin/sh", "-c", lancer], "env": env, "resources": res,
                                    "securityContext": sc, "volumeMounts": gt["volumeMounts"] + [
                                        {"name": "sortie", "mountPath": "/workspace/sortie"}, {"name": "resultats", "mountPath": "/tekton/results"},
                                        {"name": "scripts", "mountPath": "/tekton/scripts", "readOnly": True}]}],
                    "volumes": t["spec"]["volumes"] + [{"name": "sortie", "persistentVolumeClaim": {"claimName": NOM + "-sortie"}},
                                                       {"name": "resultats", "emptyDir": {}}, {"name": "scripts", "emptyDir": {}}]}}
    pvc = {"apiVersion": "v1", "kind": "PersistentVolumeClaim", "metadata": {"name": NOM + "-sortie", "namespace": "builds"},
           "spec": {"accessModes": ["ReadWriteOnce"], "resources": {"requests": {"storage": "1Gi"}}}}
    o = pathlib.Path(sortie); o.mkdir(parents=True, exist_ok=True)
    for n, x in (("pvc", pvc), ("pod", pod)):
        (o / f"{n}.json").write_text(json.dumps(x, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"{n}.json : {x['kind']} {x['metadata']['name']}, sha256 {hashlib.sha256((o / f'{n}.json').read_bytes()).hexdigest()[:16]}")
    (o / "script-0").write_text(s, encoding="utf-8")
    print("script-0 : sha256", hashlib.sha256(s.encode()).hexdigest())


main()
