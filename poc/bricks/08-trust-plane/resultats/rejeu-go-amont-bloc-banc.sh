#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », banc du script frère 07d-deb-go126/rejeu-bloc.sh (protocole rejeu-go-amont-protocole.md), à sec le
# 01/12/2026, sur l'hôte seul : ni cluster, ni Zot, ni VM. Les fonctions de chargement du script frère sont extraites par texte et
# jouées dans le dossier du banc ; leurs produits sont comparés à ceux des bancs tenus (B6, B7, B8, B10, B11, B12, B13, B14).
#   A  entrées : rejeu-bloc.sh égal à HEAD, shellcheck sans avis, scripts repris égaux à HEAD, témoins de la 07d (sha256).
#   R  charger_reseau : tâches et politiques attendues = sélection calculée sur les politiques de builds versionnées
#      (selecteurs.jq, sonde-reseau-j7 exclue) ; VerificationPolicy versionnée : les 8 dépôts couverts par taches-plateforme.
#   B  charger_builder : etape_pipeline sans E12 = variante du banc B7 ; PipelineRun rendu = témoin de la 07d (jq -S).
#   F  charger_fermeture : les deux PipelineRuns rendus = témoins de la 07d.
#   D  charger_deb : les deux PipelineRuns rendus = témoins de la 07d ; pipego_rempli chargée ; constantes égales aux attendus.
#   V  variantes : s4d3 = variante du banc B11 à la ligne h06 près ; s6a = variante du banc B12 aux lignes h06 et R près ;
#      porte-go-9 = variante du banc B14 aux lignes h, R et T près.
#   E  charger_vsa : plus aucun chemin sous 07d/e9 ; lignes du manifeste contenues telles quelles dans rejeu-go-4.sh.
#   G  étape entree réellement jouée, sous le TAG banc-bloc-<passage> (hôte seul : outils, archive Go, 8 fichiers signés vérifiés) ;
#      passage 3 : avec ACCORD, et témoin sans ACCORD (refus attendu).
#   O  passage 3 : ordre des références des fichiers signés (ordre_references) ; témoin : groupes de la version 7fc9db05 (la
#      pipeline de fermeture dans F_TACHES), une référence citée avant d'être produite.
#   K  passage 3 : commande de publication du packaging (publier_une) = celle de deb-go-4.sh publier, aux substitutions près.
#   L  passage 3 : partie locale de go (charger_go, go_local) jouée : deux layouts OCI = 2dfbca42.
# Non couvert : toutes les étapes qui touchent le cluster, Zot ou une VM (PipelineRuns, poussées, variantes jouées, VSA, porte).
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-bloc-banc.sh
# Passage 2 (01/12/2026) : PASSAGE=2 ; ligne de clé indentée de 8 espaces (bloc data: |), défaut du passage 1 (R2).
# Passage 3 (01/12/2026) : PASSAGE=3, après les corrections du script frère sur avis du conseiller (pipeline de fermeture à part,
# TYPE_PKG, ACCORD et ordre dans entree, manifeste de la VSA comparé avant le push) ; groupes O, K, L, E3 et G2 ajoutés.
# Passage 5 (01/12/2026, après l'écart V2/V3 du passage 4, cadrage de la 09) : DEB_FICHIER_SHA chargée (variante_s6a l'emploie
# depuis la correction 83af77b4, banc b12b) ; référence de V3 = variante du banc B12 plus les deux remplacements du deb de b12b.
#         (journal : resultats/rejeu-go-amont-bloc-banc[-<passage>].log, jamais réécrit ; dossier ~/.cache/supply-chain-poc/rejeu-go-amont/bloc-banc)
# shellcheck disable=SC1091,SC2013,SC2016,SC2034  # fichiers extraits à l'exécution ; noms de tâches sans espace ; motifs
# littéraux cherchés dans les textes extraits ; groupes lus par expansion indirecte (ordre_references)
set -uo pipefail
export LC_ALL=C
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-bloc-banc${PASSAGE:+-$PASSAGE}.log   # passage 1 sans numéro ; PASSAGE=2 ensuite (note du 01/12)
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/bloc-banc
FRERE=$RACINE/poc/bricks/07d-deb-go126/rejeu-bloc.sh
TAG_BANC=banc-bloc-${PASSAGE:-1}
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-bloc-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"
mkdir -p "$B/rb"
C07=$HOME/.cache/supply-chain-poc/07d   # témoins, lus par le banc seulement

echo "## A  entrées"
egal "A1 rejeu-bloc.sh : sha256" "$(sha256sum < "$FRERE" | cut -c1-64)" "$(git -C "$RACINE" show HEAD:poc/bricks/07d-deb-go126/rejeu-bloc.sh | sha256sum | cut -c1-64)"
egal "A2 shellcheck de rejeu-bloc.sh, code" "$(shellcheck -x "$FRERE" > /dev/null 2>&1; echo $?)" 0
r=$(sed -n '/^REPRIS="/,/"$/p' "$FRERE" | tr -d '"' | sed 's/^REPRIS=//' | tr ' ' '\n' | grep . | while read -r s; do git -C "$RACINE" status --porcelain -- "poc/bricks/$s"; done | wc -l)
egal "A3 scripts repris (REPRIS) modifiés hors commit" "$r" 0
egal "A4 témoins de la 07d (sha256, 5 fichiers)" "$(sha256sum "$C07/pipeline-go/pr-s5-07d-builder-1.json" "$C07/fermeture-go/pr-s6-07d-fermeture-1.json" \
  "$C07/fermeture-go/pr-s6-07d-fermeture-2.json" "$C07/construction-go-4/pr-s6-07d-deb4-1.json" "$C07/construction-go-4/pr-s6-07d-deb4-2.json" | cut -c1-16 | paste -sd' ' -)" \
  "5b509ad80388f748 b6b085acd858c0fc 5e83d7098d892281 c6d060dec3d68a6f 13572cb5848b0cbb"

echo "## chargement des fonctions du script frère (extraites par texte, sans sa boucle d'appel)"
python3 -I - "$FRERE" "$B/frere.sh" <<'PY'
import re, sys
n = open(sys.argv[1], encoding='utf-8').read()
out = ''
for f in ('echec', 'attendu', 'extraire', 'constantes', 'remplacer_texte', 'charger_reseau', 'charger_builder', 'charger_fermeture',
          'charger_deb', 'variante_s4d3', 'variante_s6a', 'variante_porte', 'charger_vsa', 'refs_signees', 'ordre_references',
          'charger_go', 'go_local'):
    i = n.index('\n' + f + '() ') + 1
    l = n[i:n.index('\n', i)]
    j = (n.index('\n', i) + 1) if re.search(r';\s*}\s*(#.*)?$', l) else n.index('\n}\n', i) + 3
    out += n[i:j]
open(sys.argv[2], 'w', encoding='utf-8').write(out)
PY
REG=sc-stockage.poc.test:5000
affectations() { # script NOM… : affectations « NOM=… », sur plusieurs lignes si la valeur entre guillemets en compte plusieurs
  python3 -I - "$@" <<'PY2'
import re, sys
n = open(sys.argv[1], encoding='utf-8').read()
for c in sys.argv[2:]:
    m = re.search(r'^' + c + r'=("[^"]*"|[^\n]*)', n, re.M)
    print(m.group(0))
PY2
}
affectations "$FRERE" PIPE_BUILDER PIPE_FERMETURE FERMETURE_ATTENDUE PIPE_DEB DEB_ATTENDU GO_SHA GO_ARCHIVE PACKAGING_ATTENDU F_TACHES \
  F_PIPE_FERMETURE F_PIPE_BUILDER F_TACHE_DEB F_PIPE_DEB PLATEFORME_AVANT TYPE_PKG DEB_FICHIER_SHA > "$B/constantes.sh"   # passage 5 : DEB_FICHIER_SHA
h=$RACINE/poc/bricks/07d-deb-go126; h06=$RACINE/poc/bricks/06-deb-sbuild; b=$RACINE/poc/bricks; TD=$B/td; RB=$B/rb
export h h06 b TD RB REG

. "$B/constantes.sh"; . "$B/frere.sh"
echo "fonctions chargées : $(grep -c '^[a-z_]*() ' "$B/frere.sh")"

echo "## R  réseau : attendus de charger_reseau contre les politiques versionnées"
( charger_reseau ) > "$B/r.out" 2>&1; egal "R0 charger_reseau, code" "$?" 0
sed -n 's/^  for t in \(preparer-builder:.*\); do$/\1/p' "$TD/reseau/fonctions.sh" | tr ' ' '\n' | tr -d '"' | sort > "$B/r-attendus"
for f in 08c-durcissement/politiques/cilium-sortie/builds-sans-internet.yaml 08c-durcissement/politiques/cilium-sortie/prefetch-deb-sortie.yaml \
         08-trust-plane/politique/prefetch-sortie.yaml 08-trust-plane/politique/construction-sans-sortie.yaml 06-deb-sbuild/builder/builder-sans-sortie.yaml \
         06-deb-sbuild/deb/construction-deb-sans-sortie.yaml 05-rpm-mock/politiques/construction-racine-rpm-sans-sortie.yaml \
         05-rpm-mock/politiques/construction-rpm-sans-sortie.yaml 05-rpm-mock/politiques/prefetch-racine-rpm-sortie.yaml 05-rpm-mock/politiques/prefetch-rpm-sortie.yaml; do
  yq -o json '.' "$b/$f"
done | jq -s '{items: .}' > "$B/politiques.json"
for t in $(cut -d: -f1 "$B/r-attendus"); do
  printf '%s:%s:%s\n' "$t" \
    "$(jq -r -L "$b/08-trust-plane" --arg n "$t" 'include "selecteurs"; [.items[] | select(.kind == "CiliumNetworkPolicy") | select(selectionne({"tekton.dev/task": $n})) | .metadata.name] | sort | join(",")' "$B/politiques.json")" \
    "$(jq -r -L "$b/08-trust-plane" --arg n "$t" 'include "selecteurs"; [.items[] | select(.kind == "NetworkPolicy") | select(selectionne({"tekton.dev/task": $n})) | .metadata.name] | sort | join(",")' "$B/politiques.json")"
done | sort > "$B/r-calcules"
diff "$B/r-attendus" "$B/r-calcules" | sed 's/^/  /'
egal "R1 tâches:CNP:NP de charger_reseau = sélection calculée ($(wc -l < "$B/r-attendus") tâches)" "$(cmp -s "$B/r-attendus" "$B/r-calcules" && echo égal || echo différent)" égal
sed 's/^@CLE@$/        cle/' "$b/08-trust-plane/politique/verification-policy.yaml" | yq -o json '.' | jq -s '{items: .}' > "$B/vp.json"
v=$(sed -n 's/^  for t in \(tekton\/pipelines\/builder-sbuild .*\); do$/\1/p' "$TD/reseau/fonctions.sh" | tr ' ' '\n' | while read -r t; do
  jq -r --arg u "$REG/$t" '[.items[] | select(any(.spec.resources[]; .pattern as $p | $u | test("^" + $p + "$"))) | .metadata.name + "/" + (.spec.mode // "enforce")] | join(",")' "$B/vp.json"
done | sort | uniq -c | sed 's/^ *//')
egal "R2 dépôts de charger_reseau couverts par la VerificationPolicy versionnée" "$v" "8 taches-plateforme/enforce"

echo "## B  builder (B7)"
( charger_builder ) > "$B/b.out" 2>&1; egal "B0 charger_builder, code" "$?" 0
python3 -I - "$h/pipeline-go.sh" "$B/b7-etape.sh" <<'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\netape_pipeline() ') + 1; j = n.index('\n}\n', i) + 3
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:j])
PY
awk '/mesure "E12 / {s = 2} s > 0 {s--; next} {print}' "$B/b7-etape.sh" > "$B/b7-variante.sh"
egal "B1 etape_pipeline chargée = variante sans E12 du banc B7" \
  "$(python3 -I -c 'import sys; print(open(sys.argv[2]).read() in open(sys.argv[1]).read())' "$TD/builder/fonctions.sh" "$B/b7-variante.sh")" True
( T=$TD/builder; . "$T/constantes.sh"; . "$T/fonctions.sh"; pr_json "$PR" )
egal "B2 PipelineRun rendu = témoin de la 07d (jq -S)" "$(cmp -s <(jq -S . "$TD/builder/pr-s5-07d-builder-1.json") <(jq -S . "$C07/pipeline-go/pr-s5-07d-builder-1.json") && echo égal || echo différent)" égal

echo "## F  fermeture (B8)"
( charger_fermeture ) > "$B/f.out" 2>&1; egal "F0 charger_fermeture, code" "$?" 0
( T=$TD/fermeture; . "$T/constantes.sh"; . "$T/fonctions.sh"; for p in $PRS; do pr_json "$p"; done )
egal "F1 deux PipelineRuns rendus = témoins de la 07d (jq -S)" "$(for i in 1 2; do cmp -s <(jq -S . "$TD/fermeture/pr-s6-07d-fermeture-$i.json") <(jq -S . "$C07/fermeture-go/pr-s6-07d-fermeture-$i.json") && echo égal || echo différent; done | paste -sd' ' -)" "égal égal"

echo "## D  deb (B10)"
( charger_deb ) > "$B/d.out" 2>&1; egal "D0 charger_deb, code" "$?" 0
( T=$TD/deb; . "$T/constantes.sh"; . "$T/fonctions.sh"; for p in $PRS; do pr_json "$p"; done
  echo "$PIPEGO $DIGEST_ATTENDU $(declare -F pipego_rempli > /dev/null && echo pipego_rempli)" > "$B/d-constantes" )
egal "D1 deux PipelineRuns rendus = témoins de la 07d (jq -S)" "$(for i in 1 2; do cmp -s <(jq -S . "$TD/deb/pr-s6-07d-deb4-$i.json") <(jq -S . "$C07/construction-go-4/pr-s6-07d-deb4-$i.json") && echo égal || echo différent; done | paste -sd' ' -)" "égal égal"
egal "D2 PIPEGO, DIGEST_ATTENDU, pipego_rempli chargée" "$(cat "$B/d-constantes")" "$PIPE_DEB $DEB_ATTENDU pipego_rempli"

echo "## V  variantes (B11, B12, B14) contre celles des bancs"
( variante_s4d3 ) > "$B/v.out" 2>&1; egal "V0 variante_s4d3, code" "$?" 0
python3 -I - "$h06/s4d3.sh" "$B/b11.sh" "$PIPE_DEB" "$DEB_ATTENDU" <<'PY'
import sys
s = open(sys.argv[1], encoding='utf-8').read()
s = s.replace('PIPE_DEB=$(cat "$W/s4d-06/pipeline.ref" 2>/dev/null || true)\n', 'PIPE_DEB=' + sys.argv[3] + '   # rejeu go-amont, B11 : pipeline 1.0.0-4 (construction-go-4-bundle_pipeline.log)\n')
s = s.replace('DEB_DIGEST=sha256:60f25f5c3fb58b7c4be625c4e20222aeef35b1490f18af4f58cadc1e27f8279e ', 'DEB_DIGEST=' + sys.argv[4] + ' ')
s = s.replace('s4d-deb-1', 's6-07d-deb4-1')
open(sys.argv[2], 'w', encoding='utf-8').write(s)
PY
egal "V1 s4d3 : diff avec la variante du banc B11 (retirées, ajoutées ; ligne h06)" "$(diff "$B/b11.sh" "$TD/variantes/s4d3.sh" | grep -c '^<') $(diff "$B/b11.sh" "$TD/variantes/s4d3.sh" | grep -c '^>') $(diff "$B/b11.sh" "$TD/variantes/s4d3.sh" | grep '^>' | grep -c '^> h06=')" "1 1 1"
( variante_s6a ) >> "$B/v.out" 2>&1; egal "V2 variante_s6a, code" "$?" 0
# passage 5 : remplacements de b12b (rejeu-go-amont-b12b-banc.sh, B3 et B4 : nom et sha256 du fichier deb 1.0.0-4)
sed -e "s/60f25f5c3fb58b7c4be625c4e20222aeef35b1490f18af4f58cadc1e27f8279e/${DEB_ATTENDU#sha256:}/" -e 's/sample-app_1\.0\.0-2_amd64\.deb/sample-app_1.0.0-4_amd64.deb/g' \
  -e "s/f66bbeb2aba31e5220b332ff3941697dce7660259aa182047a58e77f4f51892b/$DEB_FICHIER_SHA/" "$h06/s6a.sh" > "$B/b12.sh"
egal "V3 s6a : diff avec la variante du banc B12 (retirées, ajoutées ; lignes h06 et R)" "$(diff "$B/b12.sh" "$TD/variantes/s6a.sh" | grep -c '^<') $(diff "$B/b12.sh" "$TD/variantes/s6a.sh" | grep -c '^>') $(diff "$B/b12.sh" "$TD/variantes/s6a.sh" | grep -c -e '^> h06=' -e '^> R=')" "2 2 2"
( variante_porte ) >> "$B/v.out" 2>&1; egal "V4 variante_porte, code" "$?" 0
awk '/^DEB06=/ {next} /echo "## deb en service \$DEB06/ {s = 1} s && /^  echo "écarts : / {s = 0} s {next} {print}' "$h/porte-go-9.sh" > "$B/b14.sh"
egal "V5 porte : diff avec la variante du banc B14 (retirées, ajoutées ; lignes h, R et T)" "$(diff "$B/b14.sh" "$TD/variantes/porte-go-9.sh" | grep -c '^<') $(diff "$B/b14.sh" "$TD/variantes/porte-go-9.sh" | grep -c '^>') $(diff "$B/b14.sh" "$TD/variantes/porte-go-9.sh" | grep -c -e '^> h=' -e '^> R=' -e '^> T=')" "3 3 3"
grep -h '^OK \|^KO ' "$B/v.out" | sed 's/^/  /'

echo "## E  VSA (B13)"
( charger_vsa ) > "$B/e.out" 2>&1; egal "E0 charger_vsa, code" "$?" 0
egal "E1 chemins sous 07d/e9 restants" "$(grep -c 'supply-chain-poc/07d/e9' "$TD/e9/fonctions.sh")" 0
egal "E3 refus avant le push si le manifeste diffère de celui de git (passage 3)" "$(grep -c 'REFUS : manifeste reconstruit différent' "$TD/e9/fonctions.sh")" 1
egal "E2 copie du manifeste sous \$T, lignes printf du manifeste contenues dans rejeu-go-4.sh" \
  "$(grep -c '"$T/e9-vsa-manifeste.json"' "$TD/e9/fonctions.sh") $(grep -F 'printf '"'"'{"schemaVersion":2' "$TD/e9/fonctions.sh" | while IFS= read -r l; do grep -c -x -F "$l" "$h/rejeu-go-4.sh"; done)" "1 1"

echo "## O  ordre des références (passage 3)"
( ordre_references ) > "$B/o.out" 2>&1; rc=$?; sed 's/^/  /' "$B/o.out"
egal "O1 ordre_references, code" "$rc" 0
git -C "$RACINE" show 7fc9db05:poc/bricks/07d-deb-go126/rejeu-bloc.sh > "$B/frere-7fc9db05.sh"
( F_TACHES=$(python3 -I -c 'import re, sys; print(re.search(r"^F_TACHES=\"([^\"]*)\"", open(sys.argv[1]).read(), re.M).group(1))' "$B/frere-7fc9db05.sh")
  F_PIPE_FERMETURE=$(grep '^07d-deb-go126/fermetures/' <<< "$F_TACHES")
  ordre_references ) > "$B/o2.out" 2>&1; rc=$?; sed 's/^/  /' "$B/o2.out"
egal "O2 témoin (groupes de 7fc9db05) : code ; références citées avant d'être produites" "$rc $(sed -n "s/^KO   références citées avant d'être produites : \([0-9]*\) .*/\1/p" "$B/o2.out")" "1 1"
echo "## K  commande de publication du packaging (passage 3)"
python3 -I - "$h/deb-go-4.sh" "$FRERE" <<'PY3' > "$B/k.out"
import sys
def bloc(t):
    i = t.index('\n  publier_une() {') + 1; j = t.index('\n  }\n', i) + 5
    return t[i:j]
a = bloc(open(sys.argv[1], encoding='utf-8').read())
for x, y in (('"$PKGV"', '"$repo/poc/packaging"'), ('$TYPE.file', '$TYPE_PKG.file'), ('--artifact-type "$TYPE"', '--artifact-type "$TYPE_PKG"'),
             ('packaging-deb:$TAG4"', 'packaging-deb:07d-4"')):
    a = a.replace(x, y)
print('égal' if a == bloc(open(sys.argv[2], encoding='utf-8').read()) else 'différent')
PY3
egal "K1 publier_une du script frère = celle de deb-go-4.sh (PKGV, TYPE, TAG4 substitués)" "$(cat "$B/k.out")" égal
echo "## L  partie locale de go (passage 3)"
( charger_go; . "$TD/go/constantes.sh"; . "$TD/go/fonctions.sh"; go_local ) > "$B/l.out" 2>&1; rc=$?; sed 's/^/  /' "$B/l.out"
egal "L1 go_local, code ; lignes OK" "$rc $(grep -c '^OK ' "$B/l.out")" "0 2"
echo "## G  étape entree, jouée réellement sous le TAG $TAG_BANC"
( cd "$RACINE" && TAG=$TAG_BANC ACCORD='banc du script frère, hôte seul (pas un accord du propriétaire)' "$FRERE" entree ) > "$B/g.out" 2>&1; rc=$?
grep -E '^OK |^KO ' "$B/g.out" | sed 's/^/  /'
egal "G1 entree, code ; lignes KO" "$rc $(grep -c '^KO ' "$B/g.out")" "0 0"
( cd "$RACINE" && env -u ACCORD TAG="$TAG_BANC-temoin" "$FRERE" entree ) > "$B/g2.out" 2>&1; rc=$?
egal "G2 témoin sans ACCORD : code ; dernière ligne KO" "$rc $(grep '^KO ' "$B/g2.out" | tail -n 1 | cut -c1-30)" "1 KO   accord nommé absent (ACCO"
find ~/.cache/supply-chain-poc/rejeu-go-amont/bloc-banc -delete
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
