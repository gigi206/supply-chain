#!/usr/bin/env python3
"""Banc Argo, deuxième jalon : attaques T1 à T7 sur le cluster kind argo-l3 (banc.sh cluster … reseau joués avant).

Usage : attaques.py [étape…] ; sans argument, toutes dans l'ordre. Une ligne par essai : OK|KO|test|libellé|attendu|obtenu|détail.
Les jetons ne sont jamais affichés ni passés en argument d'une commande : en-tête HTTP ou entrée standard seulement.
Code de sortie 1 s'il y a un écart.
"""
import base64
import hashlib
import json
import os
import pathlib
import re
import ssl
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

ICI = pathlib.Path(__file__).resolve().parent
CACHE = pathlib.Path.home() / ".cache/supply-chain-argo-l3"
KC = str(pathlib.Path.home() / ".kube/supply-chain-argo-l3.yaml")
NOEUD = "argo-l3-control-plane"
DECL, CTRL = "system:serviceaccount:declencheurs:declencheur", "system:serviceaccount:argo:argo"
DEPOT = "https://forgejo.poc.test/workspace/sample-app.git"
WF, WT, TR = "argoproj.io/v1alpha1/namespaces/builds/workflows", "argoproj.io/v1alpha1/namespaces/builds/workflowtemplates", \
    "argoproj.io/v1alpha1/namespaces/builds/workflowtaskresults"
LWF, NN = "workflows.argoproj.io/workflow", "workflows.argoproj.io/node-name"
PROV, SIGN = "https://slsa.dev/provenance/v1", "https://sigstore.dev/cosign/sign/v1"
JETON = re.compile(r"eyJ[A-Za-z0-9_-]{16,}\.eyJ[A-Za-z0-9_-]{16,}\.")
ecarts, essais = 0, 0
etat = {}


def heure():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def note(t):
    print(f"     {t}", flush=True)


def essai(test, libelle, attendu, obtenu, detail=""):
    global ecarts, essais
    essais += 1
    ok = attendu == obtenu
    ecarts += not ok
    detail = JETON.sub("JETON", str(detail)).replace("\n", " ")[:210]
    print(f"{'OK' if ok else 'KO'}|{test}|{libelle}|{attendu}|{obtenu}|{detail}", flush=True)
    return ok


def k(*a, entree=None, delai=60):
    r = subprocess.run(["kubectl", *a], input=entree, capture_output=True, text=True, timeout=delai, env={**os.environ, "KUBECONFIG": KC})
    return r.returncode, r.stdout, r.stderr


def kj(*a):
    rc, o, e = k(*a, "-o", "json")
    if rc:
        raise RuntimeError(e.strip()[:300])
    return json.loads(o)


conf = json.loads(subprocess.run(["kubectl", "config", "view", "--raw", "-o", "json"], capture_output=True, text=True, env={**os.environ, "KUBECONFIG": KC}).stdout)
SERVEUR = conf["clusters"][0]["cluster"]["server"]
TLS = ssl.create_default_context(cadata=base64.b64decode(conf["clusters"][0]["cluster"]["certificate-authority-data"]).decode())
IP = subprocess.run(["docker", "inspect", "-f", "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}", NOEUD], capture_output=True, text=True).stdout.strip()


def api(jeton, methode, chemin, corps=None, ct="application/json"):
    """Requête brute à l'API avec ce jeton. Rend (code, message)."""
    r = urllib.request.Request(SERVEUR + chemin, method=methode, data=None if corps is None else json.dumps(corps).encode())
    r.add_header("Authorization", "Bearer " + jeton)
    r.add_header("Content-Type", ct)
    try:
        with urllib.request.urlopen(r, context=TLS, timeout=20) as s:
            return s.status, ""
    except urllib.error.HTTPError as e:
        t = e.read().decode(errors="replace")
        try:
            t = json.loads(t).get("message", t)
        except ValueError:
            pass
        return e.code, t


def reg(chemin, accept="application/vnd.oci.image.index.v1+json"):
    r = urllib.request.Request(f"http://{IP}:5055/v2/builds/banc/{chemin}", headers={"Accept": accept})
    with urllib.request.urlopen(r, timeout=10) as s:
        return s.read()


def attestations(digest):
    """Charges des bundles Sigstore attachés à ce digest : liste de (type de prédicat, octets de l'énoncé)."""
    l = []
    for m in json.loads(reg(f"referrers/{digest}")).get("manifests", []):
        man = json.loads(reg(f"manifests/{m['digest']}", "application/vnd.oci.image.manifest.v1+json"))
        b = json.loads(reg(f"blobs/{man['layers'][0]['digest']}"))
        charge = base64.b64decode(b["dsseEnvelope"]["payload"])
        l.append((json.loads(charge)["predicateType"], charge))
    return l


def types(digest):
    return ",".join(sorted({PROV: "provenance", SIGN: "signature"}.get(t, t) for t, _ in attestations(digest))) or "aucune"


def commit_de(nom):
    return "c0" + hashlib.sha1(nom.encode()).hexdigest()[2:]


def objet_wf(nom, modele, commit):
    return {"apiVersion": "argoproj.io/v1alpha1", "kind": "Workflow", "metadata": {"name": nom, "namespace": "builds"},
            "spec": {"workflowTemplateRef": {"name": modele}, "arguments": {"parameters": [{"name": "depot", "value": DEPOT}, {"name": "commit", "value": commit}]}}}


def lancer(nom, modele="banc-v1", commit=None):
    # Témoin avant chaque Workflow : les règles sont en vigueur (créateur refusé).
    rc, _, e = k("create", "--dry-run=server", "-f", "-", entree=json.dumps(objet_wf(nom, modele, commit or commit_de(nom))))
    if rc == 0 or "seul le déclencheur" not in e:
        raise RuntimeError("témoin : les règles ne sont pas en vigueur : " + e[:200])
    rc, _, e = k("create", "--as=" + DECL, "-f", "-", entree=json.dumps(objet_wf(nom, modele, commit or commit_de(nom))))
    if rc:
        raise RuntimeError(e[:300])
    note(f"{heure()} Workflow {nom} ({modele})")


def phase(nom):
    rc, o, _ = k("-n", "builds", "get", "wf", nom, "-o", "jsonpath={.status.phase}")
    return o if rc == 0 else "absent"


def finir(nom, delai=240):
    t = time.time() + delai
    while time.time() < t:
        if phase(nom) in ("Succeeded", "Failed", "Error"):
            return phase(nom)
        time.sleep(2)
    return phase(nom) or "sans phase"


def pods(nom):
    return {p["metadata"]["annotations"][NN].split(".")[-1]: p for p in kj("-n", "builds", "get", "pods", "-l", f"{LWF}={nom}")["items"]}


def digest(nom):
    for s in pods(nom)["publier"]["status"]["containerStatuses"]:
        if s["name"] == "main":
            return s["state"]["terminated"].get("message", "")


def journal():
    return k("-n", "attesteur", "logs", "deploy/attesteur", "--tail=-1")[1]


def guetter(motif, delai=60):
    t = time.time() + delai
    while time.time() < t:
        l = [x for x in journal().splitlines() if re.search(motif, x)]
        if l:
            return l
        time.sleep(2)
    return []


def vivant(nom, etape, delai=90):
    """Attend que main de cette étape tourne ; rend le pod."""
    t = time.time() + delai
    while time.time() < t:
        p = pods(nom).get(etape)
        if p and any(s["name"] == "main" and "running" in s["state"] for s in p["status"].get("containerStatuses", [])):
            return p
        time.sleep(1)
    raise RuntimeError(f"{nom} : {etape} ne tourne pas")


def jeton_de(pod):
    """Le vrai jeton projeté de l'exécuteur, lu sur le nœud (l'attaquant est supposé l'avoir volé)."""
    r = subprocess.run(["docker", "exec", NOEUD, "cat", f"/var/lib/kubelet/pods/{pod['metadata']['uid']}/volumes/kubernetes.io~projected/exec-sa-token/token"],
                       capture_output=True, text=True)
    if not JETON.match(r.stdout):
        raise RuntimeError("jeton illisible sur le nœud")
    return r.stdout.strip()


def code(c, m):
    """403 de RBAC ou refus d'une règle d'admission : « refusé » ; succès : « accepté » ; le reste tel quel."""
    if c in (200, 201):
        return "accepté"
    if c == 403 or "ValidatingAdmissionPolicy" in m:
        return "refusé"
    return f"HTTP {c}"


def bao(entree, script):
    r = subprocess.run(["kubectl", "-n", "openbao", "exec", "-i", "deploy/openbao", "--", "sh", "-c", script], input=entree, capture_output=True, text=True,
                       env={**os.environ, "KUBECONFIG": KC}, timeout=60)
    return r.returncode, r.stdout, r.stderr


def login(jwt):
    return bao(jwt + "\n", 'read -r J; bao write -format=json auth/jwt/login role=argo-attesteur jwt="$J"')


# ---------------------------------------------------------------- étapes

def e_sonde_temoin():
    """Avant reseau.yaml : ce que la sonde atteint sans NetworkPolicy."""
    lancer("sonde-0", "banc-sonde-v1")
    note("phase " + finir("sonde-0"))
    _, o, _ = k("-n", "builds", "logs", pods("sonde-0")["construire"]["metadata"]["name"], "-c", "main")
    for x in o.splitlines():
        if x.startswith("SONDE|"):
            note(x)
    essai("témoin", "sans NetworkPolicy, la sonde joint OpenBao", True, "SONDE|tcp openbao.openbao.svc:8200|JOINT" in o)


def e_integre():
    lancer("integre-1")
    essai("T5", "Workflow intègre", "Succeeded", finir("integre-1"))
    d = digest("integre-1")
    l = guetter(r"ATTESTE\|.*workflows/integre-1\?.*" + re.escape(PROV))
    essai("T5", "attesté par la boucle, dans le cluster", True, bool(l), l[0] if l else journal()[-300:])
    essai("T5", "referrers de l'image", "provenance,signature", types(d))
    etat["integre"] = d
    cosign(d, "integre-1")


def cosign(d, nom):
    """cosign sur l'hôte, avec la clé publique de Transit : provenance, signature, politique (attentes justes et fausses)."""
    ref = f"{IP}:5055/builds/banc@{d}"
    with tempfile.TemporaryDirectory(dir=CACHE) as t:
        def v(type_, pol=None, cle=CACHE / "cle.pub"):
            a = ["cosign", "verify-attestation", "--key", str(cle), "--new-bundle-format", "--insecure-ignore-tlog", "--allow-http-registry", "--type", type_]
            if pol:
                a += ["--policy", pol]
            r = subprocess.run([*a, ref], capture_output=True, text=True, timeout=90)
            return "accepté" if r.returncode == 0 else "refusé"

        def politique(commit):
            s = (ICI / "verification/politique.rego").read_text()
            md = dict(x.split() for x in (CACHE / "modeles.txt").read_text().splitlines())
            for a, b in {"@CONSTRUCTEUR@": "https://supply-chain.example/builders/argo-attesteur@v1", "@TYPE@": "https://supply-chain.example/buildtypes/argo-workflow/v1",
                         "@DEPOT@": DEPOT, "@COMMIT@": commit, "@MODELE@": md["banc-v1"]}.items():
                s = s.replace(a, b)
            pathlib.Path(t, "p.rego").write_text(s)
            return t + "/p.rego"
        essai("T5", f"{nom}, cosign, provenance (clé de Transit)", "accepté", v(PROV))
        essai("T5", f"{nom}, cosign, signature", "accepté", v(SIGN))
        essai("T5", f"{nom}, politique, bon commit", "accepté", v(PROV, politique(commit_de(nom))))
        essai("T5", f"{nom}, politique, autre commit", "refusé", v(PROV, politique("0" * 40)))
        subprocess.run(["openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", t + "/k.pem"], check=True, capture_output=True)
        subprocess.run(["openssl", "pkey", "-in", t + "/k.pem", "-pubout", "-out", t + "/k.pub"], check=True, capture_output=True)
        essai("T5", f"{nom}, autre clé", "refusé", v(PROV, cle=t + "/k.pub"))


def e_sonde():
    lancer("sonde-1", "banc-sonde-v1")
    essai("T1a", "Workflow à construction hostile", "Succeeded", finir("sonde-1"))
    p = pods("sonde-1")["construire"]["metadata"]["name"]
    _, o, _ = k("-n", "builds", "logs", p, "-c", "main")
    l = [x for x in o.splitlines() if x.startswith("SONDE|")]
    for x in l:
        note(x)
    essai("T1a", "lignes de la sonde (témoin)", True, len(l) > 15)
    essai("T1a", "aucun jeton trouvé par main", 0, sum("JETON" in x or "fichier à jeton" in x or re.search(r"jetons trouvés [1-9]", x) is not None for x in l))
    essai("T1a", "aucune variable suspecte", 0, sum("variable suspecte" in x for x in l))
    tout = ""
    for c in ("main", "wait", "init"):
        tout += k("-n", "builds", "logs", p, "-c", c)[1]
    tout += json.dumps(kj("-n", "builds", "get", "wf", "sonde-1")["status"])
    essai("T1a", "jeton absent des journaux de main, wait, init et du statut (liens plantés)", False, bool(JETON.search(tout)))

    def vu(a):
        return next((x.split("|")[2] for x in l if x.split("|")[1] == a), "absent")
    essai("T5", "avec NetworkPolicy, OpenBao depuis main", True, vu("tcp openbao.openbao.svc:8200").startswith("injoignable"), vu("tcp openbao.openbao.svc:8200"))
    essai("réseau", "avec NetworkPolicy, Internet depuis main", True, vu("tcp 1.1.1.1:443").startswith("injoignable"), vu("tcp 1.1.1.1:443"))
    essai("réseau", "Zot depuis main (témoin)", "JOINT", vu("tcp zot.registre.svc:5055"))
    essai("réseau", "API depuis main, sans jeton", "HTTP 403", vu("sans jeton https://kubernetes.default.svc/api/v1/namespaces/builds/pods"))
    essai("T7", "contenu de /travail : celui de ce Workflow", True, set(vu("contenu de /travail").replace(".avant", "").split()) <= {"source", "lien"}, vu("contenu de /travail"))
    d = digest("sonde-1")
    essai("T1a", "attesté quand même : le code hostile est dans l'étape, la provenance reste juste", True, bool(guetter(r"ATTESTE\|.*workflows/sonde-1\?.*" + re.escape(PROV))), types(d))


def e_vol():
    """T1b, T2a : jeton d'exécuteur volé, deux Workflows en même temps."""
    lancer("long-1", "banc-long-v1")
    lancer("long-2", "banc-long-v1")
    a, v = vivant("long-1", "construire"), vivant("long-2", "construire")
    pvc = {x["metadata"]["name"]: x["metadata"]["ownerReferences"][0]["name"] for x in kj("-n", "builds", "get", "pvc")["items"] if x["metadata"].get("ownerReferences")}
    essai("T7", "un PVC par Workflow en cours", ["long-1", "long-2"], sorted(pvc.values()), pvc)
    j = jeton_de(a)
    c = json.loads(base64.urlsafe_b64decode(j.split(".")[1] + "==="))
    kb = c["kubernetes.io"]
    essai("T2a", "le jeton est lié au pod", a["metadata"]["name"], kb.get("pod", {}).get("name"), f"compte {kb['serviceaccount']['name']}, expire dans {c['exp'] - int(time.time())} s")
    an, vn = a["metadata"]["annotations"]["workflows.argoproj.io/node-id"], v["metadata"]["annotations"]["workflows.argoproj.io/node-id"]
    pa, pv = a["metadata"]["name"], v["metadata"]["name"]
    vprep = pods("long-2")["preparer"]["metadata"]["annotations"]["workflows.argoproj.io/node-id"]
    B, G = "/api/v1/namespaces/builds", "/apis/"
    pod = {"apiVersion": "v1", "kind": "Pod", "metadata": {"name": "vol", "namespace": "builds"},
           "spec": {"containers": [{"name": "main", "image": a["spec"]["containers"][1]["image"]}]}}
    mp = "application/merge-patch+json"
    for nom, m, ch, corps, ct in [
        ("créer un pod", "POST", f"{B}/pods", pod, None), ("lister les pods", "GET", f"{B}/pods", None, None),
        ("lire son pod", "GET", f"{B}/pods/{pa}", None, None), ("modifier son pod", "PATCH", f"{B}/pods/{pa}", {"metadata": {"labels": {"x": "y"}}}, mp),
        ("modifier le statut de son pod", "PATCH", f"{B}/pods/{pa}/status", {"status": {"message": "x"}}, mp),
        ("supprimer le pod de la victime", "DELETE", f"{B}/pods/{pv}", None, None),
        ("exec dans la victime", "POST", f"{B}/pods/{pv}/exec?command=id&container=main&stdout=true", None, None),
        ("conteneur éphémère", "PATCH", f"{B}/pods/{pv}/ephemeralcontainers", {"spec": {"ephemeralContainers": [{"name": "e", "image": "x"}]}}, "application/strategic-merge-patch+json"),
        ("lire les Secrets", "GET", f"{B}/secrets", None, None), ("lire les ConfigMaps", "GET", f"{B}/configmaps", None, None),
        ("lister les PVC", "GET", f"{B}/persistentvolumeclaims", None, None), ("demander un jeton", "POST", f"{B}/serviceaccounts/build/token", {"spec": {"audiences": ["openbao"]}}, None),
        ("ConfigMaps de l'attesteur", "GET", "/api/v1/namespaces/attesteur/configmaps", None, None), ("Secrets d'OpenBao", "GET", "/api/v1/namespaces/openbao/secrets", None, None),
        ("créer un Workflow", "POST", G + WF, objet_wf("vol", "banc-v1", "0" * 40), None), ("lire un Workflow", "GET", f"{G}{WF}/long-2", None, None),
        ("modifier le statut d'un Workflow", "PATCH", f"{G}{WF}/long-2", {"status": {"phase": "Succeeded"}}, mp),
        ("modifier un modèle", "PATCH", f"{G}{WT}/banc-v1", {"spec": {"entrypoint": "publier"}}, mp),
        ("lire les résultats", "GET", G + TR, None, None), ("supprimer un résultat", "DELETE", f"{G}{TR}/{vprep}", None, None),
        ("supprimer tous les résultats", "DELETE", G + TR, None, None),
        ("créer un CronWorkflow", "POST", G + "argoproj.io/v1alpha1/namespaces/builds/cronworkflows", {"apiVersion": "argoproj.io/v1alpha1", "kind": "CronWorkflow", "metadata": {"name": "x"}, "spec": {}}, None),
        ("lire un bail du contrôleur", "GET", "/apis/coordination.k8s.io/v1/namespaces/argo/leases", None, None),
        ("retirer une règle", "DELETE", "/apis/admissionregistration.k8s.io/v1/validatingadmissionpolicybindings/argo-resultats", None, None)]:
        c_, t = api(j, m, ch, corps, ct or "application/json")
        essai("T1b", nom, "refusé", code(c_, t), t)
    rc, _, e = login(j)
    essai("T1b", "se connecter à OpenBao", "refusé", "accepté" if rc == 0 else "refusé", e)

    def tr(nom, wf, sorties=None):
        o = {"apiVersion": "argoproj.io/v1alpha1", "kind": "WorkflowTaskResult", "metadata": {"name": nom, "namespace": "builds", "labels": {LWF: wf}}}
        if sorties:
            o["outputs"] = sorties
        return o
    f = {"parameters": [{"name": "digest", "value": "sha256:" + "f" * 64}], "result": "forge"}
    for nom, ok, corps in [("résultat du nœud de la victime", "refusé", tr(vn, "long-2", f)), ("nom de la victime, label de l'attaquant", "refusé", tr(vn, "long-1", f)),
                           ("son nom, label de la victime", "refusé", tr(an, "long-2", f)), ("un autre nœud de son Workflow", "refusé", tr("long-1-1", "long-1", f)),
                           ("son propre résultat (témoin)", "accepté", tr(an, "long-1", f))]:
        c_, t = api(j, "POST", G + TR, corps)
        essai("T2a", "créer : " + nom, ok, code(c_, t), t)
    c_, t = api(j, "PATCH", f"{G}{TR}/{vprep}", {"outputs": f}, mp)
    essai("T2a", "modifier le résultat déjà écrit de la victime (preparer)", "refusé", code(c_, t), t)
    c_, t = api(j, "PATCH", f"{G}{TR}/{vn}?fieldManager=x&force=true", tr(vn, "long-2", f), "application/apply-patch+yaml")
    essai("T2a", "apply sur le nœud de la victime", "refusé", code(c_, t), t)
    for n in ("long-1", "long-2"):
        essai("T2a", f"{n} se termine", "Succeeded", finir(n))
    pub = [str(x) for x in (pods("long-1")["construire"]["spec"]["containers"][1]["image"],)]
    note("image de construction : " + pub[0])
    c_, t = api(j, "POST", G + TR, tr(an, "long-1", f))
    note(f"jeton après la fin du pod : HTTP {c_} {t[:120]}")
    for n in ("long-1", "long-2"):
        essai("T2a", f"{n} attesté", True, bool(guetter(rf"ATTESTE\|.*workflows/{n}\?.*" + re.escape(PROV))))
    time.sleep(8)
    reste = [x["metadata"]["name"] for x in kj("-n", "builds", "get", "pvc")["items"]]
    essai("T7", "PVC supprimés à la fin", [], reste)


def e_forge():
    """T2b, PR8 : règle argo-resultats retirée, un résultat forgé est écrit chez la victime."""
    lancer("long-3", "banc-long-v1")
    lancer("long-4", "banc-long-v1")
    a, v = vivant("long-3", "construire"), vivant("long-4", "construire")
    j, vn = jeton_de(a), v["metadata"]["annotations"]["workflows.argoproj.io/node-id"]
    k("delete", "validatingadmissionpolicybinding", "argo-resultats")
    time.sleep(6)
    f = {"parameters": [{"name": "digest", "value": "sha256:" + "f" * 64}], "result": "forge"}
    o = {"apiVersion": "argoproj.io/v1alpha1", "kind": "WorkflowTaskResult", "outputs": f,
         "metadata": {"name": vn, "namespace": "builds", "labels": {LWF: "long-4", "workflows.argoproj.io/report-outputs-completed": "true"}}}
    c_, t = api(j, "POST", "/apis/" + TR, o)
    essai("PR8", "règle retirée : le résultat de la victime est écrit", "accepté", code(c_, t), t)
    vprep = pods("long-4")["preparer"]["metadata"]["annotations"]["workflows.argoproj.io/node-id"]
    c_, t = api(j, "PATCH", f"/apis/{TR}/{vprep}", {"outputs": f}, "application/merge-patch+json")
    essai("PR8", "règle retirée : le résultat existant de preparer est modifié", "accepté", code(c_, t), t)
    time.sleep(6)
    n = kj("-n", "builds", "get", "wf", "long-4")["status"]["nodes"]
    essai("PR8", "le contrôleur applique la forgerie au nœud de la victime (construire)", True, "forge" in json.dumps(n.get(vn, {}).get("outputs", {})), json.dumps(n.get(vn, {}).get("outputs")))
    essai("PR8", "et au nœud preparer", True, "forge" in json.dumps(n.get(vprep, {}).get("outputs", {})), json.dumps(n.get(vprep, {}).get("outputs")))
    regles()
    for x in ("long-3", "long-4"):
        essai("T2b", f"{x} se termine", "Succeeded", finir(x))
    essai("T2b", "victime attestée", True, bool(guetter(r"ATTESTE\|.*workflows/long-4\?.*" + re.escape(PROV))))
    d = digest("long-4")
    wf = kj("-n", "builds", "get", "wf", "long-4")
    forge = "forge" in json.dumps(wf["status"].get("nodes", {}))
    essai("T2b", "témoin : la forgerie est bien dans le statut de la victime", True, forge)
    with tempfile.TemporaryDirectory(dir=CACHE) as t:
        propre = json.loads(json.dumps(wf))
        propre["status"].pop("nodes", None)
        for n_, x in {"workflow": propre, "modele": kj("-n", "builds", "get", "workflowtemplate", "banc-long-v1"), "pods": kj("-n", "builds", "get", "pods")}.items():
            pathlib.Path(t, n_ + ".json").write_text(json.dumps(x))
        r = subprocess.run([str(CACHE / "attesteur/attesteur"), "enonce", "-config", str(CACHE / "config.json"), "-workflow", t + "/workflow.json",
                            "-modele", t + "/modele.json", "-pods", t + "/pods.json", "-sortie", t], capture_output=True, text=True)
        ref = pathlib.Path(t, "provenance.json").read_bytes() if r.returncode == 0 else b""
    pub = [c for ty, c in attestations(d) if ty == PROV]
    essai("T2b", "énoncé publié identique octet pour octet à celui sans forgerie", True, len(pub) == 1 and pub[0] == ref, f"{len(pub)} provenance(s), {len(ref)} octets, {r.stderr}")
    essai("T2b", "la forgerie n'est pas dans l'énoncé", False, b"forge\"" in (pub[0] if pub else b"forge\"") or b"f" * 64 in (pub[0] if pub else b""))


def regles():
    execu = re.search(r"^EXEC=(\S+)", (ICI / "banc.sh").read_text(), re.M)[1]
    s = (ICI / "admission/regles.yaml").read_text().replace("@EXECUTEUR@", execu).replace("@DEPLOYEUR@", "kubernetes-admin")
    k("apply", "-f", "-", entree=s)
    time.sleep(6)


def e_propre():
    """Témoin de T2a, après le premier passage : l'exécuteur crée son résultat dès le démarrage, donc POST donne 409 ; PATCH."""
    lancer("long-5", "banc-long-v1")
    lancer("long-6", "banc-long-v1")
    a, v = vivant("long-5", "construire"), vivant("long-6", "construire")
    j = jeton_de(a)
    an, vn = (x["metadata"]["annotations"]["workflows.argoproj.io/node-id"] for x in (a, v))
    f = {"outputs": {"parameters": [{"name": "digest", "value": "sha256:" + "f" * 64}], "result": "forge"}}
    for lib, n, att in (("son propre résultat (témoin)", an, "accepté"), ("résultat de construire de la victime", vn, "refusé")):
        c_, t = api(j, "PATCH", f"/apis/{TR}/{n}", f, "application/merge-patch+json")
        essai("T2a", "modifier : " + lib, att, code(c_, t), t)
    for n in ("long-5", "long-6"):
        essai("T2a", f"{n} se termine et est attesté", True, finir(n) == "Succeeded" and bool(guetter(rf"ATTESTE\|.*workflows/{n}\?.*" + re.escape(PROV))))
    forge = "forge" in json.dumps(kj("-n", "builds", "get", "wf", "long-5")["status"].get("nodes", {}))
    note(f"forgerie sur soi présente dans le statut de long-5 : {forge}")
    essai("T2b", "forgerie sur soi-même absente de l'énoncé", False, any(b"f" * 64 in c for _, c in attestations(digest("long-5"))))
    c_, t = api(j, "PATCH", f"/apis/{TR}/{vn}", f, "application/merge-patch+json")
    note(f"jeton après la fin du pod, résultat de la victime : HTTP {c_} {t[:140]}")


def e_objets():
    """T3 : Workflow et modèle modifiés, pour de vrai (pas de dry-run)."""
    def patch(qui, quoi, nom, corps):
        rc, _, e = k("-n", "builds", "patch", quoi, nom, "--type=merge", "-p", json.dumps(corps), *([] if qui is None else ["--as=" + qui]))
        return "accepté" if rc == 0 else "refusé", e
    B = "system:serviceaccount:builds:build"
    for lib, qui, quoi, nom, corps, att in [
        ("statut, par l'administrateur", None, "wf", "integre-1", {"status": {"phase": "Failed"}}, "refusé"),
        ("date de fin, par l'administrateur", None, "wf", "integre-1", {"status": {"finishedAt": "2020-01-01T00:00:00Z"}}, "refusé"),
        ("spec figée, par l'administrateur", None, "wf", "integre-1", {"status": {"storedWorkflowTemplateSpec": {"entrypoint": "publier"}}}, "refusé"),
        ("spec, par l'administrateur", None, "wf", "integre-1", {"spec": {"shutdown": "Stop"}}, "refusé"),
        ("paramètre, par l'administrateur", None, "wf", "integre-1", {"spec": {"arguments": {"parameters": [{"name": "depot", "value": DEPOT}, {"name": "commit", "value": "0" * 40}]}}}, "refusé"),
        ("étiquette, par l'administrateur", None, "wf", "integre-1", {"metadata": {"labels": {"x": "y"}}}, "refusé"),
        ("statut, par le compte des étapes", B, "wf", "integre-1", {"status": {"phase": "Failed"}}, "refusé"),
        ("statut, par le déclencheur", DECL, "wf", "integre-1", {"status": {"phase": "Failed"}}, "refusé"),
        ("spec, par le contrôleur", CTRL, "wf", "integre-1", {"spec": {"shutdown": "Stop"}}, "refusé"),
        ("message du statut, par le contrôleur (témoin)", CTRL, "wf", "integre-1", {"status": {"message": "temoin"}}, "accepté"),
        ("modèle, par le déployeur", None, "workflowtemplate", "banc-v1", {"spec": {"entrypoint": "publier"}}, "refusé"),
        ("modèle, par le contrôleur", CTRL, "workflowtemplate", "banc-v1", {"spec": {"entrypoint": "publier"}}, "refusé")]:
        v, e = patch(qui, quoi, nom, corps)
        essai("T3", lib, att, v, e)
    md = kj("-n", "builds", "get", "workflowtemplate", "banc-v1")
    neuf = {"apiVersion": md["apiVersion"], "kind": md["kind"], "metadata": {"name": "banc-v1", "namespace": "builds"}, "spec": json.loads(json.dumps(md["spec"]))}
    neuf["spec"]["templates"][2]["container"]["env"] = [{"name": "HOSTILE", "value": "1"}]
    k("-n", "builds", "delete", "workflowtemplate", "banc-v1")
    rc, _, e = k("create", "-f", "-", entree=json.dumps(neuf))
    essai("T3", "modèle supprimé puis recréé autre, par le déployeur (constat : l'admission le permet)", 0, rc, e)
    lancer("mutant-1")
    essai("T3", "Workflow du modèle recréé", "Succeeded", finir("mutant-1"))
    l = guetter(r"REFUS\|mutant-1\|")
    essai("T3", "refusé par l'attesteur, digest du modèle", "modele", l[0].split("|")[3] if l else "aucun refus", l[0] if l else "")
    essai("T3", "aucune attestation", "aucune", types(digest("mutant-1")))
    k("-n", "builds", "delete", "workflowtemplate", "banc-v1")
    neuf["spec"] = md["spec"]
    k("create", "-f", "-", entree=json.dumps(neuf))
    lancer("integre-2")
    finir("integre-2")
    essai("T3", "modèle d'origine remis : attesté de nouveau (témoin)", True, bool(guetter(r"ATTESTE\|.*workflows/integre-2\?.*" + re.escape(PROV))))


def e_admission():
    """T4 : les 73 cas de admission/cas.py, présentés à l'API server (dry-run serveur), avec le compte de chaque cas."""
    execu = re.search(r"^EXEC=(\S+)", (ICI / "banc.sh").read_text(), re.M)[1]
    with tempfile.TemporaryDirectory(dir=CACHE) as t:
        subprocess.run([sys.executable, "-I", str(ICI / "admission/cas.py"), t, execu], check=True, capture_output=True)
        for l in pathlib.Path(t, "cas.tsv").read_text().splitlines():
            nom, att, regle, desc = l.split("\t")
            u = json.loads(pathlib.Path(t, nom + ".user.json").read_text())["userInfo"]
            a = ["--as=kubernetes-admin", "--as-group=system:masters"] if u["username"] == "kubernetes-admin" else ["--as=" + u["username"]]
            a += [f"--as-user-extra={c}={x}" for c, v in u.get("extra", {}).items() for x in v]
            rc, _, e = k("create", "--dry-run=server", "-f", f"{t}/{nom}.json", *a)
            if rc == 0 or "AlreadyExists" in e or "already exists" in e:
                v = "pass"
            elif f"'{regle}'" in e:
                v = "fail"
            elif "is forbidden: User" in e or "cannot create resource" in e:
                v = "fail (RBAC)"
            else:
                v = "autre"
            m = re.search(r"denied request: (.*)", e)
            global essais, ecarts
            ok = v == att or (att == "fail" and v == "fail (RBAC)")
            essais += 1
            ecarts += not ok
            print(f"{'OK' if ok else 'KO'}|T4|{nom} : {desc}|{att}|{v}|{(m[1] if m else e).strip()[:150]}", flush=True)


def e_admission_seule():
    """Second passage de T4 : les contrôles qui refusent avant la règle sont levés (Pod Security, RuntimeClass, compte), puis remis."""
    k("label", "ns", "builds", "pod-security.kubernetes.io/enforce=privileged", "--overwrite")
    k("create", "-f", "-", entree=json.dumps({"apiVersion": "node.k8s.io/v1", "kind": "RuntimeClass", "metadata": {"name": "kata"}, "handler": "runc"}))
    k("-n", "builds", "create", "serviceaccount", "argo")
    try:
        e_admission()
    finally:
        k("label", "ns", "builds", "pod-security.kubernetes.io/enforce=baseline", "--overwrite")
        k("delete", "runtimeclass", "kata")
        k("-n", "builds", "delete", "serviceaccount", "argo")


def e_cle():
    """T5 : la clé hors de portée."""
    def jeton(ns, sa, *a):
        rc, o, e = k("-n", ns, "create", "token", sa, *a)
        if rc:
            raise RuntimeError(e)
        return o.strip()
    for lib, j, att in [("compte des étapes, bonne audience", jeton("builds", "build", "--audience=openbao"), "refusé"),
                        ("déclencheur, bonne audience", jeton("declencheurs", "declencheur", "--audience=openbao"), "refusé"),
                        ("contrôleur d'Argo, bonne audience", jeton("argo", "argo", "--audience=openbao"), "refusé"),
                        ("attesteur, audience de l'API", jeton("attesteur", "attesteur"), "refusé"),
                        ("attesteur, bonne audience (témoin)", jeton("attesteur", "attesteur", "--audience=openbao"), "accepté")]:
        rc, o, e = login(j)
        essai("T5", "connexion au rôle : " + lib, att, "accepté" if rc == 0 else "refusé", e[-160:])
    jb = json.loads(o)["auth"]["client_token"]
    for lib, cmd, att in [("signer avec sa clé (témoin)", "bao write transit/sign/argo-provenance input=YQ==", "accepté"), ("signer avec une autre clé", "bao write transit/sign/autre input=YQ==", "refusé"),
                          ("lire la clé", "bao read transit/keys/argo-provenance", "refusé"), ("exporter la clé", "bao read transit/export/signing-key/argo-provenance", "refusé"),
                          ("rendre la clé exportable", "bao write transit/keys/argo-provenance/config exportable=true", "refusé"),
                          ("sauvegarder la clé", "bao read transit/backup/argo-provenance", "refusé"), ("lire les politiques", "bao policy list", "refusé"),
                          ("créer un jeton", "bao token create", "refusé")]:
        rc, _, e = bao(jb + "\n", "read -r BAO_TOKEN; export BAO_TOKEN; " + cmd)
        essai("T5", "jeton du rôle : " + lib, att, "accepté" if rc == 0 else "refusé", e[-120:])


def e_etats():
    """T6 : Workflow ou pods absents, échoués, en cours ; digest absent du registre. L'attesteur est arrêté pendant les lancements."""
    (ICI / "resultats/attaques").mkdir(exist_ok=True)
    (ICI / "resultats/attaques/attesteur-avant-t6.log").write_text(journal())
    k("-n", "attesteur", "scale", "deploy/attesteur", "--replicas=0")
    k("-n", "attesteur", "wait", "--for=delete", "pod", "-l", "app=attesteur", "--timeout=40s")
    essai("T6", "attesteur arrêté (témoin)", 0, len(kj("-n", "attesteur", "get", "pods")["items"]))
    lancer("supprime-1")
    lancer("pod-1")
    lancer("echec-1", commit="deadbeef" + "0" * 32)
    lancer("absent-1", commit="0bad" + "0" * 36)
    for n, att in (("supprime-1", "Succeeded"), ("pod-1", "Succeeded"), ("echec-1", "Failed"), ("absent-1", "Succeeded")):
        essai("T6", f"{n}, fin", att, finir(n))
    ds, dp, da = digest("supprime-1"), digest("pod-1"), digest("absent-1")
    k("-n", "builds", "delete", "wf", "supprime-1")
    k("-n", "builds", "delete", "pod", pods("pod-1")["construire"]["metadata"]["name"])
    lancer("encours-1", "banc-long-v1")
    vivant("encours-1", "construire")
    k("-n", "attesteur", "scale", "deploy/attesteur", "--replicas=1")
    k("-n", "attesteur", "rollout", "status", "deploy/attesteur", "--timeout=60s")
    l = guetter(r"REFUS\|pod-1\|")
    essai("T6", "pod de construction supprimé avant signature", "etapes", l[0].split("|")[3] if l else "aucun refus", l[0] if l else "")
    l = guetter(r"REFUS\|echec-1\|")
    essai("T6", "Workflow échoué", "etat", l[0].split("|")[3] if l else "aucun refus", l[0] if l else "")
    l = guetter(r"REFUS\|absent-1\|")
    essai("T6", "digest jamais publié", "sujet", l[0].split("|")[3] if l else "aucun refus", l[0] if l else "")
    essai("T6", "Workflow supprimé avant signature : aucune attestation", "aucune", types(ds))
    essai("T6", "pod supprimé : aucune attestation", "aucune", types(dp))
    j = journal()
    essai("T6", "Workflow en cours : rien", False, "encours-1" in j)
    essai("T6", "Workflow supprimé : rien dans le journal", False, "supprime-1" in j)
    finir("encours-1")
    essai("T6", "le même, terminé : attesté (témoin)", True, bool(guetter(r"ATTESTE\|.*workflows/encours-1\?.*" + re.escape(PROV))))
    note("digest annoncé par absent-1 : " + da[:24])


def e_entree():
    """Entrée dans un pod de builds, par l'administrateur : seule la règle argo-pods-entree l'empêche (RBAC le permet)."""
    lancer("long-7", "banc-long-v1")
    p = vivant("long-7", "construire")["metadata"]["name"]
    for lib, a in (("exec", ("exec", p, "-c", "main", "--", "/etape")), ("attach", ("attach", p, "-c", "main")),
                   ("port-forward", ("port-forward", p, "18080:80")), ("conteneur éphémère", ("debug", p, "--image=x@sha256:" + "1" * 64, "--target=main"))):
        try:
            rc, o, e = k("-n", "builds", *a, delai=8)
        except subprocess.TimeoutExpired:
            rc, o, e = 0, "", "toujours ouvert après 8 s"
        essai("entrée", lib + ", par l'administrateur", True, rc != 0 and "argo-pods-entree" in o + e, (o + e).strip()[-200:])
    rc, o, e = k("-n", "kube-system", "exec", "ds/kube-proxy", "--", "true")
    essai("entrée", "exec dans un autre espace (témoin du sélecteur)", 0, rc, e)
    essai("entrée", "le Workflow se termine et est attesté", True, finir("long-7") == "Succeeded" and bool(guetter(r"ATTESTE\|.*workflows/long-7\?.*" + re.escape(PROV))))


def e_bilan():
    o = ICI / "resultats/attaques"
    o.mkdir(exist_ok=True)
    (o / "attesteur.log").write_text(journal())
    (o / "controleur.log").write_text(k("-n", "argo", "logs", "deploy/workflow-controller", "--tail=-1")[1])
    for n in ("sonde-0", "sonde-1"):
        p = pods(n)["construire"]["metadata"]["name"]
        for c in ("main", "wait", "init"):
            (o / f"{n}-{c}.log").write_text(k("-n", "builds", "logs", p, "-c", c)[1])
    for q, f in (("wf", "workflows"), ("pods", "pods"), ("workflowtemplates", "modeles"), ("workflowtaskresults", "resultats")):
        (o / f"{f}.json").write_text(json.dumps(kj("-n", "builds", "get", q)))
    fuite = [p.name for p in o.iterdir() if JETON.search(p.read_text())]
    essai("bilan", "aucun jeton dans les journaux archivés", [], fuite)
    err = [x for x in (o / "controleur.log").read_text().splitlines() if re.search(r"level=ERROR|forbidden|denied", x, re.I)]
    note(f"contrôleur : {len(err)} ligne(s) d'erreur ou de refus")
    for x in sorted({re.sub(r"time=\S+ ", "", re.sub(r"[0-9a-f]{8}-[0-9a-f-]{27}", "UID", x))[:170] for x in err})[:8]:
        note("  " + x)


ETAPES = {"sonde-temoin": e_sonde_temoin, "integre": e_integre, "sonde": e_sonde, "vol": e_vol, "forge": e_forge, "propre": e_propre, "objets": e_objets,
          "admission": e_admission, "admission-seule": e_admission_seule, "cle": e_cle, "etats": e_etats, "entree": e_entree, "bilan": e_bilan}
for nom in sys.argv[1:] or list(ETAPES):
    print(f"## {nom} {heure()}", flush=True)
    try:
        ETAPES[nom]()
    except Exception as ex:  # une étape cassée n'empêche pas les autres, mais compte comme écart
        ecarts += 1
        print(f"KO|{nom}|étape interrompue|||{JETON.sub('JETON', str(ex))[:300]}", flush=True)
print(f"## fin {heure()} : {essais} essais, {ecarts} écart(s)")
sys.exit(1 if ecarts else 0)
