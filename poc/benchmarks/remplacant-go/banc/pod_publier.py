#!/usr/bin/python3 -I
"""Rendu des deux pods d'essai de publier-fermeture, version 3 (cadrage-publier-fermeture.md), depuis pod/publier-fermeture.closure.yaml.
Même forme que le second pod du 26/11/2026 (poc/benchmarks/fermetures/tache.py, pod_publier) : pod nu, script placé par un conteneur
d'initialisation puis lancé inchangé, bilan avant et après. L'image de la tâche sert aussi à placer (busybox).
  essai-publier-garde    fermeture avec refus (closure.json et bom.json d'une vraie sortie) posée dans un volume éphémère : à refuser
  essai-publier-closure  volume laissé par essai-prefetch-closure, en lecture seule : publiée dans le dépôt d'essai
Usage : pod_publier.py <tâche> <image@digest> <dépôt> <fermeture avec refus> <PVC> <dossier de sortie>"""
import base64, hashlib, json, pathlib, sys
import yaml

BILAN = r'''f=/workspace/sortie/fermeture
case $1 in
avant)
  echo "avant : montage de /workspace/sortie : $(grep ' /workspace/sortie ' /proc/self/mounts | cut -d' ' -f4 | cut -d, -f1)"
  cd "$f" || exit 1
  find . -type f | sed 's#^\./##' | LC_ALL=C sort | while read -r p; do echo "avant : fichier $p $(sha256sum < "$p" | cut -c1-64)"; done
  echo "avant : /etc/zot : $(ls /etc/zot | tr '\n' ' '); /layout : $(ls -A /layout | wc -l) entrée(s) ; /tekton/results : $(ls -A /tekton/results | wc -l) fichier(s)"
  echo "avant : busybox $(sha256sum < /busybox/busybox | cut -c1-16) ; oras $(sha256sum < "$(command -v oras)" | cut -c1-16)"
  ;;
apres)
  for r in IMAGE_URL IMAGE_DIGEST; do echo "après : résultat $r : $(cat /tekton/results/$r 2>/dev/null || echo absent)"; done
  echo "après : /layout : $(ls -A /layout | wc -l) entrée(s)"
  for m in memory.peak memory.max; do echo "après : $m : $(cat /sys/fs/cgroup/$m 2>/dev/null || echo illisible)"; done
  echo "après : code du script $2"
  ;;
esac
'''


def main():
    tache, image, depot, refusee, pvc, sortie = sys.argv[1:]
    brut = open(tache, encoding="utf-8").read()
    assert brut.count("image: @OUTILS@") == 1 and "@sha256:" in image
    t = yaml.safe_load(brut.replace("image: @OUTILS@", "image: " + image))
    p, gt = t["spec"]["steps"][0], t["spec"]["stepTemplate"]
    assert len(t["spec"]["steps"]) == 1 and p["name"] == "publier" and t["metadata"]["name"] == "publier-fermeture"
    s = p["script"]
    for a, b in [("$(workspaces.sortie.path)", "/workspace/sortie")] + [(f"$(results.{r['name']}.path)", f"/tekton/results/{r['name']}") for r in t["spec"]["results"]]:
        assert a in s, a
        s = s.replace(a, b)
    assert not any(x in s for x in ("$(params.", "$(workspaces.", "$(results.", "$(context."))
    env = [{"name": v["name"], "value": v["value"].replace("$(params.depot)", depot)} for v in p["env"]]
    assert not any("$(" in v["value"] for v in env)
    res = {"requests": {"cpu": "50m", "memory": "64Mi"}, "limits": {"cpu": "1", "memory": "512Mi"}}   # 08c, tekton-defauts.yaml
    sc = gt["securityContext"]
    b64 = lambda x: base64.b64encode(x).decode()
    placer = ('echo "$SCRIPT" | base64 -d > /tekton/scripts/script-0 && echo "$BILAN" | base64 -d > /tekton/scripts/bilan.sh'
              " && chmod 555 /tekton/scripts/script-0 && sha256sum /tekton/scripts/script-0 /tekton/scripts/bilan.sh")
    garde = ' && mkdir /workspace/sortie/fermeture && cd /workspace/sortie/fermeture && echo "$CLOSURE" | base64 -d > closure.json && echo "$BOM" | base64 -d > bom.json'
    lancer = "/busybox/sh /tekton/scripts/bilan.sh avant; /tekton/scripts/script-0; c=$?; /busybox/sh /tekton/scripts/bilan.sh apres $c; exit $c"
    r = pathlib.Path(refusee)
    refus = [{"name": n, "value": b64((r / f).read_bytes())} for n, f in (("CLOSURE", "closure.json"), ("BOM", "bom.json"))]
    o = pathlib.Path(sortie); o.mkdir(parents=True, exist_ok=True)
    (o / "script-0").write_text(s, encoding="utf-8")
    print("script-0 : sha256", hashlib.sha256(s.encode()).hexdigest())
    for nom, volume, plus, envp in (("essai-publier-garde", {"emptyDir": {}}, garde, refus),
                                    ("essai-publier-closure", {"persistentVolumeClaim": {"claimName": pvc, "readOnly": True}}, "", [])):
        monte = [{"name": "sortie", "mountPath": "/workspace/sortie"}] if envp else []
        pod = {"apiVersion": "v1", "kind": "Pod", "metadata": {"name": nom, "namespace": "builds", "labels": {"tekton.dev/task": "publier-fermeture"}},
               "spec": {"restartPolicy": "Never", "serviceAccountName": "build", "automountServiceAccountToken": False, "activeDeadlineSeconds": 900,
                        "nodeSelector": {"zone": "build"}, "tolerations": [{"effect": "NoSchedule", "key": "zone", "operator": "Equal", "value": "build"}],
                        "securityContext": {"runAsNonRoot": True, "runAsUser": 65532, "seccompProfile": {"type": "RuntimeDefault"}},
                        "initContainers": [{"name": "placer", "image": image, "command": ["/busybox/sh", "-c", placer + plus],
                                            "env": [{"name": "SCRIPT", "value": b64(s.encode())}, {"name": "BILAN", "value": b64(BILAN.encode())}] + envp,
                                            "resources": res, "securityContext": sc, "volumeMounts": [{"name": "scripts", "mountPath": "/tekton/scripts"}] + monte}],
                        "containers": [{"name": "step-publier", "image": image, "command": ["/busybox/sh", "-c", lancer], "env": env, "resources": res, "securityContext": sc,
                                        "volumeMounts": p["volumeMounts"] + [{"name": "sortie", "mountPath": "/workspace/sortie", "readOnly": True},
                                                                            {"name": "resultats", "mountPath": "/tekton/results"},
                                                                            {"name": "scripts", "mountPath": "/tekton/scripts", "readOnly": True}]}],
                        "volumes": t["spec"]["volumes"] + [{"name": "sortie", **volume}, {"name": "resultats", "emptyDir": {}}, {"name": "scripts", "emptyDir": {}}]}}
        f = o / f"{nom}.json"
        f.write_text(json.dumps(pod, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"{f.name} : sha256 {hashlib.sha256(f.read_bytes()).hexdigest()[:16]}")


main()
