#!/usr/bin/env bash
# Brique 07a, G7, point 4 (resultats/g7-replanification.md, note du 20/11/2026 sur le point 4) : état de Zot lu en anonyme, par
# HTTPS, AVANT les premières suppressions réelles (balayages n°8 et n°9), puis APRÈS, pour les comparer digest par digest.
# Lecture seule : uniquement des GET et des HEAD anonymes sur l'API de Zot ; ni ssh, ni sudo, ni Grafana, ni cluster.
# Aucun fichier temporaire. Toute ligne au motif jeton|token est masquée avant l'écriture du journal.
# Usage (racine du dépôt) :
#   MOMENT=avant mise exec -- poc/bricks/07a-sbom-grype/g7-etat.sh     -> resultats/g7-etat-avant<SUFFIXE>.log
#   MOMENT=apres AVANT=resultats/g7-etat-avant.log mise exec -- poc/bricks/07a-sbom-grype/g7-etat.sh
#     -> resultats/g7-etat-apres<SUFFIXE>.log ; relit en plus chaque digest listé dans le journal AVANT (tags de vulndb/grype,
#        referrers) et donne son code HTTP, pour voir ce qui a disparu.
# Un journal présent n'est jamais réécrit : SUFFIXE=-2 pour une relance.
# v2 (20/11/2026, sur relecture du conseiller) : section 6, blobs (config et couches) de chaque manifeste présent (referrers,
#   témoins, base grype la plus récente), HEAD dans le même dépôt, 200 attendu : aucun blob manquant après le gc (point 3 de la
#   consigne du 14/11). La relecture des digests du journal avant passe en section 7.
# v3 (01/12/2026, rejeu de zéro « go-amont », D3) : cibles des CronJobs mises à jour, IMAGE 3a7ca1b1 -> f5e6bcb0 (07c) et DEB2
#   60f25f5c -> 17cc214b (07d, 1.0.0-4) ; DEB1 gardé comme témoin du Zot du 20/11. Les journaux g7-etat-avant*.log viennent de
#   la v1 et de la v2 ; la tâche supply-chain-g7-premiere-suppression (désactivée) attend la v2 et s'arrêterait à son étape 1.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../08-trust-plane/commun.sh"   # P
MOMENT=${MOMENT:?MOMENT=avant|apres}
case $MOMENT in avant|apres) ;; *) echo "MOMENT=avant|apres" >&2; exit 2 ;; esac
SUFFIXE=${SUFFIXE:-}
LOG=$here/resultats/g7-etat-$MOMENT$SUFFIXE.log
[ ! -e "$LOG" ] || { echo "journal présent, jamais réécrit : $LOG" >&2; exit 2; }
if [ "$MOMENT" = apres ]; then
  AVANT=${AVANT:?AVANT=chemin du journal avant, relatif à la brique}
  [ -s "$here/$AVANT" ] || { echo "journal avant absent ou vide : $here/$AVANT" >&2; exit 2; }
fi
MASQUE='/jeton\|token/I c\[ligne masquée : motif jeton|token]'
U=https://192.168.161.13:5000/v2
IMAGE=sha256:96f729be29fbfc1d8b6e59aab13aed31eef9711cdfb7ee53aac8755edc9ec911   # builds/sample-app, sujet du CronJob scan-sample-app (Go 1.26.12, 31/12/2026 ; f5e6bcb0 avant)
DEB1=sha256:039949f947f218b115829aad487da7fa62a9b5c0a4c7410d107dc5d2a698492e    # deb 1.0.0-1, premier scan du deb (14/11) : témoin du Zot du 20/11, 404 attendu après un rejeu
DEB2=sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6    # deb 1.0.0-4, sujet du CronJob scan-sample-app-deb (07d, v3)
VIDE=sha256:44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a    # {} (application/vnd.oci.empty.v1+json), H7
ACC='Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.v2+json'

get() { curl -sS --cacert "$P/ca-poc.crt" "$U/$1"; }
code() { curl -sS -o /dev/null -w '%{http_code}' -I --cacert "$P/ca-poc.crt" -H "$ACC" "$U/$1" || echo "échec"; }
digest_de() { # dépôt tag : digest du manifeste (en-tête Docker-Content-Digest du HEAD)
  curl -sS -I --cacert "$P/ca-poc.crt" -H "$ACC" "$U/$1/manifests/$2" | tr -d '\r' | awk -F': ' 'tolower($1)=="docker-content-digest"{print $2}'
}
referrers() { # dépôt-des-referrers dépôt-du-sujet sujet : une ligne REF par referrer (digest, date de création annotée, type)
  local n
  n=$(get "$1/referrers/$3" | jq -r --arg r "$1" --arg s "${3:7:12}" \
    '.manifests // [] | (map("REF|\($r)|\(.digest)|\(.annotations["org.opencontainers.image.created"] // "-")|\(.artifactType // "-")|sujet \($s)") | .[]), "COMPTE|\($r)|sujet \($s)|\(length)"')
  echo "$n"
  for d in $(get "$1/referrers/$3" | jq -r '.manifests // [] | .[].digest'); do PRESENTS+=("$1|$d"); done
}
blobs() { # dépôt digest-du-manifeste : config et couches, HEAD dans le même dépôt ; une ligne BLOBS
  local m b c n=0 ok=0
  m=$(curl -sS --cacert "$P/ca-poc.crt" -H "$ACC" "$U/$1/manifests/$2")
  for b in $(printf '%s' "$m" | jq -r '[.config.digest // empty] + [.layers // [] | .[].digest] | .[]'); do
    n=$((n + 1)); c=$(code "$1/blobs/$b")
    if [ "$c" = 200 ]; then ok=$((ok + 1)); else echo "BLOB-KO|$1|${2:0:19}|$b|$c"; fi
  done
  echo "BLOBS|$1|${2:0:19}|$n|$ok"
  NB=$((NB + n)); NOK=$((NOK + ok))
}
PRESENTS=(); NB=0; NOK=0

{
  echo "# g7-etat.sh $MOMENT, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$here" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  echo "# lecture seule, anonyme, API de Zot ($U) ; ni ssh, ni sudo, ni Grafana"
  echo "## 1. image réelle et deb, avec .sig et .att (HEAD, 200 attendu)"
  for x in "builds/sample-app $IMAGE" "builds/sample-app-deb $DEB1" "builds/sample-app-deb $DEB2"; do
    set -- $x
    echo "MANIFESTE|$1@${2:0:19}|$(code "$1/manifests/$2")"
    for e in sig att; do echo "TAG|$1:sha256-${2:7:12}….$e|$(code "$1/manifests/sha256-${2:7}.$e")"; done
  done
  echo "## 2. referrers des sujets réels (scans et VSA)"
  referrers builds/scan/sample-app builds/sample-app "$IMAGE"
  referrers builds/scan/sample-app-deb builds/sample-app-deb "$DEB1"
  referrers builds/scan/sample-app-deb builds/sample-app-deb "$DEB2"
  referrers builds/vsa/sample-app builds/sample-app "$IMAGE"
  referrers builds/vsa/sample-app-deb builds/sample-app-deb "$DEB1"
  referrers builds/vsa/sample-app-deb builds/sample-app-deb "$DEB2"
  echo "## 3. témoins de G6 : referrers dans builds/scan/essai-scan, par image de builds/essai-scan"
  t=0
  for g in $(get builds/essai-scan/tags/list | jq -r '.tags // [] | .[]'); do
    d=$(digest_de builds/essai-scan "$g")
    n=$(get "builds/scan/essai-scan/referrers/$d" | jq '.manifests // [] | length')
    echo "TEMOIN|$g|${d:0:19}|$n"
    get "builds/scan/essai-scan/referrers/$d" | jq -r '.manifests // [] | .[] | "REF|builds/scan/essai-scan|\(.digest)|\(.annotations["org.opencontainers.image.created"] // "-")|\(.artifactType // "-")|témoin"'
    t=$((t + n))
    for x in $(get "builds/scan/essai-scan/referrers/$d" | jq -r '.manifests // [] | .[].digest'); do PRESENTS+=("builds/scan/essai-scan|$x"); done
  done
  echo "COMPTE|builds/scan/essai-scan|tous les témoins|$t"
  echo "## 4. vulndb/grype : tags et digests"
  for g in $(get vulndb/grype/tags/list | jq -r '.tags // [] | .[]'); do echo "BASE|$g|$(digest_de vulndb/grype "$g")"; done
  echo "COMPTE|vulndb/grype|tags|$(get vulndb/grype/tags/list | jq '.tags // [] | length')"
  g=$(get vulndb/grype/tags/list | jq -r '.tags // [] | sort | last // empty')
  if [ -n "$g" ]; then PRESENTS+=("vulndb/grype|$(digest_de vulndb/grype "$g")"); fi
  echo "## 5. blob vide {} (H7, HEAD, 200 attendu)"
  for r in builds/vsa/sample-app builds/vsa/sample-app-deb builds/scan/sample-app; do echo "BLOB|$r|${VIDE:0:19}|$(code "$r/blobs/$VIDE")"; done
  echo "## 6. blobs des manifestes présents (config et couches ; HEAD dans le même dépôt, 200 attendu)"
  for x in "${PRESENTS[@]}"; do blobs "${x%%|*}" "${x#*|}"; done
  echo "COMPTE|blobs|${#PRESENTS[@]} manifestes|$NB blobs|$NOK en 200"
  if [ "$MOMENT" = apres ]; then
    echo "## 7. digests du journal avant ($AVANT), relus un par un (200 : présent ; 404 : supprimé)"
    grep -E '^(REF|BASE)\|' "$here/$AVANT" | while IFS='|' read -r k a b _; do
      if [ "$k" = BASE ]; then echo "RELU|vulndb/grype|$a|$(code "vulndb/grype/manifests/$b")"; else echo "RELU|$a|$b|$(code "$a/manifests/$b")"; fi
    done
  fi
  echo "## fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed -u "s#$HOME#~#g" | sed -u "$MASQUE" | tee "$LOG"
exit "${PIPESTATUS[0]}"
