#!/usr/bin/env python3
"""Banc Argo, T4 à sec (PR5, PR6) : cas d'admission en création. Usage : cas.py <dossier> <image argoexec> [service].

Écrit un objet JSON et un fichier d'utilisateur par cas, plus cas.tsv (cas, attendu pass|fail, règle, description).
Les modifications (UPDATE, oldObject) et les entrées (CONNECT) ne sont pas ici : le CLI n'évalue que des créations.
Mode service (jalon 1c de l'ADR 0008, passe A) : les mêmes cas sous les noms du service (regles-service.yaml), plus ceux des
cinq changements nommés, les quatre pods exportés du banc Go et le corps du rattrapage. Sans le mode, la sortie est inchangée.
Depuis la passe B1, en mode service : déployeur system:admin (RKE2), et init et wait des pods exportés portent l'image passée
(copie Zot d'argoexec, même digest que quay.io).
"""
import copy
import json
import pathlib
import sys

out, execu = pathlib.Path(sys.argv[1]), sys.argv[2]
SERVICE = len(sys.argv) > 3 and sys.argv[3] == "service"
ICI = pathlib.Path(__file__).resolve().parent.parent
out.mkdir(parents=True, exist_ok=True)
ESPACE = "builds-argo" if SERVICE else "builds"
# Déployeur : kubernetes-admin (kind) ; system:admin en service (RKE2, lu dans l'audit de la 08 ; passe B1).
DECL, CTRL, BUILD, DEPL = ("system:serviceaccount:" + ("declencheurs-argo:rattrapage" if SERVICE else "declencheurs:declencheur"),
                           "system:serviceaccount:argo:argo", f"system:serviceaccount:{ESPACE}:build", "system:admin" if SERVICE else "kubernetes-admin")
lignes = []
D64 = "@sha256:" + "1" * 64
WF = {"apiVersion": "argoproj.io/v1alpha1", "kind": "Workflow", "metadata": {"name": "banc-abcde", "namespace": "builds"},
      "spec": {"workflowTemplateRef": {"name": "banc-v1"}, "arguments": {"parameters": [
          {"name": "depot", "value": "https://forgejo.poc.test/workspace/sample-app.git"}, {"name": "commit", "value": "6" * 40}]}}}
NOMWF = "banc-abcde"
if SERVICE:  # le corps que crée le rattrapage (jalon 1b), tel quel
    WF = json.loads((ICI / "rattrapage/testdata/workflow.json").read_text())
    NOMWF = WF["metadata"]["name"]
MD = {"apiVersion": "argoproj.io/v1alpha1", "kind": "WorkflowTemplate",
      "metadata": {"name": "sample-app-v1" if SERVICE else "banc-v1", "namespace": ESPACE}, "spec": {"entrypoint": "main"}}
TR = {"apiVersion": "argoproj.io/v1alpha1", "kind": "WorkflowTaskResult",
      "metadata": {"name": NOMWF + "-123", "namespace": ESPACE, "labels": {"workflows.argoproj.io/workflow": NOMWF}}}
POD = {"apiVersion": "v1", "kind": "Pod", "metadata": {"name": NOMWF + "-construire-123", "namespace": ESPACE},
       "spec": {"serviceAccountName": "build", "automountServiceAccountToken": False,
                "volumes": [{"name": "travail", "persistentVolumeClaim": {"claimName": "x"}}, {"name": "var-run-argo", "emptyDir": {}},
                            {"name": "exec-sa-token", "projected": {"sources": []}}],
                "initContainers": [{"name": "init", "image": execu}],
                "containers": [{"name": "wait", "image": execu, "volumeMounts": [{"name": "exec-sa-token", "mountPath": "/var/run/secrets/kubernetes.io/serviceaccount"}]},
                               {"name": "main", "image": "registre.banc/outils" + D64, "volumeMounts": [{"name": "travail", "mountPath": "/travail"}],
                                "env": [{"name": "ARGO_POD_NAME", "valueFrom": {"fieldRef": {"fieldPath": "metadata.name"}}}]}]}}


def cas(nom, attendu, regle, base, qui, desc, modif=None, extra=None):
    o = copy.deepcopy(base)
    if modif:
        modif(o)
    (out / f"{nom}.json").write_text(json.dumps(o))
    u = {"username": qui}
    if extra:
        u["extra"] = extra
    (out / f"{nom}.user.json").write_text(json.dumps({"apiVersion": "cli.kyverno.io/v1alpha1", "kind": "UserInfo", "metadata": {"name": "u"}, "userInfo": u}))
    lignes.append(f"{nom}\t{attendu}\t{regle}\t{desc}")


def sp(**kw):
    return lambda o: o["spec"].update(kw)


def wf(nom, desc, modif=None, qui=DECL, attendu="fail"):
    cas(nom, attendu, "argo-workflows", WF, qui, desc, modif)


wf("wf-integre", "modèle revu, paramètres nommés, par le déclencheur", attendu="pass")
wf("wf-sans-arguments", "sans arguments (refusé ensuite par l'attesteur)", lambda o: o["spec"].pop("arguments"), attendu="fail" if SERVICE else "pass")
wf("wf-createur", "créé par l'administrateur", qui=DEPL)
wf("wf-createur-build", "créé par le compte des étapes", qui=BUILD)
wf("wf-createur-ctrl", "créé par le contrôleur", qui=CTRL)
wf("wf-espace", f"hors de {ESPACE}", lambda o: o["metadata"].update(namespace="default"))
wf("wf-en-ligne", "templates en ligne", sp(templates=[], entrypoint="main"))
wf("wf-sans-ref", "sans workflowTemplateRef", lambda o: o["spec"].pop("workflowTemplateRef"))
wf("wf-entrypoint", "entrypoint", sp(entrypoint="publier"))
wf("wf-podspecpatch", "podSpecPatch (GHSA-3wf5-g532-rcrr)", sp(podSpecPatch="{}"))
wf("wf-hostnetwork", "hostNetwork (GHSA-3775-99mw-8rp4)", sp(hostNetwork=True))
wf("wf-compte", "serviceAccountName (GHSA-3775-99mw-8rp4)", sp(serviceAccountName="argo"))
wf("wf-contexte", "securityContext (GHSA-3775-99mw-8rp4)", sp(securityContext={"runAsUser": 0}))
wf("wf-artifactgc", "artifactGC.podSpecPatch (GHSA-48p8-g2fx-3wwm)", sp(artifactGC={"strategy": "OnWorkflowDeletion", "podSpecPatch": "{}"}))
for k, v in {"podGC": {"strategy": "OnPodCompletion"}, "ttlStrategy": {"secondsAfterCompletion": 0}, "shutdown": "Stop", "suspend": True, "onExit": "main",
             "hooks": {}, "workflowMetadata": {"labels": {}}, "volumes": [], "metrics": {"prometheus": []}, "archiveLogs": True, "priority": 1, "executor": {"serviceAccountName": "x"}}.items():
    wf("wf-" + k.lower(), k, sp(**{k: v}))
wf("wf-cluster", "clusterScope", lambda o: o["spec"]["workflowTemplateRef"].update(clusterScope=True))
wf("wf-autre-modele", "modèle absent de la liste", lambda o: o["spec"]["workflowTemplateRef"].update(name="autre"))
wf("wf-artefacts", "arguments.artifacts", lambda o: o["spec"]["arguments"].update(artifacts=[]))
wf("wf-parametre", "paramètre inconnu", lambda o: o["spec"]["arguments"]["parameters"].append({"name": "x", "value": "y"}))
wf("wf-valuefrom", "paramètre par valueFrom", lambda o: o["spec"]["arguments"]["parameters"].__setitem__(1, {"name": "commit", "valueFrom": {}}))
wf("wf-expression", "expression dans une valeur", lambda o: o["spec"]["arguments"]["parameters"][1].update(value="{{workflow.uid}}"))
wf("wf-statut", "statut posé à la création", lambda o: o.update(status={"phase": "Succeeded"}))

cas("md-integre", "pass", "argo-modeles", MD, DEPL, "modèle posé par le déployeur")
cas("md-build", "fail", "argo-modeles", MD, BUILD, "modèle posé par le compte des étapes")
cas("md-ctrl", "fail", "argo-modeles", MD, CTRL, "modèle posé par le contrôleur")
cas("md-espace", "fail", "argo-modeles", MD, DEPL, f"modèle hors de {ESPACE}", lambda o: o["metadata"].update(namespace="default"))
for k in ("CronWorkflow", "ClusterWorkflowTemplate", "WorkflowEventBinding", "WorkflowTaskSet", "WorkflowArtifactGCTask"):
    # champs exigés par le schéma des CRD : sans eux, l'API server refuse avant toute règle (premier passage en kind)
    o = {"apiVersion": "argoproj.io/v1alpha1", "kind": k, "metadata": {"name": "x", "namespace": ESPACE},
         "spec": {"CronWorkflow": {"schedules": ["0 0 * * *"], "workflowSpec": {}}, "WorkflowEventBinding": {"event": {"selector": "true"}}}.get(k, {})}
    if k == "ClusterWorkflowTemplate":
        o["metadata"].pop("namespace")
    cas("ty-" + k.lower(), "fail", "argo-types-inutilises", o, DEPL, k + ", par le déployeur")

EX = {"authentication.kubernetes.io/pod-name": [NOMWF + "-construire-123"]}
cas("tr-integre", "pass", "argo-resultats", TR, BUILD, "résultat de son propre pod", extra=EX)
cas("tr-autre-noeud", "fail", "argo-resultats", TR, BUILD, "résultat d'un autre nœud du même Workflow", lambda o: o["metadata"].update(name=NOMWF + "-999"), EX)
cas("tr-autre-wf", "fail", "argo-resultats", TR, BUILD, "résultat d'un autre Workflow (T2a)",
    lambda o: o["metadata"].update(name="victime-123", labels={"workflows.argoproj.io/workflow": "victime"}), EX)
cas("tr-autre-label", "fail", "argo-resultats", TR, BUILD, "son nom, label d'un autre Workflow", lambda o: o["metadata"].update(labels={"workflows.argoproj.io/workflow": "victime"}), EX)
cas("tr-sans-label", "fail", "argo-resultats", TR, BUILD, "sans label", lambda o: o["metadata"].pop("labels"), EX)
cas("tr-sans-pod", "fail", "argo-resultats", TR, BUILD, "jeton permanent, sans nom de pod")
cas("tr-autre-compte", "fail", "argo-resultats", TR, DEPL, "par l'administrateur", extra=EX)
cas("tr-espace", "fail", "argo-resultats", TR, BUILD, f"hors de {ESPACE}", lambda o: o["metadata"].update(namespace="default"), EX)


def po(nom, desc, modif=None, qui=CTRL, attendu="fail"):
    cas(nom, attendu, "argo-pods", POD, qui, desc, modif)


def main(**kw):
    return lambda o: o["spec"]["containers"][1].update(kw)


po("po-integre", "pod de l'étape, par le contrôleur", attendu="pass")
po("po-kata", "main privilégié sous Kata", lambda o: (o["spec"].update(runtimeClassName="kata"), main(securityContext={"privileged": True})(o)), attendu="pass")
po("po-createur", "créé par l'administrateur", qui=DEPL)
po("po-createur-build", "créé par le compte des étapes", qui=BUILD)
po("po-compte", "autre compte", sp(serviceAccountName="argo"))
po("po-jeton", "jeton monté d'office", sp(automountServiceAccountToken=True))
po("po-jeton-absent", "automountServiceAccountToken absent", lambda o: o["spec"].pop("automountServiceAccountToken"))
po("po-hote", "hostNetwork", sp(hostNetwork=True))
po("po-pid", "hostPID", sp(hostPID=True))
po("po-processus", "shareProcessNamespace", sp(shareProcessNamespace=True))
po("po-hostpath", "hostPath", lambda o: o["spec"]["volumes"].append({"name": "h", "hostPath": {"path": "/"}}))
po("po-secret", "volume secret (jeton permanent d'Argo)", lambda o: o["spec"]["volumes"].__setitem__(2, {"name": "exec-sa-token", "secret": {"secretName": "x"}}))
po("po-projete", "jeton projeté sous un autre nom", lambda o: o["spec"]["volumes"].append({"name": "t", "projected": {"sources": []}}))
po("po-jeton-main", "jeton d'exécuteur dans main", lambda o: o["spec"]["containers"][1]["volumeMounts"].append({"name": "exec-sa-token", "mountPath": "/x"}))
po("po-tag", "image de main par tag", main(image="registre.banc/outils:1"))
po("po-executeur", "autre image d'exécuteur", lambda o: o["spec"]["containers"][0].update(image="autre" + D64))
po("po-init", "autre image d'init", lambda o: o["spec"]["initContainers"][0].update(image="autre" + D64))
po("po-annexe", "conteneur annexe", lambda o: o["spec"]["containers"].append({"name": "x", "image": "x" + D64}))
po("po-privilege", "main privilégié hors Kata", main(securityContext={"privileged": True}))
po("po-capacite", "capacité ajoutée hors Kata", main(securityContext={"capabilities": {"add": ["SYS_ADMIN"]}}))
po("po-wait-privilege", "wait privilégié sous Kata", lambda o: (o["spec"].update(runtimeClassName="kata"), o["spec"]["containers"][0].update(securityContext={"privileged": True})))
po("po-envfrom", "envFrom", main(envFrom=[{"secretRef": {"name": "x"}}]))
po("po-env-secret", "variable lue d'un Secret", main(env=[{"name": "X", "valueFrom": {"secretKeyRef": {"name": "x", "key": "y"}}}]))

if SERVICE:
    # Changement 3 : nom lié au commit (le corps du rattrapage, wf-integre, est admis plus haut).
    C = WF["spec"]["arguments"]["parameters"][1]["value"]
    AUTRE = "b47e184245b0d245b7a0b9145135774965505442"

    def params(*p):
        return lambda o: o["spec"]["arguments"].update(parameters=list(p))

    def commit(v, nom=None):
        return lambda o: (o["spec"]["arguments"]["parameters"][1].update(value=v), o["metadata"].update(name=nom or "sample-app-" + v))

    DEP = WF["spec"]["arguments"]["parameters"][0]
    wf("wf-nom-autre-commit", "nom d'un autre commit", lambda o: o["metadata"].update(name="sample-app-" + AUTRE))
    wf("wf-nom-sans-prefixe", "nom = commit seul", lambda o: o["metadata"].update(name=C))
    wf("wf-commit-majuscules", "commit en majuscules, nom en minuscules", commit(C.upper(), "sample-app-" + C))
    wf("wf-commit-39", "commit de 39 caractères, nom accordé", commit(C[:39]))
    wf("wf-commit-double", "commit en double", params(DEP, {"name": "commit", "value": C}, {"name": "commit", "value": C}))
    wf("wf-depot-absent", "depot absent", params({"name": "commit", "value": C}))
    wf("wf-parametres-vides", "parameters vide", params())
    wf("wf-modele-banc", "modèle du banc kind", lambda o: o["spec"]["workflowTemplateRef"].update(name="banc-v1"))
    wf("wf-ancien-declencheur", "créé par le déclencheur du banc kind", qui="system:serviceaccount:declencheurs:declencheur")
    wf("wf-espace-builds", "dans l'espace builds de Tekton", lambda o: o["metadata"].update(namespace="builds"))
    cas("md-espace-builds", "fail", "argo-modeles", MD, DEPL, "modèle dans builds", lambda o: o["metadata"].update(namespace="builds"))
    cas("tr-ancien-compte", "fail", "argo-resultats", TR, "system:serviceaccount:builds:build", "par le compte des étapes du banc kind", extra=EX)

    # Changements 4 et 5 : les quatre pods exportés du banc Go (attesteur/testdata/sample-app-pods.json), à la forme de
    # création (sans status, uid, deletionTimestamp ni nodeName ; valeurs nulles ou vides retirées).
    def creation(x):
        if isinstance(x, dict):
            return {k: creation(v) for k, v in x.items() if v is not None and v != ""}
        if isinstance(x, list):
            return [creation(v) for v in x]
        return x

    PODS = {}
    for p in json.loads((ICI / "attesteur/testdata/sample-app-pods.json").read_text()):
        p = creation(p)
        p.pop("status", None)
        p["metadata"].pop("uid", None)
        p["spec"].pop("nodeName", None)
        for c in p["spec"]["initContainers"] + p["spec"]["containers"]:  # passe B1 : l'exécuteur du service, copie Zot au même digest
            if c["name"] in ("init", "wait"):
                assert c["image"] == "quay.io/argoproj/argoexec@" + execu.split("@", 1)[1], c["image"]
                c["image"] = execu
        PODS[p["metadata"]["annotations"]["workflows.argoproj.io/node-name"].rsplit(".", 1)[1]] = p
    assert sorted(PODS) == ["construire", "entrees", "publier", "sources"], sorted(PODS)
    banc = {"sources": "fail", "entrees": "fail", "construire": "pass", "publier": "fail"}
    for e, p in PODS.items():
        cas(f"po-sa-{e}", "pass", "argo-pods", p, CTRL, f"pod {e} de sample-app-v1 (banc Go)")
        q = copy.deepcopy(p)
        q["metadata"]["namespace"] = "builds"
        cas(f"po-sa-{e}-banc", banc[e], "argo-pods-banc", q, CTRL, f"pod {e} face à la règle du banc kind, dans builds")

    def volume(nom):
        return lambda o: next(v for v in o["spec"]["volumes"] if v["name"] == nom)

    def sur(e, desc, modif, nom):
        cas(nom, "fail", "argo-pods", PODS[e], CTRL, desc, modif)

    ZOT = next(v for v in PODS["publier"]["spec"]["volumes"] if v["name"] == "zot")
    NOTE = "workflows.argoproj.io/node-name"
    sur("entrees", "Secret zot dans le pod entrees", lambda o: o["spec"]["volumes"].append(copy.deepcopy(ZOT)), "po-secret-entrees")
    sur("publier", "autre secretName", lambda o: volume("zot")(o)["secret"].update(secretName="zot-images"), "po-secret-autre-cle")
    sur("publier", "Secret avec items", lambda o: volume("zot")(o)["secret"].update(items=[{"key": "config.json", "path": "c"}]), "po-secret-items")
    sur("publier", "volume du Secret sous un autre nom", lambda o: volume("zot")(o).update(name="zot2"), "po-secret-autre-volume")
    sur("publier", "annotation node-name absente", lambda o: o["metadata"]["annotations"].pop(NOTE), "po-secret-sans-note")
    sur("publier", "annotation node-name de construire", lambda o: o["metadata"]["annotations"].update({NOTE: NOMWF + ".construire"}), "po-secret-note-construire")
    sur("publier", "label du Workflow d'un autre nom", lambda o: o["metadata"]["labels"].update({"workflows.argoproj.io/workflow": "autre"}), "po-secret-autre-label")
    sur("entrees", "ConfigMap d'un autre nom", lambda o: o["spec"]["volumes"].append({"name": "autre", "configMap": {"name": "autre"}}), "po-cm-autre-nom")
    sur("entrees", "ca-poc vise une autre ConfigMap", lambda o: volume("ca-poc")(o)["configMap"].update(name="autre"), "po-cm-autre-cible")
    # Témoins de sélecteur (additif de la passe A) : le pod construire hors de l'espace que la liaison sélectionne. Mesuré
    # au passage 2 (admission-natives-2.log) : aucun résultat (0 0 0 0), le CLI applique le sélecteur d'espace.
    q = copy.deepcopy(PODS["construire"])
    q["metadata"]["namespace"] = "builds"
    cas("po-selecteur-service", "aucun", "argo-pods", q, CTRL, "témoin : pod dans builds face à la liaison de service (builds-argo)")
    cas("po-selecteur-banc", "aucun", "argo-pods-banc", PODS["construire"], CTRL, "témoin : pod dans builds-argo face à la liaison du banc (builds)")
(out / "cas.tsv").write_text("\n".join(lignes) + "\n")
print(f"{len(lignes)} cas")
