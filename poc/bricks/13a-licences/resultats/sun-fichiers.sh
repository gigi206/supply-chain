#!/usr/bin/env bash
# Banc hors réseau (brique 13a, point C1, notice Sun du rpm ; décision « Mesurer, puis reporter » du 02/12/2026). Lit le rpm livré
# de sample-app (M4c, M5b de la 05 : 864d55f4…) et le golang-src 1.25.9-1.el9_7 de sa fermeture (5c219069…), sha256 épinglés,
# puis cherche dans la table des lignes du binaire les fichiers de Go à en-tête Sun, plus deux témoins. Ne modifie rien.
# Usage : bash poc/bricks/13a-licences/resultats/sun-fichiers.sh > poc/bricks/13a-licences/resultats/sun-fichiers.log
set -uo pipefail
export LC_ALL=C
ici=$(cd "$(dirname "$0")" && pwd)
C=$HOME/.cache/supply-chain-poc/05
RPM=${RPM:-$C/banc-m4c-comparaison-depot/m3/sample-app-1.0.0-2.el9.x86_64.rpm}
RPM_SHA=864d55f486f423cec854cdeecd3458b13e83a5e4f4d70f77345b7e99b808c68f   # m5b-rejeu-m5b-2-construction_rpm.log:56, M4c
SRC=${SRC:-$C/m1b-repro-20261118T194449Z/racine/m/depot/golang-src-1.25.9-1.el9_7.noarch.rpm}
SRC_SHA=5c2190690660a46f7efa938d99fa067ca861f734bc838c4709ace2b27cfed2bb   # m4c-essai-preparer-pod.log:17 (10749233 octets)
echo "# sun-fichiers.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), sun-fichiers.py $(sha256sum < "$ici/sun-fichiers.py" | cut -c1-64), $(python3 -I -c 'import sys; print(sys.version.split()[0])'), $(zstd --version)"
test -f "$RPM" && test -f "$SRC" || { echo "KO   rpm absent"; exit 1; }
rc=0
unshare -rn python3 -I "$ici/sun-fichiers.py" "$RPM" "$RPM_SHA" "$SRC" "$SRC_SHA" || rc=$?
echo "# code $rc, fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
exit "$rc"
