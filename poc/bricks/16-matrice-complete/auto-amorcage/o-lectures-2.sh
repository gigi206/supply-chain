#!/usr/bin/env bash
# Chantier d'auto-amorçage, O (complément d'o-lectures.sh, demandé par le conseiller) : hôte seul, aucune requête. Les binaires que
# la vérification d'apt exécute sont-ils les mêmes dans la graine et dans la racine Debian de la 09 ? Pour chaque paquet installé
# des deux côtés (listes var/lib/dpkg/info/<paquet>[:amd64].list), sha256 de chaque fichier ordinaire, comparé entre :
#   graine : couche racine de sbuild-debian13@627a3614 gardée par G1, lue en flux (sans extraction) ;
#   racine : 09/o2/racine-debian13, lue en place.
# Les paquets du chemin de vérification (apt, libapt-pkg7.0, sqv et leurs bibliothèques) sont détaillés ; les autres sont comptés.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/o-lectures-2.sh   (journal : o-lectures-2.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../../.." && pwd)
L=$here/o-lectures-2.log
O=$HOME/.cache/supply-chain-poc/08/telechargements/oci
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
RACINE=$(sed -n 's/^OK   E3 mmdebstrap racine : [0-9]* \([0-9a-f]\{64\}\)$/\1/p' "$repo/poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log")
{
  echo "# o-lectures-2.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  [ -n "$RACINE" ] || { echo "KO   valeur vide : RACINE"; exit 1; }
  python3 -I - "$O/graines/builds/builders/sbuild-debian13/blobs/sha256/$RACINE" "$HOME/.cache/supply-chain-poc/09/o2/racine-debian13" <<'PY'
import hashlib, os, re, sys, tarfile
graine, racine = sys.argv[1:3]
CHEMIN = ["apt", "libapt-pkg7.0", "sqv", "libc6", "libstdc++6", "libgcc-s1", "zlib1g", "libzstd1", "liblzma5", "libbz2-1.0",
          "liblz4-1", "libxxhash0", "libudev1", "libsystemd0", "libssl3t64", "libnettle8t64", "libhogweed6t64", "libgmp10",
          "libseccomp2", "libcap2", "libgcrypt20", "libgpg-error0", "base-files", "debian-archive-keyring"]
def nom(f): return re.sub(r"(:amd64)?\.list$", "", f)
# graine : tout fichier ordinaire haché ; listes dpkg gardées
g_sha, g_list, g_lien = {}, {}, {}
with tarfile.open(graine, "r|*") as t:
    for m in t:
        n = "/" + (m.name[2:] if m.name.startswith("./") else m.name)
        if m.isfile():
            b = t.extractfile(m).read()
            g_sha[n] = hashlib.sha256(b).hexdigest()
            if n.startswith("/var/lib/dpkg/info/") and n.endswith(".list"): g_list[nom(os.path.basename(n))] = b.decode().split("\n")
        elif m.issym(): g_lien[n] = m.linkname
info = os.path.join(racine, "var/lib/dpkg/info")
r_list = {nom(f): open(os.path.join(info, f), encoding="utf-8").read().split("\n") for f in os.listdir(info) if f.endswith(".list")}
def r_sha(p):
    q = os.path.join(racine, p.lstrip("/"))
    if os.path.islink(q): return "lien:" + os.readlink(q)
    if os.path.isfile(q): return hashlib.sha256(open(q, "rb").read()).hexdigest()
    return None
def g_val(p):
    if p in g_lien: return "lien:" + g_lien[p]
    return g_sha.get(p)
communs = sorted(set(g_list) & set(r_list))
print("paquets : graine %d, racine %d, communs %d ; seulement graine %d ; seulement racine %d" % (len(g_list), len(r_list), len(communs),
      len(set(g_list) - set(r_list)), len(set(r_list) - set(g_list))))
print("  seulement dans la racine : %s" % " ".join(sorted(set(r_list) - set(g_list))))
tot_eg = tot_diff = 0; diffs = []
for p in communs:
    eg = diff = 0
    for f in sorted(set(x for x in g_list[p] + r_list[p] if x)):
        a, b = g_val(f), r_sha(f)
        if a is None and b is None: continue   # dossiers
        if a == b: eg += 1
        else: diff += 1; diffs.append((p, f, (a or "absent")[:16], (b or "absent")[:16]))
    tot_eg += eg; tot_diff += diff
    if p in CHEMIN: print("  %-24s fichiers égaux %4d ; différents %d" % (p, eg, diff))
print("tous paquets communs : fichiers égaux %d ; différents %d" % (tot_eg, tot_diff))
for p, f, a, b in diffs[:60]: print("  DIFF %-20s %s graine %s racine %s" % (p, f, a, b))
for f in ["/usr/bin/apt-get", "/usr/bin/sqv", "/usr/lib/apt/methods/sqv", "/usr/lib/apt/methods/gpgv", "/usr/lib/apt/methods/file",
          "/usr/lib/apt/methods/store", "/usr/share/apt/default-sequoia.config"]:
    print("  %-40s graine %s ; racine %s" % (f, (g_val(f) or "absent")[:16], (r_sha(f) or "absent")[:16]))
PY
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
