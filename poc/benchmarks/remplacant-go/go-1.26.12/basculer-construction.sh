#!/usr/bin/env bash
# Passage à Go 1.26.12, bascule, partie B : le gabarit en service construit avec la pipeline neuve. Cadrage : « Partie B ». La partie A (basculer-scan.sh) passe avant.
# Le travail est celui de « preuves.sh bascule » (08), tiré de la principale et non modifié ; ce script l'entoure : relevé, sauvegarde, journal, retour.
#   releve    lecture seule (ssh sans sudo) : gabarit, pipeline neuve, scan et VEX de l'image neuve, j7-sample-app, exécutions en cours, place sur sc-build
#   basculer  ACCORD ; relevé refait, puis pipeline.ref du cache porté à la pipeline neuve, puis « preuves.sh bascule » : gabarit remplacé, run sample-app-<tête>
#             supprimé et reconstruit deux fois (écrit dans Zot), rattrapage suspendu puis repris. Lit forgejo-admin.token ; sudo en lecture sur sc-stockage
#   retour    ACCORD ; gabarit et pipeline.ref d'avant, rattrapage repris. Ce qui est dans Zot y reste. Jamais lancé tout seul après un échec
# Usage : [ACCORD='…'] [CILIUM_PRET=<heure UTC>] mise -C <principale> exec -- bash <chemin absolu> <étape>      Journal neuf dans resultats/ à chaque lancement.
set -uo pipefail
export LC_ALL=C; umask 077
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain REF=claude/focused-fermi-ul5y20 O=$HOME/.cache/supply-chain-poc/08; CA=$O/pki/ca-poc.crt
ZOT=192.168.161.13:5000 PIPE=sc-stockage.poc.test:5000/tekton/pipelines/sample-app; CACHE=${CACHE_ESSAI:-$O/travail/construction/pipeline.ref}
VPL=2f0961fecca9324345bda393e3f46e39ebd931869a4116f722f7b0c8cd8cf64f NPL=$(awk -F'\t' '$1 == "sample-app" {sub("sha256:", "", $3); print $3}' "$h/signees/refs.tsv") NI=$(awk -F'\t' '$1 == "image" {print $2}' "$h/predits.tsv")
SORTIE=${SORTIE_ESSAI:-$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/bascule-construction}   # état d'avant et journaux de preuves.sh ; hors de git
export KUBECONFIG=${KUBECONFIG_ESSAI:-$HOME/.kube/supply-chain-poc.yaml}
SSH=(-i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10)
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; KO=$((KO + 1)); echo "## arrêt : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"; exit 1; }
accord() { [ -n "${ACCORD:-}" ] || { echo "ACCORD absent : rien n'est écrit"; exit 2; }; echo "accord du propriétaire : « $ACCORD »"; }
k() { kubectl --request-timeout=20s "$@" < /dev/null; }
z() { curl -sS --noproxy '*' --max-time 30 --cacert "$CA" -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$ZOT/v2/$1"; }
gabarit() { k get triggertemplate -n declencheurs sample-app -o json 2> /dev/null | jq -r '.spec.resourcetemplates[0].spec.pipelineRef.params[] | select(.name == "bundle") | .value'; }
rattrapage() { k get cronjob -n declencheurs rattrapage -o json 2> /dev/null | jq -r '.spec.suspend // false'; }

etape_releve() {
  local m b x
  attendu "gabarit en service" "$(gabarit)" "$PIPE@sha256:$VPL"; attendu "pipeline.ref du cache" "$(cat "$CACHE")" "$PIPE@sha256:$VPL"
  attendu "pipeline neuve dans Zot" "$(z "tekton/pipelines/sample-app/manifests/sha256:$NPL" | sha256sum | cut -c1-64)" "$NPL"
  attendu "rattrapage suspendu" "$(rattrapage)" false; attendu "j7-sample-app présent" "$(k get pipelinerun -n builds j7-sample-app -o name 2> /dev/null)" pipelinerun.tekton.dev/j7-sample-app
  attendu "runs Tekton en cours" "$(k get pipelineruns.tekton.dev,taskruns.tekton.dev -A -o json 2> /dev/null | jq '[.items[] | select(.status.completionTime == null)] | length')" 0
  m=$(z "builds/scan/sample-app/referrers/sha256:$NI" | jq -r '.manifests // [] | map(select(.annotations["dev.sigstore.bundle.predicateType"] == "https://supply-chain.example/scan/v1")) | sort_by(.annotations["org.opencontainers.image.created"]) | last | .digest // "aucun"')
  b=$(z "builds/scan/sample-app/manifests/$m" | jq -r '.layers[0].digest // "aucun"' 2> /dev/null); z "builds/scan/sample-app/blobs/$b" 2> /dev/null | jq -r '.dsseEnvelope.payload // empty' 2> /dev/null | base64 -d > "$W/scan.json"
  attendu "dernier scan de l'image neuve : 6 jours au plus, KEV, écartées par un VEX" "$(jq -r '"\((now - (.predicate.scannedAt | sub("\\.[0-9]+"; "") | fromdate)) / 86400 <= 6) \([.predicate.vulnerabilities[] | select(.kev)] | length) \([.predicate.vulnerabilities[] | select(.vex)] | length)"' "$W/scan.json" 2> /dev/null)" "true 0 5"
  x=$(ssh "${SSH[@]}" poc@192.168.161.12 'df -BM --output=avail,size / | tail -n 1' < /dev/null 2> /dev/null | tr -d M | awk '{print $1, $2}')   # purge des images par le kubelet sous 15 % ; 600 Mio par construction (I5), l'une après l'autre
  attendu "place sur sc-build : ${x:-illisible} Mio (libres, total) ; après 600 Mio, au-dessus de 15 %" "$(awk '{print ($2 > 0 && ($1 - 600) * 100 > 15 * $2) ? "oui" : "non"}' <<< "${x:-0 0}")" oui; }

etape_basculer() {
  accord; local t r
  t=$(date -u -d "${CILIUM_PRET:?heure UTC de Cilium prêt}" +%s) || arret "CILIUM_PRET illisible"; [ $(($(date -u +%s) - t)) -ge 600 ] || arret "moins de dix minutes depuis Cilium prêt : rien n'est écrit"
  [ ! -e "$SORTIE" ] || arret "existe déjà : $SORTIE ; rien n'est écrit"
  etape_releve; [ "$KO" = 0 ] || arret "relevé en écart : rien n'est écrit"
  # clone jetable, pas « git archive » : commun.sh demande la racine d'un dépôt git. Chargement essayé avant toute écriture (étape inconnue : code 2)
  git clone -q --shared --branch "$REF" "$PR" "$W/depot" || arret "clone de la principale refusé : rien n'est écrit"
  t=$(DISTRO=rke2 RESEAU=cilium APP_REEL=sha256:$NI RESULTATS=$W bash "$W/depot/poc/bricks/08-trust-plane/preuves.sh" essai-chargement 2>&1 < /dev/null); r=$?
  attendu "preuves.sh se charge depuis le clone" "$r ${t##*$'\n'}" "2 étape inconnue : essai-chargement"; [ "$KO" = 0 ] || arret "rien n'est écrit"
  mkdir -p "$SORTIE/resultats"; cp -p "$CACHE" "$SORTIE/pipeline.ref"; k get triggertemplate -n declencheurs sample-app -o json > "$SORTIE/gabarit.json"
  echo "$PIPE@sha256:$NPL" > "$CACHE" || arret "pipeline.ref non écrit"
  echo "== preuves.sh bascule, $(date -u +%FT%TZ), DEPUIS=$(date -u +%s), principale $(git -C "$PR" rev-parse --short=8 "$REF")"
  DISTRO=rke2 RESEAU=cilium APP_REEL=sha256:$NI RESULTATS=$SORTIE/resultats bash "$W/depot/poc/bricks/08-trust-plane/preuves.sh" bascule < /dev/null 2>&1 | cut -c1-400 | sed 's/^/     /'; r=${PIPESTATUS[0]}
  attendu "preuves.sh bascule : code, KO" "$r $(cat "$SORTIE"/resultats/*bascule*.log 2> /dev/null | grep -c '^KO')" "0 0"
  attendu "gabarit en service" "$(gabarit)" "$PIPE@sha256:$NPL"; attendu "pipeline.ref du cache" "$(cat "$CACHE")" "$PIPE@sha256:$NPL"; attendu "rattrapage suspendu" "$(rattrapage)" false
  [ "$KO" = 0 ] || echo "rien n'est défait : lire l'écart, puis « retour » sur accord"; }

etape_retour() {
  accord; [ -s "$SORTIE/gabarit.json" ] && [ -s "$SORTIE/pipeline.ref" ] || arret "aucun état d'avant dans $SORTIE"
  jq 'del(.status, .metadata.resourceVersion, .metadata.uid, .metadata.generation, .metadata.creationTimestamp, .metadata.managedFields)' "$SORTIE/gabarit.json" > "$W/gabarit.json"
  k replace -f "$W/gabarit.json" > /dev/null || arret "gabarit d'avant refusé"
  cat "$SORTIE/pipeline.ref" > "$CACHE"; k patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":false}}' > /dev/null
  attendu "gabarit en service" "$(gabarit)" "$PIPE@sha256:$VPL"; attendu "pipeline.ref du cache" "$(cat "$CACHE")" "$PIPE@sha256:$VPL"; attendu "rattrapage suspendu" "$(rattrapage)" false; }

[ $# = 1 ] || { sed -n 2,9p "$0"; exit 64; }
declare -F "etape_$1" > /dev/null || { echo "étape inconnue : $1"; exit 64; }
[[ $NI =~ ^[0-9a-f]{64}$ && $NPL =~ ^[0-9a-f]{64}$ ]] || { echo "digest illisible"; exit 1; }
if [ -z "${JOURNALISE:-}" ]; then   # relance de soi-même, sortie copiée dans un journal neuf ; le code rendu est celui de l'étape
  b=${JOURNAUX_ESSAI:-$h/resultats}/bascule-construction-$1; J=$b.log; n=2; while [ -e "$J" ]; do J=$b-$n.log; n=$((n + 1)); done; : > "$J" || exit 1
  JOURNALISE=1 bash "$0" "$@" 2>&1 < /dev/null | sed -u "s#$HOME#~#g" | tee "$J"; exit "${PIPESTATUS[0]}"
fi
W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/construction-w.XXXXXX"); trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT
echo "## $1, début $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD)"; "etape_$1"; echo "## $1, fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"; [ "$KO" = 0 ]
