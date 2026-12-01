#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », étape B10 du protocole (rejeu-go-amont-protocole.md), à sec le 01/12/2026 : banc sur l'hôte seul
# (ni cluster, ni Zot) de la reprise par le script frère de la phase pipeline de construction-go-4.sh (07d, R6a).
#   A  entrées : construction-go-4.sh égal à HEAD ; témoins de la 07d en lecture seule (le banc les lit, le script frère non).
#   B  fonctions extraites par texte (pr_json, fin_pr, attendu, mesure, etape_pipeline) : contenues telles quelles.
#   K  constantes lues par pr_json et etape_pipeline : lignes exactes de construction-go-4.sh.
#   C  pr_json rendu avec ces constantes et T = dossier du banc : égal (jq -S) aux deux PipelineRuns qui ont publié 17cc214b.
#   D  chemins sous $T et sous $R dans etape_pipeline (R doit pointer vers le dossier du script frère : sinon écriture dans
#      07d/resultats).
#   E  artefact publié : deux PipelineRuns (journal), rattrapage (declencheurs-go-4-reconstruire.log), essai (deb-go-4-analyse.log).
#   G  fonctions de même nom que B8 (fermeture-go.sh) : textes comparés.
# Non couvert : les PipelineRuns eux-mêmes (cluster, Kata, Forgejo et commit 6391fd43), Chains, le vrai Zot.
# Usage (racine du dépôt) : bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-b10-banc.sh
#         (journal : resultats/rejeu-go-amont-b10-banc.log, jamais réécrit ; dossier ~/.cache/supply-chain-poc/rejeu-go-amont/b10-banc)
set -uo pipefail
export LC_ALL=C
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-b10-banc.log
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/b10-banc
R7=$RACINE/poc/bricks/07d-deb-go126
SRC=$R7/construction-go-4.sh
SRC8=$R7/fermeture-go.sh
T07=$HOME/.cache/supply-chain-poc/07d/construction-go-4   # témoins, lus par le banc seulement
PIPEGO=sc-stockage.poc.test:5000/tekton/pipelines/sample-app-deb@sha256:8ca3739a22dcf7d9f10f505cb872738b917e6a6ae7f99025e44b95712c7d34af
ART=sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-b10-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"
mkdir -p "$B/b8"
extraire() { # script dossier fonction… : fonctions extraites par texte (une ligne, ou jusqu'à « } » en début de ligne)
  python3 -I - "$@" <<'PY'
import sys, re
n = open(sys.argv[1], encoding='utf-8').read()
for f in sys.argv[3:]:
    i = n.index('\n' + f + '() ') + 1
    l = n[i:n.index('\n', i)]
    j = (n.index('\n', i) + 1) if re.search(r';\s*}\s*(#.*)?$', l) else n.index('\n}\n', i) + 3
    open(f'{sys.argv[2]}/{f}.sh', 'w', encoding='utf-8').write(n[i:j])
PY
}

echo "## A  entrées"
egal "A1 construction-go-4.sh : sha256" "$(sha256sum < "$SRC" | cut -c1-64)" "$(git -C "$RACINE" show HEAD:poc/bricks/07d-deb-go126/construction-go-4.sh | sha256sum | cut -c1-64)"
egal "A2 témoin pr-s6-07d-deb4-1.json : sha256" "$(sha256sum < "$T07/pr-s6-07d-deb4-1.json" | cut -c1-64)" c6d060dec3d68a6f12a8382504fcd672c0d151c248286e8c9de440bdd3e21983
egal "A3 témoin pr-s6-07d-deb4-2.json : sha256" "$(sha256sum < "$T07/pr-s6-07d-deb4-2.json" | cut -c1-64)" 13572cb5848b0cbb03d6495c9c7888378adfdc7a1da4812d923022826d1ad9d9

echo "## B  fonctions extraites de construction-go-4.sh"
extraire "$SRC" "$B" pr_json fin_pr attendu mesure etape_pipeline
for f in pr_json fin_pr attendu mesure etape_pipeline; do
  egal "B $f contenue telle quelle ($(wc -l < "$B/$f.sh") lignes)" \
    "$(python3 -I -c 'import sys; print(open(sys.argv[2]).read() in open(sys.argv[1]).read())' "$SRC" "$B/$f.sh")" True
done

echo "## K  constantes de construction-go-4.sh (début de ligne exact)"
for c in "PIPEGO=\$REG/tekton/pipelines/sample-app-deb@${PIPEGO#*@}" "DIGEST_ATTENDU=$ART" \
         "COMMIT=6391fd437f26696847041be3226bbbf633f55a2f" "DEPOT_GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git" \
         'PRS="s6-07d-deb4-1 s6-07d-deb4-2"'; do
  egal "K ${c%%=*}" "$(grep -c -F -e "$c" "$SRC" | head -n 1)" 1
done

echo "## C  PipelineRuns rendus par le script frère"
for pr in s6-07d-deb4-1 s6-07d-deb4-2; do
  ( # shellcheck disable=SC2034  # lues par pr_json, chargée par la ligne suivante
    T=$B COMMIT=6391fd437f26696847041be3226bbbf633f55a2f DEPOT_GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
    # shellcheck source=/dev/null  # fonction extraite à l'étape B
    . "$B/pr_json.sh"
    pr_json "$pr" )
  egal "C $pr rendu = PipelineRun de la 07d (jq -S)" "$(cmp -s <(jq -S . "$B/pr-$pr.json") <(jq -S . "$T07/pr-$pr.json") && echo égal || echo différent)" égal
done

echo "## D  chemins sous \$T et \$R dans etape_pipeline"
# shellcheck disable=SC2016  # motifs littéraux
egal "D1 sous \$T" "$(grep -o '\$T/[A-Za-z0-9$._-]*' "$B/etape_pipeline.sh" | sort -u | paste -s -d' ' -)" '$T/$pr.digest $T/$t.log $T/pr-$pr.json'
# shellcheck disable=SC2016  # motifs littéraux
egal "D2 sous \$R (écritures et lectures)" "$(grep -o '\$R/[A-Za-z0-9$._-]*' "$B/etape_pipeline.sh" | sort -u | paste -s -d' ' -)" '$R/construction-go-4-pipeline$SUF-$i-construire.log'

echo "## E  artefact publié, quatre constructions archivées"
for pr in s6-07d-deb4-1 s6-07d-deb4-2; do
  egal "E $pr (construction-go-4-pipeline.log)" "$(sed -n "s/^OK   E3 $pr : artefact égal au digest attendu (pod d'essai) : //p" "$R7/resultats/construction-go-4-pipeline.log")" "$ART"
done
egal "E rattrapage (declencheurs-go-4-reconstruire.log, lignes qui citent 17cc214b)" "$([ "$(grep -c "$ART" "$R7/resultats/declencheurs-go-4-reconstruire.log")" -ge 1 ] && echo oui || echo non)" oui
egal "E essai (deb-go-4-analyse.log, lignes qui citent 17cc214b)" "$([ "$(grep -c "$ART" "$R7/resultats/deb-go-4-analyse.log")" -ge 1 ] && echo oui || echo non)" oui

echo "## G  fonctions de même nom dans fermeture-go.sh (B8)"
extraire "$SRC8" "$B/b8" pr_json fin_pr attendu mesure etape_pipeline
d=""; s=""
for f in pr_json fin_pr attendu mesure etape_pipeline; do
  if cmp -s "$B/$f.sh" "$B/b8/$f.sh"; then s="$s $f"; else d="$d $f"; fi
done
egal "G1 textes différents de B8 (à isoler)" "${d# }" "pr_json etape_pipeline"
egal "G2 textes identiques à B8" "${s# }" "fin_pr attendu mesure"
find ~/.cache/supply-chain-poc/rejeu-go-amont/b10-banc -delete
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
