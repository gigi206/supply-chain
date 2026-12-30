#!/usr/bin/env bash
# Passage à Go 1.26.12 : UN scan signé de l'image neuve, par un Job ponctuel tiré du CronJob scan/scan-sample-app. Le CronJob, l'image en service et
# les unités de sc-stockage ne changent pas. Cadrage : « Scan de la nouvelle image », prédictions N-1 à N-4.
#   --- CLUSTER ALLUMÉ, OpenBao descellé (« tekton_cluster.sh reprise », accord) ---
#   releve    lecture seule : cluster, CronJob, base Grype, image et scans dans Zot, Job rendu et admis à blanc ; alertes de Prometheus, pour information
#   scanner   ACCORD ; ÉCRIT DANS LE CLUSTER (un Job, effacé par Kubernetes une heure après sa fin, VM allumées) ET DANS ZOT (un scan signé ; rétention réglée à 336 h). Relevé refait avant : un écart, rien n'est créé
#   controle  lecture seule, rejouable : scan relu dans Zot, signature, entrées face aux six attendues, CronJob inchangé
#   loki      lecture seule, lit controle.key : manifestes de scan écrits dans Zot depuis DEPUIS (epoch), par compte
# Usage : [ACCORD='…'] [CILIUM_PRET=<heure UTC>] mise -C <principale> exec -- bash <chemin absolu> <étape>…   Arrêt à la première étape en écart.
set -uo pipefail
export LC_ALL=C; umask 077
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain O=$HOME/.cache/supply-chain-poc/08
PKI=$O/pki CA=$O/pki/ca-poc.crt REG=sc-stockage.poc.test:5000 ZOT=192.168.161.13:5000 DEPOT=builds/scan/sample-app CJ=scan-sample-app
VI=f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7 NI=$(awk -F'\t' '$1 == "image" {print $2}' "$h/predits.tsv"); COMMIT=6391fd437f26696847041be3226bbbf633f55a2f
CLE=${CLE_ESSAI:-$PR/poc/bricks/07a-sbom-grype/resultats/scanner-cle-publique.pem}; T=https://supply-chain.example/scan/v1
ATTENDUES="GHSA-3fxj-6jh8-hvhx GHSA-j6qf-3m9c-vwj3 GHSA-mqqf-5wvp-8fh8 GHSA-rjr7-jggh-pgcp GO-2026-5775 GO-2026-6824"
SORTIE=${SORTIE_ESSAI:-$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/scan}   # Job, journal, scan relu, CronJob d'avant ; hors de git
export KUBECONFIG=${KUBECONFIG_ESSAI:-$HOME/.kube/supply-chain-poc.yaml}
SSH=(ssh -i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10)
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; KO=$((KO + 1)); echo "## arrêt : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"; exit 1; }
k() { kubectl --request-timeout=20s "$@" < /dev/null; }
z() { curl -sS --noproxy '*' --max-time 30 --cacert "$CA" "${@:2}" "https://$ZOT/v2/$1"; }
cron() { k get cronjob -n scan $CJ -o json 2> "$W/err" | jq -S .spec 2> /dev/null; }
images() { jq -r '[.. | objects | select(.name? == "IMAGE") | .value] | "\(length) \(unique | join(" "))"' "$1"; }
actifs() { # Jobs de scan actifs, runs Tekton non terminés ; « illisible » si le cluster ne répond pas
  local a b; a=$(k get jobs -n scan -o json 2> /dev/null | jq '[.items[] | select((.status.active // 0) > 0)] | length') || a=
  b=$(k get pipelineruns.tekton.dev,taskruns.tekton.dev -A -o json 2> /dev/null | jq '[.items[] | select(.status.completionTime == null)] | length') || b=
  echo "${a:-illisible} ${b:-illisible}"; }
scans() { z "$DEPOT/referrers/sha256:$1" | jq -r '.manifests // [] | .[].digest'; }

rendre() { # spec du CronJob ($1) → $W/job.json ; les valeurs IMAGE changent et ttlSecondsAfterFinished est ajouté : le CronJob n'en a pas, un Job sans propriétaire resterait
  jq --arg n "$JOB" --arg a "$REG/builds/sample-app@sha256:$VI" --arg b "$REG/builds/sample-app@sha256:$NI" '{apiVersion: "batch/v1", kind: "Job", metadata: {name: $n, namespace: "scan"}, spec: (.jobTemplate.spec + {ttlSecondsAfterFinished: 3600})}
    | .spec.template.spec.initContainers |= map(if .env then .env |= map(if .name == "IMAGE" and .value == $a then .value = $b else . end) else . end)' "$1" > "$W/job.json"; }

etape_releve() {
  attendu "nœuds prêts" "$(k get nodes -o json 2> /dev/null | jq '[.items[] | select(any(.status.conditions[]; .type == "Ready" and .status == "True"))] | length')" 3
  attendu "Cilium prêt" "$(k get ds -n kube-system cilium -o json 2> /dev/null | jq -r '"\(.status.numberReady)/\(.status.desiredNumberScheduled)"')" 3/3
  attendu "OpenBao" "$(k exec -n openbao openbao-0 -- bao status -format=json 2> /dev/null | jq -r 'if .sealed then "scellé" else "descellé" end')" descellé
  attendu "Jobs de scan actifs, runs Tekton en cours" "$(actifs)" "0 0"
  cron > "$W/cron.json"; attendu "CronJob : valeurs IMAGE" "$(images "$W/cron.json")" "3 $REG/builds/sample-app@sha256:$VI"
  echo "     CronJob : ttlSecondsAfterFinished $(jq '.jobTemplate.spec.ttlSecondsAfterFinished' "$W/cron.json"), activeDeadlineSeconds $(jq '.jobTemplate.spec.activeDeadlineSeconds' "$W/cron.json")"
  attendu "CronJob : NOM, DEPOT, COMMIT" "$(jq -r '[.. | objects | select(.name? | IN("NOM", "DEPOT", "COMMIT")?) | .value] | sort | join(" ")' "$W/cron.json")" "$COMMIT sample-app $REG/$DEPOT"
  [ -s "$W/cron.json" ] || { attendu "CronJob lisible" non oui; return; }
  rendre "$W/cron.json"; attendu "Job : valeurs IMAGE" "$(images "$W/job.json")" "3 $REG/builds/sample-app@sha256:$NI"
  attendu "Job : lignes changées face au CronJob, durée de vie à part ; durée de vie" "$(diff <(jq -S '.jobTemplate.spec | del(.ttlSecondsAfterFinished)' "$W/cron.json") <(jq -S '.spec | del(.ttlSecondsAfterFinished)' "$W/job.json") | grep -c '^[<>]') $(jq .spec.ttlSecondsAfterFinished "$W/job.json")" "6 3600"
  attendu "Job admis à blanc par le serveur" "$(kubectl --request-timeout=20s create --dry-run=server -o name -f "$W/job.json" < /dev/null 2>&1 | tail -1 | cut -c1-200)" "job.batch/$JOB"
  attendu "image neuve dans Zot" "$(z "builds/sample-app/manifests/sha256:$NI" -H 'Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' | sha256sum | cut -c1-64)" "$NI"
  attendu "scans déjà publiés pour l'image neuve" "$(scans "$NI" | wc -l)" 0
  local s; s=$(z vulndb/grype/tags/list | jq -r '.tags // [] | map(select(test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$"))) | sort | last // empty')
  attendu "base Grype la plus récente, ${s:-aucune} : 3 jours au plus" "$([ -n "$s" ] && [ $((($(date -u +%s) - $(date -u -d "$s" +%s)) / 86400)) -le 3 ] && echo oui || echo non)" oui
  echo "     alertes de Prometheus, pour information : $("${SSH[@]}" poc@192.168.161.13 'curl -s --max-time 10 http://127.0.0.1:9090/api/v1/alerts' < /dev/null 2> /dev/null | jq -r '[.data.alerts[] | "\(.labels.alertname) (\(.state))"] | if length == 0 then "aucune" else unique | join(", ") end' 2> /dev/null || echo illisibles)"
}

etape_scanner() {
  [ -n "${ACCORD:-}" ] || { echo "ACCORD absent : rien n'est créé"; exit 2; }; echo "accord du propriétaire : « $ACCORD »"
  local t p; t=$(date -u -d "${CILIUM_PRET:?heure UTC de Cilium prêt}" +%s) || arret "CILIUM_PRET illisible"
  [ $(($(date -u +%s) - t)) -ge 600 ] || arret "moins de dix minutes depuis Cilium prêt : rien n'est créé"
  [ ! -e "$SORTIE" ] || arret "existe déjà : $SORTIE ; rien n'est créé"
  etape_releve; [ "$KO" = 0 ] || arret "relevé en écart : rien n'est créé"
  mkdir -p "$SORTIE"; cp "$W/cron.json" "$W/job.json" "$SORTIE/"; echo "$JOB" > "$SORTIE/nom"
  echo "== création, $(date -u +%FT%TZ), DEPUIS=$(date -u +%s)"; kubectl --request-timeout=20s create -f "$W/job.json" < /dev/null || arret "création refusée"
  for _ in $(seq 190); do p=$(k get job -n scan "$JOB" -o json 2> /dev/null | jq -r '[.status.conditions[]? | select(.status == "True") | .type | select(IN("Complete", "Failed"))] | first // empty'); [ -z "$p" ] || break; sleep "${PAUSE_ESSAI:-10}"; done
  echo "fin observée à $(date -u +%FT%TZ) : ${p:-aucune}"
  k logs -n scan "job/$JOB" --all-containers > "$SORTIE/journal.txt" 2>&1; cut -c1-300 "$SORTIE/journal.txt" | sed 's/^/     /'
  attendu "Job terminé" "${p:-aucune}" Complete; etape_controle; }

etape_controle() {
  local m b n=0 j=$SORTIE/journal.txt; [ -s "$SORTIE/nom" ] && [ -s "$SORTIE/cron.json" ] || arret "aucun scan lancé par ce script"
  echo "== N-2"; attendu "VEX lus, repli" "$(sed -n 's/^VEX|\([0-9]*\) .*/\1/p' "$j") $(grep -c '^REPLI|' "$j")" "0 0"
  attendu "sujet du scan" "$(sed -n 's/^SCAN|\([^,]*\),.*/\1/p' "$j")" "$REG/builds/sample-app@sha256:$NI"
  echo "== N-4"; for m in $(scans "$NI"); do n=$((n + 1)); b=$(z "$DEPOT/manifests/$m" | jq -r '.layers[0].digest'); z "$DEPOT/blobs/$b" > "$W/b.json"
    attendu "scan ${m:7:8} : empreinte et signature du scanner" "$([ "sha256:$(sha256sum < "$W/b.json" | cut -c1-64)" = "$b" ] && cosign verify-blob-attestation --key "$CLE" --insecure-ignore-tlog --type "$T" --bundle "$W/b.json" --digest "$NI" --digestAlg sha256 < /dev/null > "$W/v" 2>&1 && echo valides || echo refusées)" valides; done
  attendu "scans publiés pour l'image neuve" "$n" 1; attendu "digest publié = journal" "${m:-aucun}" "$(sed -n 's/^PUBLIE|[^@]*@\(sha256:[0-9a-f]*\),.*/\1/p' "$j")"
  attendu "CronJob inchangé" "$(cron | cmp -s - "$SORTIE/cron.json" && echo oui || echo non)" oui
  [ "$KO" = 0 ] || return
  echo "== N-3"; jq -r .dsseEnvelope.payload "$W/b.json" | base64 -d | jq .predicate > "$W/p.json"; cp "$W/p.json" "$SORTIE/scan.json"
  echo "     scan du $(jq -r .scannedAt "$W/p.json"), base construite le $(jq -r .scanner.db.built "$W/p.json")"
  jq -r '.vulnerabilities[] | "\(.id) \(.package // "-") KEV \(.kev) \(.vex.status // "sans VEX")"' "$W/p.json" | sort | sed 's/^/     /'
  attendu "KEV, écartées par un VEX, malveillants" "$(jq -r '"\([.vulnerabilities[] | select(.kev)] | length) \([.vulnerabilities[] | select(.vex)] | length) \(.malicious | length)"' "$W/p.json")" "0 0 0"
  jq -r '.vulnerabilities[].id' "$W/p.json" | sort -u > "$W/vues"; tr ' ' '\n' <<< "$ATTENDUES" | sort > "$W/prevues"
  attendu "entrées en plus" "$(comm -13 "$W/prevues" "$W/vues" | paste -sd' ' | sed 's/^$/aucune/')" aucune; attendu "entrées en moins" "$(comm -23 "$W/prevues" "$W/vues" | paste -sd' ' | sed 's/^$/aucune/')" aucune; }

etape_loki() {
  local x n; for _ in $(seq 24); do x=$(curl -sS --noproxy '*' --cacert "$CA" --cert "$PKI/controle.crt" --key "$O/secrets/controle.key" -G https://192.168.161.13:3100/loki/api/v1/query_range --data-urlencode "query={source=\"audit-zot\"} |= \"/v2/$DEPOT/manifests/\"" \
      --data-urlencode "start=${DEPUIS:?epoch de la création}" --data-urlencode limit=1000 | jq -r '.data.result[]?.values[]? | .[1] | fromjson? | select(.action == "PUT") | "\(.time[0:19])Z \(.subject) \(.object) \(.status)"' | sort)
    n=$(awk 'NF {print $2, $4}' <<< "$x" | sort | uniq -c | awk '{print $2 "=" $1 " " $3}' | paste -sd' ' -); [ "$n" != "poc-scan=1 201" ] || break; sleep 5; done
  attendu "Loki, manifestes sous /v2/$DEPOT/" "${n:-aucun}" "poc-scan=1 201"; sed '/^$/d; s/^/       /' <<< "$x" | cut -c1-230; }

[ $# -gt 0 ] || { sed -n 2,10p "$0"; exit 64; }
for e in "$@"; do declare -F "etape_$e" > /dev/null || { echo "étape inconnue : $e"; exit 64; }; done
[[ $NI =~ ^[0-9a-f]{64}$ ]] || { echo "digest illisible"; exit 1; }; JOB=scan-sample-app-go12612-$(date -u +%H%M%S)
W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/scan-w.XXXXXX"); trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT
for e in "$@"; do echo "## $e, début $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD)"; "etape_$e"; echo "## $e, fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"; [ "$KO" = 0 ] || exit 1; done
