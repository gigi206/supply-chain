#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », point D2 du protocole (rejeu-go-amont-protocole.md), à sec le 01/12/2026 : banc sur l'hôte seul
# (ni cluster, ni Zot, aucun téléchargement) du retrait de construire-builder@746c2e11 et construire-deb@3726ff0b de la liste revue
# (politique/porte/taches.yml), sur une copie ; le dépôt n'est pas modifié.
#   A  entrées : taches.yml égal à HEAD ; nombre de références ; les deux digests présents une fois.
#   V  variante : deux lignes retirées, aucune ajoutée ; les deux digests absents.
#   T  ec opa check et ec opa test (bibliothèque conforma/policy du commit de politique.sh, comme s4d2.sh regle) sur HEAD et sur
#      la variante.
#   P  tâches de la provenance du deb 17cc214b (07d/resultats/construction-go-4-provenance.log) : toutes dans la variante.
#   L  lecteurs : listee sur CB06 et CD06 (pipeline-go.sh, construction-go-4.sh), porte-go-9.sh l. 59 : étapes qui les portent.
# Non couvert : le Job de la porte (ec validate, trusted_task de la bibliothèque, cluster), la ConfigMap posée par J6.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-d2-banc.sh   (ec de mise)
#         (journal : resultats/rejeu-go-amont-d2-banc.log, jamais réécrit ; dossier ~/.cache/supply-chain-poc/rejeu-go-amont/d2-banc)
set -uo pipefail
export LC_ALL=C
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-d2-banc.log
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/d2-banc
P08=$RACINE/poc/bricks/08-trust-plane/politique/porte
L=$P08/taches.yml
CPOL=$HOME/.cache/supply-chain-poc/08/telechargements/conforma-policy
CPOL_COMMIT=$(sed -n 's/^CPOL_COMMIT=\([0-9a-f]\{40\}\).*/\1/p' "$RACINE/poc/bricks/08-trust-plane/politique.sh")
B06=sha256:746c2e11858d37ae9a449e22dbd085986ddcdba7c01f3b2708d9b6d70d1198ce
D06=sha256:3726ff0b116cb6f4e13a44de69ca7a9be84061f4f70585783932f2685c79d10a
PROV=$RACINE/poc/bricks/07d-deb-go126/resultats/construction-go-4-provenance.log
D7=$RACINE/poc/bricks/07d-deb-go126
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-d2-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"
echo "ec $(ec version 2>/dev/null | awk '/^Version/ {print $2}') ; bibliothèque $CPOL_COMMIT"
mkdir -p "$B"

echo "## A  entrées"
egal "A1 taches.yml : sha256" "$(sha256sum < "$L" | cut -c1-64)" "$(git -C "$RACINE" show HEAD:poc/bricks/08-trust-plane/politique/porte/taches.yml | sha256sum | cut -c1-64)"
egal "A2 références ref: sha256:" "$(grep -c 'ref: sha256:' "$L")" 23
egal "A3 746c2e11 et 3726ff0b, lignes ref" "$(grep -c -x "    - ref: $B06" "$L") $(grep -c -x "    - ref: $D06" "$L")" "1 1"

echo "## V  variante"
grep -v -x -e "    - ref: $B06" -e "    - ref: $D06" "$L" > "$B/taches-d2.yml"
egal "V1 diff : lignes retirées, lignes ajoutées" "$(diff "$L" "$B/taches-d2.yml" | grep -c '^<') $(diff "$L" "$B/taches-d2.yml" | grep -c '^>')" "2 0"
egal "V2 références de la variante" "$(grep -c 'ref: sha256:' "$B/taches-d2.yml")" 21
egal "V3 746c2e11 et 3726ff0b dans la variante" "$(grep -c -e "${B06#sha256:}" -e "${D06#sha256:}" "$B/taches-d2.yml")" 0

echo "## T  ec opa test (bibliothèque du commit de la porte, sans ses tests)"
bib() { # dossier fichier-taches
  mkdir -p "$1"
  git -C "$CPOL" archive "$CPOL_COMMIT" policy/lib policy/release/lib < /dev/null | tar -xf - -C "$1"
  find "$1/policy" -name '*_test.rego' -delete
  cp "$P08/porte.rego" "$P08/porte_test.rego" "$1/"
  cp "$2" "$1/taches.yml"
}
bib "$B/head" "$L"
bib "$B/d2" "$B/taches-d2.yml"
egal "T1 ec opa check (variante)" "$( (cd "$B/d2" && ec opa check policy porte.rego porte_test.rego) > /dev/null 2>&1 && echo OK || echo KO)" OK
nt=$(grep -c '^test_' "$P08/porte_test.rego")
for v in head d2; do
  (cd "$B/$v" && ec opa test -v policy porte.rego porte_test.rego taches.yml) > "$B/$v/test.out" 2>&1
  grep -E '^FAIL|^ERROR|: FAIL' "$B/$v/test.out" | sed 's/ ([0-9.]*[µm]*s)$//'
  egal "T $v : tests PASS" "$(grep -cE '^data\.porte_test\.test_[a-z0-9_]*: PASS' "$B/$v/test.out")/$nt" 39/39
done

echo "## P  tâches de la provenance du deb 17cc214b"
grep -q 'sur sha256:17cc214b' "$PROV" && echo "provenance archivée : sujet 17cc214b"
t=$(sed -n 's#^  pipelineTask [^ ]*/tekton/tasks/\([a-z-]*\) \(sha256:[0-9a-f]\{64\}\)$#\1 \2#p' "$PROV" | sort -u)
echo "$t" | sed 's/^/tâche : /; s/\(sha256:[0-9a-f]\{8\}\)[0-9a-f]*/\1/'
egal "P1 tâches de la provenance dans la variante" "$(echo "$t" | while read -r _ d; do grep -c -x "    - ref: $d" "$B/taches-d2.yml"; done | grep -c '^1$')/$(echo "$t" | grep -c .)" 3/3

echo "## L  lecteurs hors du rejeu sous (b)"
fonctions() { # fichier motif : fonctions etape_* qui contiennent les lignes au motif (hors définition de constante)
  awk -v m="$2" '/^etape_[a-z_0-9]+\(\) *\{/ {f = $1} index($0, m) && !/^[A-Z0-9]+=/ {print (f ? f : "hors fonction")}' "$1" | sort -u | paste -sd' ' -
}
# shellcheck disable=SC2016  # motifs littéraux cherchés dans les scripts
egal "L1 CB06 (pipeline-go.sh) et CD06 (construction-go-4.sh) lus dans" \
  "$(fonctions "$D7/pipeline-go.sh" '$CB06') | $(fonctions "$D7/construction-go-4.sh" '$CD06')" "etape_prealables() | etape_prealables()"
egal "L2 porte-go-9.sh : 3726ff0b et 746c2e11 lus dans" "$(fonctions "$D7/porte-go-9.sh" 3726ff0b116cb6f4)" "etape_poser()"
find ~/.cache/supply-chain-poc/rejeu-go-amont/d2-banc -delete
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
