#!/usr/bin/python3 -I
"""Passage à Go 1.26.12 : épinglages du chemin vivant de la principale, remplacés en une fois. Rien n'est écrit dans la principale :
l'arbre est pris par « git archive » dans un dossier jetable ; le résultat est un correctif (diff) à relire puis à appliquer sur accord.
Chaque ligne de la table donne un fichier, l'ancienne valeur, le nombre EXACT d'occurrences attendu et la clé de la valeur neuve.
Un compte différent = la principale a bougé : arrêt. Restent hors de la table, à écrire à la main : fichiers signés, liste revue
(on y ajoute, on n'y retire rien), packaging 1.0.0-5, VEX, relevé de la 20, rejeu.sh, variantes « -5 » des scripts de la 07d.
Usage : epingler.py <valeurs.json> <ref> <correctif à écrire>      valeurs.json : « version » et au moins une autre
clé de CLES. Les valeurs arrivent par étapes (image_de_build après I2, invocation après I5, deb après D6) : les lignes d'une clé absente
sont listées comme sautées, et comptées quand même. « image_essais » (images d'essai signées de la 08) est à part : la porter à la nouvelle
image demande de re-signer aussi publier-essai (07c, « Un seul digest », choix du propriétaire) ; absente, les essais restent en 1.26.11. La tâche mise de 1.26.11 est gardée (caddy en dépend), celle de 1.26.12 s'ajoute après elle.
"""
import json, os, re, subprocess, sys, tempfile, tomllib
R = "/home/gigi/Documents/git/github/gigi206/supply-chain"
B = "poc/bricks/"
IMG = "f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7"
BIN = "56f3cd7d256562bef660f596de462af4105462356858b11f71cd04761c13b5c2"
BLD = "8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7"
DEB = "17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6"
ARC = "9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec"
INV = "9539952b-07a7-4a0b-a6e1-084304d0e8af"
CLES = {"version": r"1\.26\.12", "image": r"[0-9a-f]{64}", "image_essais": r"[0-9a-f]{64}", "binaire_image": r"[0-9a-f]{64}", "image_de_build": r"[0-9a-f]{64}",
        "archive": r"[0-9a-f]{64}", "deb": r"[0-9a-f]{64}", "invocation": r"[0-9a-f-]{36}"}
MOD = "toolchain@v0.0.1-go1.26.11.linux-amd64"
TABLE = [  # fichier, ancien, occurrences, clé, gabarit de la valeur neuve
    (B + "08-trust-plane/voie-d.sh", "GO_MODULE=golang.org/" + MOD, 1, "version", "GO_MODULE=golang.org/toolchain@v0.0.1-go{}.linux-amd64"),
    (B + "08-trust-plane/voie-d.sh", BLD, 1, "image_de_build", "{}"),
    (B + "08-trust-plane/voie-d.sh", IMG, 1, "image", "{}"),
    (B + "08-trust-plane/voie-d.sh", BIN, 1, "binaire_image", "{}"),
    (B + "08-trust-plane/buildkit.sh", BLD, 1, "image_de_build", "{}"),
    (B + "08-trust-plane/buildkit.sh", IMG, 1, "image", "{}"),
    (B + "08-trust-plane/buildkit.sh", BIN, 1, "binaire_image", "{}"),
    (B + "08-trust-plane/construction.sh", IMG, 1, "image", "{}"),
    (B + "08-trust-plane/construction.sh", BIN, 1, "binaire_image", "{}"),
    (B + "08-trust-plane/construction.sh", BLD, 1, "image_de_build", "{}"),
    (B + "08-trust-plane/kyverno-admission.sh", IMG, 1, "image_essais", "{}"),
    (B + "08-trust-plane/kyverno-correctif.sh", IMG, 1, "image_essais", "{}"),
    (B + "08-trust-plane/kyverno-permanent.sh", IMG, 1, "image_essais", "{}"),
    (B + "08-trust-plane/politique.sh", IMG, 1, "image_essais", "{}"),
    (B + "08-trust-plane/stockage.sh", IMG, 1, "image_essais", "{}"),
    (B + "08-trust-plane/tekton.sh", IMG, 5, "image_essais", "{}"),
    (B + "08-trust-plane/tsa.sh", IMG, 1, "image_essais", "{}"),
    (B + "07a-sbom-grype/plateforme.sh", IMG, 1, "image", "{}"),
    (B + "07a-sbom-grype/g7-etat.sh", IMG, 1, "image", "{}"),
    (B + "07a-sbom-grype/g7-etat.sh", DEB, 1, "deb", "{}"),
    (B + "06-deb-sbuild/s6a.sh", IMG, 1, "image", "{}"),
    (B + "10-independent-replay/replay.sh", "sample-app@sha256:" + IMG, 1, "image", "sample-app@sha256:{}"),
    (B + "10-independent-replay/replay.sh", "INVOCATION:-" + INV, 1, "invocation", "INVOCATION:-{}"),
    (B + "10-independent-replay/replay.sh", "GO_SHA256:-" + ARC, 1, "archive", "GO_SHA256:-{}"),
    (B + "10-independent-replay/replay.sh", "GO_ARCHIVE:=go1.26.11.linux-amd64.tar.gz", 1, "version", "GO_ARCHIVE:=go{}.linux-amd64.tar.gz"),
]
MISE = re.compile(r'\[tasks\."outils:go-1\.26\.11"\]\n(?:.*\n)*?\'\'\'\n(?:|(?=\n))')
def ajout_mise(t, v):
    m = MISE.findall(t)
    if len(m) != 1 or m[0].count("1.26.11") != 4 or f"go-{v}" in t: fin("mise.toml : tâche outils:go-1.26.11 inattendue")
    b = re.sub(r'description = ".*"', f'description = "Go {v} comme module golang.org/toolchain, vérifié par sum.golang.org (reconstruction de sample-app ; 1.26.11 gardée pour caddy)"', m[0])
    t2 = t.replace(m[0], m[0] + "\n" + b.replace("1.26.11", v, 1).replace("go1.26.11", f"go{v}"))
    x, y = tomllib.loads(t), tomllib.loads(t2); n = y["tasks"].pop(f"outils:go-{v}")   # le reste du fichier ne change pas
    if x != y or n["run"] != x["tasks"]["outils:go-1.26.11"]["run"].replace("1.26.11", v): fin("mise.toml : ajout mal formé")
    return t2
def fin(m): print("ARRÊT :", m); sys.exit(1)
def git(*a, **k): return subprocess.run(["git", "-C", R, *a], check=True, capture_output=True, **k).stdout
val, ref, sortie = json.load(open(sys.argv[1])), sys.argv[2], sys.argv[3]
if os.path.exists(sortie): fin(f"existe déjà : {sortie}")
if not {"version"} < set(val) <= set(CLES): fin(f"clés attendues : version, et au moins une de {sorted(set(CLES) - {'version'})}")
for k, m in CLES.items():
    if k in val and not re.fullmatch(m, val[k]): fin(f"valeur mal formée : {k}")
if len({v for k, v in val.items() if k != "image_essais"}) != len(val) - ("image_essais" in val): fin("deux clés ont la même valeur")
if val.get("image_essais", val.get("image")) != val.get("image"): fin("image_essais : la même valeur que image, ou rien")
commit = git("rev-parse", "--verify", ref + "^{commit}").decode().strip()
textes, ko, faits, sautes = {}, 0, [], []
for f, vieux, n, cle, gab in TABLE:
    if f not in textes: textes[f] = [git("show", f"{commit}:{f}").decode()] * 2
    c = textes[f][0].count(vieux)
    if c != n: print(f"KO   {f} : {vieux[:40]} vu {c} fois, attendu {n}"); ko += 1
    if cle not in val: sautes.append((f, cle)); continue
    faits.append(n); textes[f][1] = textes[f][1].replace(vieux, gab.format(val[cle]))
t = git("show", f"{commit}:mise.toml").decode(); textes["mise.toml"] = [t, ajout_mise(t, val["version"])]
if ko: fin(f"{ko} écart(s), rien écrit")
with tempfile.TemporaryDirectory(dir=os.path.dirname(os.path.abspath(sortie))) as t:
    for c in "ab":
        for f, x in textes.items():
            p = f"{t}/{c}/{f}"; os.makedirs(os.path.dirname(p), exist_ok=True); open(p, "w").write(x[c == "b"])
    for f in textes:
        if f.endswith(".sh"): subprocess.run(["bash", "-n", f"{t}/b/{f}"], check=True)
    d = subprocess.run(["diff", "-ru", "a", "b"], cwd=t, capture_output=True, text=True).stdout
    d = re.sub(r"^(---|\+\+\+) (\S+)\t.*$", r"\1 \2", re.sub(r"^diff -ru .*\n", "", d, flags=re.M), flags=re.M)
    # contrôle : appliqué sur l'ancien donne le neuf ; inversé sur le neuf redonne l'ancien
    for c, o in (("a", []), ("b", ["-R"])):
        subprocess.run(["cp", "-a", f"{t}/{c}", f"{t}/e{c}"], check=True)
        subprocess.run(["patch", "-s", "-p1", *o], cwd=f"{t}/e{c}", input=d, text=True, check=True)
        autre = "b" if c == "a" else "a"
        if subprocess.run(["diff", "-r", f"{t}/e{c}", f"{t}/{autre}"]).returncode: fin("le correctif ne se rejoue pas")
open(sortie, "w").write(d)
print(f"base {commit[:8]} : {len(faits)} remplacements sur {len(TABLE)}, {sum(faits)} occurrences, une tâche ajoutée à mise.toml ; appliqué et inversé : conforme")
for f, c in sautes: print(f"  sauté, clé « {c} » absente : {f}")
