#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », étape B4 du protocole (rejeu-go-amont-protocole.md), à sec le 01/12/2026 : banc hors du vrai Zot
# et hors cluster de la republication de l'archive Go amont (entrees/builders/go@2dfbca42), logique de entree-go.sh (local et
# publier). Modèle : rejeu-go-amont-b5-banc.sh (Zot jetable sur loopback, fonction extraite par texte).
#   A  outils et environnement : oras, zot, SOURCE_DATE_EPOCH absente, TZ absente, archive de 10/telechargements (sha256, taille).
#   B  fonction pousser extraite par texte de entree-go.sh (entree-go.sh n'est pas sourcé : il écrit sous ~/.cache/…/07d) ;
#      constantes de entree-go.sh relues ligne exacte.
#   C  lecteurs de l'attendu dans git : builder-go.sh, pipeline-go.sh, builder-sbuild.signee.yaml, entree-go-publier.log.
#   L  étape local : deux layouts OCI, TZ absente.
#   H  étape publier : deux poussées dans le Zot jetable, TZ absente, tirage par digest.
#   P  TZ=Europe/Paris (celle du script frère) ; U  TZ=UTC.
# Ne lit rien sous ~/.cache/supply-chain-poc/07d (ni .asc ni clé : entree-go.sh publier ne les lit pas). Aucune clé, aucun compte.
# Non couvert : vrai Zot (TLS, authentification, compte poc-ecriture), tirage dans le cluster par la tâche du builder.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-b4-banc.sh
#         (journal : resultats/rejeu-go-amont-b4-banc.log, jamais réécrit ; dossier ~/.cache/supply-chain-poc/rejeu-go-amont/b4-banc)
set -uo pipefail
export LC_ALL=C
unset SOURCE_DATE_EPOCH
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-b4-banc.log
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/b4-banc
ADR=127.0.0.1:5079
REG=sc-stockage.poc.test:5000
ENTREE=$RACINE/poc/bricks/07d-deb-go126/entree-go.sh
SRC=$HOME/.cache/supply-chain-poc/10/telechargements
V=go1.26.11.linux-amd64.tar.gz
GO_SHA=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec
ATT=sha256:2dfbca42f64fea2f5bcb89f0b420e4bbdd53ef17b40d5345b74f449ea4756399
DEPOT=entrees/builders/go
TAG=go1.26.11
TYPE=application/vnd.supply-chain.go-archive.v1
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
! curl -fsS "http://$ADR/v2/" > /dev/null 2>&1 || { echo "adresse déjà prise : $ADR" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-b4-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"

echo "## A  outils et environnement"
egal "A1 oras" "$(oras version | awk '$1 == "Version:" {print $2}')" 1.3.6
egal "A2 zot" "$(zot --version 2>&1 | jq -r '.commit // empty' | head -n 1)" v2.1.22-0-g6bbc7e5
egal "A3 SOURCE_DATE_EPOCH" "${SOURCE_DATE_EPOCH-absente}" absente
egal "A4 TZ héritée de l'hôte" "${TZ-absente}" absente
egal "A5 archive : sha256 (GO_SHA de entree-go.sh)" "$(sha256sum < "$SRC/$V" | cut -c1-64)" "$GO_SHA"
egal "A6 archive : octets" "$(stat -c %s "$SRC/$V")" 66999944

echo "## B  fonction pousser extraite de entree-go.sh"
mkdir -p "$B/zot/data" "$B/auth"
echo '{}' > "$B/auth/config.json"
python3 -I - "$ENTREE" "$B/pousser.sh" <<'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\npousser() {') + 1; j = n.index('\n}\n', i) + 3
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:j])
PY
echo "entree-go.sh : sha256 $(sha256sum < "$ENTREE" | cut -c1-16)… ; fonction extraite : $(wc -l < "$B/pousser.sh") lignes"
egal "B1 pousser contenue telle quelle dans entree-go.sh" "$(python3 -I -c 'import sys; print(open(sys.argv[2]).read() in open(sys.argv[1]).read())' "$ENTREE" "$B/pousser.sh")" True
for c in "V=$V" "GO_SHA=$GO_SHA" "DEPOT=$DEPOT" "TAG=$TAG" "TYPE=$TYPE" "CREE=1970-01-01T00:00:00Z"; do
  egal "B2 constante de entree-go.sh, ligne exacte : ${c%%=*}" "$(grep -c -x -F "$c" "$ENTREE")" 1
done
egal "B3 pousser : ni TZ ni date" "$(grep -c -e 'TZ' -e 'date' "$B/pousser.sh")" 0

echo "## C  lecteurs de l'attendu dans git"
# shellcheck disable=SC2016  # motif littéral
egal "C1 builder-go.sh" "$(grep -c -F 'GO_ARCHIVE=$REG/'"$DEPOT@$ATT" "$RACINE/poc/bricks/07d-deb-go126/builder-go.sh")" 1
# shellcheck disable=SC2016  # motif littéral
egal "C2 pipeline-go.sh" "$(grep -c -F 'GO_ARCHIVE=$REG/'"$DEPOT@$ATT" "$RACINE/poc/bricks/07d-deb-go126/pipeline-go.sh")" 1
egal "C3 builder-sbuild.signee.yaml (271dbb2f)" "$(grep -c -F "$REG/$DEPOT@$ATT" "$RACINE/poc/bricks/07d-deb-go126/builder/builder-sbuild.signee.yaml")" 1
egal "C4 entree-go-publier.log" "$(grep -c -x -F "GO_ARCHIVE=$REG/$DEPOT@$ATT" "$RACINE/poc/bricks/07d-deb-go126/resultats/entree-go-publier.log")" 1

pousser_tz() { # fuseau(absente|valeur) cible [options…] : digest renvoyé par pousser (sous-shell : SRC, V, TYPE, CREE du banc)
  ( set -uo pipefail
    if [ "$1" = absente ]; then unset TZ; else export TZ=$1; fi
    shift
    # shellcheck disable=SC2034  # lues par pousser, chargée par la ligne suivante
    CREE=1970-01-01T00:00:00Z
    # shellcheck source=/dev/null  # fonction extraite à l'étape B
    . "$B/pousser.sh"
    pousser "$@" )
}

t0=$(date +%s)
echo "## L  étape local : deux layouts OCI, TZ absente"
d1=$(pousser_tz absente "$B/l1:$TAG" --oci-layout)
d2=$(pousser_tz absente "$B/l2:$TAG" --oci-layout)
egal "L1 layout 1" "$d1" "$ATT"
egal "L2 layout 2" "$d2" "$ATT"
m=$B/l1/blobs/sha256/${d1#sha256:}
egal "L3 une seule couche" "$(jq '.layers | length' "$m")" 1
egal "L4 digest de la couche = sha256 de l'archive" "$(jq -r '.layers[0].digest' "$m")" "sha256:$GO_SHA"
egal "L5 type de la couche" "$(jq -r '.layers[0].mediaType' "$m")" "$TYPE.tar+gzip"

jq --arg d "$B/zot/data" '.storage.rootDirectory = $d | .http.port = "5079" | .http.compat = ["docker2s2"]' \
  "$RACINE/poc/bricks/03-deps-closure/zot-config.json" > "$B/zot/config.json"
zot serve "$B/zot/config.json" > "$B/zot/zot.log" 2>&1 &
srv=$!
trap 'kill $srv 2> /dev/null; wait $srv 2> /dev/null || true' EXIT
for _ in $(seq 30); do curl -fsS "http://$ADR/v2/" > /dev/null 2>&1 && break; sleep 1; done
curl -fsS "http://$ADR/v2/" > /dev/null && echo "registre jetable : prêt (zot, http, $ADR, adresse $(jq -r .http.address "$B/zot/config.json"))"

echo "## H  étape publier : Zot jetable, TZ absente"
o=(--plain-http --registry-config "$B/auth/config.json")
egal "H1 première poussée" "$(pousser_tz absente "$ADR/$DEPOT:$TAG" "${o[@]}")" "$ATT"
egal "H2 deuxième poussée" "$(pousser_tz absente "$ADR/$DEPOT:$TAG" "${o[@]}")" "$ATT"
mkdir "$B/tire"
(cd "$B/tire" && oras pull "${o[@]}" --no-tty "$ADR/$DEPOT@$ATT" > /dev/null)
egal "H3 archive tirée par digest = originale" "$(sha256sum < "$B/tire/$V" | cut -c1-64)" "$GO_SHA"
echo "## P  TZ=Europe/Paris (script frère), tag paris"
egal "P1 poussée" "$(pousser_tz Europe/Paris "$ADR/$DEPOT:paris" "${o[@]}")" "$ATT"
echo "## U  TZ=UTC, tag utc"
egal "U1 poussée" "$(pousser_tz UTC "$ADR/$DEPOT:utc" "${o[@]}")" "$ATT"
echo "durée : $(($(date +%s) - t0)) s ; place du registre jetable : $(du -sk "$B/zot/data" | cut -f1) Kio ; place du banc : $(du -sk "$B" | cut -f1) Kio"
echo "dépôts du registre jetable : $(curl -fsS "http://$ADR/v2/_catalog" | jq -r '.repositories | join(" ")')"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
