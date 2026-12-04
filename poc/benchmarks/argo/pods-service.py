#!/usr/bin/env python3
"""Jalon 1c de l'ADR 0008, passe B1 (à sec) : pods de création formés comme le contrôleur d'Argo v4.1.6, et cas jugés au CLI.

  pods-service.py oracle <modele.json> <executeur.json> <image de l'exécuteur> <pods capturés.json> <workflow>...
      forme les pods des Workflows nommés et les compare aux pods capturés, sur les champs que lisent les règles (forme())
  pods-service.py exportes <modele.json> <executeur.json> <image de l'exécuteur> <corps du rattrapage.json> <sample-app-pods.json>
      relevé : pods formés face aux pods exportés du banc Go (passe A), sur ce que porte la forme réduite de l'attesteur
  pods-service.py cas <dossier> <modele.json> <executeur.json> <image de l'exécuteur> <manifestes.jsonl> <corps du rattrapage.json>
      écrit un pod JSON par cas, plus cas.tsv : cas, jeu de règles, verdicts attendus (règle:verdict triés, ou aucun), description

Ce qui est émulé, lu dans workflow/controller/workflowpod.go au tag v4.1.6 :
  - nom <workflow>-<gabarit>-<FNV-32a du nom de nœud> ; label du Workflow, annotations node-name et node-id ;
  - init et wait par newExecContainer : image de l'exécuteur, resources et securityContext de la clé executor de la ConfigMap ;
    jeton de l'exécuteur monté dans les deux, var-run-argo partout, tmp-dir-argo dans wait ;
  - wait reçoit les montages de main sous /mainctrfs, readOnly à faux (addOutputArtifactsVolumes) ;
  - compte, automountServiceAccountToken, securityContext, nodeSelector et tolérances : gabarit, sinon spec du modèle ;
  - volumes : var-run-argo, tmp-dir-argo, exec-sa-token (Secret, avant podSpecPatch), puis ceux que main monte (gabarit,
    modèle, PVC <workflow>-<nom>) ; podSpecPatch du modèle puis du gabarit (volumes par nom, $retainKeys ; clés simples) ;
  - API server : tolérances par défaut (DefaultTolerationSeconds). Aucune autre mutation.
Ce qui ne l'est pas : variables d'environnement sans valueFrom (aucune règle ne les lit), commandes réécrites par emissary.
"""
import copy
import json
import pathlib
import sys

EXEC_JETON = "/var/run/secrets/kubernetes.io/serviceaccount"
TOLERANCES_API = [{"key": "node.kubernetes.io/not-ready", "operator": "Exists", "effect": "NoExecute", "tolerationSeconds": 300},
                  {"key": "node.kubernetes.io/unreachable", "operator": "Exists", "effect": "NoExecute", "tolerationSeconds": 300}]
CHAMP_REF = [{"name": "ARGO_POD_NAME", "valueFrom": {"fieldRef": {"fieldPath": "metadata.name"}}},
             {"name": "ARGO_POD_UID", "valueFrom": {"fieldRef": {"fieldPath": "metadata.uid"}}}]


def fnv32a(s):
    h = 0x811c9dc5
    for b in s.encode():
        h = ((h ^ b) * 0x01000193) & 0xffffffff
    return h


def appliquer_patch(spec, patch):
    """podSpecPatch : seules les formes des modèles du banc sont admises (volumes par nom avec $retainKeys, clés simples)."""
    for k, v in patch.items():
        if k == "volumes":
            for pv in v:
                pv = dict(pv)
                garder = pv.pop("$retainKeys", None)
                i = next(i for i, x in enumerate(spec["volumes"]) if x["name"] == pv["name"])
                spec["volumes"][i] = pv if garder else {**spec["volumes"][i], **pv}
                assert not garder or set(pv) <= set(garder), (garder, pv)
        else:
            assert not isinstance(v, (dict, list)), f"podSpecPatch : clé {k} non émulée"
            spec[k] = v


def conteneur_exec(nom, executeur, image):
    c = {"name": nom, "image": image, "env": copy.deepcopy(CHAMP_REF),
         "resources": copy.deepcopy(executeur.get("resources", {})),
         "volumeMounts": [{"name": "exec-sa-token", "mountPath": EXEC_JETON, "readOnly": True}]}
    if "securityContext" in executeur:
        c["securityContext"] = copy.deepcopy(executeur["securityContext"])
    return c


def former(modele, executeur, image, wf, espace):
    """Les pods des tâches du DAG d'entrée, tels que le contrôleur les présente à l'API server (puis tolérances par défaut)."""
    sp = modele["spec"]
    gab = {t["name"]: t for t in sp["templates"]}
    pods = []
    for tache in gab[sp["entrypoint"]]["dag"]["tasks"]:
        t = gab[tache["template"]]
        noeud = f"{wf}.{tache['name']}"
        h = fnv32a(noeud)
        main = copy.deepcopy(t["container"])
        main["name"] = "main"
        montages_main = list(main.get("volumeMounts", []))
        wait = conteneur_exec("wait", executeur, image)
        for m in montages_main:  # addOutputArtifactsVolumes
            m = dict(m, mountPath="/mainctrfs" + m["mountPath"])
            m.pop("readOnly", None)
            wait["volumeMounts"].append(m)
        wait["volumeMounts"].append({"name": "tmp-dir-argo", "mountPath": "/tmp", "subPath": "0"})
        init = conteneur_exec("init", executeur, image)
        for c in (init, wait, main):
            c.setdefault("volumeMounts", []).append({"name": "var-run-argo", "mountPath": "/var/run/argo"})
        pod_sp = {"restartPolicy": "Never", "serviceAccountName": t.get("serviceAccountName", sp.get("serviceAccountName")),
                  "initContainers": [init], "containers": [wait, main],
                  "volumes": [{"name": "var-run-argo", "emptyDir": {}}, {"name": "tmp-dir-argo", "emptyDir": {}},
                              {"name": "exec-sa-token", "secret": {"secretName": "build-token"}}]}
        auto = t.get("automountServiceAccountToken", sp.get("automountServiceAccountToken"))
        if auto is False:
            pod_sp["automountServiceAccountToken"] = False
        for k in ("securityContext", "nodeSelector", "tolerations"):
            if t.get(k) or sp.get(k):
                pod_sp[k] = copy.deepcopy(t.get(k) or sp.get(k))
        connus = {v["name"]: v for v in sp.get("volumes", [])}
        connus.update({c["metadata"]["name"]: {"name": c["metadata"]["name"], "persistentVolumeClaim": {"claimName": f"{wf}-{c['metadata']['name']}"}}
                       for c in sp.get("volumeClaimTemplates", [])})
        connus.update({v["name"]: v for v in t.get("volumes", [])})
        for m in montages_main:  # addVolumeReferences
            if m["name"] not in [v["name"] for v in pod_sp["volumes"]]:
                pod_sp["volumes"].append(copy.deepcopy(connus[m["name"]]))
        for p in (sp.get("podSpecPatch"), t.get("podSpecPatch")):
            if p:
                appliquer_patch(pod_sp, json.loads(p))
        pod_sp["tolerations"] = pod_sp.get("tolerations", []) + copy.deepcopy(TOLERANCES_API)
        pods.append({"apiVersion": "v1", "kind": "Pod",
                     "metadata": {"name": f"{wf}-{t['name']}-{h}", "namespace": espace,
                                  "labels": {"workflows.argoproj.io/workflow": wf, "workflows.argoproj.io/completed": "false"},
                                  "annotations": {"workflows.argoproj.io/node-name": noeud, "workflows.argoproj.io/node-id": f"{wf}-{h}",
                                                  "kubectl.kubernetes.io/default-container": "main"}},
                     "spec": pod_sp})
    return pods


def forme(pod):
    """Les champs que lisent les règles jugées (Kyverno du service, Pod Security, argo-pods), sous une forme comparable."""
    s, m = pod["spec"], pod["metadata"]

    def ctr(c):
        return {"image": c.get("image"), "securityContext": c.get("securityContext") or {}, "resources": c.get("resources") or {},
                "montages": sorted([v["name"], v["mountPath"], v.get("subPath", ""), bool(v.get("readOnly"))] for v in c.get("volumeMounts", [])),
                "env_valueFrom": sorted([e["name"], sorted(e["valueFrom"])] for e in c.get("env", []) if "valueFrom" in e),
                "envFrom": c.get("envFrom", []), "ports": c.get("ports", [])}

    def vol(v):
        v = {k: x for k, x in v.items() if k != "name"}
        if "projected" in v:
            src = []
            for x in v["projected"].get("sources", []):
                if "downwardAPI" in x:
                    x = {"downwardAPI": [[i["path"], i["fieldRef"]["fieldPath"]] for i in x["downwardAPI"]["items"]]}
                src.append(x)
            v = {"projected": {"defaultMode": v["projected"].get("defaultMode"), "sources": src}}
        return v

    return {"nom": m["name"], "workflow": m.get("labels", {}).get("workflows.argoproj.io/workflow"),
            "node-name": m.get("annotations", {}).get("workflows.argoproj.io/node-name"),
            "compte": s.get("serviceAccountName"), "automount": s.get("automountServiceAccountToken"),
            "contexte": s.get("securityContext") or {}, "hote": [s.get(k, False) for k in ("hostNetwork", "hostPID", "hostIPC", "shareProcessNamespace")],
            "runtimeClassName": s.get("runtimeClassName"), "nodeSelector": s.get("nodeSelector") or {},
            "tolerances": sorted(json.dumps(t, sort_keys=True) for t in s.get("tolerations", [])),
            "init": {c["name"]: ctr(c) for c in s.get("initContainers", [])},
            "conteneurs": {c["name"]: ctr(c) for c in s["containers"]},
            "volumes": {v["name"]: vol(v) for v in s.get("volumes", [])}}


def oracle(modele, executeur, image, captures, wfs):
    lus = {p["metadata"]["name"]: p for p in json.loads(pathlib.Path(captures).read_text())["items"]}
    ko = n = 0
    for wf in wfs:
        for p in former(json.loads(pathlib.Path(modele).read_text()), executeur, image, wf, "builds"):
            n += 1
            a, b = forme(p), forme(lus.get(p["metadata"]["name"], {"metadata": {"name": "absent"}, "spec": {"containers": []}}))
            if a == b:
                print(f"OK   {p['metadata']['name']} : forme jugée égale au pod capturé")
            else:
                ko += 1
                print(f"KO   {p['metadata']['name']} : " + "; ".join(f"{k} formé {json.dumps(a[k], ensure_ascii=False)} capturé {json.dumps(b[k], ensure_ascii=False)}"
                                                         for k in a if a[k] != b[k]))
    print(f"oracle : {n} pods formés, {len(lus)} capturés, {n - ko} égaux")
    return 1 if ko or n != len(lus) else 0


def reduite(pod):
    """Ce que porte la forme réduite de l'attesteur (types Conteneur et Contexte) : images, privilège, montages, volumes."""
    s = pod["spec"]

    def ctr(c):
        sc = c.get("securityContext") or {}
        return {"image": c.get("image"), "privilege": [bool(sc.get("privileged")), sorted((sc.get("capabilities") or {}).get("add") or [])],
                "montages": sorted([v["name"], v["mountPath"], v.get("subPath") or "", bool(v.get("readOnly"))] for v in c.get("volumeMounts") or [])}

    def vol(v):
        return {k: x for k, x in v.items() if k != "name" and x is not None}
    return {"compte": [s.get("serviceAccountName"), s.get("automountServiceAccountToken"), s.get("runtimeClassName") or None],
            "conteneurs": {c["name"]: ctr(c) for c in (s.get("initContainers") or []) + s["containers"]},
            "volumes": {v["name"]: vol(v) for v in s.get("volumes") or []}}


def exportes(modele, executeur, image, corps, fichier):
    """Relevé (passe B1, additif) : pods formés face aux pods exportés du banc Go de la passe A, sur la forme réduite."""
    wf = json.loads(pathlib.Path(corps).read_text())["metadata"]["name"]
    formes = {p["metadata"]["annotations"]["workflows.argoproj.io/node-name"]: p
              for p in former(json.loads(pathlib.Path(modele).read_text()), executeur, image, wf, "builds-argo")}
    for p in json.loads(pathlib.Path(fichier).read_text()):
        n = p["metadata"]["annotations"]["workflows.argoproj.io/node-name"]
        a, b = reduite(formes[n]), reduite(p)
        print(f"## {n.rsplit('.', 1)[1]}")
        for k in ("compte", "volumes"):
            print(f"  {k} : " + ("égal" if a[k] == b[k] else f"formé {json.dumps(a[k], ensure_ascii=False)} ; exporté {json.dumps(b[k], ensure_ascii=False)}"))
        for c in sorted(set(a["conteneurs"]) | set(b["conteneurs"])):
            x, y = a["conteneurs"].get(c, {}), b["conteneurs"].get(c, {})
            for k in ("image", "privilege", "montages"):
                if x.get(k) == y.get(k):
                    print(f"  {c}.{k} : égal")
                else:
                    print(f"  {c}.{k} : formé {json.dumps(x.get(k), ensure_ascii=False)} ; exporté {json.dumps(y.get(k), ensure_ascii=False)}")


def reduire(o):
    """Pod d'un Deployment ou d'un CronJob, comme h5_sec de la 08c : nom et espace de l'objet, spec du gabarit."""
    s = o["spec"]["template"]["spec"] if o["kind"] == "Deployment" else o["spec"]["jobTemplate"]["spec"]["template"]["spec"]
    return {"apiVersion": "v1", "kind": "Pod", "metadata": {"name": o["metadata"]["name"], "namespace": o["metadata"]["namespace"]},
            "spec": copy.deepcopy(s)}


def cas(dossier, modele, executeur, image, manifestes, corps):
    out = pathlib.Path(dossier)
    out.mkdir(parents=True, exist_ok=True)
    lignes = []
    wf = json.loads(pathlib.Path(corps).read_text())["metadata"]["name"]
    md = json.loads(pathlib.Path(modele).read_text())
    etapes = {p["metadata"]["annotations"]["workflows.argoproj.io/node-name"].rsplit(".", 1)[1]: p for p in former(md, executeur, image, wf, "builds-argo")}
    assert sorted(etapes) == ["construire", "entrees", "publier", "sources"], sorted(etapes)
    objets = [json.loads(x) for x in pathlib.Path(manifestes).read_text().splitlines() if x.strip()]
    FAUX = "@sha256:" + "0" * 64
    subst = {"@ATTESTEUR@": "sc-stockage.poc.test:5000/plateforme/argo-attesteur" + FAUX,
             "@RATTRAPAGE@": "sc-stockage.poc.test:5000/plateforme/argo-rattrapage" + FAUX}
    autres = {}
    for o in objets:
        if o.get("kind") in ("Deployment", "CronJob"):
            p = reduire(o)
            for c in p["spec"]["containers"]:
                c["image"] = subst.get(c["image"], c["image"])
            autres[o["metadata"]["namespace"]] = p
    assert sorted(autres) == ["argo", "attesteur", "declencheurs-argo"], sorted(autres)
    ctrl, att, rat = autres["argo"], autres["attesteur"], autres["declencheurs-argo"]
    QUAY = "quay.io/argoproj/argoexec@sha256:" + image.rsplit(":", 1)[1]

    def ecrire(nom, jeu, attendu, pod, desc, modif=None):
        o = copy.deepcopy(pod)
        if modif:
            modif(o)
        (out / f"{nom}.json").write_text(json.dumps(o))
        lignes.append(f"{nom}\t{jeu}\t{','.join(sorted(attendu)) if attendu else 'aucun'}\t{desc}")

    def att_service(**k):  # verdicts attendus des politiques du service telles quelles (PB3)
        v = {"pods-isolation": "pass", "limites-obligatoires": "pass", "images-zot-par-digest": "pass", "jeton-compte-default": "pass"}
        v.update(k)
        return [f"{r}:{x}" for r, x in v.items() if x]

    def att_propose(zone, **k):  # avec les règles proposées (PB4) : zone = (règle, verdict)
        return att_service(**k) + [f"{zone[0]}:{zone[1]}"]

    tous = [(e, etapes[e], "zone-build-argo") for e in ("sources", "entrees", "construire", "publier")] + \
           [("controleur", ctrl, "zone-confiance"), ("attesteur", att, "zone-confiance"), ("rattrapage", rat, "zone-confiance")]
    # PB3, PB4, PB6 : les sept pods, trois jeux
    for n, p, z in tous:
        ecrire(f"{n}-service", "service", att_service(), p, f"{n} : politiques du service telles qu'à e91e91eb")
        ecrire(f"{n}-propose", "propose", att_propose((z, "pass")), p, f"{n} : avec zone-confiance élargie et zone-build-argo")
        ecrire(f"{n}-psa", "psa", ["pod-security-restricted:" + ("fail" if n == "construire" else "pass")], p,
               f"{n} : Pod Security restricted" + (" (privilégié, root : admis en service par la seule exemption kata)" if n == "construire" else ""))
    # PB7 : les quatre pods d'étape face à argo-pods (règles natives de service), créés par le contrôleur
    for e in ("sources", "entrees", "construire", "publier"):
        ecrire(f"{e}-natif", "natif", ["argo-pods:pass"], etapes[e], f"{e} : argo-pods de regles-service.yaml")

    # PB5 : témoins négatifs, un par ligne ajoutée
    def sans_limites_exec(o):
        for c in o["spec"]["initContainers"] + o["spec"]["containers"]:
            if c["name"] in ("init", "wait"):
                c["resources"] = {}
    for e in ("sources", "entrees", "construire", "publier"):
        ecrire(f"{e}-sans-limites-exec", "service", att_service(**{"limites-obligatoires": "fail"}), etapes[e],
               f"{e} : executor sans resources (ConfigMap du banc)", sans_limites_exec)

    def sans_cpu(o):
        del o["spec"]["containers"][0]["resources"]["limits"]["cpu"]
    ecrire("controleur-sans-cpu", "service", att_service(**{"limites-obligatoires": "fail"}), ctrl, "contrôleur sans limite de CPU (banc)", sans_cpu)
    ecrire("attesteur-sans-cpu", "service", att_service(**{"limites-obligatoires": "fail"}), att, "attesteur sans limite de CPU (banc)", sans_cpu)

    def exec_quay(o):
        for c in o["spec"]["initContainers"] + o["spec"]["containers"]:
            if c["name"] in ("init", "wait"):
                c["image"] = QUAY
    for e in ("sources", "entrees", "construire", "publier"):
        ecrire(f"{e}-exec-quay", "service", att_service(**{"images-zot-par-digest": "fail"}), etapes[e], f"{e} : argoexec pris sur quay.io", exec_quay)
        ecrire(f"{e}-exec-quay-natif", "natif", ["argo-pods:fail"], etapes[e], f"{e} : argoexec pris sur quay.io, face à argo-pods", exec_quay)
    ecrire("controleur-quay", "service", att_service(**{"images-zot-par-digest": "fail"}), ctrl, "contrôleur pris sur quay.io",
           lambda o: o["spec"]["containers"][0].update(image="quay.io/argoproj/workflow-controller@sha256:a012a639ead374a4a9306093d6b29dfdc7e6c4c1a85c684582cb961a6cc8bcf3"))
    ecrire("construire-sans-kata", "service", att_service(**{"pods-isolation": "fail"}), etapes["construire"], "construire sans RuntimeClass kata",
           lambda o: o["spec"].pop("runtimeClassName"))
    ecrire("controleur-sans-zone", "propose", att_propose(("zone-confiance", "fail")), ctrl, "contrôleur sans nodeSelector zone=confiance",
           lambda o: o["spec"].pop("nodeSelector"))
    ecrire("rattrapage-tolere-zone", "propose", att_propose(("zone-confiance", "fail")), rat, "rattrapage avec une tolérance de zone=build",
           lambda o: o["spec"].update(tolerations=[{"key": "zone", "operator": "Equal", "value": "build", "effect": "NoSchedule"}]))
    ecrire("sources-sans-zone", "propose", att_propose(("zone-build-argo", "fail")), etapes["sources"], "sources sans nodeSelector zone=build",
           lambda o: o["spec"].pop("nodeSelector"))
    jeton = {"name": "autre", "projected": {"sources": [{"serviceAccountToken": {"path": "token", "expirationSeconds": 600}}]}}
    ecrire("sources-jeton-autre", "propose", att_propose(("zone-build-argo", "fail")), etapes["sources"], "jeton projeté hors d'exec-sa-token",
           lambda o: o["spec"]["volumes"].append(copy.deepcopy(jeton)))

    def exec_jeton(**k):
        def f(o):
            v = next(v for v in o["spec"]["volumes"] if v["name"] == "exec-sa-token")
            next(s for s in v["projected"]["sources"] if "serviceAccountToken" in s)["serviceAccountToken"].update(k)
        return f
    # ajoutés avec le code, hors des prédictions : les deux autres conditions de la règle neuve
    ecrire("sources-jeton-audience", "propose", att_propose(("zone-build-argo", "fail")), etapes["sources"], "exec-sa-token avec une audience",
           exec_jeton(audience="openbao"))
    ecrire("sources-jeton-long", "propose", att_propose(("zone-build-argo", "fail")), etapes["sources"], "exec-sa-token de deux heures",
           exec_jeton(expirationSeconds=7200))
    # Additif (relecture du conseiller, passage 2) : témoins des lignes ajoutées qui n'en avaient pas
    ecrire("attesteur-sans-zone", "propose", att_propose(("zone-confiance", "fail")), att, "attesteur sans nodeSelector zone=confiance",
           lambda o: o["spec"].pop("nodeSelector"))
    ecrire("rattrapage-sans-zone", "propose", att_propose(("zone-confiance", "fail")), rat, "rattrapage sans nodeSelector zone=confiance",
           lambda o: o["spec"].pop("nodeSelector"))
    ecrire("rattrapage-sans-limites", "service", att_service(**{"limites-obligatoires": "fail"}), rat, "rattrapage sans resources",
           lambda o: o["spec"]["containers"][0].pop("resources"))
    # PB2 : sélecteurs des ValidatingPolicy (In de zone-confiance, NotIn des règles de la 08c)
    ecrire("rattrapage-dans-declencheurs", "service", att_service() + ["zone-confiance:pass"], rat, "témoin : rattrapage dans declencheurs (In)",
           lambda o: o["metadata"].update(namespace="declencheurs"))
    ecrire("controleur-dans-kube-system", "service", ["pods-isolation:pass"], ctrl, "témoin : contrôleur dans kube-system (NotIn)",
           lambda o: o["metadata"].update(namespace="kube-system"))
    # PB6 : témoins de l'intermédiaire de Pod Security
    ecrire("sources-privilegie-psa", "psa", ["pod-security-restricted:fail"], etapes["sources"], "témoin : main privilégié hors Kata",
           lambda o: o["spec"]["containers"][1]["securityContext"].update(privileged=True))

    def sans_seccomp(o):
        o["spec"]["securityContext"].pop("seccompProfile")
    ecrire("sources-sans-seccomp-psa", "psa", ["pod-security-restricted:fail"], etapes["sources"], "témoin : sans seccompProfile du pod (main n'en a pas)", sans_seccomp)
    (out / "cas.tsv").write_text("\n".join(lignes) + "\n")
    print(f"{len(lignes)} cas")


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["oracle"] and len(a) >= 6:
        sys.exit(oracle(a[1], json.loads(pathlib.Path(a[2]).read_text()), a[3], a[4], a[5:]))
    if a[:1] == ["exportes"] and len(a) == 6:
        exportes(a[1], json.loads(pathlib.Path(a[2]).read_text()), a[3], a[4], a[5])
        sys.exit(0)
    if a[:1] == ["cas"] and len(a) == 7:
        cas(a[1], a[2], json.loads(pathlib.Path(a[3]).read_text()), a[4], a[5], a[6])
        sys.exit(0)
    print(__doc__, file=sys.stderr)
    sys.exit(2)
