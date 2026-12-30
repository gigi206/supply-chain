#!/usr/bin/env bash
# Passage à Go 1.26.12, étape I4 : signature de construire-image, de publier-essai et de la pipeline sample-app. Hôte seul : rien
# n'est écrit dans Zot, le cluster ou la principale. SUR ACCORD NOMMÉ (ACCORD='<réponse>', recopiée au journal). tkn lit la clé des
# tâches, jamais affichée. Rendus recopiés de construction.sh et politique.sh, gabarits lus dans la principale par git show.
# Digests des bundles calculés dans un Zot jetable (méthode de 07c/signer-publier-essai.sh). Sortie écrite seulement sans écart.
# Répétition (REPETITION=1) : CLE_REP et PUB_REP, clé jetable.
# Usage (racine du dépôt) : ACCORD='…' bash <ce fichier> <dossier de sortie neuf> <journal>
set -uo pipefail
export LC_ALL=C
SORTIE=${1:?dossier de sortie} J=${2:?journal}; : "${ACCORD:?accord du propriétaire requis (signature des tâches)}"
h=$(cd "$(dirname "$0")" && pwd); racine=$(git -C "$h" rev-parse --show-toplevel); PR=/home/gigi/Documents/git/github/gigi206/supply-chain REF=claude/focused-fermi-ul5y20
O=$HOME/.cache/supply-chain-poc/08 PUB=$HOME/.cache/supply-chain-poc/08/pki/taches.pub; CLE=$O/secrets/taches.key PUBN=$PUB
if [ "${REPETITION:-}" = 1 ]; then CLE=${CLE_REP:?} PUBN=${PUB_REP:?}; case $CLE in "$O"/*) echo "répétition : clé jetable seulement"; exit 1 ;; esac; fi
for x in "$SORTIE" "$J"; do test ! -e "$x" || { echo "existe déjà : $x"; exit 1; }; done
test -s "$CLE" || { echo "clé absente"; exit 1; }
W=$(mktemp -d -p "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12" signer.XXXXXX)
TKN=$(mise -C "$PR" which tkn) CR=$(mise -C "$PR" which crane) ZO=$(mise -C "$PR" which zot) R=127.0.0.1:5079
pid=; fin() { [ -z "$pid" ] || kill "$pid" 2>/dev/null; rm -r -f --one-file-system -- "${W:?}"; }; trap fin EXIT
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
C=$(git rev-parse --verify "$REF^{commit}") B=poc/bricks/08-trust-plane
lire() { git -C "$racine" show "$C:$1"; }
genre() { [ "$1" = sample-app ] && echo pipeline || echo task; }
depot() { [ "$1" = sample-app ] && echo tekton/pipelines/sample-app || echo "tekton/tasks/$1"; }
verifie() { "$TKN" "$(genre "$1")" verify "$2" -K "$3" > "$W/verif" 2>&1 < /dev/null && echo acceptée || echo refusée; }
sans() { grep -v 'tekton.dev/signature:' "$1"; }
VB=8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7 VI=f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7
pred() { awk -F'\t' -v k="$1" '$1 == k {print $2}' "$h/predits.tsv"; }
NB=$(pred image_de_build) NI=$(pred image)
declare -A VIEUX=([construire-image]=4dcbc4b7468137d894bb40085b32b9cc816a37bfece3204ed06466ee4741eb6b [publier-essai]=17b50c7c8bfa6c617f21946e75839db2acd0a0d159565e9ab45aed01301881af
  [sample-app]=2f0961fecca9324345bda393e3f46e39ebd931869a4116f722f7b0c8cd8cf64f) LIGNES=([construire-image]=2 [publier-essai]=1 [sample-app]=2)
{
echo "# signature des tâches Go 1.26.12, $(date -u +%FT%TZ), $(git -C "$racine" rev-parse --short=8 HEAD), principale ${C:0:8}, tkn $("$TKN" version --component client)${REPETITION:+, RÉPÉTITION}"
echo "accord du propriétaire (verbatim) : « $ACCORD »"
lire $B/politique/taches/construire-image.yaml > "$W/g-construire"; lire $B/politique/taches/publier-essai.yaml > "$W/g-essai"; lire $B/politique/taches/sample-app.yaml > "$W/g-pipeline"
lire poc/bricks/04-hermetic-repro/Dockerfile > "$W/Dockerfile"; lire $B/construction.sh > "$W/construction"
REG=$(lire $B/commun.sh | sed -n 's/^REG=\([^ ]*\).*/\1/p'); BK=$REG$(sed -n 's/^BUILDKIT=\$REG\(\/[^ ]*\).*/\1/p' "$W/construction")
WD=$REG/$(sed -n 's/^DEPOT_WEB_DIST=\([^ ]*\).*/\1/p' "$W/construction")@$(sed -n 's/^WEB_DIST_DIGEST=\([^ ]*\).*/\1/p' "$W/construction")
BB=$(lire $B/resultats/tekton-images.tsv | awk -F'\t' '$1 == "docker.io/rancher/mirrored-library-busybox:1.37.0" {print $4}')
lire $B/politique/porte/taches.yml > "$W/liste"
refs_liste() { awk -v d="  oci://$REG/tekton/tasks/$1:" '$0 == d {b = 1; next} b && /^  [^ ]/ {b = 0} b && $2 == "ref:" {print $3}' "$W/liste"; }
# référence en service : celle que cite la pipeline en service (signature contrôlée plus bas), exigée dans la liste revue. La liste peut en porter
# plusieurs sous une clé (caddy, 30/12/2026) : la version qui a signé le 30/12 en supposait une seule.
seule() { local r; r=$(grep -oE "tekton/tasks/$1@sha256:[0-9a-f]{64}" "$O/travail/construction/sample-app-signee.yaml" | cut -d@ -f2 | sort -u); [ "$(refs_liste "$1" | grep -cx -- "$r")" = 1 ] && echo "$r" || echo "sha256:absente"; }
rendre() { # objet image-de-build image bundle-de-construire
  local s; case $1 in
  construire-image) s=$(sha256sum < "$W/Dockerfile" | cut -c1-64)
    awk -v f="$W/Dockerfile" '$1 == "@DOCKERFILE@" && NF == 1 { match($0, /^ */); i = substr($0, 1, RLENGTH); while ((getline l < f) > 0) print (l == "" ? "" : i l); next } { print }' "$W/g-construire" \
      | sed -e "s#@BUILDKIT@#$BK#g" -e "s#@BUILDER_DIGEST@#sha256:$2#g" -e "s#@DOCKERFILE_SHA@#$s#g" ;;
  publier-essai) sed -e "s#@IMAGE@#$REG/builds/essai-webhook#" -e "s#@DIGEST@#sha256:$3#" -e "s#@BUSYBOX@#$BB#" "$W/g-essai" ;;
  sample-app) sed -e "s#@PREPARER@#$REG/tekton/tasks/preparer-entrees@$(seule preparer-entrees)#" -e "s#@CONSTRUIRE@#$REG/tekton/tasks/construire-image@sha256:$4#" \
      -e "s#@PUBLIER@#$REG/tekton/tasks/publier-image@$(seule publier-image)#" -e "s#@WEB_DIST@#$WD#" -e "s#@BUILDER@#$REG/plateforme/builder-go-voie-d@sha256:$2#" \
      -e "s#@FERMETURE@#$REG/builds/fermetures/sample-app@sha256:74c265e703fb1ab823b64ac7d62c31c73b5e426895a15d54c57670bdfbffbcdd#" -e "s#@IMAGE@#$REG/builds/sample-app#" "$W/g-pipeline" ;;
  esac; }
signer() { "$TKN" "$(genre "$1")" sign "$2" -K "$3" -f "$4" > "$W/sign" 2>&1 < /dev/null && test -s "$4" && echo oui || { tail -1 "$W/sign" >&2; echo non; }; }
mkdir -p "$W/zot" "$W/doc"; export DOCKER_CONFIG=$W/doc
lire poc/bricks/03-deps-closure/zot-config.json | jq --arg d "$W/zot" '.storage.rootDirectory = $d | .http.port = "5079" | .http.compat = ["docker2s2"]' > "$W/zot.json"
"$ZO" serve "$W/zot.json" > "$W/zot.log" 2>&1 & pid=$!
for _ in $(seq 1 30); do curl -fsS "http://$R/v2/" >/dev/null 2>&1 && break; sleep 1; done
bundle() { "$TKN" bundle push "$R/$(depot "$1"):$3" -f "$2" > "$W/tkn" 2>&1 < /dev/null || tail -2 "$W/tkn" >&2; "$CR" digest --insecure "$R/$(depot "$1"):$3" 2>/dev/null || echo absente; }
echo "## témoins Go 1.26.11"
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/jetable.key" 2>/dev/null
lire $B/politique/taches/construire-image.signee.yaml > "$W/service-construire-image.yaml"; lire $B/politique/taches/publier-essai.signee.yaml > "$W/service-publier-essai.yaml"
cp "$O/travail/construction/sample-app-signee.yaml" "$W/service-sample-app.yaml"
for o in construire-image publier-essai sample-app; do
  rendre $o $VB $VI "${VIEUX[construire-image]}" > "$W/vieux-$o.yaml"; signer $o "$W/vieux-$o.yaml" "$W/jetable.key" "$W/vieux-$o-signee.yaml" > /dev/null
  attendu "$o : rendu = objet en service, signature exceptée" "$(cmp -s <(sans "$W/vieux-$o-signee.yaml") <(sans "$W/service-$o.yaml") && echo oui || echo non)" oui
  attendu "$o : signature en service, clé publique des tâches" "$(verifie $o "$W/service-$o.yaml" "$PUB")" acceptée
  attendu "$o : bundle en service" "$(bundle $o "$W/service-$o.yaml" temoin)" "sha256:${VIEUX[$o]}"
done
echo "## Go 1.26.12"
nc=
for o in construire-image publier-essai sample-app; do
  [ "$KO" = 0 ] || { echo "ARRÊT avant de signer $o : écart"; break; }
  rendre $o "$NB" "$NI" "$nc" > "$W/neuf-$o.yaml"
  attendu "$o : variables non rendues" "$(grep '@[A-Z_]*@' "$W/neuf-$o.yaml" | grep -vc '^#')" 0
  attendu "$o : signée" "$(signer $o "$W/neuf-$o.yaml" "$CLE" "$W/$o.signee.yaml")" oui
  attendu "$o : signature, clé publique" "$(verifie $o "$W/$o.signee.yaml" "$PUBN")" acceptée
  sed -e "s/$NB/$VB/g" -e "s/$NI/$VI/g" "$W/$o.signee.yaml" > "$W/alteree.yaml"
  attendu "$o : témoin, ancien digest remis après signature" "$(cmp -s "$W/alteree.yaml" "$W/$o.signee.yaml" && echo inchangée || verifie $o "$W/alteree.yaml" "$PUBN")" refusée
  diff <(sans "$W/service-$o.yaml") <(sans "$W/$o.signee.yaml") > "$W/diff"; grep '^>' "$W/diff" | cut -c1-190
  attendu "$o : lignes changées" "$(grep -c '^<' "$W/diff") $(grep -c '^>' "$W/diff")" "${LIGNES[$o]} ${LIGNES[$o]}"
  attendu "$o : seuls les digests changent" "$(cmp -s <(sans "$W/service-$o.yaml" | sed -e "s/$VB/$NB/g" -e "s/$VI/$NI/g" -e "s/${VIEUX[construire-image]}/${nc:-x}/g") <(sans "$W/$o.signee.yaml") && echo oui || echo non)" oui
  a=$(bundle $o "$W/$o.signee.yaml" a); attendu "$o : bundle, deux poussées" "$(bundle $o "$W/$o.signee.yaml" b)" "$a"
  case $a in sha256:????????????????????????????????????????????????????????????????) ;; *) attendu "$o : digest du bundle" "$a" "sha256:…" ;; esac
  [ $o != construire-image ] || nc=${a#sha256:}
  printf '%s\t%s\t%s\t%s\n' "$o" "$(depot $o)" "$a" "$(sha256sum < "$W/$o.signee.yaml" | cut -c1-64)" >> "$W/refs.tsv"; echo "BUNDLE|$(depot $o)@$a"
done
if [ "$KO" = 0 ] && [ "$(wc -l < "$W/refs.tsv")" = 3 ]; then mkdir -p "$SORTIE" && cp "$W"/{construire-image,publier-essai,sample-app}.signee.yaml "$W/refs.tsv" "$SORTIE/" && chmod 644 "$SORTIE"/* && echo "sortie écrite : 4 fichiers"
else echo "RIEN ÉCRIT : écart"; KO=$((KO + (KO == 0))); fi
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"
grep -q ' contrôles, 0 écart(s), 20' <(tail -1 "$J")
