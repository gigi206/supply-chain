#!/usr/bin/env bash
# Passage à Go 1.26.12, bascule, partie A : les scans planifiés passent de f5e6bcb0 à 96f729be. Modèle : 07d-deb-go126/scan-go-4.sh. Cadrage : « Bascule ».
#   releve     lecture seule (ssh sans sudo) : cible du CronJob, remplacement à blanc, VEX et scans de l'image neuve, base Grype, SCANS des deux unités
#   cible      ACCORD ; ÉCRIT DANS LE CLUSTER (CronJob remplacé, un Job) ET DANS ZOT (un scan signé). Relevé refait avant : un écart, rien n'est écrit
#   fraicheur  ACCORD ; sudo SUR sc-stockage : drop-in s6a-deb.conf, une ligne ; daemon-reload, un passage. Exige un scan de l'image neuve
#   entrees    ACCORD ; sudo SUR sc-stockage : entrees-scan.sh pose puis verif (07a, tirés de la principale) ; verif lit grafana-auditeur.password
#   retour     ACCORD ; sudo : CronJob et drop-in d'avant remis, puis « entrees » à rejouer. Le scan publié reste dans Zot
# Usage : [ACCORD='…'] [CILIUM_PRET=<heure UTC>] mise -C <principale> exec -- bash <chemin absolu> <étape>…   Arrêt à la première étape en écart.
# Journal neuf dans resultats/ à chaque lancement (bascule-scan-<étapes>[-n].log) : un « kubectl replace » ne laisse aucune trace dans Loki.
set -uo pipefail
export LC_ALL=C; umask 077
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain REF=claude/focused-fermi-ul5y20 O=$HOME/.cache/supply-chain-poc/08
CA=$O/pki/ca-poc.crt REG=sc-stockage.poc.test:5000 ZOT=192.168.161.13:5000 CJ=scan-sample-app DS=builds/scan/sample-app
VI=f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7 NI=$(awk -F'\t' '$1 == "image" {print $2}' "$h/predits.tsv"); DEB=17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6
CLE=${CLE_ESSAI:-$PR/poc/bricks/07a-sbom-grype/resultats/scanner-cle-publique.pem}; TS=https://supply-chain.example/scan/v1 TV=https://openvex.dev/ns/v0.2.0
DI=/etc/systemd/system/fraicheur-scan.service.d/s6a-deb.conf
SORTIE=${SORTIE_ESSAI:-$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/bascule-scan}   # état d'avant, pour le retour ; hors de git
export KUBECONFIG=${KUBECONFIG_ESSAI:-$HOME/.kube/supply-chain-poc.yaml}
SSH=(-i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10)
sur() { env -u SSH_AUTH_SOCK ssh "${SSH[@]}" poc@192.168.161.13 "$@"; }
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; KO=$((KO + 1)); echo "## arrêt : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"; exit 1; }
accord() { [ -n "${ACCORD:-}" ] || { echo "ACCORD absent : rien n'est écrit"; exit 2; }; echo "accord du propriétaire : « $ACCORD »"; }
k() { kubectl --request-timeout=20s "$@" < /dev/null; }
z() { curl -sS --noproxy '*' --max-time 30 --cacert "$CA" "https://$ZOT/v2/$1"; }
images() { jq -r '[.. | objects | select(.name? == "IMAGE") | .value | sub(".*@sha256:"; "") | .[0:8]] | join(",")' "$1"; }
actifs() { local a b; a=$(k get jobs -n scan -o json 2> /dev/null | jq '[.items[] | select((.status.active // 0) > 0)] | length') || a=
  b=$(k get pipelineruns.tekton.dev,taskruns.tekton.dev -A -o json 2> /dev/null | jq '[.items[] | select(.status.completionTime == null)] | length') || b=; echo "${a:-illisible} ${b:-illisible}"; }
refs() { z "$1/referrers/sha256:$2" | jq -r --arg t "$3" '.manifests // [] | map(select(.annotations["dev.sigstore.bundle.predicateType"] == $t)) | sort_by(.annotations["org.opencontainers.image.created"]) | .[] | "\(.digest) \(.annotations["org.opencontainers.image.created"])"'; }
unite() { sur "systemctl show -p Environment --value $1.service" < /dev/null | tr ' ' '\n' | tr -d '"' | sed 's/^SCANS=//' | grep -E '^builds/scan/[a-z0-9-]+@sha256:[0-9a-f]{64}$' | paste -sd' '; }
scans() { echo "$DS@sha256:$1 builds/scan/sample-app-deb@sha256:$DEB"; }

rendre() { # CronJob lu ($W/avant.json) → $W/apres.json : seules les valeurs IMAGE des conteneurs d'init changent
  jq --arg a "$VI" --arg b "$NI" '.spec.jobTemplate.spec.template.spec.initContainers |= map(if .env then .env |= map(if .name == "IMAGE" then .value |= sub($a; $b) else . end) else . end)' "$W/avant.json" > "$W/apres.json"; }

etape_releve() {
  attendu "nœuds prêts" "$(k get nodes -o json 2> /dev/null | jq '[.items[] | select(any(.status.conditions[]; .type == "Ready" and .status == "True"))] | length')" 3
  attendu "OpenBao" "$(k exec -n openbao openbao-0 -- bao status -format=json 2> /dev/null | jq -r 'if .sealed then "scellé" else "descellé" end')" descellé
  attendu "Jobs de scan actifs, runs Tekton en cours" "$(actifs)" "0 0"
  k get cronjob -n scan $CJ -o json > "$W/avant.json" 2> /dev/null; attendu "CronJob : IMAGE en place" "$(images "$W/avant.json" 2> /dev/null)" "${VI:0:8},${VI:0:8},${VI:0:8}"
  [ -s "$W/avant.json" ] || return
  rendre; attendu "CronJob rendu : IMAGE" "$(images "$W/apres.json")" "${NI:0:8},${NI:0:8},${NI:0:8}"
  attendu "CronJob rendu : lignes changées" "$(diff <(jq -S . "$W/avant.json") <(jq -S . "$W/apres.json") | grep -c '^[<>]')" 6
  attendu "remplacement admis à blanc par le serveur" "$(k replace --dry-run=server -o name -f "$W/apres.json" 2>&1 | tail -1 | cut -c1-200)" "cronjob.batch/$CJ"
  attendu "VEX publiés pour l'image neuve" "$(refs builds/vex/sample-app "$NI" $TV | wc -l)" 1
  echo "     scans publiés : image neuve $(refs $DS "$NI" $TS | wc -l), image en service $(refs $DS "$VI" $TS | wc -l), dernier $(refs $DS "$VI" $TS | tail -1 | cut -d' ' -f2)"
  local s; s=$(z vulndb/grype/tags/list | jq -r '.tags // [] | map(select(test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$"))) | sort | last // empty')
  attendu "base Grype la plus récente, ${s:-aucune} : 3 jours au plus" "$([ -n "$s" ] && [ $((($(date -u +%s) - $(date -u -d "$s" +%s)) / 86400)) -le 3 ] && echo oui || echo non)" oui
  attendu "fraicheur-scan, SCANS en place" "$(unite fraicheur-scan)" "$(scans "$VI")"; attendu "entrees-scan, SCANS en place" "$(unite entrees-scan)" "$(scans "$VI")"
  attendu "drop-ins de fraicheur-scan" "$(sur 'ls /etc/systemd/system/fraicheur-scan.service.d/' < /dev/null | paste -sd' ')" s6a-deb.conf; }

etape_cible() {
  accord; local t j p m b l
  t=$(date -u -d "${CILIUM_PRET:?heure UTC de Cilium prêt}" +%s) || arret "CILIUM_PRET illisible"; [ $(($(date -u +%s) - t)) -ge 600 ] || arret "moins de dix minutes depuis Cilium prêt : rien n'est écrit"
  [ ! -e "$SORTIE" ] || arret "existe déjà : $SORTIE ; rien n'est écrit"
  etape_releve; [ "$KO" = 0 ] || arret "relevé en écart : rien n'est écrit"
  mkdir -p "$SORTIE"; cp "$W/avant.json" "$SORTIE/"
  k replace -f "$W/apres.json" > /dev/null || arret "remplacement refusé"
  k get cronjob -n scan $CJ -o json > "$W/relu.json"; attendu "CronJob relu : IMAGE" "$(images "$W/relu.json")" "${NI:0:8},${NI:0:8},${NI:0:8}"
  attendu "CronJob relu : spec = rendu" "$(cmp -s <(jq -S .spec "$W/relu.json") <(jq -S .spec "$W/apres.json") && echo oui || echo non)" oui
  j=$CJ-go12612-$(date -u +%H%M%S); echo "== Job $j, $(date -u +%FT%TZ), DEPUIS=$(date -u +%s)"; k create job -n scan --from=cronjob/$CJ "$j" > /dev/null || arret "création du Job refusée"
  for _ in $(seq 190); do p=$(k get job -n scan "$j" -o json 2> /dev/null | jq -r '[.status.conditions[]? | select(.status == "True") | .type | select(IN("Complete", "Failed"))] | first // empty'); [ -z "$p" ] || break; sleep "${PAUSE_ESSAI:-10}"; done
  k logs -n scan "job/$j" --all-containers 2> /dev/null | grep -E '^(BASE|VEX|REJET|REPLI|SCAN|PUBLIE)\|' > "$SORTIE/journal.txt"; cut -c1-300 "$SORTIE/journal.txt" | sed 's/^/     /'; l=$SORTIE/journal.txt
  attendu "Job terminé" "${p:-aucune}" Complete
  attendu "VEX vérifiés, retenus, rejetés ; replis" "$(sed -n 's/^VEX|\([0-9]*\) [^,]*, \([0-9]*\) [^,]*, \([0-9]*\) .*/\1 \2 \3/p' "$l") ; $(grep -c '^REPLI|' "$l")" "1 1 0 ; 0"
  attendu "sujet du scan" "$(sed -n 's/^SCAN|\([^,]*\),.*/\1/p' "$l")" "$REG/builds/sample-app@sha256:$NI"
  m=$(sed -n 's/^PUBLIE|[^@]*@sha256:\([0-9a-f]*\),.*/\1/p' "$l"); attendu "scan publié = le plus récent de l'image neuve" "sha256:$m" "$(refs $DS "$NI" $TS | tail -1 | cut -d' ' -f1)"
  b=$(z "$DS/manifests/sha256:$m" | jq -r '.layers[0].digest'); z "$DS/blobs/$b" > "$W/b.json"
  attendu "scan : empreinte et signature du scanner" "$([ "sha256:$(sha256sum < "$W/b.json" | cut -c1-64)" = "$b" ] && cosign verify-blob-attestation --key "$CLE" --insecure-ignore-tlog --type $TS --bundle "$W/b.json" --digest "$NI" --digestAlg sha256 < /dev/null > "$W/v" 2>&1 && echo valides || echo refusées)" valides
  jq -r '.dsseEnvelope.payload // empty' "$W/b.json" | base64 -d | jq .predicate > "$SORTIE/scan.json"
  attendu "entrées, KEV, écartées" "$(jq -r '"\(.vulnerabilities | length) \([.vulnerabilities[] | select(.kev)] | length) \([.vulnerabilities[] | select(.vex)] | length)"' "$SORTIE/scan.json")" "6 0 5"
  attendu "entrées sans VEX" "$(jq -r '[.vulnerabilities[] | select(.vex | not) | .id] | sort | join(" ")' "$SORTIE/scan.json")" GO-2026-6824; }

poser_dropin() { # fichier : installé, daemon-reload, un passage
  sur 'if [ -e /tmp/basculer-scan ]; then find /tmp/basculer-scan -delete; fi; mkdir -m 0700 /tmp/basculer-scan && cat > /tmp/basculer-scan/s6a-deb.conf' < "$1" || arret "copie du drop-in refusée"
  sur 'sudo bash -s' <<'EOS' || arret "pose du drop-in en échec"
set -euo pipefail
install -m 0644 /tmp/basculer-scan/s6a-deb.conf /etc/systemd/system/fraicheur-scan.service.d/s6a-deb.conf
find /tmp/basculer-scan -delete
systemctl daemon-reload
systemctl start fraicheur-scan.service
EOS
  attendu "drop-in installé = rendu" "$(sur "sha256sum $DI" < /dev/null | cut -c1-64)" "$(sha256sum < "$1" | cut -c1-64)"
  attendu "passage de fraicheur-scan ; timer" "$(sur 'systemctl show -p Result --value fraicheur-scan.service; systemctl is-active fraicheur-scan.timer' < /dev/null | paste -sd' ')" "success active"; }

etape_fraicheur() {
  accord; local d t
  d=$(refs $DS "$NI" $TS | tail -1 | cut -d' ' -f2); [ -n "$d" ] && [ -d "$SORTIE" ] || arret "étape « cible » non faite : rien n'est écrit"
  attendu "fraicheur-scan, SCANS en place" "$(unite fraicheur-scan)" "$(scans "$VI")"; sur "cat $DI" < /dev/null > "$W/en-place.conf"
  sed "s#$DS@sha256:$VI#$DS@sha256:$NI#" "$W/en-place.conf" > "$W/neuf.conf"; attendu "drop-in rendu : lignes changées" "$(diff "$W/en-place.conf" "$W/neuf.conf" | grep -c '^>')" 1
  [ "$KO" = 0 ] || arret "drop-in inattendu : rien n'est écrit"
  [ -e "$SORTIE/en-place.conf" ] || cp "$W/en-place.conf" "$SORTIE/"; poser_dropin "$W/neuf.conf"
  attendu "fraicheur-scan, SCANS après" "$(unite fraicheur-scan)" "$(scans "$NI")"
  t=$(sur 'cat /etc/fichiers-metriques/fraicheur-scan.prom' < /dev/null | sed -n 's/^scan_dernier_referrer_timestamp_seconds{depot="builds\/scan\/sample-app"} //p')
  attendu "horodatage de la série = dernier scan de l'image neuve" "$(date -u -d "@${t%.*}" +%FT%TZ 2> /dev/null)" "$d"; }

etape_entrees() {
  accord; local v e r; v=$(unite fraicheur-scan); [ "$v" = "$(scans "$NI")" ] || [ "$v" = "$(scans "$VI")" ] || arret "SCANS de fraicheur-scan inattendu : rien n'est écrit"
  git -C "$PR" archive "$REF" poc/bricks/07a-sbom-grype | tar -x -C "$W"
  for e in pose verif; do echo "== entrees-scan.sh $e"; [ $e = pose ] || sleep "${PAUSE_ESSAI:-60}"; bash "$W/poc/bricks/07a-sbom-grype/entrees-scan.sh" $e > "$W/e" 2>&1 < /dev/null; r=$?; cut -c1-260 "$W/e" | sed 's/^/     /'; attendu "entrees-scan.sh $e : code, KO" "$r $(grep -c '^KO' "$W/e")" "0 0"; [ "$KO" = 0 ] || return; done
  attendu "entrees-scan, SCANS après" "$(unite entrees-scan)" "$v"; }

etape_retour() {
  accord; [ -s "$SORTIE/avant.json" ] || arret "aucun état d'avant dans $SORTIE"
  jq 'del(.status, .metadata.resourceVersion, .metadata.uid, .metadata.generation, .metadata.creationTimestamp, .metadata.managedFields)' "$SORTIE/avant.json" > "$W/retour.json"; k replace -f "$W/retour.json" > /dev/null || arret "remplacement refusé"
  k get cronjob -n scan $CJ -o json > "$W/relu.json"; attendu "CronJob : spec d'avant" "$(cmp -s <(jq -S .spec "$W/relu.json") <(jq -S .spec "$SORTIE/avant.json") && echo oui || echo non)" oui
  [ ! -s "$SORTIE/en-place.conf" ] || { poser_dropin "$SORTIE/en-place.conf"; attendu "fraicheur-scan, SCANS" "$(unite fraicheur-scan)" "$(scans "$VI")"; echo "     rejouer « entrees » si elle avait été jouée"; }; }

[ $# -gt 0 ] || { sed -n 2,9p "$0"; exit 64; }
for e in "$@"; do declare -F "etape_$e" > /dev/null || { echo "étape inconnue : $e"; exit 64; }; done
if [ -z "${JOURNALISE:-}" ]; then   # relance de soi-même, sortie copiée dans un journal neuf ; le code rendu est celui des étapes
  JR=${JOURNAUX_ESSAI:-$h/resultats}; b=$JR/bascule-scan-$(IFS=-; echo "$*"); J=$b.log; n=2; while [ -e "$J" ]; do J=$b-$n.log; n=$((n + 1)); done; : > "$J" || exit 1
  JOURNALISE=1 bash "$0" "$@" 2>&1 < /dev/null | sed -u "s#$HOME#~#g" | tee "$J"; exit "${PIPESTATUS[0]}"
fi
[[ $NI =~ ^[0-9a-f]{64}$ ]] || { echo "digest illisible"; exit 1; }
W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/bascule-w.XXXXXX"); trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT
for e in "$@"; do echo "## $e, début $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD)"; "etape_$e"; echo "## $e, fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"; [ "$KO" = 0 ] || exit 1; done
