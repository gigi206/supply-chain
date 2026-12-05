#!/usr/bin/env bash
# Chantier d'auto-amorçage, O (préparation à sec de la question du second vérificateur OpenPGP) : hôte seul, aucune requête, ni Zot,
# ni pod, ni VM, ni clé. Compare les trois environnements de vérification candidats, lus sans extraction ni exécution :
#   graine  : couche racine de sbuild-debian13@627a3614 gardée par G1 (digest lu dans le journal du rejeu, comme g1-graine.sh) ;
#   amorce  : couche unique de debian:trixie-20261104-slim (manifeste lu dans openpgp-go-4.sh de la 07d) ;
#   racine  : racine Debian 13 de signature de la 09 (09/o2/racine-debian13, dossier lu en place).
# Relevé : versions (dpkg/status) d'apt, libapt-pkg7.0, sqv, gpgv, gpg, gnupg ; présence de usr/bin/sqv, gpgv, gpg ; sha256 de
# usr/share/apt/default-sequoia.config ; utilisateur _apt ; entrées de etc/apt/apt.conf.d/.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/o-lectures.sh   (journal : o-lectures.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../../.." && pwd)
L=$here/o-lectures.log
O=$HOME/.cache/supply-chain-poc/08/telechargements/oci
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
RACINE=$(sed -n 's/^OK   E3 mmdebstrap racine : [0-9]* \([0-9a-f]\{64\}\)$/\1/p' "$repo/poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log")
AM=$(sed -n 's/^DEB_M=\([0-9a-f]\{64\}\)$/\1/p' "$repo/poc/bricks/07d-deb-go126/openpgp-go-4.sh")
{
  echo "# o-lectures.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  for v in RACINE AM; do [ -n "${!v}" ] || { echo "KO   valeur vide : $v"; exit 1; }; done
  python3 -I - "$O/graines/builds/builders/sbuild-debian13/blobs/sha256/$RACINE" "$O/amont/library/debian" "$AM" \
    "$HOME/.cache/supply-chain-poc/09/o2/racine-debian13" <<'PY'
import hashlib, json, os, re, sys, tarfile
graine, amorce, am, racine = sys.argv[1:5]
PAQ = ["apt", "libapt-pkg7.0", "sqv", "gpgv", "gpg", "gnupg"]
OUT = ["usr/bin/sqv", "usr/bin/gpgv", "usr/bin/gpg"]
SEQ = "usr/share/apt/default-sequoia.config"
def status(txt):
    pk = {}
    for blk in txt.split("\n\n"):
        f = dict(re.findall(r"^(Package|Version|Status): (.*)$", blk, re.M))
        if f.get("Package") in PAQ: pk[f["Package"]] = "%s (%s)" % (f.get("Version"), f.get("Status"))
    return pk
def de_couche(chemin):
    r = {"outils": set(), "conf": [], "apt": "?", "seq": "absent", "pk": {}}
    with tarfile.open(chemin, "r|*") as t:
        for m in t:
            n = m.name[2:] if m.name.startswith("./") else m.name
            if n in OUT and (m.isfile() or m.issym()): r["outils"].add(n)
            elif n == "var/lib/dpkg/status": r["pk"] = status(t.extractfile(m).read().decode())
            elif n == SEQ and m.isfile(): r["seq"] = hashlib.sha256(t.extractfile(m).read()).hexdigest()
            elif n == "etc/passwd": r["apt"] = sum(1 for l in t.extractfile(m).read().decode().split("\n") if l.startswith("_apt:"))
            elif n.startswith("etc/apt/apt.conf.d/") and n != "etc/apt/apt.conf.d/": r["conf"].append(n.split("/")[-1])
    return r
def de_dossier(d):
    r = {"outils": {o for o in OUT if os.path.lexists(os.path.join(d, o))}, "conf": [], "apt": "?", "seq": "absent", "pk": {}}
    r["pk"] = status(open(os.path.join(d, "var/lib/dpkg/status"), encoding="utf-8").read())
    p = os.path.join(d, SEQ)
    if os.path.isfile(p): r["seq"] = hashlib.sha256(open(p, "rb").read()).hexdigest()
    r["apt"] = sum(1 for l in open(os.path.join(d, "etc/passwd"), encoding="utf-8") if l.startswith("_apt:"))
    r["conf"] = sorted(os.listdir(os.path.join(d, "etc/apt/apt.conf.d")))
    return r
b = os.path.join(amorce, "blobs/sha256")
assert hashlib.sha256(open(os.path.join(b, am), "rb").read()).hexdigest() == am, "manifeste de l'amorce"
couches = json.load(open(os.path.join(b, am)))["layers"]
print("amorce : manifeste %s, %d couche(s) %s" % (am[:12], len(couches), " ".join(c["digest"][7:19] for c in couches)))
print("graine : couche racine %s (sha256 du fichier non recalculé ici : contrôlé par G1 et V)" % os.path.basename(graine)[:12])
E = {"graine": de_couche(graine), "amorce": de_couche(os.path.join(b, couches[0]["digest"][7:])), "racine": de_dossier(racine)}
for nom, r in E.items():
    print("## %s" % nom)
    for p in PAQ: print("  paquet %-14s %s" % (p, r["pk"].get(p, "absent")))
    for o in OUT: print("  %-14s %s" % (o, "présent" if o in r["outils"] else "absent"))
    print("  %s : %s" % (SEQ, r["seq"]))
    print("  lignes _apt dans etc/passwd : %s" % r["apt"])
    print("  etc/apt/apt.conf.d/ : %s" % " ".join(sorted(r["conf"])))
s = {n: r["seq"] for n, r in E.items()}
print("## default-sequoia.config égal : graine=amorce %s ; graine=racine %s ; amorce=racine %s" % (s["graine"] == s["amorce"], s["graine"] == s["racine"], s["amorce"] == s["racine"]))
PY
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
