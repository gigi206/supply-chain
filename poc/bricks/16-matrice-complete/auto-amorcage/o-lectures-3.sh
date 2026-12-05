#!/usr/bin/env bash
# Chantier d'auto-amorçage, O (complément d'o-lectures-2.sh) : hôte seul, aucune requête. Seul écart d'o-lectures-2.log :
# usr/bin/perl5.40.1 « absent » de la graine. o-lectures-2.sh ne hache que les fichiers ordinaires de la couche : un lien dur
# y passerait pour absent. Relève le type de ce membre dans la couche racine de la graine, sa cible, et compare le sha256 de la
# cible à celui du fichier de la racine Debian de la 09.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/o-lectures-3.sh   (journal : o-lectures-3.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../../.." && pwd)
L=$here/o-lectures-3.log
O=$HOME/.cache/supply-chain-poc/08/telechargements/oci
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
RACINE=$(sed -n 's/^OK   E3 mmdebstrap racine : [0-9]* \([0-9a-f]\{64\}\)$/\1/p' "$repo/poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log")
{
  echo "# o-lectures-3.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  [ -n "$RACINE" ] || { echo "KO   valeur vide : RACINE"; exit 1; }
  python3 -I - "$O/graines/builds/builders/sbuild-debian13/blobs/sha256/$RACINE" "$HOME/.cache/supply-chain-poc/09/o2/racine-debian13" <<'PY'
import hashlib, os, sys, tarfile
graine, racine = sys.argv[1:3]
sha = {}; vu = None
with tarfile.open(graine, "r|*") as t:
    for m in t:
        n = m.name[2:] if m.name.startswith("./") else m.name
        if m.isfile() and n.startswith("usr/bin/perl"): sha[n] = hashlib.sha256(t.extractfile(m).read()).hexdigest()
        if n == "usr/bin/perl5.40.1": vu = ("lien dur" if m.islnk() else "lien symbolique" if m.issym() else "fichier" if m.isfile() else "autre", m.linkname)
print("graine : usr/bin/perl5.40.1 : %s, cible %s" % vu if vu else "graine : usr/bin/perl5.40.1 absent de la couche")
if vu and vu[0] == "lien dur":
    c = vu[1][2:] if vu[1].startswith("./") else vu[1]
    print("graine : sha256 de la cible %s : %s" % (c, sha.get(c, "non hachée")))
q = os.path.join(racine, "usr/bin/perl5.40.1")
print("racine : usr/bin/perl5.40.1 : %s, sha256 %s, liens %d" % ("fichier" if os.path.isfile(q) and not os.path.islink(q) else "autre",
      hashlib.sha256(open(q, "rb").read()).hexdigest(), os.stat(q).st_nlink))
PY
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
