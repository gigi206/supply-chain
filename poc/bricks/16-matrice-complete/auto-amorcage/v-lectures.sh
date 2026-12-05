#!/usr/bin/env bash
# Chantier d'auto-amorçage, V (préparation à sec, demandée par le conseiller avant les prédictions) : hôte seul, aucune requête,
# ni Zot, ni pod, ni VM. Lit en flux (python3 -I, tarfile, sans extraire) la couche racine de la graine gardée par G1 et les
# couches de l'amorce du cache OCI de l'hôte :
#   (1) outils que le script de construire-builder ou mmdebstrap appellent (gpg, gpgv, sqv, python3, getent, timeout…) ;
#   (2) paquets installés hors ligne dans l'amorce par la tâche (paramètre amorce de builder-sbuild.signee.yaml de la 07d),
#       comparés à la base dpkg de la graine (nom, version, état) ;
#   (3) configuration d'hôte lue par apt, dpkg et mmdebstrap : etc/apt/, etc/dpkg/dpkg.cfg.d/, usr/share/keyrings/ (type, mode,
#       taille, sha256), comparée entre les deux images ;
#   (4) mmdebstrap de la graine : sha256, et numéros de ligne où la valeur signed-by inférée est ajoutée (sans recopier le code).
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/v-lectures.sh   (journal : v-lectures.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../../.." && pwd)
L=$here/v-lectures.log
O=$HOME/.cache/supply-chain-poc/08/telechargements/oci
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
RACINE=$(sed -n 's/^OK   E3 mmdebstrap racine : [0-9]* \([0-9a-f]\{64\}\)$/\1/p' "$repo/poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log")   # comme g1-graine.sh
AM=$(sed -n 's#.*amont/library/debian@sha256:\([0-9a-f]\{64\}\).*#\1#p' "$repo/poc/bricks/07d-deb-go126/builder/construire-builder.signee.yaml" | head -n 1)
PIPE=$repo/poc/bricks/07d-deb-go126/builder/builder-sbuild.signee.yaml
{
  echo "# v-lectures.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  for v in RACINE AM; do [ -n "${!v}" ] || { echo "KO   valeur vide : $v"; exit 1; }; done
  python3 -I - "$O/graines/builds/builders/sbuild-debian13" "$RACINE" "$O/amont/library/debian" "$AM" "$PIPE" <<'PY'
import hashlib, json, os, re, sys, tarfile
graine, racine, amorce, am, pipe = sys.argv[1:6]
OUTILS = ["usr/bin/gpg", "usr/bin/gpgv", "usr/bin/sqv", "usr/bin/python3", "usr/bin/getent", "usr/bin/timeout", "usr/bin/mawk",
          "usr/bin/du", "usr/bin/find", "usr/bin/bash", "usr/bin/gzip", "usr/bin/xz", "usr/bin/mmdebstrap", "usr/lib/apt/apt-helper"]
CONF = ("etc/apt/", "etc/dpkg/dpkg.cfg.d/", "usr/share/keyrings/")
def lire(couches):
    vus, pk, conf, mm = set(), {}, {}, None
    for c in couches:
        with tarfile.open(c, "r|*") as t:
            for m in t:
                n = m.name[2:] if m.name.startswith("./") else m.name
                if n in OUTILS: vus.add(n)
                if n == "var/lib/dpkg/status":
                    for blk in t.extractfile(m).read().decode().split("\n\n"):
                        f = dict(re.findall(r"^(Package|Version|Status): (.*)$", blk, re.M))
                        if f.get("Package"): pk[f["Package"]] = (f.get("Version"), f.get("Status"))
                if n.startswith(CONF) or n.rstrip("/") + "/" in CONF:
                    if m.isfile(): conf[n] = "fichier %o %d %s" % (m.mode, m.size, hashlib.sha256(t.extractfile(m).read()).hexdigest())
                    elif m.issym(): conf[n] = "lien -> %s" % m.linkname
                    elif m.isdir(): conf[n.rstrip("/") + "/"] = "dossier %o" % m.mode
                    else: conf[n] = "autre"
                if n == "usr/bin/mmdebstrap": mm = t.extractfile(m).read()
    return vus, pk, conf, mm
g_vus, g_pk, g_conf, g_mm = lire([os.path.join(graine, "blobs/sha256", racine)])
b = os.path.join(amorce, "blobs/sha256")
a_vus, a_pk, a_conf, a_mm = lire([os.path.join(b, l["digest"].split(":")[1]) for l in json.load(open(os.path.join(b, am)))["layers"]])
print("## (1) outils : présents dans la graine / dans l'amorce")
for o in OUTILS: print("  %-24s graine %-8s amorce %s" % (o, "présent" if o in g_vus else "absent", "présent" if o in a_vus else "absent"))
print("## (2) paquets installés hors ligne dans l'amorce par construire-builder (paramètre amorce de la pipeline signée de la 07d)")
txt = open(pipe).read()
m = re.search(r"- name: amorce\n\s+value: (.*?)\n\s+- name:", txt, re.S)
assert m, "paramètre amorce introuvable"
debs = re.findall(r"([^/\s]+)_([^_\s]+)_(?:amd64|all)\.deb", m.group(1))
eg = 0
for p, v in debs:
    v = v.replace("%3a", ":")
    gg = g_pk.get(p)
    if gg and gg[0] == v and gg[1] == "install ok installed": eg += 1
    else: print("  diffère : %s %s ; graine %s" % (p, v, gg))
    if p in a_pk: print("  déjà dans l'amorce : %s %s" % (p, a_pk[p][0]))
print("  %d paquets listés ; installés à version égale dans la graine : %d ; mmdebstrap de la liste : %s" % (len(debs), eg, dict(debs).get("mmdebstrap")))
print("## (3) configuration d'hôte (%s) : entrées graine %d, amorce %d" % (" ".join(CONF), len(g_conf), len(a_conf)))
for n in sorted(set(g_conf) | set(a_conf)):
    x, y = g_conf.get(n, "absent"), a_conf.get(n, "absent")
    print("  %-6s %-58s graine %s" % ("égal" if x == y else "DIFF", n, x))
    if x != y: print("  %-6s %-58s amorce %s" % ("", "", y))
print("## (4) mmdebstrap de la graine : sha256 %s, %d lignes" % (hashlib.sha256(g_mm).hexdigest(), g_mm.count(b"\n")))
lignes = g_mm.decode().split("\n")
def ou(motif): return [i + 1 for i, l in enumerate(lignes) if re.search(motif, l)]
print("  avertissement « cannot infer signed-by » (gpg absent) : lignes %s" % ou(r"gpg --version failed: cannot infer signed-by"))
print("  appel de l'inférence (gpgproc) : lignes %s" % ou(r"\$signedby\s*=\s*\$gpgproc->\(\)"))
print("  argument « deb … » pris tel quel, sans signed-by : lignes %s" % ou(r"elsif \(\$arg =~ /\^deb\(-src\)\? /\)"))
print("  signed-by ajouté aux seules URI nues et sources devinées : lignes %s" % ou(r'"deb\$signedby'))
print("  dossier temporaire de gpg sous TMPDIR, effacé : lignes %s" % ou(r'"mmdebstrap\.gpghome\.'))
PY
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
