#!/usr/bin/env python3
"""Brique 21, étape D : générateur des outils du rejeu de caddy, depuis ceux de la brique 10 (image de sample-app).

Dessin et prédictions : resultats/d1-rejeu-dessin.md. Produit, sans toucher à la brique 10 :
  rejeu-caddy/verifier_image.py, rebuild.sh, vsa.py   joués dans la VM
  rejeu-caddy.sh                                      script de l'hôte, depuis rejeu-u24.sh de la brique 16
  caddy-rv-domaine.sh                                 VM de rejeu, depuis u24-rv-domaine.sh de la brique 16
  caddy-porte-reelle.sh                               porte et test négatif, depuis u24-rv-porte.sh de la brique 16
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

# script de l'hôte : depuis celui du deb noble (brique 16), le plus récent
HOTE = [
    ("""DEB_DIGEST=$(sed -n 's/^ *publiée : [^ ]*builds\\/sample-app-ubuntu2404@\\(sha256:[0-9a-f]\\{64\\}\\) .*/\\1/p' "$R/u24-d2-build.log")
INVOCATION=$(sed -n 's/^ *uid du PipelineRun : \\([0-9a-f-]\\{36\\}\\)$/\\1/p' "$R/u24-d2-build.log")""",
     """DEB_DIGEST=$(sed -n 's/^IMAGE : [^ ]*builds\\/caddy@\\(sha256:[0-9a-f]\\{64\\}\\)$/\\1/p' "$R/caddy-plateforme-construire.log")
INVOCATION=$(sed -n 's/^c2-caddy-1 créé à [^ ]*, uid \\([0-9a-f-]\\{36\\}\\)$/\\1/p' "$R/caddy-plateforme-construire.log")""", 1),
    ("journal de D2, jamais recopiés", "journal de la construction (étape C), jamais recopiés", 1),
    ("DEB_SUJET=builds/sample-app-ubuntu2404@", "DEB_SUJET=builds/caddy@", 1),
    ("illisibles dans u24-d2-build.log", "illisibles dans caddy-plateforme-construire.log", 1),
    ("""noms = {"tekton/tasks/construire-deb": "construire-deb", "tekton/tasks/preparer-deb": "preparer-deb",
        "builds/builders/sbuild-ubuntu2404": "sbuild-ubuntu2404", "plateforme/outils-prefetch": "outils-prefetch",
        "builds/fermetures/sample-app-ubuntu2404": "fermeture-deb", "builds/fermetures/sample-app-sources": "fermeture-sources",
        "entrees/sample-app/packaging-deb": "packaging"}
""", """noms = {"tekton/tasks/construire-image": "construire-image", "tekton/tasks/preparer-entrees": "preparer-entrees",
        "builds/fermetures/caddy": "fermeture", "plateforme/builder-go-voie-d": "builder-go-voie-d"}
""", 1),
    ("""    if [ "$nom" = sbuild-ubuntu2404 ]; then   # image de build : manifeste seul (le chroot est reconstruit dans le domaine)
      oras manifest fetch --ca-file "$CA" "$ZOT/$ref" > "$x/sbuild-ubuntu2404.manifeste.json" && echo "manifeste seul : $ref"
    else
      oc "$ref" "$nom"
    fi
""", """    oc "$ref" "$nom"
""", 1),
    ("""  echo "entrées lues (non vérifiées) : $(wc -l < "$x/entrees.txt")"
""", """  echo "entrées lues (non vérifiées) : $(wc -l < "$x/entrees.txt")"
  [ "$(sort -u "$x/entrees.txt" | wc -l)" = 4 ] || { echo "REFUS : quatre entrées distinctes attendues"; exit 1; }
""", 1),
    (" sbuild-ubuntu2404.manifeste.json", "", 2),
    ("workspace/sample-app.git", "workspace/caddy.git", 1),
    ("sample-app.bundle", "caddy.bundle", 4),
    ("rejeu-u24/verifier_deb.py", "rejeu-caddy/verifier_image.py", 1),
    ("verifier_deb.py", "verifier_image.py", 5),
    (" '$URL_TSA' /home/replay/u24rv/noble-amd64-go-node.tar\"", " '$URL_TSA'\"", 1),
    ("sur 'rm -rf -- /home/replay/u24rv/r3 && mkdir -m 0700 /home/replay/u24rv/r3'", "sur 'mkdir -p -m 0700 /home/replay/u24rv && rm -rf -- /home/replay/u24rv/r3 && mkdir -m 0700 /home/replay/u24rv/r3'", 1),
    ("""  # en root (corrigé avant tout lancement, après b50b6ad) : go mod vendor laisse des modules en lecture seule, et un sbuild
  # interrompu des fichiers des subuid, que replay ne peut pas supprimer ; chemins littéraux
  sur 'sudo rm -rf --one-file-system -- /home/replay/u24rv/r4 /var/tmp/u24rv-r4 && ""","""  # en root : rebuild.sh y écrit en root ; racine de BuildKit d'un passage précédent vidée aussi, pour la place ; chemins littéraux
  sur 'sudo rm -rf --one-file-system -- /home/replay/u24rv/r4 /var/lib/caddyrv-buildkit && """, 1),
    (" --uid=replay --gid=replay /bin/bash", " /bin/bash", 2),
    ("rebuild_deb.sh", "rebuild.sh", 12),
    ("""$(date -u -d "$fo" +%s) ))""", """$(date -u -d "$fo" +%s) + 86400 ))""", 1),
    ("REFUS : fin du build postérieure à maintenant", "REFUS : moins de 24 h depuis la fin du build", 1),
    (" ; sans délai minimal (dérogation du 28/12/2026, politique, section 3), mais après finishedOn", " ; pas avant finishedOn + 24 h (politique, section 3)", 1),
    ('manifeste_reconstruit=$DEB_DIGEST" "$R', 'image_reconstruite=$DEB_DIGEST ([0-9]* s)" "$R', 1),
    ("politique-replay-deb.md", "politique-replay-caddy.md", 8),
    ("politique-replay-u24.md", "politique-replay-caddy.md", 2),
    ("vsa_deb.py", "vsa.py", 17),
    ("""p["verifiedLevels"] == ["POC_REPLAY_BIT_IDENTIQUE"]""", """p["verifiedLevels"] == ["SLSA_BUILD_LEVEL_3", "POC_REPLAY_BIT_IDENTIQUE"]""", 1),
    ("rejeu-u24", "rejeu-caddy", 13),
    ("builds/vsa/sample-app-ubuntu2404", "builds/vsa/caddy", 1),
    ("supply-chain-poc/16/u24-rv", "supply-chain-poc/21/caddy-rv", 17),
    ("poc/bricks/16-matrice-complete", "poc/bricks/21-applications", 2),
    ("u24-rv-", "caddy-rv-", 22),
    ("u24rv", "caddyrv", 36),
    ("DEB_SUJET", "IMAGE_SUJET", 21),
    ("DEB_DIGEST", "IMAGE_DIGEST", 16),
    ("horodatés du deb", "horodatés de l'image", 1),
    ("la politique du deb", "la politique de caddy", 1),
    ("VSA du deb dans Zot (préparée à sec le 12/11/2026 à partir de 11:58:09 UTC ; après S5b et vsa)", "VSA de caddy dans Zot", 1),
    ("descripteur du layout du deb", "descripteur de l'image", 1),
    ("referrers du deb", "referrers de l'image", 4),
    ("""  local k; k=$(grep -c '^KO ' <<< "$o" || true)
""", """  local k j=2; k=$(grep -c '^KO ' <<< "$o" || true)
  # vsa.py compare l'heure de fin de l'image reconstruite, pas l'heure courante
  [ "$(date -u -d "$(sur "sed -n 's/^fin_image=//p' /home/replay/caddyrv/r4/resultat.txt")" +%s)" -ge $(( $(date -u -d "$(sur "sed -n 's/^finishedOn=//p' /home/replay/caddyrv/r3/verifie.txt")" +%s) + 86400 )) ] || j=3
""", 1),
    ("""[ "$k" = 2 ] &&""", """[ "$k" -ge 2 ] && [ "$k" -le "$j" ] &&""", 1),
    ("""     && grep -q '"verificationResult": "PASSED"' <<< "$o" && grep -q '"vsa.py": "[0-9a-f]\\{64\\}"' <<< "$o" \\
""", "", 1),
    (""" \\
     && grep -q '^OK   timeVerified .* postérieur à finishedOn' <<< "$o" && grep -q '"go": "go1.26.10"' <<< "$o"; then""", """ \\
     && { [ "$k" = 2 ] || grep -q '^KO   timeVerified .* au moins 24 h après finishedOn' <<< "$o"; }; then""", 1),
    ("(2 KO : lien établi au départ et à la fin ; postérieure à finishedOn ; go1.26.10), énoncé construit mais non écrit, clé présente", "($k KO : lien établi au départ et à la fin, et délai de 24 h s'il n'est pas écoulé), aucun énoncé, clé présente", 1),
    ("""Attendu (délai de 24 h levé) : refus, exactement sur les deux conditions que la
  # répétition ne peut pas tenir (lien établi au départ et à la fin), postérieure à finishedOn, Go du domaine go1.26.10, et aucun énoncé écrit""",
     """Attendu : refus, sur les deux conditions que la répétition ne peut pas tenir (lien établi
  # au départ et à la fin), sur le délai de 24 h s'il n'est pas écoulé, et aucun énoncé écrit""", 1),    # place relue après l'effacement du passage précédent, avant toute coupure du lien (ajouté après la séance A)
    ("""  echo "rebuild.sh transporté : """, """  local l; l=$(sur 'df -BM --output=avail / | tail -1 | tr -dc 0-9')
  [[ $l =~ ^[0-9]+$ ]] && [ "$l" -ge 8600 ] || { echo "REFUS : place libre dans la VM : ${l:-illisible} Mo (8600 exigés)"; exit 1; }
  echo "OK   place libre dans la VM : $l Mo (8600 exigés)"
  echo "rebuild.sh transporté : """, 1),
]

# porte réelle : depuis celle du deb noble (brique 16), avec le test négatif du seuil et la déclaration de l'application
PORTE = [
    ("""DEB=$(sed -n "s#^image publiée : $REG/\\(builds/sample-app-ubuntu2404@sha256:[0-9a-f]\\{64\\}\\)\\$#\\1#p" "$R/u24-d2-build.log")""",
     """IMG=$(sed -n "s#^IMAGE : $REG/\\(builds/caddy@sha256:[0-9a-f]\\{64\\}\\)\\$#\\1#p" "$R/caddy-plateforme-construire.log")""", 1),
    ("""SRC=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')   # comme u24-s.sh
""", """cd "$repo"
SRC=$(python3 -I "$h/applications.py" source caddy)   # déclaration approuvée, applications/caddy.json : refus si absente ou non commitée
RECETTE=$(python3 -I "$h/applications.py" recette caddy image)
PROV=$HOME/.cache/supply-chain-poc/21/c1/construire-1/prov.json   # provenance vérifiée à l'étape C
""", 1),
    ("""  attendu "deb noble lu dans u24-d2-build.log (image publiée)" "$(grep -c . <<< "$DEB")|${DEB:28:15}" "1|@sha256:9a39e89"
""", """  attendu "image lue dans caddy-plateforme-construire.log" "$(grep -c . <<< "$IMG")|${IMG:12:16}" "1|@sha256:df740531"
  attendu "tâche de construction : celle de la provenance est la déclarée" \\
    "$(jq -r '[.predicate.buildDefinition.resolvedDependencies[] | select((.uri // "") | endswith("/construire-image")) | .digest.sha256] | unique | join(",")' "$PROV")" "${RECETTE#sha256:}"
""", 1),
    ("""graf() { #""", """etape_refus() { # seuil, point 2 : la même image, jugée pour une autre source que la déclarée, est refusée, et pour ce seul motif
  local cas nom v s
  accord
  grep -q '^bilan : tout OK' "$R/u24-rv-porte-porte.log" 2> /dev/null || echec "image pas encore admise avec sa source déclarée (étape porte d'abord)"
  mkdir -p "$T"
  for cas in depot commit; do
    case $cas in
      depot) s=$(jq -c '.git.url |= sub("/caddy.git$"; "/sample-app.git")' <<< "$SRC") ;;
      commit) s=$(jq -c '.git.revision = "0000000000000000000000000000000000000000"' <<< "$SRC") ;;
    esac
    [ "$s" != "$SRC" ] || echec "$cas : source non modifiée"
    nom=16-rv-noble-$cas-$(date -u +%H%M%S)
    juger "$nom" "$REG/$DEB" policy.yaml porte "$s" "$REG/$DEPOT_BUNDLES" > "$T/$nom.out" 2>&1 || true
    cat "$T/$nom.out"
    v=$(grep '^VERDICT|' "$T/$nom.out" | tail -1 || true)
    [ -n "$v" ] || echec "aucune ligne VERDICT"
    mesure "$cas : ec, succès" "$(cut -d'|' -f3 <<< "$v")" false
    mesure "$cas : ec, violations" "$(cut -d'|' -f4 <<< "$v")" slsa_source_correlated.expected_source_code_reference
    mesure "$cas : horodatage, VSA et scan toujours bons" "$(cut -d'|' -f7,9,11 <<< "$v")" "ok|ok|ok"
    mesure "$cas : Job en échec" "$(kubectl get job -n porte "porte-$nom" -o jsonpath='{.status.succeeded}')" ""
  done
  [ "$ECARTS" = 0 ] && echo "bilan : tout OK" || echec "$ECARTS écart(s)"
}

graf() { #""", 1),
    ("porte|grafana) ;;", "porte|refus|grafana) ;;", 1),
    ("<porte|grafana>", "<porte|refus|grafana>", 1),
    ("16-rv-noble-", "21-caddy-", 4),
    ("$DEB", "$IMG", 3),
    ("builds/vsa/sample-app-ubuntu2404", "builds/vsa/caddy", 1),
    ("supply-chain-poc/16/u24-rv/porte", "supply-chain-poc/21/caddy-rv/porte", 1),
    ("UR-22 : ", "", 1),
    ("UR-22 ", "", 7),
    ("UR-23 ", "", 1),
    (" # UR-23", "", 1),
    ("copie de d12-s.sh", "copie du script de Debian 12", 1),
    ("u24-rv-porte.sh", "caddy-porte-reelle.sh", 1),
    ("u24-rv-", "caddy-rv-", 9),
]

# VM de rejeu : allumage, relevé, nettoyage, arrêt, depuis ceux du deb noble
VM = [
    ("""P=$h/ubuntu2404/racine-debian13/pipelines/builder-sbuild.signee.yaml
""", """BESOIN=8600   # Mo libres exigés dans la VM : 7301 écrits au plus haut (caddy-rejeu-banc-rebuild.log), 289 de transport, 1010 de marge
""", 1),
    ("# deb noble, lu dans le journal de D : sa lecture anonyme sert de sonde à Zot (geste déjà joué par rejeu-d12.sh)", "# image de caddy, lue dans le journal de construction : sa lecture anonyme sert de sonde à Zot", 1),
    ("""DEB=$(sed -n 's/^ *publiée : [^ ]*builds\\/sample-app-ubuntu2404@\\(sha256:[0-9a-f]\\{64\\}\\) .*/\\1/p' "$R/u24-d2-build.log")""",
     """IMG=$(sed -n 's/^IMAGE : [^ ]*builds\\/caddy@\\(sha256:[0-9a-f]\\{64\\}\\)$/\\1/p' "$R/caddy-plateforme-construire.log")""", 1),
    ("REFUS : deb noble illisible dans u24-d2-build.log", "REFUS : image de caddy illisible dans caddy-plateforme-construire.log", 1),
    ("""unique() { # paramètre de la pipeline signée : une seule valeur admise, quel que soit le nombre d'occurrences
  local x; x=$(awk -v n="$1" '$0 ~ "- name: " n "$" {getline; sub(/.*value: /, ""); gsub(/"/, ""); print}' "$P" | sort -u)
  [ "$(grep -c . <<< "$x")" = 1 ] || { echo "REFUS : $1 absent ou à plusieurs valeurs dans la pipeline signée" >&2; exit 1; }
  echo "$x"
}
""", "", 1),
    ("""  local i ir s sr
  i=$(unique instantane-chroot) ir=$(unique inrelease-chroot) s=$(unique instantane-securite) sr=$(unique inrelease-securite)
  [[ $i == https://snapshot.ubuntu.com/ubuntu/* && $s == "$i" && $ir =~ ^[0-9a-f]{64}$ && $sr =~ ^[0-9a-f]{64}$ ]] || echec "instantané ou InRelease illisibles"
  echo "attendus (pipeline signée) : $i ; noble ${ir:0:8} ; noble-security ${sr:0:8}"
  sur bash -s "$i" "$ir" "$sr" < "$h/u24-rv-releve-vm.sh"
}
""", """  sur bash -s "$BESOIN" < "$h/caddy-rv-releve-vm.sh"
}
etape_nettoyer() { # efface dans la VM les dossiers de travail des rejeux Ubuntu et Debian 12, en root (fichiers d'UID décalés) ; chemins
  # littéraux. Leurs journaux et leurs VSA sont dans git. /home/replay/s6b, vsa, r3, r4, r5 : non touchés.
  local l
  sur 'for d in /home/replay/U24RV /var/tmp/U24RV-r4 /home/replay/d12rv /var/tmp/d12rv-r4; do [ -e "$d" ] && sudo du -sm "$d" || echo "absent $d"; done
    sudo rm -rf --one-file-system -- /home/replay/U24RV /var/tmp/U24RV-r4 /home/replay/d12rv /var/tmp/d12rv-r4
    for d in /home/replay/U24RV /var/tmp/U24RV-r4 /home/replay/d12rv /var/tmp/d12rv-r4; do [ ! -e "$d" ] || { echo "KO   reste $d"; exit 1; }; done'
  l=$(sur 'df -BM --output=avail / | tail -1 | tr -dc 0-9')
  [[ $l =~ ^[0-9]+$ ]] && [ "$l" -ge "$BESOIN" ] || echec "place libre : ${l:-illisible} Mo ($BESOIN exigés)"
  echo "OK   place libre : $l Mo ($BESOIN exigés)"
}
""", 1),
    ("releve|arreter-a|", "releve|nettoyer|arreter-a|", 2),
    ("manifests/$DEB", "manifests/$IMG", 1),
    ("[[ $DEB =~", "[[ $IMG =~", 1),
    ("builds/sample-app-ubuntu2404", "builds/caddy", 1),
    ("supply-chain-poc/16/u24-rv-vm", "supply-chain-poc/21/caddy-rv-vm", 1),
    ("16/u24-rv-vm/", "21/caddy-rv-vm/", 2),
    ("u24-rv-domaine.sh", "caddy-rv-domaine.sh", 1),
    ("(u24-s-vm.sh)", "", 2),
    ("u24-rv-", "caddy-rv-", 1),
    ("U24RV", "u24rv", 6),
]

ENTETE_VM = """#!/usr/bin/env bash
# Brique 21, étape D : la VM de rejeu pour caddy. GÉNÉRÉ par rejeu-caddy-copie.py depuis u24-rv-domaine.sh de la brique 16. Ne pas
# éditer à la main : modifier le générateur. Étapes, chacune sur ACCORD nommé :
#   demarrer-a  sc-replay et sc-stockage SEULES (Zot et Forgejo) ; ni cluster, ni OpenBao
#   releve      lecture seule, sans sudo : caddy-rv-releve-vm.sh
#   nettoyer    SUPPRIME dans la VM les dossiers de travail des rejeux Ubuntu 24.04 et Debian 12, puis exige la place
#   demarrer-b  sc-replay seule, pour le rejeu compté
#   arreter-a, arreter-b   arrêt ACPI des seules VM démarrées par la session, jamais de destroy
# Usage (racine du dépôt) : ACCORD='…' bash poc/bricks/21-applications/caddy-rv-domaine.sh <étape>
#   journal : resultats/caddy-rv-<étape>.log, refusé s'il existe ; adresses masquées.
"""

ENTETE_PORTE = """#!/usr/bin/env bash
# shellcheck disable=SC2154   # repo, here, REG, REG_HOTE, DEPOT_BUNDLES, PORTE…, OUTILS… : politique.sh et commun.sh
# Brique 21, étape D : porte réelle sur l'image de caddy, après la poussée de sa VSA. GÉNÉRÉ par rejeu-caddy-copie.py depuis
# u24-rv-porte.sh de la brique 16. Ne pas éditer à la main : modifier le générateur. La source attendue et la recette viennent de la
# déclaration approuvée, applications/caddy.json. Étapes, chacune sur ACCORD nommé (Jobs gardés dans l'espace porte) :
#   porte    image de caddy jugée avec sa source déclarée : admise attendue
#   refus    même image, autre dépôt puis autre commit attendus : refus attendu, pour ce seul motif (seuil, point 2)
#   grafana  comptes lus par l'auditeur, au moins 5 min après la fin de porte
# Usage (racine du dépôt) : ACCORD='…' DISTRO=rke2 mise exec -- bash poc/bricks/21-applications/caddy-porte-reelle.sh <étape>
#   journal : resultats/caddy-rv-porte-<étape>.log, refusé s'il existe
"""

ENTETE_HOTE = """#!/usr/bin/env bash
# Brique 21, étape D : rejeu de l'image de caddy dans sc-replay et VSA. GÉNÉRÉ par rejeu-caddy-copie.py depuis rejeu-u24.sh de la
# brique 16. Ne pas éditer à la main : modifier le générateur. Dessin et prédictions : resultats/d1-rejeu-dessin.md.
# Étapes, chacune sur accord nommé du propriétaire :
#   transporter, verifier, repetition, vsa_essai   session A (lectures anonymes de Zot et de Forgejo ; sudo dans la VM ; rien signé)
#   rebuild                             session B, pas avant la fin du build + 24 h (virsh domif-setlink : lien coupé)
#   vsa, pousser_vsa, lire_vsa          session B, après la poussée git qui fige la politique
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/rejeu-caddy.sh <étape>   (journal :
#   resultats/caddy-rv-<étape>.log, refusé s'il existe ; adresses de Zot et de la VM masquées)
"""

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
MODELES = [
    ("rejeu-u24.sh", "rejeu-caddy.sh", ENTETE_HOTE, HOTE),
    ("u24-rv-porte.sh", "caddy-porte-reelle.sh", ENTETE_PORTE, PORTE),
    ("u24-rv-domaine.sh", "caddy-rv-domaine.sh", ENTETE_VM, VM),
]
for source, cible, entete, regles in MODELES:
    a = open(f"poc/bricks/16-matrice-complete/{source}", encoding="utf-8").read()
    t = a[a.index("set -euo pipefail\n"):]
    for vieux, neuf, fois in regles:
        n = t.count(vieux)
        if n != fois:
            print(f"KO   {source} : {n} fois au lieu de {fois} : {vieux[:110]!r}")
            ko += 1
        t = t.replace(vieux, neuf)
    for m in re.finditer(r"sample-app(?!\.git\"\))|u24|ubuntu|noble|sbuild|\bdeb\b|_deb\b|DEB_|\bDEB\b|matrice|UR-", t.replace("/home/replay/u24rv", "").replace("/var/tmp/u24rv-r4", "") if cible == "caddy-rv-domaine.sh" else t):
        print(f"KO   {cible} : reste {m.group(0)!r} : {t[max(0, m.start() - 70):m.end() + 30]!r}")
        ko += 1
    sorties[f"{D}/{cible}"] = entete + t
    diffs += difflib.unified_diff(a.splitlines(keepends=True), (entete + t).splitlines(keepends=True), source, cible, n=0)
if ko:
    sys.exit(f"{ko} écart(s) : rien écrit")
os.makedirs(f"{D}/rejeu-caddy", exist_ok=True)
for chemin, t in sorties.items():
    open(chemin, "w", encoding="utf-8").write(t)
open(f"{D}/resultats/rejeu-caddy-copie.diff", "w", encoding="utf-8").write("".join(diffs))
print("écrits :", ", ".join(sorted(sorties)), f"; règles : {sum(len(c[2]) for c in COPIES) + len(HOTE) + len(PORTE) + len(VM)}, toutes utilisées")
