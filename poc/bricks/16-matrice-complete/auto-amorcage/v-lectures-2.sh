#!/usr/bin/env bash
# Chantier d'auto-amorçage, V (complément de v-lectures.sh) : hôte seul, aucune requête. Numéros de ligne, dans le mmdebstrap de la
# graine (sha256 relevé), de la configuration d'apt que mmdebstrap écrit et passe par APT_CONFIG : racine de l'arbre d'apt dans
# le chroot (Dir), dpkg lancé dans le chroot (DPkg::Chroot-Directory), trousseaux de l'hôte (Dir::Etc::Trusted, TrustedParts).
# Sert à dire quelle configuration de l'image qui lance mmdebstrap peut atteindre le contenu produit. Le code n'est pas recopié.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/v-lectures-2.sh   (journal : v-lectures-2.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../../.." && pwd)
L=$here/v-lectures-2.log
O=$HOME/.cache/supply-chain-poc/08/telechargements/oci
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
RACINE=$(sed -n 's/^OK   E3 mmdebstrap racine : [0-9]* \([0-9a-f]\{64\}\)$/\1/p' "$repo/poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log")
{
  echo "# v-lectures-2.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  [ -n "$RACINE" ] || { echo "KO   valeur vide : RACINE"; exit 1; }
  python3 -I - "$O/graines/builds/builders/sbuild-debian13/blobs/sha256/$RACINE" <<'PY'
import hashlib, re, sys, tarfile
mm = None
with tarfile.open(sys.argv[1], "r|*") as t:
    for m in t:
        n = m.name[2:] if m.name.startswith("./") else m.name
        if n == "usr/bin/mmdebstrap": mm = t.extractfile(m).read(); break
assert mm, "mmdebstrap absent de la couche racine"
L = mm.decode().split("\n")
def ou(motif): return [i + 1 for i, l in enumerate(L) if re.search(motif, l)]
print("## mmdebstrap de la graine : sha256 %s" % hashlib.sha256(mm).hexdigest())
print("  Dir = racine du chroot (apt.conf.d et sources lus sous le chroot) : lignes %s" % ou(r'print \$conf "Dir \\"\$options->\{root\}'))
print("  DPkg::Chroot-Directory = racine du chroot (dpkg et sa configuration du chroot) : lignes %s" % ou(r'print \$conf "DPkg::Chroot-Directory'))
print("  trousseaux de l'hôte (Dir::Etc::Trusted, TrustedParts) : lignes %s" % ou(r'print \$conf "Dir::Etc::Trusted(Parts)? '))
print("  APT_CONFIG pointé sur le fichier écrit : lignes %s" % ou(r'\$ENV\{"APT_CONFIG"\} = "\$tmpfile"'))
print("  APT_CONFIG et TMPDIR retirés dans les commandes du chroot : lignes %s" % ou(r"'env', '--unset=APT_CONFIG', '--unset=TMPDIR'"))
PY
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
