#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », étape B9 du protocole (rejeu-go-amont-protocole.md), à sec le 01/12/2026 : banc sur l'hôte seul
# (ni cluster, ni Zot, layouts OCI locaux) de l'artefact de packaging entrees/sample-app/packaging-deb@d4b7f14c, publié depuis
# poc/packaging après la bascule D1 (simulée ici sur une copie de HEAD ; poc/packaging n'est pas touché).
#   A  outils et état : oras ; poc/packaging et la variante de la 07d sans modification hors commit.
#   B  fonction pousser extraite par texte de deb-go-4.sh (même commande que s4c.sh) ; type et date de création fixes.
#   H  témoin : poc/packaging de HEAD (avant la bascule) poussé deux fois = f0ed7a71 (packaging de la 06 en service).
#   V  variante de la 07d de HEAD poussée deux fois = d4b7f14c (mesure de R2).
#   D  bascule simulée : copie de poc/packaging de HEAD, debian/ et verrou-deb.txt remplacés par ceux de la variante ; poussée
#      deux fois = d4b7f14c ; fichiers hors artefact (rpm, sources.sh, README) inchangés ; liste des fichiers changés.
#   U  même poussée sous TZ=UTC et TZ=Europe/Paris = d4b7f14c.
# Non couvert : le vrai Zot (TLS, compte poc-ecriture), les lecteurs de poc/packaging touchés par D1 (relus à part).
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-b9-banc.sh
#         (journal : resultats/rejeu-go-amont-b9-banc.log, jamais réécrit ; dossier ~/.cache/supply-chain-poc/rejeu-go-amont/b9-banc)
set -uo pipefail
export LC_ALL=C
unset SOURCE_DATE_EPOCH
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-b9-banc.log
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/b9-banc
SRC=$RACINE/poc/bricks/07d-deb-go126/deb-go-4.sh
PKG06=sha256:f0ed7a71cfcc72e15f2c91d0ec6d81f4452bf6627d3dec40a5a7ceac6dcfe88f
PKGGO=sha256:d4b7f14ce56bd01f8ad9c198646e449b9383fa4f99e561a4de03613e2bdfe5d3
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-b9-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"
mkdir -p "$B/head" "$B/variante" "$B/bascule/poc"

echo "## A  outils et état"
egal "A1 oras" "$(oras version | awk '$1 == "Version:" {print $2}')" 1.3.6
egal "A2 poc/packaging sans modification hors commit" "$(git -C "$RACINE" status --porcelain -- poc/packaging | wc -l)" 0
egal "A3 variante de la 07d sans modification hors commit" "$(git -C "$RACINE" status --porcelain -- poc/bricks/07d-deb-go126/packaging | wc -l)" 0

echo "## B  fonction pousser extraite de deb-go-4.sh"
python3 -I - "$SRC" "$B/pousser.sh" <<'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\npousser() {') + 1; j = n.index('\n}\n', i) + 3
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:j])
PY
egal "B1 pousser contenue telle quelle ($(wc -l < "$B/pousser.sh") lignes)" "$(python3 -I -c 'import sys; print(open(sys.argv[2]).read() in open(sys.argv[1]).read())' "$SRC" "$B/pousser.sh")" True
egal "B2 type, ligne de deb-go-4.sh" "$(grep -c '^TYPE=application/vnd.supply-chain.packaging-deb.v1 ' "$SRC")" 1
egal "B3 date de création fixe dans pousser" "$(grep -c -F 'org.opencontainers.image.created=1970-01-01T00:00:00Z' "$B/pousser.sh")" 1
pousser_tz() { # fuseau(absente|valeur) dossier layout : digest renvoyé par pousser
  ( set -uo pipefail
    if [ "$1" = absente ]; then unset TZ; else export TZ=$1; fi
    # shellcheck disable=SC2034  # lue par pousser, chargée par la ligne suivante
    TYPE=application/vnd.supply-chain.packaging-deb.v1
    # shellcheck source=/dev/null  # fonction extraite à l'étape B
    . "$B/pousser.sh"
    pousser "$2" "$3" )
}

echo "## H  témoin : poc/packaging de HEAD, avant la bascule"
git -C "$RACINE" archive HEAD poc/packaging | tar -x -C "$B/head" --strip-components=2
egal "H1 deux layouts" "$(pousser_tz absente "$B/head" "$B/l-h1") $(pousser_tz absente "$B/head" "$B/l-h2")" "$PKG06 $PKG06"

echo "## V  variante de la 07d de HEAD"
git -C "$RACINE" archive HEAD poc/bricks/07d-deb-go126/packaging | tar -x -C "$B/variante" --strip-components=4
egal "V1 deux layouts" "$(pousser_tz absente "$B/variante" "$B/l-v1") $(pousser_tz absente "$B/variante" "$B/l-v2")" "$PKGGO $PKGGO"

echo "## D  bascule D1 simulée sur une copie de poc/packaging de HEAD"
P=$B/bascule/poc/packaging
git -C "$RACINE" archive HEAD poc/packaging | tar -x -C "$B/bascule"
find ~/.cache/supply-chain-poc/rejeu-go-amont/b9-banc/bascule/poc/packaging/debian -delete
cp -a "$B/variante/debian" "$P/debian"
cp -a "$B/variante/verrou-deb.txt" "$P/verrou-deb.txt"
egal "D1 deux layouts depuis poc/packaging basculé" "$(pousser_tz absente "$P" "$B/l-d1") $(pousser_tz absente "$P" "$B/l-d2")" "$PKGGO $PKGGO"
egal "D2 fichiers hors artefact inchangés (README.md, sample-app.spec, sources.sh, verrou-rpm.json)" \
  "$(cd "$P" && sha256sum README.md sample-app.spec sources.sh verrou-rpm.json | sha256sum | cut -c1-64)" \
  "$(cd "$B/head" && sha256sum README.md sample-app.spec sources.sh verrou-rpm.json | sha256sum | cut -c1-64)"
egal "D3 fichiers changés par la bascule (M modifié, A ajouté)" \
  "$(diff -rq "$B/head" "$P" | sed -n -e "s#^Files $B/head/\([^ ]*\) and .* differ#M \1#p" -e "s#^Only in $P/\(.*\): \(.*\)#A \1/\2#p" | sort | paste -s -d' ' -)" \
  "A debian/sample-app.lintian-overrides M debian/changelog M debian/control M debian/copyright M debian/rules M verrou-deb.txt"

echo "## U  fuseaux"
egal "U1 TZ=UTC" "$(pousser_tz UTC "$P" "$B/l-u")" "$PKGGO"
egal "U2 TZ=Europe/Paris" "$(pousser_tz Europe/Paris "$P" "$B/l-p")" "$PKGGO"
find ~/.cache/supply-chain-poc/rejeu-go-amont/b9-banc -delete
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
