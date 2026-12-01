#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », étape B5 du protocole (rejeu-go-amont-protocole.md), à sec le 01/12/2026 : banc hors du vrai Zot
# et hors cluster de la republication sans signature des 8 fichiers signés versionnés de la fermeture de la 07d (5 tâches,
# 3 pipelines). Modèle : m5b-republication-banc.sh de la 05 (RE1 à RE7) et le Zot jetable de pipeline-go.sh (zj_demarrer).
#   A  outils et environnement : tkn, crane, zot, SOURCE_DATE_EPOCH absente, TZ de l'hôte, décalage de l'époque 0.
#   B  fonction bundle extraite par texte de commun.sh (commun.sh n'est pas sourcé : son REG_HOTE est le vrai Zot et son
#      compte celui d'écriture) ; DOCKER_CONFIG vide, aucune authentification, registre en http sur loopback.
#   C  par fichier : sha256 épinglé, annotation de signature, attendu présent dans sa source de git (taches.yml, ligne exacte ;
#      journal de poussée ou constante pour les pipelines), références par digest du contenu signé égales à la liste épinglée.
#   H  TZ absente (cas de rejeu.sh et de commun.sh) : digest = attendu, deuxième tag = attendu, date de création.
#   P  TZ=Europe/Paris explicite : digest = attendu.
#   U  TZ=UTC, témoin négatif : digest différent de l'attendu, date de création.
# Hors périmètre : sample-app-deb.signee.yaml (517161f1, 1.0.0-3). Aucune clé n'est lue : rien n'est signé.
# Non couvert : vrai Zot (TLS, authentification, compte poc-ecriture), Tekton, admission par Trusted Resources, Kyverno.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-b5-banc.sh
#         (journal : resultats/rejeu-go-amont-b5-banc.log, jamais réécrit ; dossier ~/.cache/supply-chain-poc/rejeu-go-amont/b5-banc)
set -uo pipefail
export LC_ALL=C
unset SOURCE_DATE_EPOCH
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-b5-banc.log
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/b5-banc
ADR=127.0.0.1:5079
REG=sc-stockage.poc.test:5000
COMMUN=$RACINE/poc/bricks/08-trust-plane/commun.sh
LISTE=$RACINE/poc/bricks/08-trust-plane/politique/porte/taches.yml
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
! curl -fsS "http://$ADR/v2/" > /dev/null 2>&1 || { echo "adresse déjà prise : $ADR" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
differe() { if [ "$2" != "$3" ]; then echo "OK   $1 : $2 (différent de $3)"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : différent)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-b5-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"

# fichier (relatif à poc/bricks) | dépôt | sha256 du fichier | digest attendu | source de l'attendu | références du contenu signé
FICHIERS="06-deb-sbuild/builder/prefetch-deb.signee.yaml|tekton/tasks/prefetch-deb|1cd6c3b789543f435fd39ab42e2d53469739c08dec2afbe3833731e1101d1811|sha256:4dac0609a5d1d980501f4f08cdeb0916912b4f3accd9cf56fea456a399e793a5|liste|amont/library/debian@7378260c
06-deb-sbuild/deb/preparer-deb.signee.yaml|tekton/tasks/preparer-deb|5d8afd769eb6736d9ffb5548e031ab545da610828b50f7f3bf2cc780788c8a2f|sha256:588617b8382513c3aa5b2d79de8f45324ab6cfdc2b6009664ab0a50e1123c492|liste|plateforme/outils-horodatage@c7bebae2,plateforme/outils-prefetch@68e0ae70
07d-deb-go126/builder/construire-builder.signee.yaml|tekton/tasks/construire-builder|069453d3b7e7f3bd15d34206603a6d0c2e1edca41c49313abcdaa7d97cf0426a|sha256:ee7e49ac874057de91de7dbf22615980a09747e22f945529a59c52b979f8c6ed|liste|amont/library/debian@7378260c
07d-deb-go126/builder/preparer-builder.signee.yaml|tekton/tasks/preparer-builder|8fc4c421bbb58e091c7a19081c43991577bcff37b506f1423c67bea67440b9ce|sha256:b4635986e675e01bb82ce5f5e4cf817febac797356b12eb97ecd2496998cf347|liste|plateforme/outils-horodatage@c7bebae2
07d-deb-go126/deb/construire-deb.signee.yaml|tekton/tasks/construire-deb|73ca03a568fc117febd7c46b035104c4a19119d51de5cc0af0d2ed85dbafe2c0|sha256:fc29f22135579b10b6f725118106dde69d0d10a0624d97784e60c68de49bfbcb|liste|builds/builders/sbuild-debian13@627a3614
07d-deb-go126/builder/builder-sbuild.signee.yaml|tekton/pipelines/builder-sbuild|afa2bf5e1a2469fa770b8c7dbf8624f689488edf3dedcfcae566fa5bfee31145|sha256:271dbb2fe442216829966bfe1ec15ec55723f0749be6d6fccaec381446d20bd8|07d-deb-go126/resultats/pipeline-go-bundle.log|entrees/builders/go@2dfbca42,tekton/tasks/construire-builder@ee7e49ac,tekton/tasks/prefetch-deb@4dac0609,tekton/tasks/preparer-builder@b4635986,tekton/tasks/publier-image@d21931f3
07d-deb-go126/fermetures/prefetch-deb-sample-app.signee.yaml|tekton/pipelines/prefetch-deb-sample-app|1e02bc0b44de1faad476bd8f1863291cb8e50c710027e21b573699da6f6a4b1f|sha256:83169ee012df81be880fbd82437f57362c5689b00cd515f2cbcf7fd0ae4580bd|07d-deb-go126/resultats/fermeture-go-bundle.log|tekton/tasks/prefetch-deb@4dac0609,tekton/tasks/publier-fermeture@7fa92ad3
07d-deb-go126/deb/sample-app-deb-4.signee.yaml|tekton/pipelines/sample-app-deb|c5680efe4bdf67cfb8644fc1e80a190c83fe105c429b4dceed1429d720046033|sha256:8ca3739a22dcf7d9f10f505cb872738b917e6a6ae7f99025e44b95712c7d34af|07d-deb-go126/construction-go-4.sh|builds/fermetures/sample-app-deb@e47f8719,builds/fermetures/sample-app-sources@50dc73f7,entrees/sample-app/packaging-deb@d4b7f14c,tekton/tasks/construire-deb@fc29f221,tekton/tasks/preparer-deb@588617b8,tekton/tasks/publier-image@d21931f3"

echo "## A  outils et environnement"
egal "A1 tkn (client)" "$(tkn version --component client)" 0.46.2
egal "A2 crane" "$(crane version)" 0.20.6
egal "A3 zot" "$(zot --version 2>&1 | jq -r '.commit // empty' | head -n 1)" v2.1.22-0-g6bbc7e5
egal "A4 SOURCE_DATE_EPOCH" "${SOURCE_DATE_EPOCH-absente}" absente
egal "A5 TZ héritée de l'hôte (celle de rejeu.sh)" "${TZ-absente}" absente
egal "A6 décalage de l'époque 0, TZ absente" "$(env -u TZ date -d @0 +%:z)" +01:00
egal "A7 décalage de l'époque 0, TZ=UTC" "$(TZ=UTC date -d @0 +%:z)" +00:00

echo "## B  fonction bundle extraite de commun.sh"
mkdir -p "$B/zot/data" "$B/t/auth/docker" "$B/p"
echo '{}' > "$B/t/auth/docker/config.json"
python3 -I - "$COMMUN" "$B/bundle.sh" <<'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\nbundle() {') + 1; j = n.index('\n}\n', i) + 3
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:j])
PY
echo "commun.sh : sha256 $(sha256sum < "$COMMUN" | cut -c1-16)… ; fonction extraite : $(wc -l < "$B/bundle.sh") lignes"
egal "B1 bundle contenue telle quelle dans commun.sh" "$(python3 -I -c 'import sys; print(open(sys.argv[2]).read() in open(sys.argv[1]).read())' "$COMMUN" "$B/bundle.sh")" True
# shellcheck disable=SC2016  # motifs littéraux cherchés dans la fonction extraite
egal "B2 bundle : tkn bundle push vers REG_HOTE" "$(grep -c -F 'tkn bundle push "$REG_HOTE/$2:${3:-essai}" -f "$1"' "$B/bundle.sh")" 1
# shellcheck disable=SC2016  # motif littéral
egal "B3 bundle : digest lu par crane" "$(grep -c -F 'crane digest "$REG_HOTE/$2:${3:-essai}"' "$B/bundle.sh")" 1
egal "B4 bundle : ni TZ ni --ctime" "$(grep -c -e '--ctime' -e 'TZ=' "$B/bundle.sh")" 0
egal "B5 config.json du banc" "$(cat "$B/t/auth/docker/config.json")" '{}'

jq --arg d "$B/zot/data" '.storage.rootDirectory = $d | .http.port = "5079" | .http.compat = ["docker2s2"]' \
  "$RACINE/poc/bricks/03-deps-closure/zot-config.json" > "$B/zot/config.json"
zot serve "$B/zot/config.json" > "$B/zot/zot.log" 2>&1 &
srv=$!
trap 'kill $srv 2> /dev/null; wait $srv 2> /dev/null || true' EXIT
for _ in $(seq 30); do curl -fsS "http://$ADR/v2/" > /dev/null 2>&1 && break; sleep 1; done
curl -fsS "http://$ADR/v2/" > /dev/null && echo "registre jetable : prêt (zot, http, $ADR, adresse $(jq -r .http.address "$B/zot/config.json"))"

pousser() { # fuseau(absente|valeur) fichier dépôt tag : digest renvoyé par bundle (sous-shell : T, P, REG_HOTE du banc seulement)
  ( set -uo pipefail
    if [ "$1" = absente ]; then unset TZ; else export TZ=$1; fi
    # shellcheck disable=SC2034  # lues par bundle, chargée par la ligne suivante
    T=$B/t P=$B/p REG_HOTE=$ADR
    # shellcheck source=/dev/null  # fonction extraite à l'étape B
    . "$B/bundle.sh"
    bundle "$2" "$3" "$4" )
}
cree() { crane config "$ADR/$1" 2> /dev/null | jq -r '.created // "absente"'; }
refs() { # fichier : références par digest du contenu signé, forme dépôt@8 premiers caractères, triées, séparées par des virgules
  grep -v 'tekton.dev/signature:' "$1" | grep -o "$REG/[a-z0-9._/-]*@sha256:[0-9a-f]\{64\}" | sort -u \
    | sed -e "s#^$REG/##" -e 's#@sha256:\(.\{8\}\).*#@\1#' | paste -s -d, -
}
listee() { # dépôt référence : « listée » si la référence exacte est sous ce dépôt dans taches.yml (m5b-republier.sh)
  awk -v d="oci://$REG/$1:" -v r="$2" '$1 == d {b = 1; next} b && /^  [^ ]/ {b = 0}
    b && $1 == "-" && $2 == "ref:" && $3 == r {t = 1} END {print (t ? "listée" : "absente")}' "$LISTE"
}

echo "## C  fichiers signés de git (8 ; hors périmètre : 07d-deb-go126/deb/sample-app-deb.signee.yaml, 517161f1)"
nr=0
while IFS='|' read -r f depot sha att src rf; do
  p=$RACINE/poc/bricks/$f
  echo "### $f"
  egal "C1 sha256 du fichier" "$(sha256sum < "$p" | cut -c1-64)" "$sha"
  egal "C2 annotation de signature présente" "$(yq '.metadata.annotations["tekton.dev/signature"] | length > 0' "$p")" true
  case $src in
    liste) egal "C3 $depot@${att:7:8} dans taches.yml (référence exacte)" "$(listee "$depot" "$att")" listée ;;
    *) egal "C3 $REG/$depot@$att écrit dans $src" "$(grep -c -F "$REG/$depot@$att" "$RACINE/poc/bricks/$src")" 1 ;;
  esac
  egal "C4 références par digest du contenu signé" "$(refs "$p")" "$rf"
  nr=$((nr + $(printf '%s\n' "$rf" | tr ',' '\n' | grep -c .)))
done <<< "$FICHIERS"
echo "références par digest, total des 8 fichiers : $nr"

t0=$(date +%s)
echo "## H  TZ absente (fuseau de l'hôte), tags rejeu puis banc2"
while IFS='|' read -r f depot sha att src rf; do
  d1=$(pousser absente "$RACINE/poc/bricks/$f" "$depot" rejeu)
  egal "H1 ${f##*/} ($depot:rejeu)" "$d1" "$att"
  egal "H2 ${f##*/} ($depot:banc2)" "$(pousser absente "$RACINE/poc/bricks/$f" "$depot" banc2)" "$att"
  egal "H3 ${f##*/} : date de création de la configuration" "$(cree "$depot@$d1")" 1970-01-01T01:00:00+01:00
done <<< "$FICHIERS"
echo "## P  TZ=Europe/Paris explicite, tag paris"
while IFS='|' read -r f depot sha att src rf; do
  egal "P1 ${f##*/} ($depot:paris)" "$(pousser Europe/Paris "$RACINE/poc/bricks/$f" "$depot" paris)" "$att"
done <<< "$FICHIERS"
echo "## U  TZ=UTC, témoin négatif, tag utc"
while IFS='|' read -r f depot sha att src rf; do
  d=$(pousser UTC "$RACINE/poc/bricks/$f" "$depot" utc)
  differe "U1 ${f##*/} ($depot:utc)" "$d" "$att"
  egal "U2 ${f##*/} : date de création de la configuration" "$(cree "$depot@$d")" 1970-01-01T00:00:00Z
done <<< "$FICHIERS"
echo "durée des poussées : $(($(date +%s) - t0)) s ; place du registre jetable : $(du -sk "$B/zot/data" | cut -f1) Kio"
echo "dépôts du registre jetable : $(crane catalog "$ADR" | sort | paste -s -d' ' -)"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
