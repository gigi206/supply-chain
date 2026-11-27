#!/usr/bin/env bash
# Brique 07d, révision 1.0.0-4 (2026-11-27), sur avis du conseiller : avant de réécrire le Comment: de debian/copyright, balayage
# borné des notices de la bibliothèque standard liée. Fichiers retenus : ceux de go/src de l'archive épinglée (hors testdata et
# _test.go) dont le chemin relatif figure dans le binaire du deb 1.0.0-3 (méthode de x11-fichiers.py : table des lignes, -trimpath ;
# un même code Go donne le même ensemble en 1.0.0-4, seul l'empaquetage change). Pour chacun, lignes de commentaire qui parlent de
# copyright, de permission ou de licence, hors des trois lignes d'en-tête habituelles de Go (« Copyright AAAA The Go Authors. All
# rights reserved. », « Use of this source code is governed by a BSD-style », « license that can be found in the LICENSE file. »).
# Fichiers LICENSE, PATENTS et COPYING de go/src/vendor et de go/ relevés à part. Lecture seule, en mémoire ; rien n'est extrait.
# Limite : un fichier lié dont le chemin n'est pas dans la table des lignes (fichier sans code, données incorporées) n'est pas vu.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
GOA=$HOME/.cache/supply-chain-poc/10/telechargements/go1.26.11.linux-amd64.tar.gz
GOA_SHA=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec
DEB3=$HOME/.cache/supply-chain-poc/07d/openpgp-go-entree/deb/sample-app_1.0.0-3_amd64.deb
DEB3_SHA=7d39e4281891213f60a6665d6214a10ea16e2f2de432389c2bad61bbb340f048
{
echo "# notices des fichiers liés de go1.26.11, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
python3 -I - "$GOA" "$GOA_SHA" "$DEB3" "$DEB3_SHA" <<'EOP'
import hashlib, io, re, sys, tarfile
from collections import Counter
a = open(sys.argv[1], "rb").read(); d = open(sys.argv[3], "rb").read()
N = KO = 0
def attendu(lib, v, att):
    global N, KO
    N += 1; ok = v == att; KO += not ok
    print(f"{'OK  ' if ok else 'KO  '} {lib} : {v}" + ("" if ok else f" (attendu {att})"))
attendu("sha256 de l'archive", hashlib.sha256(a).hexdigest(), sys.argv[2])
attendu("sha256 du deb", hashlib.sha256(d).hexdigest(), sys.argv[4])
k, data = 8, None
while k < len(d):
    h = d[k:k + 60]; n = h[:16].decode().strip(); t = int(h[48:58])
    if n == "data.tar.xz": data = d[k + 60:k + 60 + t]
    k += 60 + t + (t & 1)
b = tarfile.open(fileobj=io.BytesIO(data), mode="r:xz").extractfile("./usr/bin/sample-app").read()
src, licences = {}, {}
with tarfile.open(fileobj=io.BytesIO(a), mode="r:gz") as t:
    for m in t:
        if not m.isfile(): continue
        base = m.name.rsplit("/", 1)[-1]
        if base in ("LICENSE", "PATENTS", "COPYING") or base.startswith("LICENSE."):
            licences[m.name] = hashlib.sha256(t.extractfile(m).read()).hexdigest()
        if m.name.startswith("go/src/") and "/testdata/" not in m.name and not m.name.endswith("_test.go") \
                and m.name.endswith((".go", ".s", ".h", ".c")):
            src[m.name[7:]] = t.extractfile(m).read()
lies = sorted(c for c in src if c.encode() in b)
print(f"fichiers sources de go/src (hors testdata et _test.go) : {len(src)} ; chemins présents dans le binaire : {len(lies)}")
attendu("témoin runtime/memmove_amd64.s lié", "runtime/memmove_amd64.s" in lies, True)
attendu("témoin math/log.go lié", "math/log.go" in lies, True)
attendu("témoin runtime/asm_arm.s non lié", "runtime/asm_arm.s" in lies, False)
paquets = Counter(c.rsplit("/", 1)[0] for c in lies)
print(f"paquets liés : {len(paquets)} ; dont vendor/ : {sum(1 for p in paquets if p.startswith('vendor/'))}")
for p in sorted(p for p in paquets if p.startswith("vendor/")):
    print(f"  {p} : {paquets[p]} fichier(s)")
HABITUEL = [re.compile(r"^Copyright (\(c\) )?\d{4}(-\d{4})? The Go Authors\. All rights reserved\.$"),
            re.compile(r"^Use of this source code is governed by a BSD-style$"),
            re.compile(r"^license that can be found in the LICENSE file\.$")]
MOT = re.compile(r"copyright|\(c\)|©|permission|licen[cs]e|all rights reserved", re.I)
print("## fichiers liés avec une ligne de commentaire hors de l'en-tête habituel")
nf = 0
for c in lies:
    lignes = []
    for x in src[c].decode("utf-8", "replace").splitlines():
        s = x.strip()
        if not (s.startswith("//") or s.startswith("/*") or s.startswith("*") or s.startswith("#")): continue
        s = re.sub(r"^(//+|/\*+|\*+/?|#)\s?", "", s).strip()
        if MOT.search(s) and not any(r.match(s) for r in HABITUEL):
            lignes.append(s)
    if lignes:
        nf += 1
        print(f"{c} : {len(lignes)} ligne(s)")
        for s in lignes[:6]: print(f"    {s[:150]}")
        if len(lignes) > 6: print(f"    … {len(lignes) - 6} de plus")
print(f"fichiers liés concernés : {nf}")
print("## fichiers LICENSE, PATENTS, COPYING de l'archive")
for n, s in sorted(licences.items()): print(f"  {n} : sha256 {s[:16]}")
print(f"## bilan : {N} cas, {KO} écart(s)")
EOP
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
