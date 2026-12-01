#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », étape B13 du protocole (rejeu-go-amont-protocole.md), à sec le 01/12/2026 : banc sur l'hôte seul
# (ni cluster, ni Zot, aucune clé, aucun mot de passe) de la re-poussée de la VSA 5bca79d7 par la logique de
# rejeu-go-4.sh pousser_vsa (07d, étape 9), avec le bundle archivé dans git.
#   A  entrées : rejeu-go-4.sh égal à HEAD ; bundle, énoncé et manifeste archivés ; manifeste archivé = 5bca79d7.
#   M  manifeste reconstruit par les trois lignes printf de etape_pousser_vsa (extraites telles quelles), avec le bundle de git et
#      le descripteur du sujet (deb 17cc214b, 400 octets) : égal octet pour octet au manifeste archivé, donc 5bca79d7.
#   J  appel tel quel impossible : journal e9-pousser_vsa.log déjà présent (refusé) ; chemins littéraux sous 07d/e9.
# Non couvert : le push lui-même (compte poc-replay, vrai Zot), lire_vsa, la validité de la VSA pour la porte (B14).
# Usage (racine du dépôt) : bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-b13-banc.sh
#         (journal : resultats/rejeu-go-amont-b13-banc.log, jamais réécrit ; dossier ~/.cache/supply-chain-poc/rejeu-go-amont/b13-banc)
set -uo pipefail
export LC_ALL=C
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-b13-banc.log
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/b13-banc
SRC=$RACINE/poc/bricks/07d-deb-go126/rejeu-go-4.sh
R7=$RACINE/poc/bricks/07d-deb-go126/resultats
VSA=sha256:5bca79d71aeda433773d5d639fe4f9ed510e4b5ed25151c393175eb048de8a75
DEB4=sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-b13-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"
mkdir -p "$B"

echo "## A  entrées"
egal "A1 rejeu-go-4.sh : sha256" "$(sha256sum < "$SRC" | cut -c1-64)" "$(git -C "$RACINE" show HEAD:poc/bricks/07d-deb-go126/rejeu-go-4.sh | sha256sum | cut -c1-64)"
egal "A2 bundle, énoncé et manifeste archivés sans modification hors commit" "$(git -C "$RACINE" status --porcelain -- "$R7/e9-vsa.bundle.json" "$R7/e9-vsa-enonce.json" "$R7/e9-vsa-manifeste.json" | wc -l)" 0
egal "A3 manifeste archivé : sha256" "sha256:$(sha256sum < "$R7/e9-vsa-manifeste.json" | cut -c1-64)" "$VSA"
echo "bundle : sha256 $(sha256sum < "$R7/e9-vsa.bundle.json" | cut -c1-16)…, $(wc -c < "$R7/e9-vsa.bundle.json") octets"

echo "## M  manifeste reconstruit par les lignes de etape_pousser_vsa"
python3 -I - "$SRC" "$B/manifeste.sh" <<'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\n  printf \'{"schemaVersion":2') + 1
j = n.index('> "$x/manifeste.json"\n', i) + len('> "$x/manifeste.json"\n')
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:j])
PY
egal "M1 lignes printf extraites, contenues telles quelles ($(wc -l < "$B/manifeste.sh") lignes)" \
  "$(python3 -I -c 'import sys; print(open(sys.argv[2]).read() in open(sys.argv[1]).read())' "$SRC" "$B/manifeste.sh")" True
s=$(python3 -I -c 'import json, sys
m = json.load(open(sys.argv[1]))["subject"]
print(json.dumps({"mediaType": m["mediaType"], "digest": m["digest"], "size": m["size"]}))' "$R7/e9-vsa-manifeste.json")
echo "descripteur du sujet (forme de etape_pousser_vsa) : $s"
egal "M2 sujet du manifeste archivé" "$(python3 -I -c 'import json, sys; print(json.loads(sys.argv[1])["digest"])' "$s")" "$DEB4"
( # shellcheck disable=SC2034  # lues par les lignes extraites, chargées plus bas
  x=$B R=$R7 TYPE_BUNDLE=application/vnd.dev.sigstore.bundle.v0.3+json TYPE_VSA=https://slsa.dev/verification_summary/v1
  printf '{}' > "$x/config.json"
  # shellcheck source=/dev/null  # lignes extraites à l'étape M
  . "$B/manifeste.sh" )
egal "M3 manifeste reconstruit = manifeste archivé (octets)" "$(cmp -s "$B/manifeste.json" "$R7/e9-vsa-manifeste.json" && echo identiques || echo différents)" identiques
egal "M4 digest du manifeste reconstruit" "sha256:$(sha256sum < "$B/manifeste.json" | cut -c1-64)" "$VSA"

echo "## J  appel tel quel"
egal "J1 journal e9-pousser_vsa.log déjà présent (rejeu-go-4.sh refuse)" "$([ -e "$R7/e9-pousser_vsa.log" ] && echo présent || echo absent)" présent
# shellcheck disable=SC2088  # tilde cherché comme texte dans le script
egal "J2 chemins littéraux sous ~/.cache/supply-chain-poc/07d/e9 dans etape_pousser_vsa et etape_lire_vsa" \
  "$(sed -n '/^etape_pousser_vsa() /,/^}/p;/^etape_lire_vsa() /,/^}/p' "$SRC" | grep -c '~/.cache/supply-chain-poc/07d/e9' | awk '{print ($1 > 0) ? "présents" : "absents"}')" présents
find ~/.cache/supply-chain-poc/rejeu-go-amont/b13-banc -delete
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
