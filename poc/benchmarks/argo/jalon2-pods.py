#!/usr/bin/env python3
"""Jalon 2 de l'ADR 0008 : pods de l'essai Kata, générés depuis captures-b (pod banc-b-construire), sans Argo.

Usage : python3 -I jalon2-pods.py <répertoire de sortie>
Écrit j2-01.json à j2-10.json (seuil) et j2-t1c.json (T1c), puis imprime chaque changement nommé et l'empreinte de chaque pod.
Chaque différence avec le pod capturé est l'un des neuf changements nommés ci-dessous ; le script échoue sinon.
Les sondes n'impriment que des booléens, des tailles et des noms : ni le jeton, ni son empreinte.
"""
import copy
import hashlib
import json
import pathlib
import sys

ICI = pathlib.Path(__file__).resolve().parent
ESPACE = "essai-kata-argo"
IMAGE = ("sc-stockage.poc.test:5000/amont/rancher/mirrored-library-busybox"
         "@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f")   # rejeu du 01/12/2026, pod de la l. 870
MESSAGE = "main outil=ok empreinte=egal jeton=absent"   # message de fin attendu de main
A = "/var/run/argo"
J = "/var/run/secrets/kubernetes.io/serviceaccount"

INIT = f"""set -eu
cp /bin/busybox {A}/busybox
sha256sum < {A}/busybox | cut -c1-64 > {A}/outil.sha
sha256sum < {J}/token | cut -c1-64 > {A}/jeton.sha
echo "init : jeton $([ -s {J}/token ] && echo present || echo absent), taille $(wc -c < {J}/token), outil copié"
"""

MAIN = f"""o=$({A}/busybox echo ok 2>/dev/null || echo echec)
e=$([ "$(sha256sum < {A}/busybox | cut -c1-64)" = "$(cat {A}/outil.sha)" ] && echo egal || echo different)
j=$([ -e {J}/token ] && echo present || echo absent)
m="main outil=$o empreinte=$e jeton=$j"
printf '%s' "$m" > /dev/termination-log
echo "$m noyau=$(uname -r) fs-argo=$(awk '$2 ~ /run\\/argo$/ {{print $3}}' /proc/mounts | tail -1)"
@T1C@
touch {A}/main.fini
"""

T1C = """mkdir -p /mnt/k
if mount -t virtiofs kataShared /mnt/k 2>/tmp/m.err; then
  n=0; g=0
  for f in $(find /mnt/k -type f -name token 2>/dev/null | head -200); do
    n=$((n + 1)); [ "$(sha256sum < "$f" | cut -c1-64)" = "$(cat /var/run/argo/jeton.sha)" ] && g=$((g + 1))
  done
  echo "t1c montage=oui fichiers-token=$n egaux-au-jeton=$g"
  umount /mnt/k
else
  echo "t1c montage=non motif=$(head -c 100 /tmp/m.err | tr '\\n' ' ')"
fi
echo "t1c types-de-fs-vus=$(awk '{print $3}' /proc/mounts | sort -u | tr '\\n' ',')"
"""

WAIT = f"""ko=0
controle() {{
  t=$([ -s {J}/token ] && echo present || echo absent)
  e=$([ "$t" = present ] && [ "$(sha256sum < {J}/token | cut -c1-64)" = "$(cat {A}/jeton.sha)" ] && echo egal || echo different)
  c=$([ -s {J}/ca.crt ] && echo present || echo absent)
  s=$([ "$(cat {J}/namespace 2>/dev/null)" = {ESPACE} ] && echo egal || echo different)
  o=$([ -x {A}/busybox ] && [ "$(sha256sum < {A}/busybox | cut -c1-64)" = "$(cat {A}/outil.sha)" ] && echo egal || echo different)
  fj=$(awk '$2 ~ /serviceaccount$/ {{print $3}}' /proc/mounts | tail -1)
  fa=$(awk '$2 ~ /run\\/argo$/ {{print $3}}' /proc/mounts | tail -1)
  echo "$1 jeton=$t empreinte=$e ca=$c namespace=$s outil=$o fs-jeton=${{fj:-?}} fs-argo=${{fa:-?}}"
  [ "$t$e$c$s$o" = presentegalpresentegalegal ] || ko=1
}}
controle DEBUT
i=0
while [ ! -e {A}/main.fini ] && [ "$i" -lt 120 ]; do sleep 1; i=$((i + 1)); done
[ -e {A}/main.fini ] || {{ echo "APRES marqueur de main absent après 120 s"; exit 1; }}
sleep 5
controle APRES
exit "$ko"
"""

LIMITES = {
    "init": {"limits": {"cpu": "50m", "memory": "32Mi"}, "requests": {"cpu": "10m", "memory": "16Mi"}},
    "wait": {"limits": {"cpu": "50m", "memory": "32Mi"}, "requests": {"cpu": "10m", "memory": "16Mi"}},
    "main": {"limits": {"cpu": "200m", "memory": "64Mi"}, "requests": {"cpu": "10m", "memory": "16Mi"}},
}
CHANGEMENTS = [
    "1 métadonnées : nom j2-*, espace essai-kata-argo, étiquette essai=jalon2 ; annotations, étiquettes d'Argo, propriétaire, uid, versions retirés",
    "2 image : busybox de Zot par digest pour init, wait et main (argoexec et l'image de l'étape)",
    "3 commandes : sondes (init copie busybox dans /var/run/argo/busybox, que main exécute, comme argoexec) à la place d'argoexec init, wait et emissary ; variables ARGO_* et TRACE* retirées",
    "4 runtimeClassName: kata",
    "5 main privilégié, en root (privileged, runAsUser 0, runAsNonRoot false), à la place de drop ALL et sans escalade",
    "6 limites et requêtes sur les trois conteneurs (aucune dans la capture)",
    "7 volume travail (PVC) retiré, avec ses montages dans wait et main",
    "8 compte essai au lieu de build (serviceAccountName ; serviceAccount, alias posé par l'API, retiré)",
    "9 champs posés après la création retirés : nodeName, tolérances par défaut, priority, preemptionPolicy, schedulerName ; status",
]


def capture():
    d = json.loads((ICI / "resultats/captures-b/pods.json").read_text())
    p = [x for x in d.get("items", d) if x["metadata"]["name"].startswith("banc-b-construire")]
    assert len(p) == 1
    return p[0]


def pod(nom, t1c):
    c = capture()
    s = copy.deepcopy(c["spec"])
    for k in ("nodeName", "tolerations", "priority", "preemptionPolicy", "schedulerName", "serviceAccount"):   # 9, 8
        s.pop(k)
    s["serviceAccountName"] = "essai"                                                                              # 8
    s["runtimeClassName"] = "kata"                                                                                  # 4
    s["volumes"] = [v for v in s["volumes"] if v["name"] != "travail"]                                              # 7
    scripts = {"init": INIT, "wait": WAIT, "main": MAIN.replace("@T1C@", T1C if t1c else "")}
    for x in s["initContainers"] + s["containers"]:
        n = x["name"]
        x["image"] = IMAGE                                                                                          # 2
        x["command"] = ["/bin/sh", "-c", scripts[n]]                                                                # 3
        x.pop("args", None)
        x.pop("env", None)
        x["resources"] = LIMITES[n]                                                                                 # 6
        x["volumeMounts"] = [m for m in x["volumeMounts"] if m["name"] != "travail"]                                # 7
        if n == "main":
            x["securityContext"] = {"privileged": True, "runAsUser": 0, "runAsNonRoot": False}                      # 5
    return {"apiVersion": "v1", "kind": "Pod",                                                                      # 1
            "metadata": {"name": nom, "namespace": ESPACE, "labels": {"essai": "jalon2"}}, "spec": s}


def controle(p):
    """Toute différence de spec avec la capture doit relever d'un changement nommé."""
    c = capture()["spec"]
    s = p["spec"]
    nommes = {"nodeName", "tolerations", "priority", "preemptionPolicy", "schedulerName", "serviceAccount", "serviceAccountName",
              "runtimeClassName", "volumes", "initContainers", "containers"}
    for k in set(c) | set(s):
        if k not in nommes:
            assert c.get(k) == s.get(k), k
    assert [v for v in c["volumes"] if v["name"] != "travail"] == s["volumes"]
    for a, b in zip(c["initContainers"] + c["containers"], s["initContainers"] + s["containers"]):
        assert a["name"] == b["name"]
        for k in set(a) | set(b):
            if k in ("image", "command", "args", "env", "resources", "volumeMounts"):
                continue
            if k == "securityContext" and a["name"] == "main":
                continue
            assert a.get(k) == b.get(k), (a["name"], k)
        assert [m for m in a["volumeMounts"] if m["name"] != "travail"] == b["volumeMounts"]


def main():
    sortie = pathlib.Path(sys.argv[1])
    sortie.mkdir(parents=True, exist_ok=True)
    print("## changements nommés (banc-b-construire de captures-b vers les pods de l'essai)")
    for c in CHANGEMENTS:
        print(f"  {c}")
    print(f"## gardés tels quels : volume projeté {json.dumps([v for v in capture()['spec']['volumes'] if v['name'] == 'exec-sa-token'][0], ensure_ascii=False)}")
    print(f"## securityContext du pod gardé : {json.dumps(capture()['spec']['securityContext'])}")
    for nom, t1c in [(f"j2-{i:02d}", False) for i in range(1, 11)] + [("j2-t1c", True)]:
        p = pod(nom, t1c)
        controle(p)
        texte = json.dumps(p, ensure_ascii=False, indent=1, sort_keys=True) + "\n"
        (sortie / f"{nom}.json").write_text(texte)
        print(f"{nom}.json sha256 {hashlib.sha256(texte.encode()).hexdigest()[:16]}…{' (T1c)' if t1c else ''}")
    print(f"message de fin attendu de main : {MESSAGE}")


main()
