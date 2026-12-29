#!/usr/bin/env python3
"""Brique 21, étape D : générateur des outils du rejeu de caddy, depuis ceux de la brique 10 (image de sample-app).

Dessin et prédictions : resultats/d1-rejeu-dessin.md. Produit, sans toucher à la brique 10 :
  rejeu-caddy/verifier_image.py, rebuild.sh, vsa.py   joués dans la VM
  resultats/rejeu-caddy-copie.diff                    diff de chaque copie avec son original
Remplacements explicites ; chacun doit servir le nombre de fois écrit. Sortie : aucun « sample-app » ni « web-dist ». Sinon rien
n'est écrit (code 1). La politique (rejeu-caddy/politique-replay-caddy.md) est rédigée à part.
Usage (racine du dépôt) : python3 -I poc/bricks/21-applications/rejeu-caddy-copie.py
"""
import difflib
import os
import re
import sys

O = "poc/bricks/10-independent-replay/outils"
D = "poc/bricks/21-applications"
VM = "/home/replay/caddyrv"

VERIFIER = [
    ('L = "layout"\n', 'L = "layout"\nDEPOT_GIT, BUNDLE_GIT = "/workspace/caddy.git", "caddy.bundle"\n', 1),
    ('("construire-image", "fermeture", "web-dist", "builder-go-voie-d", "sample-app.git")',
     '("construire-image", "preparer-entrees", "fermeture", "builder-go-voie-d", DEPOT_GIT)', 1),
    ('("construire-image", "fermeture", "web-dist", "builder-go-voie-d")',
     '("construire-image", "preparer-entrees", "fermeture", "builder-go-voie-d")', 1),
    ('return uri.endswith(nom) or (nom == "fermeture" and "/fermetures/" in uri)',
     'return uri.endswith(nom) or (nom == "fermeture" and uri.endswith("/builds/fermetures/caddy"))', 1),
    ('''print("## commit")
# le bundle ne porte que refs/heads/main, sans HEAD : le clone n'a que origin/main (mesuré au 1er passage)
sh("rm", "-rf", "src")
sh("git", "clone", "-q", "--no-checkout", "sample-app.bundle", "src")
r = sh("git", "-C", "src", "bundle", "verify", "-q", "../sample-app.bundle")
verdict(r.returncode == 0, "bundle git cohérent (git bundle verify, dans le dépôt cloné)")
c = sh("git", "-C", "src", "rev-parse", "refs/remotes/origin/main").stdout.decode().strip()
verdict(c == attendus.get("sample-app.git"), f"commit de main {c}")
''', '''print("## version : paramètre des TaskRun signés, jamais lue dans le transport")
versions = {}
for x in p["buildDefinition"]["resolvedDependencies"]:
    if x.get("content"):
        tr = json.loads(base64.b64decode(x["content"]))
        t = tr["metadata"]["labels"].get("tekton.dev/pipelineTask")
        if t in ("preparer", "construire"):
            versions[t] = [q["value"] for q in tr["spec"].get("params", []) if q["name"] == "version"]
version = (versions.get("construire") or [""])[0]
verdict(re.fullmatch(r"v[0-9]+\\.[0-9]+\\.[0-9]+", version) is not None and versions == {"preparer": [version], "construire": [version]},
        f"version donnée aux deux tâches : {versions}")

print("## commit")
# le commit construit est celui d'un tag, pas la tête d'une branche : le tag de la version doit désigner le commit déclaré
sh("rm", "-rf", "src")
sh("git", "clone", "-q", "--no-checkout", BUNDLE_GIT, "src")
r = sh("git", "-C", "src", "bundle", "verify", "-q", "../" + BUNDLE_GIT)
verdict(r.returncode == 0, "bundle git cohérent (git bundle verify, dans le dépôt cloné)")
c = sh("git", "-C", "src", "rev-parse", "--verify", "--quiet", f"refs/tags/{version}^{{commit}}").stdout.decode().strip()
verdict(bool(c) and c == attendus.get(DEPOT_GIT), f"tag {version} : commit {c or 'introuvable'}")
if not c or ko:
    print(f"## bilan : {ko} KO")
    sys.exit(1)
''', 1),
    ('verdict(bool(b), "options de buildctl : "', 'verdict(bool(b) and b.group(1).count(\'--opt build-arg:VERSION="$VERSION"\') == 1 and b.group(1).count("--opt ") == 5, "options de buildctl : "', 1),
    ('print("## heures du build")\n', '''open("recette/version", "w").write(version)
print("## heures du build")
open("verifie.txt", "w").write(f"finishedOn={p['runDetails']['metadata']['finishedOn']}\\nko={ko}\\n")
''', 1),
]

REBUILD = [
    ("R3=/home/replay/r3 R4=/home/replay/r4 E=/home/replay/r4/e BK=/var/lib/replay-buildkit",
     f"R3={VM}/r3 R4={VM}/r4 E={VM}/r4/e BK=/var/lib/caddyrv-buildkit", 1),
    ("res sortie_invite_debut \"$(tx)\"\n", '''res sortie_invite_debut "$(tx)"
VERSION=$(cat "$R3/recette/version")   # écrite par verifier_image.py d'après les TaskRun signés
[[ $VERSION =~ ^v[0-9]+\\.[0-9]+\\.[0-9]+$ ]] || { res verdict "REFUS : version « $VERSION »"; exit 1; }
res version "$VERSION"
''', 1),
    ('"$R3/provenance.json" "$R4/layout" <<', '"$R3/provenance.json" "$R3/layout" <<', 1),
    ("""                   ("web_dist_src", 'oras pull --no-tty --ca-file /etc/ca-poc/ca.crt -o "$e/src/web/dist" "$WEB_DIST"')):""",
     """                   ("version_tag", 'v=$(git -C /tmp/depot rev-parse --verify --quiet "refs/tags/$VERSION^{commit}")')):""", 1),
    (" : sources du commit, fermeture dans deps, web-dist dans src/web/dist", " : sources du commit, fermeture dans deps", 1),
    ('endswith("sample-app.git")', 'endswith("/workspace/caddy.git")', 1),
    ('oras pull --no-tty --oci-layout "$R3/layout:web-dist" -o "$E/src/web/dist" > /dev/null\n', "", 1),
    (' fichiers ; web/dist $(find "$E/src/web/dist" -type f | wc -l) fichiers"', ' fichiers"', 1),
    ('''buildctl --addr unix:///tmp/run-bk/bk.sock build --frontend dockerfile.v0 --no-cache --opt build-arg:SOURCE_DATE_EPOCH=0 \\
  --local context="$E/src"''', '''buildctl --addr unix:///tmp/run-bk/bk.sock build --frontend dockerfile.v0 --no-cache --opt build-arg:SOURCE_DATE_EPOCH=0 --opt build-arg:VERSION="$VERSION" \\
  --local context="$E/src"''', 1),
    ('x.name.lstrip("./") == "sample-app"', 'x.name.lstrip("./") == "caddy"', 1),
    ('''cp -a "$E/src" "$E/src2"
( cd "$E/src2" && env -i PATH=/usr/local/go/bin:/bin:/usr/bin HOME=/tmp CGO_ENABLED=0 GOTOOLCHAIN=local GOFLAGS=-mod=readonly GOSUMDB=off \\
    GOPROXY="file://$E/deps/deps/gomod/pkg/mod/cache/download" GOMODCACHE="$E/mod" GOCACHE="$E/cache" \\
    go build -trimpath -buildvcs=false -ldflags "-s -w -buildid= -X main.Version=1.0.0" -o "$E/binaire-go" . )
''', '''# pas de -trimpath dans la recette : les chemins sont dans le binaire, d'où un chroot aux chemins de la recette, fait du contexte
# de l'image de build du domaine (busybox, Go officiel)
r=$E/racine
mkdir -p "$r"/{bin,src,deps,tmp,out,dev,proc,usr/local} && cp /bin/busybox "$r/bin/busybox" && cp -a "$E/bctx/go" "$r/usr/local/go" && : > "$r/dev/null"
# shellcheck disable=SC2016   # variables du sh lancé
unshare -m sh -c 'mount --bind "$1/src" "$2/src" && mount --bind "$1/deps" "$2/deps" && mount --bind /dev/null "$2/dev/null" && mount --rbind /proc "$2/proc" \\
  && chroot "$2" /bin/busybox --install -s /bin && exec chroot "$2" /bin/env -i PATH=/usr/local/go/bin:/bin HOME=/tmp CGO_ENABLED=0 GOTOOLCHAIN=local \\
  GOFLAGS=-mod=readonly GOSUMDB=off GOPROXY=file:///deps/deps/gomod/pkg/mod/cache/download GOMODCACHE=/tmp/mod GOCACHE=/tmp/cache VERSION="$3" \\
  /bin/sh -c "cd /src && go build -tags nobadger,nomysql,nopgx -buildvcs=false \\
    -ldflags \\"-s -w -buildid= -X github.com/caddyserver/caddy/v2.CustomVersion=\\${VERSION:?} -X main.version=\\${VERSION:?}\\" -o /out/caddy ./cmd/caddy"' sh "$E" "$r" "$VERSION"
cp "$r/out/caddy" "$E/binaire-go"
''', 1),
    ('''grep -q -- '-trimpath -buildvcs=false -ldflags "-s -w -buildid= -X main.Version=1.0.0"' "$R3/recette/Dockerfile" \\
''', '''grep -qF -- 'go build -tags nobadger,nomysql,nopgx -buildvcs=false -ldflags "-s -w -buildid= -X github.com/caddyserver/caddy/v2.CustomVersion=${VERSION:?} -X main.version=${VERSION:?}" -o /out/caddy ./cmd/caddy' <<< "$(tr -d '\\\\\\n' < "$R3/recette/Dockerfile" | tr -s ' ')" \\
''', 1),
]

VSA = [
    ("résultat de R4 (~/r4/resultat.txt)", "résultat de la reconstruction (~/caddyrv/r4/resultat.txt)", 1),
    ('R3, R4 = "/home/replay/r3", "/home/replay/r4"', f'R3, R4 = "{VM}/r3", "{VM}/r4"', 1),
    ('"verifier_entrees.py": sha256(f"{R3}/verifier_entrees.py")', '"verifier_image.py": sha256(f"{R3}/verifier_image.py")', 1),
    ("politique-replay.md", "politique-replay-caddy.md", 1),
    ("""verdict(verifie - fini >= datetime.timedelta(hours=24)""", """porteuses = [v for k, v in r4.items() if k.startswith("porteuse_") and k != "porteuse_fin"]
verdict(bool(porteuses) and set(porteuses) == {"0"}, f"lien coupé au départ : porteuses {porteuses}")
fin = [x.split("=")[1] for x in r4.get("porteuse_fin", "").split()]
verdict(bool(fin) and set(fin) == {"0"}, f"lien toujours coupé à la fin : porteuses {fin}")
verdict(re.fullmatch(r"v[0-9]+\\.[0-9]+\\.[0-9]+", r4.get("version", "")) is not None, f"version reconstruite : {r4.get('version')}")
verdict(verifie - fini >= datetime.timedelta(hours=24)""", 1),
    ("import base64, datetime, hashlib, json, os, subprocess, sys", "import base64, datetime, hashlib, json, os, re, subprocess, sys", 1),
]

ENTETE = """# Brique 21, étape D : {} GÉNÉRÉ par rejeu-caddy-copie.py depuis {} de la brique 10
# (différences : resultats/rejeu-caddy-copie.diff). Ne pas éditer à la main : modifier le générateur.
"""
COPIES = [
    ("verifier_entrees.py", "verifier_image.py", VERIFIER, "contrôle des entrées du rejeu de caddy, DANS LA VM (~/caddyrv/r3).", "import base64"),
    ("rebuild.sh", "rebuild.sh", REBUILD, "reconstruction de caddy, DANS LA VM, en root, lien réseau coupé par l'hôte.", "set -euo"),
    ("vsa.py", "vsa.py", VSA, "énoncé de la VSA de caddy, DANS LA VM (~/caddyrv/r5), sous unshare -rn.", "import base64"),
]

sorties, diffs, ko = {}, [], 0
for orig, copie, regles, objet, borne in COPIES:
    a = open(f"{O}/{orig}", encoding="utf-8").read()
    t = a
    for vieux, neuf, fois in regles:
        n = t.count(vieux)
        if n != fois:
            print(f"KO   {orig} : {n} fois au lieu de {fois} : {vieux[:90]!r}")
            ko += 1
        t = t.replace(vieux, neuf)
    lignes = t.splitlines(keepends=True)
    tete = lignes[:1] if lignes[0].startswith("#!") else []
    i = next(k for k, x in enumerate(lignes) if x.startswith(borne))
    t = "".join(tete) + ENTETE.format(objet, orig) + "".join(lignes[i:])
    for m in re.finditer(r"sample-app|web.dist|replay/r[345]\b|~/r[345]\b|replay-buildkit|1\.0\.0", t):
        print(f"KO   {copie} : reste {m.group(0)!r} : {t[max(0, m.start() - 60):m.end() + 20]!r}")
        ko += 1
    sorties[f"{D}/rejeu-caddy/{copie}"] = t
    diffs += difflib.unified_diff(a.splitlines(keepends=True), t.splitlines(keepends=True), orig, copie, n=0)
if ko:
    sys.exit(f"{ko} écart(s) : rien écrit")
os.makedirs(f"{D}/rejeu-caddy", exist_ok=True)
for chemin, t in sorties.items():
    open(chemin, "w", encoding="utf-8").write(t)
open(f"{D}/resultats/rejeu-caddy-copie.diff", "w", encoding="utf-8").write("".join(diffs))
print("écrits :", ", ".join(sorted(sorties)), f"; règles : {sum(len(c[2]) for c in COPIES)}, toutes utilisées")
