#!/usr/bin/env bash
# Brique 07d, révision 1.0.0-4 (2026-11-27), sur avis du conseiller : passe élargie de notices-liees.sh (R0) avant de figer le
# Comment: de debian/copyright. Mêmes fichiers (go/src de l'archive épinglée, hors testdata et _test.go, chemin présent dans le
# binaire du deb 1.0.0-3) ; TOUTES les lignes de chaque fichier sont lues (pas seulement les lignes de commentaire, donc l'intérieur
# des blocs /* */ aussi), avec un motif élargi : copyright, (c), ©, permission, licence, all rights reserved, public domain, et les
# provenances sans le mot copyright (derived from, based on, ported from, translated from, adapted from, taken from, came with,
# original C code). En-tête habituel de Go exclu ; les fichiers déjà triés par R0 sont marqués. Lecture seule, en mémoire.
# Limite : la méthode de lien est celle de R0 (chemin dans la table des lignes) ; un motif absent de la liste n'est pas vu.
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
echo "# notices des fichiers liés de go1.26.11, passe élargie, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
python3 -I - "$GOA" "$GOA_SHA" "$DEB3" "$DEB3_SHA" <<'EOP'
import hashlib, io, re, sys, tarfile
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
src = {}
with tarfile.open(fileobj=io.BytesIO(a), mode="r:gz") as t:
    for m in t:
        if m.isfile() and m.name.startswith("go/src/") and "/testdata/" not in m.name and not m.name.endswith("_test.go") \
                and m.name.endswith((".go", ".s", ".h", ".c")):
            src[m.name[7:]] = t.extractfile(m).read()
lies = sorted(c for c in src if c.encode() in b)
attendu("fichiers liés (même nombre que R0)", len(lies), 701)
HABITUEL = [re.compile(r"^Copyright (\(c\) )?\d{4}(-\d{4})? The Go Authors\. All rights reserved\.$"),
            re.compile(r"^Use of this source code is governed by a BSD-style$"),
            re.compile(r"^license that can be found (in|src) the LICENSE file\.$")]
MOT = re.compile(r"copyright|\(c\) *\d|©|permission is|permission to|licen[cs]e|all rights reserved|public domain|derived from|"
                 r"based on|ported from|translated from|adapted from|taken from|came with|original c code|freely granted", re.I)
R0 = {"runtime/memmove_amd64.s", "math/log.go", "crypto/internal/fips140/edwards25519/scalar.go"}
nf = 0
print("## fichiers liés avec au moins une ligne au motif élargi (hors en-tête habituel)")
for c in lies:
    lignes = []
    for x in src[c].decode("utf-8", "replace").splitlines():
        s = re.sub(r"^\s*(//+|/\*+|\*+/?|#)?\s*", "", x).strip()
        if MOT.search(s) and not any(r.match(s) for r in HABITUEL):
            lignes.append(s)
    if lignes:
        nf += 1
        print(f"{c}{' (notice de R0)' if c in R0 else ''} : {len(lignes)} ligne(s)")
        for s in lignes[:4]: print(f"    {s[:150]}")
        if len(lignes) > 4: print(f"    … {len(lignes) - 4} de plus")
print(f"fichiers liés concernés : {nf}")
print(f"## bilan : {N} cas, {KO} écart(s)")
EOP
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
