#!/usr/bin/python3 -I
"""Faux kubectl de la répétition de pose_liste.sh : un état dans des fichiers, aucun réseau. Les verdicts rendus sont de vrais journaux
de la porte (pose du 08/12 et essai du 25/12), choisis d'après l'image jugée et la liste en place à la création du Job.
Cas (fichier cas) : voir pose_liste_banc.sh."""
import hashlib, json, os, re, sys, datetime
D = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); a = sys.argv[1:]
lire = lambda f: open(os.path.join(D, f), encoding="utf-8").read()
def ecrire(f, s): open(os.path.join(D, f), "w", encoding="utf-8").write(s)
cas = lire("cas").strip(); cm = json.loads(lire("cm.json")); h = lambda s: hashlib.sha256(s.encode()).hexdigest()[:16]
APRES = "1dbe9f5bb4c0e1c6"; liste = h(cm["data"]["taches.yml"])
with open(os.path.join(D, "appels"), "a", encoding="utf-8") as f: f.write(" ".join(a)[:160] + "\n")
def fini(x=""): sys.stdout.write(x); sys.exit(0)
def option(n): return a[a.index(n) + 1] if n in a else None
ns, t = option("-n"), a[:2]
if t == ["get", "cm"]: fini(json.dumps(cm))
if t == ["patch", "cm"]:
    n = len([l for l in lire("appels").splitlines() if l.startswith("patch cm")])
    if cas == "patch-refuse": sys.stderr.write("Error from server (Forbidden)\n"); sys.exit(1)
    if cas == "course" and n == 1: cm["data"]["taches.yml"] += "# posée par quelqu'un d'autre\n"
    for op in json.load(open(option("--patch-file"), encoding="utf-8")):
        assert op["path"] == "/data/taches.yml"
        if op["op"] == "test" and cm["data"]["taches.yml"] != op["value"]: ecrire("cm.json", json.dumps(cm)); sys.stderr.write("the server rejected our request: test failed\n"); sys.exit(1)
        if op["op"] == "replace": cm["data"]["taches.yml"] = op["value"]
    if cas == "autre-cle" and n == 1: cm["data"]["policy.yaml"] += "#\n"
    ecrire("cm.json", json.dumps(cm)); fini("configmap/porte patched\n")
if t == ["get", "pipelineruns"]: fini(json.dumps({"items": [{"status": {}}] if cas == "run-en-cours" else []}))
if t == ["get", "jobs"] and ns == "porte": fini(json.dumps({"items": [{"status": {"active": 1}}] if cas == "job-en-cours" else []}))
if t == ["get", "jobs"]:
    demain = (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(minutes=1)).strftime("%Y-%m-%dT%H:%M:%SZ")
    fini(json.dumps({"items": [{"metadata": {"name": "horodatage-faux", "creationTimestamp": demain, "ownerReferences": [{"kind": "CronJob", "name": "horodatage"}]}, "status": {"succeeded": 1}}]}))
if t == ["delete", "job"]: fini()
if t[:1] == ["create"]:
    y = sys.stdin.read(); nom = re.search(r'name: "?(porte-closure-[a-z0-9-]+)', y).group(1); img = re.search(r"builds/([a-z0-9-]+)@sha256:([0-9a-f]{64})", y).group(1)
    assert "@IMAGE@" not in y and "@CM@" not in y and "6391fd437f26696847041be3226bbbf633f55a2f" in y, "gabarit mal rempli"
    ecrire(f"job-{nom}", f"{img} {liste}"); fini("job created\n")
if t == ["get", "job"]: fini("1")
if t == ["get", "pod"]: fini(json.dumps({"items": [{"status": {"initContainerStatuses": [{"state": {"terminated": {"startedAt": "2026-12-28T00:00:00Z", "finishedAt": "2026-12-28T00:00:01Z"}}}]}}]}))
if t[:1] == ["logs"]:
    nom = [x for x in a if x.startswith("job/")][0][4:]; c = option("-c"); img, l = lire(f"job-{nom}").split(); apres = l == APRES
    refus = json.loads(lire("vrais/essai-avant.json"))
    if img == "essai-closure-deb":
        admis = (apres and cas != "closure-refusee") or cas == "closure-deja-admise"
        if c == "porte": fini("Success\n" + lire("vrais/essai-apres.json" if admis else "vrais/essai-avant.json"))
        fini(lire(f"vrais/sans-vsa.{c}"))
    if c == "porte":
        if apres and cas == "sans-verdict": fini("panique : Zot injoignable\n")
        if apres and (cas, img) in (("deb-refuse", "sample-app-deb"), ("image-refusee", "sample-app")): fini(json.dumps(refus) + "\n")
        fini(lire("vrais/deb.json"))
    if apres and cas == "vsa-change" and c == "vsa": fini(lire("vrais/sans-vsa.vsa"))
    fini(lire(f"vrais/deb.{c}"))
sys.stderr.write(f"faux kubectl : appel non prévu : {a}\n"); sys.exit(97)
