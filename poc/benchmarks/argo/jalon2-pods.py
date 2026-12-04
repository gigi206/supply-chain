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
CG = """cg() { echo "max=$(cat /sys/fs/cgroup/memory.max 2>/dev/null || echo ?) pic=$(cat /sys/fs/cgroup/memory.peak 2>/dev/null || echo ?) oom_kill=$(awk '$1 == "oom_kill" {print $2}' /sys/fs/cgroup/memory.events 2>/dev/null || echo ?) memtotal=$(awk '/^MemTotal/ {print $2}' /proc/meminfo)kB"; }
"""   # série 2 : nombres seulement
J = "/var/run/secrets/kubernetes.io/serviceaccount"

INIT = CG + f"""set -eu
cp /bin/busybox {A}/busybox
sha256sum < {A}/busybox | cut -c1-64 > {A}/outil.sha
sha256sum < {J}/token | cut -c1-64 > {A}/jeton.sha
echo "init : jeton $([ -s {J}/token ] && echo present || echo absent), taille $(wc -c < {J}/token), outil copié"
echo "init cgroup $(cg)"
"""

MAIN = CG + f"""o=$({A}/busybox echo ok 2>/dev/null || echo echec)
e=$([ "$(sha256sum < {A}/busybox | cut -c1-64)" = "$(cat {A}/outil.sha)" ] && echo egal || echo different)
j=$([ -e {J}/token ] && echo present || echo absent)
m="main outil=$o empreinte=$e jeton=$j"
printf '%s' "$m" > /dev/termination-log
echo "$m noyau=$(uname -r) fs-argo=$(awk '$2 ~ /run\\/argo$/ {{print $3}}' /proc/mounts | tail -1)"
@T1C@
touch {A}/main.fini
echo "main cgroup $(cg) memtotal=$(awk '/^MemTotal/ {{print $2 $3}}' /proc/meminfo) oom-invite=$(dmesg 2>/dev/null | grep -c -i -E 'out of memory|oom-kill|oom_reaper') tues=$(dmesg 2>/dev/null | sed -n 's/.*Killed process [0-9]* (\\([^)]*\\)).*/\\1/p' | sort | uniq -c | tr -s ' ' | tr '\\n' ',')"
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

T1C2 = """mkdir -p /mnt/k
if mount -t virtiofs kataShared /mnt/k 2>/tmp/m.err; then
  tot=$(find /mnt/k -type f 2>/dev/null | wc -l)
  js=0; je=0; for f in $(find /mnt/k -type f -name jeton.sha 2>/dev/null); do js=$((js + 1)); cmp -s "$f" /var/run/argo/jeton.sha && je=$((je + 1)); done
  os=0; for f in $(find /mnt/k -type f -name outil.sha 2>/dev/null); do cmp -s "$f" /var/run/argo/outil.sha && os=$((os + 1)); done
  n=0; g=0
  for f in $(find /mnt/k -type f -size -64k 2>/dev/null); do n=$((n + 1)); [ "$(sha256sum < "$f" | cut -c1-64)" = "$(cat /var/run/argo/jeton.sha)" ] && g=$((g + 1)); done
  echo "t1c2 montage=oui fichiers=$tot temoin-jeton.sha-trouves=$js egaux=$je temoin-outil.sha-egaux=$os petits-fichiers-lus=$n contenu-egal-au-jeton=$g"
  umount /mnt/k
else
  echo "t1c2 montage=non motif=$(head -c 100 /tmp/m.err | tr '\\n' ' ')"
fi
"""

WAIT = CG + f"""ko=0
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
echo "wait cgroup $(cg)"
exit "$ko"
"""

MAIN_LIM = {"limits": {"cpu": "200m", "memory": "64Mi"}, "requests": {"cpu": "10m", "memory": "16Mi"}}
TEMOIN = {"limits": {"cpu": "50m", "memory": "32Mi"}, "requests": {"cpu": "10m", "memory": "16Mi"}}       # série 1 et série témoin
EXECUTEUR = {"limits": {"cpu": "500m", "memory": "256Mi"}, "requests": {"cpu": "10m", "memory": "64Mi"}}   # executor.resources de B1
LIMITES = {"temoin": {"init": TEMOIN, "wait": TEMOIN, "main": MAIN_LIM}, "seuil": {"init": EXECUTEUR, "wait": EXECUTEUR, "main": MAIN_LIM},
           "diag": {n: {"limits": {"cpu": "200m", "memory": m}, "requests": {"cpu": "10m", "memory": "16Mi"}}   # j2-diag : quelle limite dimensionne la VM
                    for n, m in (("init", "96Mi"), ("wait", "160Mi"), ("main", "320Mi"))}}
CHANGEMENTS = [
    "1 métadonnées : nom j2-*, espace essai-kata-argo, étiquette essai=jalon2 ; annotations, étiquettes d'Argo, propriétaire, uid, versions retirés",
    "2 image : busybox de Zot par digest pour init, wait et main (argoexec et l'image de l'étape)",
    "3 commandes : sondes (init copie busybox dans /var/run/argo/busybox, que main exécute, comme argoexec) à la place d'argoexec init, wait et emissary ; variables ARGO_* et TRACE* retirées",
    "4 runtimeClassName: kata",
    "5 main privilégié, en root (privileged, runAsUser 0, runAsNonRoot false), à la place de drop ALL et sans escalade",
    "6 limites et requêtes sur les trois conteneurs (aucune dans la capture) : init et wait à 32Mi pour j2t-* (série 1 et témoin), à executor.resources de B1 (64Mi/256Mi) pour j2-* et j2-t1c depuis la série 2 ; main à 64Mi",
    "7 volume travail (PVC) retiré, avec ses montages dans wait et main",
    "8 compte essai au lieu de build (serviceAccountName ; serviceAccount, alias posé par l'API, retiré)",
    "9 champs posés après la création retirés : nodeName, tolérances par défaut, priority, preemptionPolicy, schedulerName ; status",
]


def capture():
    d = json.loads((ICI / "resultats/captures-b/pods.json").read_text())
    p = [x for x in d.get("items", d) if x["metadata"]["name"].startswith("banc-b-construire")]
    assert len(p) == 1
    return p[0]


def pod(nom, t1c, jeu):
    c = capture()
    s = copy.deepcopy(c["spec"])
    for k in ("nodeName", "tolerations", "priority", "preemptionPolicy", "schedulerName", "serviceAccount"):   # 9, 8
        s.pop(k)
    s["serviceAccountName"] = "essai"                                                                              # 8
    s["runtimeClassName"] = "kata"                                                                                  # 4
    s["volumes"] = [v for v in s["volumes"] if v["name"] != "travail"]                                              # 7
    scripts = {"init": INIT, "wait": WAIT, "main": MAIN.replace("@T1C@", {"t1c": T1C, "diag": T1C2}.get(t1c, ""))}
    for x in s["initContainers"] + s["containers"]:
        n = x["name"]
        x["image"] = IMAGE                                                                                          # 2
        x["command"] = ["/bin/sh", "-c", scripts[n]]                                                                # 3
        x.pop("args", None)
        x.pop("env", None)
        x["resources"] = LIMITES[jeu][n]                                                                                 # 6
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
    for nom, t1c, jeu in ([(f"j2t-{i:02d}", False, "temoin") for i in range(1, 11)] + [(f"j2-{i:02d}", False, "seuil") for i in range(1, 11)]
                          + [("j2-t1c", "t1c", "seuil"), ("j2-diag", "diag", "diag")]):
        p = pod(nom, t1c, jeu)
        controle(p)
        texte = json.dumps(p, ensure_ascii=False, indent=1, sort_keys=True) + "\n"
        (sortie / f"{nom}.json").write_text(texte)
        print(f"{nom}.json sha256 {hashlib.sha256(texte.encode()).hexdigest()[:16]}…{' (' + t1c + ')' if t1c else ''}")
    print(f"message de fin attendu de main : {MESSAGE}")


main()
