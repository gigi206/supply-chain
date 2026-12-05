#!/usr/bin/env bash
# Chantier d'auto-amorçage, O (complément demandé par le conseiller après 1a1cba1d) : hôte seul, aucune requête. Ce qui distingue
# la racine de signature de la 09 d'un Debian neuf hors des fichiers de paquets : fichiers sous etc/apt/ qu'aucun paquet ne
# possède (listes var/lib/dpkg/info/*.list), avec type, taille et sha256, dans la graine et dans la racine ; contenu de
# etc/apt/apt.conf.d/99mmdebstrap de la racine (réglages écrits par mmdebstrap pour cette racine). Compte aussi les lignes OK
# et KO de la seule section « amorce » d'openpgp-go-4-signer.log (07d, 27/11).
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/o-lectures-4.sh   (journal : o-lectures-4.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../../.." && pwd)
L=$here/o-lectures-4.log
O=$HOME/.cache/supply-chain-poc/08/telechargements/oci
J=$repo/poc/bricks/07d-deb-go126/resultats/openpgp-go-4-signer.log
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
RACINE=$(sed -n 's/^OK   E3 mmdebstrap racine : [0-9]* \([0-9a-f]\{64\}\)$/\1/p' "$repo/poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log")
{
  echo "# o-lectures-4.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  [ -n "$RACINE" ] || { echo "KO   valeur vide : RACINE"; exit 1; }
  echo "## openpgp-go-4-signer.log : $(wc -l < "$J") lignes ; journal entier : OK $(grep -c '^OK' "$J"), KO $(grep -c '^KO' "$J")"
  d=$(grep -n '^### vérifier (amorce Debian 13 neuve' "$J" | cut -d: -f1)
  f=$(awk -v d="$d" 'NR > d && /^### / { print NR; exit }' "$J")
  [ -n "$f" ] || f=$(( $(wc -l < "$J") + 1 ))
  echo "  section amorce : lignes $d à $((f - 1)) ; OK $(sed -n "${d},$((f - 1))p" "$J" | grep -c '^OK') ; KO $(sed -n "${d},$((f - 1))p" "$J" | grep -c '^KO') ; dont « (amorce) » : $(sed -n "${d},$((f - 1))p" "$J" | grep -c '^OK .*(amorce')"
  python3 -I - "$O/graines/builds/builders/sbuild-debian13/blobs/sha256/$RACINE" "$HOME/.cache/supply-chain-poc/09/o2/racine-debian13" <<'PY'
import hashlib, os, sys, tarfile
graine, racine = sys.argv[1:3]
def possedes(listes): return {l.rstrip("/") for x in listes for l in x.split("\n") if l}
g, g_listes = {}, []
with tarfile.open(graine, "r|*") as t:
    for m in t:
        n = "/" + (m.name[2:] if m.name.startswith("./") else m.name).rstrip("/")
        if n.startswith("/var/lib/dpkg/info/") and n.endswith(".list"): g_listes.append(t.extractfile(m).read().decode())
        if n.startswith("/etc/apt/"):
            if m.isfile(): g[n] = "fichier %d %s" % (m.size, hashlib.sha256(t.extractfile(m).read()).hexdigest()[:16])
            elif m.issym(): g[n] = "lien -> " + m.linkname
            elif m.isdir(): g[n] = "dossier"
            else: g[n] = "autre"
info = os.path.join(racine, "var/lib/dpkg/info")
r_listes = [open(os.path.join(info, f), encoding="utf-8").read() for f in os.listdir(info) if f.endswith(".list")]
r = {}
for base, ds, fs in os.walk(os.path.join(racine, "etc/apt")):
    for x in ds + fs:
        p = os.path.join(base, x); n = "/" + os.path.relpath(p, racine)
        if os.path.islink(p): r[n] = "lien -> " + os.readlink(p)
        elif os.path.isdir(p): r[n] = "dossier"
        elif os.path.isfile(p): r[n] = "fichier %d %s" % (os.path.getsize(p), hashlib.sha256(open(p, "rb").read()).hexdigest()[:16])
        else: r[n] = "autre"
for nom, e, pos in (("graine", g, possedes(g_listes)), ("racine", r, possedes(r_listes))):
    hors = sorted(n for n in e if n not in pos and e[n] != "dossier")
    print("## %s : entrées sous etc/apt/ %d ; fichiers et liens qu'aucun paquet ne possède : %d" % (nom, len(e), len(hors)))
    for n in hors: print("  %-60s %s" % (n, e[n]))
p = os.path.join(racine, "etc/apt/apt.conf.d/99mmdebstrap")
print("## racine : etc/apt/apt.conf.d/99mmdebstrap (%d octets), contenu :" % os.path.getsize(p))
for l in open(p, encoding="utf-8").read().split("\n"): print("  | " + l)
PY
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
