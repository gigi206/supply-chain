#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », étape B12 du protocole (rejeu-go-amont-protocole.md), à sec le 01/12/2026 : banc sur l'hôte seul
# (ni cluster, ni Zot, ni VM) de la variante de s6a.sh (06) que le script frère jouerait pour le scan du deb 17cc214b
# (periodique, fraicheur, grafana ; porte relève de B14). s6a.sh vise le deb de la 06 par une seule constante, DEB_REF (l. 54).
#   A  entrées : s6a.sh égal à HEAD ; 60f25f5c n'y apparaît qu'une fois.
#   V  variante par une substitution (60f25f5c → 17cc214b dans DEB_REF) : diff d'une ligne, syntaxe, plus de 60f25f5c.
#   F  drop-in s6a-deb.conf rendu par la commande printf d'etape_fraicheur avec APP f5e6bcb0 et DEB 17cc214b : égal (sha256)
#      au drop-in installé par la 07d sur sc-stockage (scan-go-4-fraicheur.log, F3).
#   E  entrees-scan.sh (07a, pose) : aucun digest de deb écrit en dur.
#   H  horaire du CronJob : 15 11 * * * dans s6a.sh (scan-planifie.sh le relit dans le cluster, sans constante).
# Non couvert : periodique, fraicheur, grafana eux-mêmes (cluster, Zot, VM, Grafana), le contenu du scan (base Grype du jour,
# VEX re-signé après le rejeu).
# Usage (racine du dépôt) : bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-b12-banc.sh
#         (journal : resultats/rejeu-go-amont-b12-banc.log, jamais réécrit ; dossier ~/.cache/supply-chain-poc/rejeu-go-amont/b12-banc)
set -uo pipefail
export LC_ALL=C
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-b12-banc.log
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/b12-banc
SRC=$RACINE/poc/bricks/06-deb-sbuild/s6a.sh
ES=$RACINE/poc/bricks/07a-sbom-grype/entrees-scan.sh
APP=sha256:f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7
D06=sha256:60f25f5c3fb58b7c4be625c4e20222aeef35b1490f18af4f58cadc1e27f8279e
DEB4=sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6
DI07D=6112b4af1da1d9fb2a4323863eeabf9436493969e75b49f5bd4518d46509c250   # scan-go-4-fraicheur.log, l. 12 (F3)
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-b12-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"
mkdir -p "$B"

echo "## A  entrées"
egal "A1 s6a.sh : sha256" "$(sha256sum < "$SRC" | cut -c1-64)" "$(git -C "$RACINE" show HEAD:poc/bricks/06-deb-sbuild/s6a.sh | sha256sum | cut -c1-64)"
egal "A2 occurrences de 60f25f5c dans s6a.sh" "$(grep -o "${D06#sha256:}" "$SRC" | wc -l)" 1

echo "## V  variante de s6a.sh"
sed "s/${D06#sha256:}/${DEB4#sha256:}/" "$SRC" > "$B/s6a-b12.sh"
egal "V1 diff : lignes retirées, lignes ajoutées" "$(diff "$SRC" "$B/s6a-b12.sh" | grep -c '^<') $(diff "$SRC" "$B/s6a-b12.sh" | grep -c '^>')" "1 1"
egal "V2 ligne changée" "$(diff "$SRC" "$B/s6a-b12.sh" | grep '^>' | cut -c3- | cut -d'=' -f1)" DEB_REF
egal "V3 variante : syntaxe bash, 60f25f5c restants" "$(bash -n "$B/s6a-b12.sh" 2>&1 && echo OK) $(grep -c "${D06#sha256:}" "$B/s6a-b12.sh")" "OK 0"

echo "## F  drop-in de fraicheur-scan rendu par la variante"
# shellcheck disable=SC2016,SC1003  # ligne littérale cherchée dans s6a.sh (antislash final compris)
L='  printf '"'"'# Brique 06, S6a : deux dépôts de scan (fraicheur-scan.py corrigé par s6a-fraicheur-deb.patch) ; SCANS remplace DEPOT_SCAN et DIGEST.\n[Service]\nEnvironment="SCANS=builds/scan/sample-app@%s %s@%s"\n'"'"' \'
egal "F1 commande printf d'etape_fraicheur, ligne exacte" "$(grep -c -x -F "$L" "$SRC")" 1
# shellcheck disable=SC2059  # format repris tel quel de s6a.sh
printf '# Brique 06, S6a : deux dépôts de scan (fraicheur-scan.py corrigé par s6a-fraicheur-deb.patch) ; SCANS remplace DEPOT_SCAN et DIGEST.\n[Service]\nEnvironment="SCANS=builds/scan/sample-app@%s %s@%s"\n' \
  "$APP" builds/scan/sample-app-deb "$DEB4" > "$B/s6a-deb.conf"
egal "F2 drop-in rendu = drop-in installé par la 07d (sha256)" "$(sha256sum < "$B/s6a-deb.conf" | cut -c1-64)" "$DI07D"

echo "## E  entrees-scan.sh"
egal "E1 digests de deb écrits en dur (60f25f5c, 734e2abd, 17cc214b)" "$(grep -c -e 60f25f5c -e 734e2abd -e 17cc214b "$ES")" 0

echo "## H  horaire"
egal "H1 HORAIRE_DEB de s6a.sh" "$(sed -n "s/^HORAIRE_DEB='\([^']*\)'.*/\1/p" "$SRC")" "15 11 * * *"
find ~/.cache/supply-chain-poc/rejeu-go-amont/b12-banc -delete
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
