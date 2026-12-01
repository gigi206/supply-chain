#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont » : banc hors ligne de variante_s6a (07d-deb-go126/rejeu-bloc.sh) après l'arrêt de
# go-amont-1-reprise-2 à « 07d (scan_periodique) » (« ÉCART deb extrait dans analyser : 0 », nom et sha256 du deb 1.0.0-2 en dur
# dans s6a.sh). Hôte seul : fonctions et constantes extraites par texte, variante écrite dans un dossier jetable, motif de la
# mesure appliqué à la ligne DEB| réelle du Job de scan de la reprise (journal commité). Ni cluster, ni Zot, ni VM.
set -euo pipefail
export LC_ALL=C TZ=UTC
racine=$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)
B=$racine/poc/bricks/07d-deb-go126/rejeu-bloc.sh
h06=$racine/poc/bricks/06-deb-sbuild
JR=$racine/poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log
ok=0 ko=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; ok=$((ok + 1)); else echo "KO   $1 : $2 (attendu : $3)"; ko=$((ko + 1)); fi; }
echec() { echo "KO   $*"; ko=$((ko + 1)); }
echo "# rejeu-go-amont-b12b-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$racine" rev-parse --short=8 HEAD)"
x=$(mktemp -d); trap 'rm -rf "${x:?}"' EXIT
awk '/^remplacer_texte\(\) \{/{f=1} f{print} f&&/^}/{f=0} /^variante_s6a\(\) \{/{g=1} g{print} g&&/^}/{g=0}' "$B" > "$x/f.sh"
sed -n -E '/^(DEB_ATTENDU|DEB_FICHIER_SHA)=/p' "$B" > "$x/c.sh"
# shellcheck disable=SC1091  # fichiers extraits à l'exécution
. "$x/c.sh"
# shellcheck disable=SC1091
. "$x/f.sh"
# shellcheck disable=SC2034  # TD et RB lus par variante_s6a
TD=$x/td RB=$x/rb
egal "A1 rejeu-bloc.sh : syntaxe" "$(bash -n "$B" && echo OK)" OK
egal "A2 DEB_FICHIER_SHA égal à DEB_ATTENDU de construction-go-4.sh" "$DEB_FICHIER_SHA" \
  "$(sed -n 's/^DEB_ATTENDU=\([0-9a-f]*\).*/\1/p' "$racine/poc/bricks/07d-deb-go126/construction-go-4.sh")"
variante_s6a > "$x/sortie" 2>&1 || true
v=$TD/variantes/s6a.sh
egal "B1 variante écrite, syntaxe" "$(grep -c '^OK   variante de s6a.sh : syntaxe' "$x/sortie")" 1
egal "B2 aucun KO de remplacement" "$(grep -c '^KO' "$x/sortie" || true)" 0
egal "B3 restes du deb 1.0.0-2 (nom)" "$(grep -c 'sample-app_1.0.0-2' "$v" || true)" 0
egal "B4 restes du deb 1.0.0-2 (f66bbeb2)" "$(grep -c 'f66bbeb2' "$v" || true)" 0
egal "B5 restes de 60f25f5c" "$(grep -c '60f25f5c' "$v" || true)" 0
egal "B6 lignes changées face à s6a.sh (retirées, ajoutées)" \
  "$(diff "$h06/s6a.sh" "$v" | grep -c '^<') $(diff "$h06/s6a.sh" "$v" | grep -c '^>')" "7 7"
# shellcheck disable=SC2016  # lignes cherchées telles quelles
egal "B7 mesure de periodique sur le deb 1.0.0-4" \
  "$(grep -cF 'mesure "deb extrait dans analyser" "$(grep -c "^DEB|sample-app_1.0.0-4_amd64.deb, sha256 $DEB_SHA, "' "$v")" 1
# shellcheck disable=SC2016
egal "B8 motif de grafana sur le deb 1.0.0-4" "$(grep -cF '"^DEB|sample-app_1.0.0-4_amd64.deb, sha256 $DEB_SHA, "' "$v")" 2
vs=$(sed -n 's/^DEB_SHA=\([0-9a-f]*\).*/\1/p' "$v")
egal "B9 DEB_SHA de la variante" "$vs" "$DEB_FICHIER_SHA"
grep '^  DEB|' "$JR" | sed 's/^  //' > "$x/analyser.log"
egal "C1 ligne DEB| du Job de la reprise (journal commité)" "$(wc -l < "$x/analyser.log")" 1
egal "C2 motif de la variante sur cette ligne (mesure attendue : 1)" \
  "$(grep -c "^DEB|sample-app_1.0.0-4_amd64.deb, sha256 $vs, " "$x/analyser.log" || true)" 1
os=$(sed -n 's/^DEB_SHA=\([0-9a-f]*\).*/\1/p' "$h06/s6a.sh")
egal "C3 motif de s6a.sh d'origine sur cette ligne (écart de la reprise : 0)" \
  "$(grep -c "^DEB|sample-app_1.0.0-2_amd64.deb, sha256 $os, " "$x/analyser.log" || true)" 0
echo "bilan : $ok OK, $ko KO"
[ "$ko" = 0 ]
