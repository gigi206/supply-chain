#!/usr/bin/env python3
"""Passage à Go 1.26.12, étape I4 : correctif de la principale, NON APPLIQUÉ : signatures versionnées remplacées et références ajoutées à la
liste revue (publier-essai en premier sous sa clé, construire-image en dernier), aucune retirée. ec opa test avant et après. À I4 : construire-image
seule ; publier-essai va avec les épinglages de I8 (politique.sh s'arrête si elle ne suit pas APP_DIGEST).
Usage : correctif-liste.py <dossier signé> <ref git> <accord et date, une ligne> <correctif neuf> <construire-image|publier-essai>…"""
import hashlib, os, re, subprocess, sys, tempfile
H = os.path.expanduser("~"); PR = H + "/Documents/git/github/gigi206/supply-chain"; CPOL = H + "/.cache/supply-chain-poc/16/u24-q-cpol/depot"
B = "poc/bricks/08-trust-plane/"; L = B + "politique/porte/taches.yml"; P = "  oci://sc-stockage.poc.test:5000/tekton/tasks/"
def fin(m): print("ARRÊT :", m); sys.exit(1)
def git(d, *a): return subprocess.run(["git", "-C", d, *a], check=True, capture_output=True).stdout
if len(sys.argv) < 6: fin("au moins cinq arguments")
E, ref, accord, sortie, *OBJ = sys.argv[1:]
if len(set(OBJ)) != len(OBJ) or not set(OBJ) <= {"construire-image", "publier-essai"}: fin("objets : construire-image, publier-essai")
if os.path.exists(sortie): fin("existe déjà : " + sortie)
if "\n" in accord or not accord.strip() or len(accord) > 90: fin("accord : une ligne de 90 caractères au plus")
c = git(PR, "rev-parse", "--verify", ref + "^{commit}").decode().strip()
refs = {x.split("\t")[0]: x.rstrip("\n").split("\t") for x in open(E + "/refs.tsv")}
avant, apres = {}, {}
for o in OBJ:
    s = open(f"{E}/{o}.signee.yaml", "rb").read()
    if hashlib.sha256(s).hexdigest() != refs[o][3]: fin("fichier signé modifié : " + o)
    if not re.fullmatch(r"sha256:[0-9a-f]{64}", refs[o][2]): fin("digest mal formé : " + o)
    f = f"{B}politique/taches/{o}.signee.yaml"; avant[f] = git(PR, "show", f"{c}:{f}"); apres[f] = s
t = git(PR, "show", f"{c}:{L}").decode(); l = t.split("\n")
def bloc(o):
    k = P + o + ":"
    if l.count(k) != 1: fin("clé absente ou double : " + o)
    i = l.index(k) + 1; d = [n for n in range(i, len(l)) if l[n].startswith("    - ref: ")]
    f = next((n for n in range(i, len(l)) if re.match(r"  [^ ]", l[n])), len(l)); return [n for n in d if n < f]
for o in OBJ:
    if refs[o][2] in t: fin("référence déjà dans la liste : " + o)
if "publier-essai" in OBJ:
  p = bloc("publier-essai")[0]
  l[p:p] = ["    - ref: " + refs["publier-essai"][2],
  "    # Passage à Go 1.26.12 (décision « Un seul digest » reconduite par le propriétaire le 30/12/2026) : même tâche, résultat",
  "    # IMAGE_DIGEST 96f729be au lieu de f5e6bcb0. EN PREMIER : preuves.sh lit la première référence comme tâche en service.",
  "    # 17b50c7c reste : le cluster en service a ses images d'essai en f5e6bcb0 ; sa note « EN PREMIER » valait jusqu'ici. " + accord]
if "construire-image" in OBJ:
  d = bloc("construire-image")[-1]
  l[d + 1:d + 1] = ["    # Passage à Go 1.26.12 : même tâche, image de build plateforme/builder-go-voie-d@c0499d43 au lieu de 8c11e856. 4dcbc4b7 reste :",
  "    # l'image f5e6bcb0, ses provenances et celles de caddy doivent rester jugeables. " + accord, "    - ref: " + refs["construire-image"][2]]
avant[L] = t.encode(); apres[L] = "\n".join(l).encode()
R = lambda x: re.findall(r"^    - ref: (sha256:[0-9a-f]{64})$", x.decode(), re.M)
a, b = R(avant[L]), R(apres[L])
if len(b) != len(a) + len(OBJ) or [x for x in b if x in a] != a: fin("références retirées ou déplacées")
awk = subprocess.run(["awk", r"/tekton\/tasks\/publier-essai:/ {getline; print $3}"], input=apres[L], capture_output=True).stdout.decode().strip()
if awk != (refs["publier-essai"][2] if "publier-essai" in OBJ else subprocess.run(["awk", r"/tekton\/tasks\/publier-essai:/ {getline; print $3}"], input=avant[L], capture_output=True).stdout.decode().strip()): fin("première référence de publier-essai, lue par preuves.sh")
EC = subprocess.run(["mise", "-C", PR, "which", "ec"], check=True, capture_output=True, text=True).stdout.strip()
arbre = re.search(r"^CPOL_ARBRE=([0-9a-f]{40})", git(PR, "show", f"{c}:{B}politique.sh").decode(), re.M)[1]
rego = git(PR, "show", f"{c}:{B}politique/porte/porte_test.rego").decode(); nt = len(re.findall(r"^test_", rego, re.M))
with tempfile.TemporaryDirectory(dir=os.path.dirname(os.path.abspath(sortie))) as w:
    lib = git(CPOL, "archive", arbre, "policy/lib", "policy/release/lib")
    for n, x in (("avant", avant[L]), ("apres", apres[L])):
        q = f"{w}/{n}"; os.mkdir(q); subprocess.run(["tar", "-xf", "-", "-C", q], input=lib, check=True)
        subprocess.run(["find", q + "/policy", "-name", "*_test.rego", "-delete"], check=True)
        open(q + "/porte.rego", "wb").write(git(PR, "show", f"{c}:{B}politique/porte/porte.rego")); open(q + "/porte_test.rego", "w").write(rego); open(q + "/taches.yml", "wb").write(x)
        r = subprocess.run([EC, "opa", "test", "-v", "policy", "porte.rego", "porte_test.rego", "taches.yml"], cwd=q, capture_output=True, text=True)
        ok = len(re.findall(r"^data\.porte_test\.test_\w+: PASS", r.stdout, re.M)); print(f"ec opa test, liste {n} : {ok}/{nt}")
        if r.returncode or ok != nt: fin("tests de la porte")
    for n, x in (("a", avant), ("b", apres)):
        for f, y in x.items(): os.makedirs(os.path.dirname(f"{w}/{n}/{f}"), exist_ok=True); open(f"{w}/{n}/{f}", "wb").write(y)
    s = subprocess.run(["diff", "-ru", "a", "b"], cwd=w, capture_output=True, text=True).stdout
    s = re.sub(r"^(---|\+\+\+) (\S+)\t.*$", r"\1 \2", re.sub(r"^diff -ru .*\n", "", s, flags=re.M), flags=re.M)
    subprocess.run(["cp", "-a", w + "/a", w + "/e"], check=True); subprocess.run(["patch", "-s", "-p1"], cwd=w + "/e", input=s, text=True, check=True)
    if subprocess.run(["diff", "-r", w + "/e", w + "/b"]).returncode: fin("le correctif ne se rejoue pas")
open(sortie, "w").write(s)
print(f"base {c[:8]} : {len(apres)} fichiers ({', '.join(OBJ)}) ; liste {len(a)} → {len(b)} références, aucune retirée, première de publier-essai {awk[7:15]} ; sha256 {hashlib.sha256(apres[L]).hexdigest()[:8]}")
