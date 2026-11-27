#!/usr/bin/env bash
# Brique 07d, étape 8 (2026-11-27), sur avis du conseiller : les notices 2, 3, 8 et 9 du Comment: de debian/copyright (correctif de
# la 07d) se disent « présentes dans les en-têtes des sources de go1.26.11 ». Mesure hors réseau : chaque ayant droit de ces notices
# est cherché, en mémoire, dans les fichiers de go/src de l'archive épinglée (rien n'est extrait) ; pour chaque fichier trouvé, son
# chemin sans « go/src/ » est cherché dans le binaire du deb 1.0.0-3 (méthode de x11-fichiers.py : table des lignes, -trimpath).
# Lecture seule ; aucun fichier écrit hors du journal.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
GOA=$HOME/.cache/supply-chain-poc/10/telechargements/go1.26.11.linux-amd64.tar.gz
GOA_SHA=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec
DEB3=$HOME/.cache/supply-chain-poc/07d/openpgp-go-entree/deb/sample-app_1.0.0-3_amd64.deb
DEB3_SHA=7d39e4281891213f60a6665d6214a10ea16e2f2de432389c2bad61bbb340f048
CR=poc/bricks/07d-deb-go126/packaging/debian/copyright
{
echo "# notices du Comment: dans les sources de go1.26.11, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), copyright sha256 $(sha256sum < "$CR" | cut -c1-16)"
python3 -I - "$GOA" "$GOA_SHA" "$DEB3" "$DEB3_SHA" <<'EOP'
import hashlib, io, sys, tarfile
a = open(sys.argv[1], "rb").read()
d = open(sys.argv[3], "rb").read()
N = KO = 0
def attendu(lib, v, att):
    global N, KO
    N += 1
    ok = v == att
    KO += not ok
    print(f"{'OK  ' if ok else 'KO  '} {lib} : {v}" + ("" if ok else f" (attendu {att})"))
attendu("sha256 de l'archive", hashlib.sha256(a).hexdigest(), sys.argv[2])
attendu("sha256 du deb", hashlib.sha256(d).hexdigest(), sys.argv[4])
k, data = 8, None
while k < len(d):
    h = d[k:k + 60]; n = h[:16].decode().strip(); t = int(h[48:58])
    if n == "data.tar.xz":
        data = d[k + 60:k + 60 + t]
    k += 60 + t + (t & 1)
b = tarfile.open(fileobj=io.BytesIO(data), mode="r:xz").extractfile("./usr/bin/sample-app").read()
print(f"binaire : sha256 {hashlib.sha256(b).hexdigest()}")
attendu("témoin runtime/memmove_amd64.s dans le binaire", b"runtime/memmove_amd64.s" in b, True)
attendu("témoin runtime/asm_arm.s dans le binaire", b"runtime/asm_arm.s" in b, False)
# ayants droit des notices, tels que le Comment: les écrit (motif cherché : nom seul, sans les années)
NOTICES = [("2", "The Go Authors"), ("3", "Lucent Technologies Inc"), ("3", "Vita Nuova Limited"), ("3", "Vita Nuova Holdings Limited"),
           ("3", "Russ Cox"), ("3", "Bruce Ellis"), ("3", "Forsyth"), ("8", "Stephen L. Moshier"), ("9", "Sun Microsystems")]
src = {}
with tarfile.open(fileobj=io.BytesIO(a), mode="r:gz") as t:
    for m in t:
        if m.isfile() and m.name.startswith("go/src/") and "/testdata/" not in m.name and not m.name.endswith("_test.go"):
            src[m.name[7:]] = t.extractfile(m).read()
print(f"fichiers de go/src lus (hors testdata et _test.go) : {len(src)}")
for no, nom in NOTICES:
    fs = sorted(c for c, x in src.items() if nom.encode() in x)
    if nom == "The Go Authors":
        print(f"notice {no} : « {nom} » dans {len(fs)} fichier(s)")
        continue
    lies = [c for c in fs if c.encode() in b]
    hors_cmd = [c for c in fs if not c.startswith("cmd/")]
    print(f"notice {no} : « {nom} » dans {len(fs)} fichier(s), {len(hors_cmd)} hors de cmd/, {len(lies)} lié(s) au binaire")
    for c in fs:
        print(f"    {'lié    ' if c in lies else 'non lié'} {c}")
print(f"## bilan : {N} cas, {KO} écart(s)")
EOP
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
