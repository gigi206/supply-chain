#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », étape B8 du protocole (rejeu-go-amont-protocole.md), à sec le 01/12/2026 : banc sur l'hôte seul
# (ni cluster, ni Zot) de la reprise par le script frère de la phase pipeline de fermeture-go.sh (07d, étape 6).
#   A  entrées : fermeture-go.sh égal à HEAD ; témoins de la 07d en lecture seule (le banc les lit, le script frère ne les lira pas).
#   B  fonctions extraites par texte de fermeture-go.sh (pr_json, fin_pr, attendu, mesure, etape_pipeline) : contenues telles quelles.
#   C  pr_json rendu avec T = dossier du banc et pipeline.ref = constante 83169ee0 : égal (jq -S) aux deux PipelineRuns de la 07d
#      qui ont publié e47f8719.
#   D  fichiers de T lus ou écrits par etape_pipeline : pipeline.ref, fermeture-predite, pr-<pr>.json, <taskrun>.log, <pr>.digest.
#   E  fermeture publiée par les deux PipelineRuns (journal) = constante e47f8719.
#   F  témoins de la 07d : pipeline.ref et fermeture-predite égaux aux constantes.
#   G  fonctions de même nom que celles de B7 (pipeline-go.sh) : textes comparés ; le script frère doit isoler chaque étape.
# Non couvert : les PipelineRuns eux-mêmes (cluster, snapshot.debian.org), Chains, le vrai Zot.
# Usage (racine du dépôt) : bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-b8-banc.sh
#         (journal : resultats/rejeu-go-amont-b8-banc.log, jamais réécrit ; dossier ~/.cache/supply-chain-poc/rejeu-go-amont/b8-banc)
set -uo pipefail
export LC_ALL=C
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-b8-banc.log
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/b8-banc
SRC=$RACINE/poc/bricks/07d-deb-go126/fermeture-go.sh
SRC7=$RACINE/poc/bricks/07d-deb-go126/pipeline-go.sh
JPIPE=$RACINE/poc/bricks/07d-deb-go126/resultats/fermeture-go-pipeline.log
T07=$HOME/.cache/supply-chain-poc/07d/fermeture-go   # témoins, lus par le banc seulement
REF=sc-stockage.poc.test:5000/tekton/pipelines/prefetch-deb-sample-app@sha256:83169ee012df81be880fbd82437f57362c5689b00cd515f2cbcf7fd0ae4580bd
FERM=sha256:e47f8719bf358ce1288539a5f8947d35f6809123f48006f38334e9a5e77768c7
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-b8-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"
mkdir -p "$B/b7"

echo "## A  entrées"
egal "A1 fermeture-go.sh : sha256" "$(sha256sum < "$SRC" | cut -c1-64)" "$(git -C "$RACINE" show HEAD:poc/bricks/07d-deb-go126/fermeture-go.sh | sha256sum | cut -c1-64)"
egal "A2 témoin pr-s6-07d-fermeture-1.json : sha256" "$(sha256sum < "$T07/pr-s6-07d-fermeture-1.json" | cut -c1-64)" b6b085acd858c0fc8ab8972ac256527c7116ef622eb915637a38873329938be0
egal "A3 témoin pr-s6-07d-fermeture-2.json : sha256" "$(sha256sum < "$T07/pr-s6-07d-fermeture-2.json" | cut -c1-64)" 5e83d7098d892281818a08d92c683971c60354c4b09647088c608ec9ec42c046

echo "## B  fonctions extraites de fermeture-go.sh"
python3 -I - "$SRC" "$B" <<'PY'
import sys, re
n = open(sys.argv[1], encoding='utf-8').read()
for f in ('pr_json', 'fin_pr', 'attendu', 'mesure', 'etape_pipeline'):
    i = n.index('\n' + f + '() ') + 1
    l = n[i:n.index('\n', i)]
    j = (n.index('\n', i) + 1) if re.search(r';\s*}\s*(#.*)?$', l) else n.index('\n}\n', i) + 3   # une ligne, ou jusqu'à « } »
    open(f'{sys.argv[2]}/{f}.sh', 'w', encoding='utf-8').write(n[i:j])
PY

for f in pr_json fin_pr attendu mesure etape_pipeline; do
  egal "B $f contenue telle quelle ($(wc -l < "$B/$f.sh") lignes)" \
    "$(python3 -I -c 'import sys; print(open(sys.argv[2]).read() in open(sys.argv[1]).read())' "$SRC" "$B/$f.sh")" True
done

echo "## C  PipelineRuns rendus par le script frère"
echo "$REF" > "$B/pipeline.ref"
for pr in s6-07d-fermeture-1 s6-07d-fermeture-2; do
  ( # shellcheck disable=SC2034  # T est lue par pr_json, chargée par la ligne suivante
    T=$B
    # shellcheck source=/dev/null  # fonction extraite à l'étape B
    . "$B/pr_json.sh"
    pr_json "$pr" )
  egal "C $pr rendu = PipelineRun de la 07d (jq -S)" "$(cmp -s <(jq -S . "$B/pr-$pr.json") <(jq -S . "$T07/pr-$pr.json") && echo égal || echo différent)" égal
done
egal "C bundle de la pipeline dans le rendu" "$(jq -r '.spec.pipelineRef.params[] | select(.name == "bundle") | .value' "$B/pr-s6-07d-fermeture-1.json")" "$REF"

echo "## D  fichiers de T dans etape_pipeline"
# shellcheck disable=SC2016  # motif littéral
egal "D1 chemins sous \$T" "$(grep -o '\$T/[A-Za-z0-9$._-]*' "$B/etape_pipeline.sh" | sort -u | paste -s -d' ' -)" '$T/$pr.digest $T/$t.log $T/fermeture-predite $T/pipeline.ref $T/pr-$pr.json'

echo "## E  fermeture publiée par les deux PipelineRuns (journal de la 07d)"
for pr in s6-07d-fermeture-1 s6-07d-fermeture-2; do
  egal "E $pr" "$(sed -n "s/^OK   P2 $pr : fermeture publiée égale à la fermeture prédite : //p" "$JPIPE")" "$FERM"
done

echo "## F  témoins de la 07d"
egal "F1 pipeline.ref de la 07d" "$(cat "$T07/pipeline.ref")" "$REF"
egal "F2 fermeture-predite de la 07d" "$(cat "$T07/fermeture-predite")" "$FERM"

echo "## G  fonctions de même nom dans pipeline-go.sh (B7)"
python3 -I - "$SRC7" "$B/b7" <<'PY'
import sys, re
n = open(sys.argv[1], encoding='utf-8').read()
for f in ('pr_json', 'fin_pr', 'mesure', 'etape_pipeline'):
    i = n.index('\n' + f + '() ') + 1
    l = n[i:n.index('\n', i)]
    j = (n.index('\n', i) + 1) if re.search(r';\s*}\s*(#.*)?$', l) else n.index('\n}\n', i) + 3
    open(f'{sys.argv[2]}/{f}.sh', 'w', encoding='utf-8').write(n[i:j])
PY
d=""; s=""
for f in pr_json fin_pr mesure etape_pipeline; do
  if cmp -s "$B/$f.sh" "$B/b7/$f.sh"; then s="$s $f"; else d="$d $f"; fi
done
egal "G1 textes différents de B7 (à isoler)" "${d# }" "pr_json fin_pr etape_pipeline"
egal "G2 textes identiques à B7" "${s# }" mesure
find ~/.cache/supply-chain-poc/rejeu-go-amont/b8-banc -delete
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
