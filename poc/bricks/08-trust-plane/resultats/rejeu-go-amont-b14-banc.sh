#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », étape B14 du protocole (rejeu-go-amont-protocole.md), à sec le 01/12/2026 : banc sur l'hôte seul
# (ni cluster, ni Zot) de la variante de porte-go-9.sh juger (07d, étape 9) que le script frère jouerait : sans le témoin de
# non-régression sur le deb 60f25f5c de la 06, que (b) ne reconstruit plus.
#   A  entrées : porte-go-9.sh égal à HEAD ; 60f25f5c présent seulement dans DEB06 et dans les commentaires.
#   V  variante : DEB06 et le bloc J3 retirés (lignes comptées), syntaxe, plus aucun DEB06 ni 60f25f5c hors commentaires ; J1 et
#      J2 inchangés.
#   P  vsa.sh de la porte : aucun contrôle de date de la VSA (timeVerified absent), donc la VSA 5bca79d7 du 30/11 reste
#      recevable après le rejeu ; critères retenus par vsa.sh.
# Non couvert : le Job de la porte lui-même (cluster), la ConfigMap posée par J6 après D2, le scan du jour (B12).
# Usage (racine du dépôt) : bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-b14-banc.sh
#         (journal : resultats/rejeu-go-amont-b14-banc.log, jamais réécrit ; dossier ~/.cache/supply-chain-poc/rejeu-go-amont/b14-banc)
set -uo pipefail
export LC_ALL=C
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-b14-banc.log
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/b14-banc
SRC=$RACINE/poc/bricks/07d-deb-go126/porte-go-9.sh
VSASH=$RACINE/poc/bricks/08-trust-plane/politique/porte/vsa.sh
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-b14-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"
mkdir -p "$B"

echo "## A  entrées"
egal "A1 porte-go-9.sh : sha256" "$(sha256sum < "$SRC" | cut -c1-64)" "$(git -C "$RACINE" show HEAD:poc/bricks/07d-deb-go126/porte-go-9.sh | sha256sum | cut -c1-64)"
egal "A2 lignes hors commentaires qui citent 60f25f5c" "$(grep -v '^\s*#' "$SRC" | grep -c 60f25f5c)" 1

echo "## V  variante sans le témoin 60f25f5c"
awk '/^DEB06=/ {next} /echo "## deb en service \$DEB06/ {s = 1} s && /^  echo "écarts : / {s = 0} s {next} {print}' "$SRC" > "$B/porte-b14.sh"
egal "V1 diff : lignes retirées, lignes ajoutées" "$(diff "$SRC" "$B/porte-b14.sh" | grep -c '^<') $(diff "$SRC" "$B/porte-b14.sh" | grep -c '^>')" "6 0"
egal "V2 variante : syntaxe bash" "$(bash -n "$B/porte-b14.sh" 2>&1 && echo OK)" OK
egal "V3 variante : DEB06, J3 et 60f25f5c hors commentaires" "$(grep -v '^\s*#' "$B/porte-b14.sh" | grep -c -e 'DEB06' -e '"J3 ' -e 60f25f5c)" 0
egal "V4 variante : contrôles J1 et J2 gardés" "$(grep -c -e 'mesure "J1 ' -e 'mesure "J2 ' "$B/porte-b14.sh")" 7

echo "## P  porte : jugement de la VSA"
egal "P1 vsa.sh : contrôle de date (timeVerified, created, date)" "$(grep -v '^\s*#' "$VSASH" | grep -c -i -e timeVerified -e 'created' -e 'date ')" 0
# shellcheck disable=SC2016  # motifs littéraux cherchés dans vsa.sh
egal "P2 vsa.sh : critères retenus" "$(grep -o 'm="$m [a-zA-Z.]*"' "$VSASH" | sed 's/m="$m //; s/"$//' | paste -s -d' ' -)" "predicateType sujet verifier.id verificationResult"
find ~/.cache/supply-chain-poc/rejeu-go-amont/b14-banc -delete
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
