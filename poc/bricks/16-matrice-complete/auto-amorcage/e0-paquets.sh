#!/usr/bin/env bash
# Chantier d'auto-amorçage, E0 (complément demandé par le conseiller après 9357c05f) : hôte seul, aucune requête, ni Zot, ni pod,
# ni VM. (1) Versions de tous les paquets communs à la graine (couche racine) et à l'amorce, lues en flux dans var/lib/dpkg/status
# (python3 -I, tarfile, sans extraire). (2) Paquets de la liste du constructeur (06, builder/paquets.txt) retrouvés à sha256 égal,
# par nom de fichier, dans le cache de l'hôte (~/.cache/supply-chain-poc).
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/e0-paquets.sh   (journal : e0-paquets.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../../.." && pwd)
L=$here/e0-paquets.log
C=$HOME/.cache/supply-chain-poc
O=$C/08/telechargements/oci
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
RACINE=$(sed -n 's/^OK   E3 mmdebstrap racine : [0-9]* \([0-9a-f]\{64\}\)$/\1/p' "$repo/poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log")   # comme g1-graine.sh
AM=$(sed -n 's#.*amont/library/debian@sha256:\([0-9a-f]\{64\}\).*#\1#p' "$repo/poc/bricks/07d-deb-go126/builder/construire-builder.signee.yaml" | head -n 1)
{
  echo "# e0-paquets.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  for v in RACINE AM; do [ -n "${!v}" ] || { echo "KO   valeur vide : $v"; exit 1; }; done
  python3 -I - "$O/graines/builds/builders/sbuild-debian13" "$RACINE" "$O/amont/library/debian" "$AM" "$repo/poc/bricks/06-deb-sbuild/builder/paquets.txt" "$C" <<'PY'
import hashlib, json, os, re, sys, tarfile
graine, racine, amorce, am, liste, cache = sys.argv[1:7]
def status(couches):
    pk = {}
    for c in couches:
        with tarfile.open(c, "r|*") as t:
            for m in t:
                n = m.name[2:] if m.name.startswith("./") else m.name
                if n == "var/lib/dpkg/status":
                    for blk in t.extractfile(m).read().decode().split("\n\n"):
                        f = dict(re.findall(r"^(Package|Version): (.*)$", blk, re.M))
                        if f.get("Package"): pk[f["Package"]] = f.get("Version")
    return pk
g = status([os.path.join(graine, "blobs/sha256", racine)])
b = os.path.join(amorce, "blobs/sha256")
a = status([os.path.join(b, l["digest"].split(":")[1]) for l in json.load(open(os.path.join(b, am)))["layers"]])
communs = sorted(set(g) & set(a))
diff = [p for p in communs if g[p] != a[p]]
print("## (1) paquets : graine %d, amorce %d, communs %d, de version différente %d, de l'amorce absents de la graine %d"
      % (len(g), len(a), len(communs), len(diff), len(set(a) - set(g))))
for p in diff: print("  différent : %-24s graine %-28s amorce %s" % (p, g[p], a[p]))
for p in sorted(set(a) - set(g)): print("  absent de la graine : %s %s" % (p, a[p]))
for p in ["tar", "perl-base", "coreutils", "gzip", "xz-utils", "dpkg", "apt"]:
    print("  %-10s graine %-24s amorce %s" % (p, g.get(p, "absent"), a.get(p, "absent")))
idx = {}
for r, ds, fs in os.walk(cache):
    for f in fs:
        if f.endswith(".deb"): idx.setdefault(f, []).append(os.path.join(r, f))
ent = [l.split() for l in open(liste) if l.strip() and not l.startswith("#")]
def sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for x in iter(lambda: f.read(1 << 20), b""): h.update(x)
    return h.hexdigest()
ok = 0; manq = []
for e in ent:
    if any(sha(p) == e[3] for p in idx.get(os.path.basename(e[5]), [])): ok += 1
    else: manq.append(e[0])
print("## (2) liste du constructeur : %d entrées ; présentes à sha256 égal dans le cache de l'hôte : %d ; manquantes : %d" % (len(ent), ok, len(manq)))
print("  manquantes : " + " ".join(manq))
PY
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
