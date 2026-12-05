#!/usr/bin/env bash
# Chantier d'auto-amorçage, E0 : lectures locales qui fondent l'estimation (estimation.md). Hôte seul, aucune requête, ni Zot,
# ni pod, ni VM. Lit en flux (python3 -I, tarfile, sans extraire) la couche racine de la graine gardée par G1 et la couche de
# l'amorce du cache OCI de l'hôte ; compte, par brique, les fichiers du dépôt qui citent le digest de l'amorce.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/e0-lectures.sh   (journal : e0-lectures.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../../.." && pwd)
L=$here/e0-lectures.log
O=$HOME/.cache/supply-chain-poc/08/telechargements/oci
GRAINE=$O/graines/builds/builders/sbuild-debian13
AMORCE=$O/amont/library/debian
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
# Digests lus dans les fichiers, jamais recopiés
RACINE=$(sed -n 's/^OK   E3 mmdebstrap racine : [0-9]* \([0-9a-f]\{64\}\)$/\1/p' "$repo/poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log")   # comme g1-graine.sh
AM=$(sed -n 's#.*amont/library/debian@sha256:\([0-9a-f]\{64\}\).*#\1#p' "$repo/poc/bricks/07d-deb-go126/builder/construire-builder.signee.yaml" | head -n 1)
{
  echo "# e0-lectures.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  for v in RACINE AM; do [ -n "${!v}" ] || { echo "KO   valeur vide : $v"; exit 1; }; done
  python3 -I - "$GRAINE" "$RACINE" "$AMORCE" "$AM" <<'PY'
import json, os, re, sys, tarfile
graine, racine, amorce, am = sys.argv[1:5]
FICHIERS = ["usr/lib/apt/apt-helper", "usr/bin/mmdebstrap", "usr/bin/apt-get", "usr/bin/dpkg", "usr/bin/sqv", "usr/bin/gpgv", "usr/bin/sbuild"]
PAQUETS = ["apt", "libapt-pkg7.0", "dpkg", "mmdebstrap", "sqv", "gpgv", "sbuild", "base-files"]
def lire(couche):
    vus, pk = set(), {}
    with tarfile.open(couche, "r|*") as t:
        for m in t:
            n = m.name[2:] if m.name.startswith("./") else m.name
            if n in FICHIERS: vus.add(n)
            if n == "var/lib/dpkg/status":
                for blk in t.extractfile(m).read().decode().split("\n\n"):
                    f = dict(re.findall(r"^(Package|Version): (.*)$", blk, re.M))
                    if f.get("Package"): pk[f["Package"]] = f.get("Version")
    return vus, pk
def rapport(nom, couches):
    vus, pk = set(), {}
    for c in couches:
        v, p = lire(c); vus |= v; pk.update(p)
    print("## %s" % nom)
    print("  fichiers présents : %s" % " ".join(sorted(vus)))
    print("  fichiers absents  : %s" % (" ".join(sorted(set(FICHIERS) - vus)) or "-"))
    print("  paquets installés : %d" % len(pk))
    for n in PAQUETS: print("  %-14s %s" % (n, pk.get(n, "absent")))
# Graine : couche racine seule (la couche du chroot ne contient que opt/sbuild/trixie-amd64.tar)
cg = os.path.join(graine, "blobs/sha256", racine)
assert os.path.isfile(cg), "couche racine de la graine absente"
rapport("graine sbuild-debian13, couche racine %s…" % racine[:12], [cg])
# Amorce : manifeste amd64 lu par son digest, toutes ses couches
b = os.path.join(amorce, "blobs/sha256")
man = json.load(open(os.path.join(b, am)))
rapport("amorce debian, manifeste %s…, %d couche(s)" % (am[:12], len(man["layers"])), [os.path.join(b, l["digest"].split(":")[1]) for l in man["layers"]])
PY
  echo "## fichiers du dépôt qui citent le digest de l'amorce (${AM:0:12}…), par brique : fichiers"
  ( cd "$repo" && grep -rl "$AM" poc docs | awk -F/ '{k = ($1 == "docs") ? "docs" : $3; n[k]++} END {for (k in n) print "  " k " : " n[k]}' | sort )
  echo "## dont tâches signées et scripts"
  ( cd "$repo" && grep -rl "$AM" poc --include='*.signee.yaml' | sed 's/^/  tâche signée : /'; grep -rl "$AM" poc --include='*.sh' | sort | sed 's/^/  script : /' )
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
