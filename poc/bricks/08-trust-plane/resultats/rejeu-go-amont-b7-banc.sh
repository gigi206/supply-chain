#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », étape B7 du protocole (rejeu-go-amont-protocole.md), à sec le 01/12/2026 : banc sur l'hôte seul
# (ni cluster, ni Zot) de la reprise par le script frère de la phase pipeline de pipeline-go.sh (07d, étape 5).
#   A  entrées : sha256 de pipeline-go.sh ; témoins de la 07d en lecture seule (le banc les lit, le script frère ne les lira pas).
#   B  fonctions extraites par texte de pipeline-go.sh (pr_json, fin_pr, val, mesure, borne, etape_pipeline) : contenues telles
#      quelles.
#   C  pr_json rendu avec T = dossier du banc et pipeline.ref = constante 271dbb2f : égal (jq -S) au PipelineRun de la 07d qui
#      a publié 627a3614 (témoin pr-s5-07d-builder-1.json).
#   D  variante d'etape_pipeline sans E12 (749d746c, image de S4a, que (b) ne reconstruit plus) : seules les deux lignes d'E12
#      retirées, syntaxe bash valide.
#   E  attendus E2 à E7 d'etape_pipeline égaux aux valeurs mesurées en service (pipeline-go-pipeline.log, lignes OK).
#   F  témoins de la 07d : pipeline.ref et bundle prédit égaux à la constante 271dbb2f.
# Non couvert : le PipelineRun lui-même (cluster, Kata, snapshot.debian.org), Chains, le vrai Zot.
# Usage (racine du dépôt) : bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-b7-banc.sh
#         (journal : resultats/rejeu-go-amont-b7-banc.log, jamais réécrit ; dossier ~/.cache/supply-chain-poc/rejeu-go-amont/b7-banc)
set -uo pipefail
export LC_ALL=C
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-b7-banc.log
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/b7-banc
SRC=$RACINE/poc/bricks/07d-deb-go126/pipeline-go.sh
JPIPE=$RACINE/poc/bricks/07d-deb-go126/resultats/pipeline-go-pipeline.log
T07=$HOME/.cache/supply-chain-poc/07d/pipeline-go   # témoins, lus par le banc seulement
REF=sc-stockage.poc.test:5000/tekton/pipelines/builder-sbuild@sha256:271dbb2fe442216829966bfe1ec15ec55723f0749be6d6fccaec381446d20bd8
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-b7-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"
mkdir -p "$B"

echo "## A  entrées"
egal "A1 pipeline-go.sh : sha256" "$(sha256sum < "$SRC" | cut -c1-64)" "$(git -C "$RACINE" show HEAD:poc/bricks/07d-deb-go126/pipeline-go.sh | sha256sum | cut -c1-64)"
egal "A2 témoin pr-s5-07d-builder-1.json : sha256" "$(sha256sum < "$T07/pr-s5-07d-builder-1.json" | cut -c1-64)" 5b509ad80388f748355ca1d95b7f7fde1ea4fad2ad5436d6b9c7ba6abb9ec710

echo "## B  fonctions extraites de pipeline-go.sh"
python3 -I - "$SRC" "$B" <<'PY'
import sys, re
n = open(sys.argv[1], encoding='utf-8').read()
for f in ('pr_json', 'fin_pr', 'val', 'mesure', 'borne', 'etape_pipeline'):
    i = n.index('\n' + f + '() ') + 1
    l = n[i:n.index('\n', i)]
    j = (n.index('\n', i) + 1) if re.search(r';\s*}\s*(#.*)?$', l) else n.index('\n}\n', i) + 3   # une ligne, ou jusqu'à « } »
    open(f'{sys.argv[2]}/{f}.sh', 'w', encoding='utf-8').write(n[i:j])
PY
for f in pr_json fin_pr val mesure borne etape_pipeline; do
  egal "B $f contenue telle quelle ($(wc -l < "$B/$f.sh") lignes)" \
    "$(python3 -I -c 'import sys; print(open(sys.argv[2]).read() in open(sys.argv[1]).read())' "$SRC" "$B/$f.sh")" True
done

echo "## C  PipelineRun rendu par le script frère"
echo "$REF" > "$B/pipeline.ref"
( # shellcheck disable=SC2034  # T est lue par pr_json, chargée par la ligne suivante
  T=$B
  # shellcheck source=/dev/null  # fonction extraite à l'étape B
  . "$B/pr_json.sh"
  pr_json s5-07d-builder-1 )
egal "C1 PipelineRun rendu = PipelineRun de la 07d (jq -S)" "$(cmp -s <(jq -S . "$B/pr-s5-07d-builder-1.json") <(jq -S . "$T07/pr-s5-07d-builder-1.json") && echo égal || echo différent)" égal
egal "C2 bundle de la pipeline dans le rendu" "$(jq -r '.spec.pipelineRef.params[] | select(.name == "bundle") | .value' "$B/pr-s5-07d-builder-1.json")" "$REF"

echo "## D  variante d'etape_pipeline sans E12"
egal "D1 lignes qui nomment E12 dans etape_pipeline" "$(grep -c 'E12' "$B/etape_pipeline.sh")" 1
awk '/mesure "E12 / {s = 2} s > 0 {s--; next} {print}' "$B/etape_pipeline.sh" > "$B/etape_pipeline-b7.sh"
egal "D2 diff : lignes retirées, lignes ajoutées" "$(diff "$B/etape_pipeline.sh" "$B/etape_pipeline-b7.sh" | grep -c '^<') $(diff "$B/etape_pipeline.sh" "$B/etape_pipeline-b7.sh" | grep -c '^>')" "2 0"
egal "D3 variante : syntaxe bash" "$(bash -n "$B/etape_pipeline-b7.sh" 2>&1 && echo OK)" OK
echo "lignes retirées :"; diff "$B/etape_pipeline.sh" "$B/etape_pipeline-b7.sh" | grep '^<' | cut -c1-110

echo "## E  attendus d'etape_pipeline égaux aux valeurs mesurées en service"
for e in 'E2 archive tirée par preparer' 'E3 mmdebstrap racine' 'E3 chroot sans Go amont' 'E4 chroot avec Go amont' \
         'E5 couche du chroot, configuration' 'E6 digest publié' 'E7 image.tar'; do
  v=$(grep -F "OK   $e : " "$JPIPE" | head -n 1 | sed "s/^OK   $e : //")
  python3 -I - "$B/etape_pipeline.sh" "$e" "$B/e.sh" <<'PY'
import sys
t = open(sys.argv[1], encoding='utf-8').read().replace('\\\n', ' ')
open(sys.argv[3], 'w', encoding='utf-8').write(next(l for l in t.split('\n') if 'mesure "' + sys.argv[2] + '"' in l) + '\n')
PY
  # attendu = 3e argument de mesure, évalué avec des fonctions factices (aucune commande du cluster : val et mesure remplacées)
  a=$(bash -c 'GO_SHA=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec; val() { :; }; mesure() { printf "%s" "$3"; }; . "$1"' _ "$B/e.sh")
  egal "$e (attendu du script = mesure du journal)" "$a" "${v:-absente}"
done

echo "## F  témoins de la 07d"
egal "F1 pipeline.ref de la 07d" "$(cat "$T07/pipeline.ref")" "$REF"
egal "F2 bundle prédit de la 07d" "$(cat "$T07/builder-sbuild.bundle-predit")" "${REF#*@}"
find ~/.cache/supply-chain-poc/rejeu-go-amont/b7-banc -delete
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
