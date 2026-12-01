#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », étape B11 du protocole (rejeu-go-amont-protocole.md), à sec le 01/12/2026 : banc sur l'hôte seul
# (ni cluster, ni Zot) de la variante de s4d3.sh (06) que le script frère jouerait pour les déclencheurs sur la pipeline 8ca3739a.
# s4d3.sh ne tourne pas tel quel sous (b) : il lit $W/s4d-06/pipeline.ref (écrit par S4d, retirée), compare au PipelineRun
# s4d-deb-1 (S4d, retirée) et attend le deb 60f25f5c (06).
#   A  entrées : s4d3.sh égal à HEAD ; image du rattrapage identique dans politique.sh et declencheurs-go-4.sh.
#   V  variante par trois substitutions de texte : PIPE_DEB = constante 8ca3739a ; DEB_DIGEST = 17cc214b ; s4d-deb-1 →
#      s6-07d-deb4-1 (PipelineRun de B10). Nombre de remplacements, diff, syntaxe, plus aucune trace de S4d ni de 60f25f5c.
#   R  commandes de rendu de declencheur.yaml dans s4d3.sh et dans declencheurs-go-4.sh (gabarit en service depuis R6) : mêmes
#      substitutions ; rendu sans variable restante, qui cite 8ca3739a et l'image du rattrapage.
#   E  mesures de la 07d qui justifient s6-07d-deb4-1 comme référence : spec admise au nom de el-forgejo et de rattrapage-deb
#      = spec de s6-07d-deb4-1 (declencheurs-go-4-sec-2.log).
# Non couvert : deployer et chemins eux-mêmes (cluster, Forgejo, webhook, CronJob), porte (B14).
# Usage (racine du dépôt) : bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-b11-banc.sh
#         (journal : resultats/rejeu-go-amont-b11-banc.log, jamais réécrit ; dossier ~/.cache/supply-chain-poc/rejeu-go-amont/b11-banc)
set -uo pipefail
export LC_ALL=C
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-b11-banc.log
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/b11-banc
SRC=$RACINE/poc/bricks/06-deb-sbuild/s4d3.sh
DG4=$RACINE/poc/bricks/07d-deb-go126/declencheurs-go-4.sh
POL=$RACINE/poc/bricks/08-trust-plane/politique.sh
GAB=$RACINE/poc/bricks/06-deb-sbuild/deb/declencheur.yaml
SEC2=$RACINE/poc/bricks/07d-deb-go126/resultats/declencheurs-go-4-sec-2.log
REG=sc-stockage.poc.test:5000
PIPEGO=$REG/tekton/pipelines/sample-app-deb@sha256:8ca3739a22dcf7d9f10f505cb872738b917e6a6ae7f99025e44b95712c7d34af
DEB4=sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6
RIMG=$REG/plateforme/rattrapage@sha256:c3992728ff77d2d7b412626ab2c34de8d84154bb384aae572042b9aabe0e3c03
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-b11-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"
mkdir -p "$B"

echo "## A  entrées"
egal "A1 s4d3.sh : sha256" "$(sha256sum < "$SRC" | cut -c1-64)" "$(git -C "$RACINE" show HEAD:poc/bricks/06-deb-sbuild/s4d3.sh | sha256sum | cut -c1-64)"
egal "A2 image du rattrapage (politique.sh)" "$REG/$(sed -n 's/^RATTRAPAGE=\([^ ]*\).*/\1/p' "$POL")@$(sed -n 's/^RATTRAPAGE_DIGEST=\([^ ]*\).*/\1/p' "$POL")" "$RIMG"
# shellcheck disable=SC2016  # motif sed littéral ($REG du script lu)
egal "A3 image du rattrapage (declencheurs-go-4.sh)" "$(sed -n 's/^RATTRAPAGE_IMG=\$REG\/\([^ ]*\).*/\1/p' "$DG4" | sed "s#^#$REG/#")" "$RIMG"

echo "## V  variante de s4d3.sh par trois substitutions"
python3 -I - "$SRC" "$B/s4d3-b11.sh" "$PIPEGO" "$DEB4" <<'PY' > "$B/remplacements"
import sys
s = open(sys.argv[1], encoding='utf-8').read()
a = 'PIPE_DEB=$(cat "$W/s4d-06/pipeline.ref" 2>/dev/null || true)\n'
b = 'DEB_DIGEST=sha256:60f25f5c3fb58b7c4be625c4e20222aeef35b1490f18af4f58cadc1e27f8279e '
c = 's4d-deb-1'
print(s.count(a), s.count(b), s.count(c))
s = s.replace(a, 'PIPE_DEB=' + sys.argv[3] + '   # rejeu go-amont, B11 : pipeline 1.0.0-4 (construction-go-4-bundle_pipeline.log)\n')
s = s.replace(b, 'DEB_DIGEST=' + sys.argv[4] + ' ')
s = s.replace(c, 's6-07d-deb4-1')
open(sys.argv[2], 'w', encoding='utf-8').write(s)
PY
egal "V1 occurrences remplacées (PIPE_DEB, DEB_DIGEST, s4d-deb-1)" "$(cat "$B/remplacements")" "1 1 7"
egal "V2 diff : lignes retirées, lignes ajoutées" "$(diff "$SRC" "$B/s4d3-b11.sh" | grep -c '^<') $(diff "$SRC" "$B/s4d3-b11.sh" | grep -c '^>')" "9 9"
egal "V3 variante : syntaxe bash" "$(bash -n "$B/s4d3-b11.sh" 2>&1 && echo OK)" OK
egal "V4 variante : traces de S4d et de 60f25f5c (s4d-06, s4d-deb-1, 60f25f5c)" "$(grep -c -e 's4d-06' -e 's4d-deb-1' -e '60f25f5c' "$B/s4d3-b11.sh")" 0

echo "## R  declencheur.yaml rendu par s4d3.sh et par declencheurs-go-4.sh"
# shellcheck disable=SC2016  # lignes littérales cherchées dans les scripts
egal "R1 commande de rendu de s4d3.sh, ligne exacte" "$(grep -c -F 'sed -e "s#@PIPELINE@#$PIPE_DEB#" -e "s#@RATTRAPAGE@#$REG/$RATTRAPAGE@$RATTRAPAGE_DIGEST#" "$h06/deb/declencheur.yaml" > "$T/declencheur.yaml"' "$SRC")" 1
# shellcheck disable=SC2016  # ligne littérale
egal "R2 commande de rendu de declencheurs-go-4.sh, ligne exacte" "$(grep -c -F 'sed -e "s#@PIPELINE@#$1#" -e "s#@RATTRAPAGE@#$RATTRAPAGE_IMG#" "$D06/declencheur.yaml" > "$2.yaml"' "$DG4")" 1
# A2 et A3 donnent la même image, R1 et R2 la même commande : un seul rendu suffit pour les deux scripts
sed -e "s#@PIPELINE@#$PIPEGO#" -e "s#@RATTRAPAGE@#$RIMG#" "$GAB" > "$B/declencheur.yaml"
egal "R3 variables restantes hors commentaires" "$(grep -n '@[A-Z_]*@' "$B/declencheur.yaml" | grep -vc '^[0-9]*:\s*#')" 0
egal "R4 rendu : cite la pipeline 8ca3739a et l'image du rattrapage" \
  "$(grep -q -F "$PIPEGO" "$B/declencheur.yaml" && grep -q -F "$RIMG" "$B/declencheur.yaml" && echo oui || echo non)" oui

echo "## E  mesures de la 07d : référence s6-07d-deb4-1"
for c in el-forgejo rattrapage-deb; do
  egal "E $c : spec admise = spec de s6-07d-deb4-1" "$(grep -c -F "OK   S5 $c : spec admise = spec de s6-07d-deb4-1 (lignes changées) : 0" "$SEC2")" 1
done
find ~/.cache/supply-chain-poc/rejeu-go-amont/b11-banc -delete
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
