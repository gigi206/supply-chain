#!/usr/bin/env bash
# Jalon B38 (30/11/2026) : l'image OCI de traefik construite par Nix (attribut imageOci) poussée dans Zot PAR DIGEST, puis
# lancée dans un espace neuf hors de livraison (choix du propriétaire « A : espace neuf », 30/11). Prédictions :
# resultats/b38-predictions.md. Lecture préalable : resultats/b38-lecture-pod.md.
# Paramètres : RSRC (racine du store qui contient la sortie), OCI (chemin de store de imageOci), M (digest attendu du
# manifeste, sha256:…), WEBUI (chemin de store de webuiFinale, dans RSRC_WEBUI). Étapes :
#   banc     Zot 2.1.22 jetable (même binaire que sc-stockage) sur 127.0.0.1:18500, sans TLS ni compte : poussée par digest,
#            relecture, crane validate ; puis arrêt et effacement.
#   pousser  ÉCRITURE DÉFINITIVE dans le vrai Zot : nix/traefik@M, compte poc-ecriture (hors de builds/ : aucun automate ne
#            lit ce dépôt), sans étiquette. Relecture anonyme. Mot de passe jamais affiché ni en argument.
#   pod      espace essais-nix (Pod Security restricted) et pod traefik-nix sur la zone NOEUD (pas stockage : sur ce nœud,
#            sc-stockage.poc.test se résout en 127.0.1.1 et Zot n'écoute que sur 192.168.161.13) ; dry-run serveur d'abord ;
#            contrôles par le proxy de l'API (ping, version, tableau de bord, fichiers comparés à webuiFinale).
#   verifier lecture seule : l'attestation signée de imageOci (cache-openbao) contre le manifeste relu anonymement dans Zot,
#            par b16-attester.py (signature supply-chain-attestation-1, digest du manifeste parmi les sujets).
#   loki     lecture seule, compte auditeur : journaux du pod et audit de Zot dans Loki.
#   retour   pod et espace retirés (l'image reste dans Zot : aucun compte ne peut supprimer).
# Usage : poc/benchmarks/nix/b38-zot-pod.sh <étape>   (sortie standard ; journal tenu par l'appelant)
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
O8=$HOME/.cache/supply-chain-poc/08; CA=$O8/pki/ca-poc.crt
REG_HOTE=192.168.161.13:5000; REG=sc-stockage.poc.test:5000; DEPOT_Z=nix/traefik
NS=essais-nix; POD=traefik-nix
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
RSRC=${RSRC:?}; OCI=${OCI:?}; M=${M:?}
L=$RSRC$OCI; KO=0
ko() { echo "KO   $*"; KO=1; }
ok() { echo "OK   $*"; }
h16() { sha256sum | cut -c1-16; }
T=$(mktemp -d "$HOME/.cache/supply-chain-poc/nix-b38-$1.XXXXXX"); trap 'chmod -R u+w "$T" 2>/dev/null; rm -rf --one-file-system -- "$T"' EXIT
echo "début : $(date -u +%FT%TZ) ; b38-zot-pod.sh $(sha256sum < "${BASH_SOURCE[0]}" | cut -c1-16)… ; étape $1 ; crane $(crane version)"

source_ok() { # la disposition OCI désigne bien M, et le blob a ce sha256
  local d; d=$(jq -r '.manifests[0].digest' "$L/index.json")
  [ "$d" = "$M" ] && [ "sha256:$(sha256sum < "$L/blobs/sha256/${M#sha256:}" | cut -c1-64)" = "$M" ] \
    && ok "source : $L, index.json et blob du manifeste = $M" || { ko "source : index.json donne $d, attendu $M"; exit 1; }
}

relire() { # référence options… : manifeste relu égal au blob, validation complète, étiquettes
  local ref=$1; shift
  crane manifest "$@" "$ref" > "$T/m.json" 2> "$T/m.err" || { ko "manifeste illisible : $(head -c 200 "$T/m.err")"; return; }
  [ "sha256:$(sha256sum < "$T/m.json" | cut -c1-64)" = "$M" ] && cmp -s "$T/m.json" "$L/blobs/sha256/${M#sha256:}" \
    && ok "manifeste relu : sha256 = $M, octets identiques au blob de Nix" || ko "manifeste relu différent"
  crane validate --remote "$ref" "$@" > "$T/v.out" 2>&1 && ok "crane validate : $(tr '\n' ' ' < "$T/v.out" | cut -c1-160)" || ko "crane validate : $(tr '\n' ' ' < "$T/v.out" | cut -c1-200)"
  echo "     type : $(jq -r .mediaType "$T/m.json") ; couches : $(jq '.layers | length' "$T/m.json") ; config $(jq -r .config.digest "$T/m.json" | cut -c1-19)…"
}

etape_banc() {
  source_ok
  local Z; Z=$(mise which zot); echo "     zot : $(sha256sum < "$Z" | cut -c1-16)… (sc-stockage : 33b9b5bfe05d6788)"
  mkdir -p "$T/zot"
  jq -n --arg r "$T/zot" --arg l "$T/zot.log" '{distSpecVersion:"1.1.1", storage:{rootDirectory:$r},
    http:{address:"127.0.0.1", port:"18500", compat:["docker2s2"]}, log:{level:"warn", output:$l}}' > "$T/zot.json"
  "$Z" serve "$T/zot.json" > "$T/zot.out" 2>&1 & local P=$!
  for _ in $(seq 40); do [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18500/v2/)" = 200 ] && break; sleep 0.25; done
  local R=127.0.0.1:18500/$DEPOT_Z@$M
  echo "## poussée par digest : $R ($(date -u +%T))"
  crane push --insecure "$L" "$R" > "$T/p.out" 2>&1 && ok "crane push : $(tail -1 "$T/p.out")" || ko "crane push : $(tr '\n' ' ' < "$T/p.out" | cut -c1-300)"
  relire "$R" --insecure
  echo "     étiquettes : $(curl -s "http://127.0.0.1:18500/v2/$DEPOT_Z/tags/list" | jq -c .tags) ; catalogue : $(curl -s http://127.0.0.1:18500/v2/_catalog | jq -c .repositories)"
  echo "     taille du stockage : $(du -sb "$T/zot" | cut -f1) octets"
  kill "$P"; wait "$P" 2>/dev/null
  echo "## témoin : digest altéré (dernier caractère) refusé"
  "$Z" serve "$T/zot.json" > "$T/zot2.out" 2>&1 & P=$!
  for _ in $(seq 40); do [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18500/v2/)" = 200 ] && break; sleep 0.25; done
  local X=${M%?}; if [ "${M: -1}" = 0 ]; then X="${X}1"; else X="${X}0"; fi
  crane push --insecure "$L" "127.0.0.1:18500/$DEPOT_Z-temoin@$X" > "$T/t.out" 2>&1 && ko "poussée sous un digest altéré ACCEPTÉE" \
    || ok "poussée sous un digest altéré refusée : $(tr "\n" " " < "$T/t.out" | sed "s/[[:space:]]\+/ /g" | tail -c 300)"
  kill "$P"; wait "$P" 2>/dev/null
}

etape_pousser() {
  source_ok
  local R=$REG_HOTE/$DEPOT_Z@$M c
  c=$(curl -s --cacert "$CA" -o /dev/null -w '%{http_code}' -I -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$REG_HOTE/v2/$DEPOT_Z/manifests/$M")
  echo "     avant : HEAD anonyme $c ; catalogue : $(curl -s --cacert "$CA" "https://$REG_HOTE/v2/_catalog" | jq '.repositories | length') dépôts"
  if [ "$c" = 200 ]; then echo "     déjà présent : aucune poussée"; else
    (umask 077 && mkdir -p "$T/docker" && printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$REG_HOTE" \
      "$(printf 'poc-ecriture:%s' "$(cat "$O8/secrets/zot-poc-ecriture.password")" | base64 -w0)" > "$T/docker/config.json")
    echo "## poussée par digest : $R ($(date -u +%T))"
    DOCKER_CONFIG=$T/docker SSL_CERT_FILE=$CA crane push "$L" "$R" > "$T/p.out" 2>&1 && ok "crane push : $(tail -1 "$T/p.out")" || ko "crane push : $(tr '\n' ' ' < "$T/p.out" | cut -c1-300)"
    rm -rf -- "$T/docker"; echo "     fin de la poussée : $(date -u +%T)"
  fi
  echo "## relecture anonyme"
  SSL_CERT_FILE=$CA relire "$R"
  echo "     étiquettes : $(curl -s --cacert "$CA" "https://$REG_HOTE/v2/$DEPOT_Z/tags/list" | jq -c .tags) ; catalogue : $(curl -s --cacert "$CA" "https://$REG_HOTE/v2/_catalog" | jq '.repositories | length') dépôts ; $DEPOT_Z au catalogue : $(curl -s --cacert "$CA" "https://$REG_HOTE/v2/_catalog" | jq --arg d "$DEPOT_Z" '.repositories | index($d) != null')"
}

espace() { cat <<FIN
apiVersion: v1
kind: Namespace
metadata:
  name: $NS
  labels: {pod-security.kubernetes.io/enforce: restricted, pod-security.kubernetes.io/enforce-version: latest}
FIN
}
pod() { cat <<FIN
apiVersion: v1
kind: Pod
metadata:
  name: $POD
  namespace: $NS
  labels: {app: $POD}
spec:
  automountServiceAccountToken: false
  nodeSelector: {zone: $NOEUD}
$( [ "$NOEUD" = build ] && printf '  tolerations: [{key: zone, operator: Equal, value: build, effect: NoSchedule}]\n')
  securityContext: {runAsNonRoot: true, seccompProfile: {type: RuntimeDefault}}
  containers:
  - name: traefik
    image: $REG/$DEPOT_Z@$M
    args: [--entryPoints.web.address=:8000, --entryPoints.traefik.address=:8002, --api.insecure=true, --ping=true,
           --ping.entryPoint=web, --global.checkNewVersion=false, --global.sendAnonymousUsage=false, --log.level=INFO]
    ports: [{name: web, containerPort: 8000}, {name: traefik, containerPort: 8002}]
    readinessProbe: {httpGet: {path: /ping, port: 8000}, periodSeconds: 5}
    resources: {requests: {cpu: 100m, memory: 64Mi}, limits: {cpu: 500m, memory: 256Mi}}
    securityContext: {allowPrivilegeEscalation: false, readOnlyRootFilesystem: true, capabilities: {drop: [ALL]}}
FIN
}
temoin() { # fichier libellé motif : dry-run serveur refusé AVEC le motif attendu
  if kubectl create --dry-run=server -f "$T/$1.yaml" < /dev/null > /dev/null 2> "$T/$1.err"; then ko "$2 ACCEPTÉ"
  elif grep -qF "$3" "$T/$1.err"; then ok "$2 refusé : « $3 »"; else ko "$2 refusé pour une autre raison : $(head -c 300 "$T/$1.err")"; fi
}
proxy() { kubectl get --raw "/api/v1/namespaces/$NS/pods/$POD:$1/proxy/$2" > "$3" 2> "$3.err"; }

etape_pod() {
  local W=${WEBUI:?}; local RW=${RSRC_WEBUI:?}; NOEUD=${NOEUD:?zone du nœud (confiance ou build) : choix du propriétaire}
  espace > "$T/espace.yaml"; pod > "$T/pod.yaml"
  echo "     espace $(h16 < "$T/espace.yaml") ; pod $(h16 < "$T/pod.yaml")"
  if kubectl get ns "$NS" > /dev/null 2>&1; then echo "     espace $NS déjà présent"; else
    kubectl apply -f "$T/espace.yaml" < /dev/null && ok "espace $NS créé ($(date -u +%T))" || { ko "espace"; return; }; fi
  kubectl create --dry-run=server -f "$T/pod.yaml" < /dev/null > /dev/null 2> "$T/d.err" && ok "pod : dry-run serveur accepté" \
    || { ko "pod refusé au dry-run : $(head -c 400 "$T/d.err")"; return; }
  if kubectl get pod -n "$NS" "$POD" > /dev/null 2>&1; then echo "     pod déjà présent"; else
    kubectl create -f "$T/pod.yaml" < /dev/null > /dev/null && ok "pod créé ($(date -u +%T))" || { ko "création du pod"; return; }; fi
  kubectl wait -n "$NS" --for=condition=Ready "pod/$POD" --timeout=180s > /dev/null 2>&1 && ok "pod prêt ($(date -u +%T))" || ko "pod non prêt en 180 s"
  kubectl get pod -n "$NS" "$POD" -o json > "$T/pod.json"
  jq -r '"     nœud \(.spec.nodeName) ; phase \(.status.phase) ; redémarrages \(.status.containerStatuses[0].restartCount) ; image \(.status.containerStatuses[0].image) ; imageID \(.status.containerStatuses[0].imageID)"' "$T/pod.json"
  [ "$(jq -r '.status.containerStatuses[0].imageID' "$T/pod.json")" = "$REG/$DEPOT_Z@$M" ] && ok "imageID = $REG/$DEPOT_Z@$M" || ko "imageID différent"
  echo "## contrôles par le proxy de l'API ($(date -u +%T))"
  proxy 8000 ping "$T/ping" && echo "     /ping : « $(cat "$T/ping") »" || ko "/ping : $(head -c 200 "$T/ping.err")"
  proxy 8002 api/version "$T/v.json" && echo "     /api/version : $(jq -c . "$T/v.json" | cut -c1-200)" || ko "/api/version : $(head -c 200 "$T/v.json.err")"
  proxy 8002 dashboard/ "$T/d.html" && echo "     /dashboard/ : $(stat -c %s "$T/d.html") octets" || ko "/dashboard/ : $(head -c 200 "$T/d.html.err")"
  local n=0 f
  for f in $(grep -oE '(\./)?assets/[A-Za-z0-9_.-]+\.js' "$T/d.html" | sed 's|^\./||' | sort -u) assets/scriptVerificationWorker-C9wwA5Qa.js; do
    n=$((n+1)); proxy 8002 "dashboard/$f" "$T/f" && cmp -s "$T/f" "$RW$W/$f" && ok "/dashboard/$f identique à webuiFinale" || ko "/dashboard/$f différent ou absent"
  done
  [ "$n" -ge 2 ] || ko "moins de 2 fichiers JS comparés ($n)"
  kubectl logs -n "$NS" "$POD" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > "$T/pod.log"
  echo "     journal : $(grep -c ' ERR ' "$T/pod.log" || true) ERR, $(grep -c ' WRN ' "$T/pod.log" || true) WRN, $(grep -c ' INF ' "$T/pod.log" || true) INF"
  grep -E ' (ERR|WRN) ' "$T/pod.log" | cut -c1-220 | sed 's/^/       /' | head -5
  echo "## témoins d'admission (dry-run serveur seulement)"
  sed "s|$REG/$DEPOT_Z@$M|$REG/$DEPOT_Z:3.7.16-complet|" "$T/pod.yaml" | sed "s/name: $POD$/name: $POD-temoin/" > "$T/t1.yaml"
  temoin t1 "image par étiquette" "image du Zot du PoC, par digest"
  sed '/limits:/s/, limits: {cpu: 500m, memory: 256Mi}//' "$T/pod.yaml" | sed "s/name: $POD$/name: $POD-temoin/" > "$T/t2.yaml"
  temoin t2 "pod sans limites" "limites de mémoire et de CPU obligatoires"
}

loki() { # requête instantanée LogQL, réponse « étiquette valeur » par série
  local body
  body=$(jq -nc --arg q "$1" --arg t "$(date -u +%s)000" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -sS -K - --cacert "$CA" -H 'Content-Type: application/json' -X POST "https://192.168.161.13:3001/api/ds/query" -d "$body" \
    | jq -r '[.results.A.frames[]? | select((.data.values | length) > 1) | "\(.schema.fields[1].labels | to_entries | map(.value) | join("/")) \(.data.values[1][0])"] | if length == 0 then "aucune série" else join(" ; ") end'
}
etape_loki() {
  echo "     journaux du pod (3 h) : $(loki "sum by (espace, pod) (count_over_time({source=\"pods\", espace=\"$NS\"} [3h]))")"
  echo "     audit de Zot, $DEPOT_Z (3 h) : $(loki "sum by (source) (count_over_time({source=\"audit-zot\"} |= \"$DEPOT_Z\" [3h]))")"
  echo "     audit de Kubernetes, espace $NS (3 h) : $(loki "sum by (source) (count_over_time({source=\"audit-k8s\"} |= \"$NS\" [3h]))")"
}

etape_verifier() { # provenance signée (cache-openbao) contre le manifeste relu anonymement dans Zot
  local E=$HOME/.cache/supply-chain-poc/nix-cache/cache-openbao/attestations/${OCI:11:32}.provenance.dsse.json
  [ -s "$E" ] || { ko "attestation absente : ${E##*/}"; return; }
  echo "     attestation : ${E##*/} ($(wc -c < "$E") octets) ; énoncé sha256 $(jq -r .payload "$E" | base64 -d | h16)…"
  curl -s --cacert "$CA" -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$REG_HOTE/v2/$DEPOT_Z/manifests/$M" > "$T/m.json"
  echo "     manifeste relu anonymement dans Zot : sha256:$(sha256sum < "$T/m.json" | cut -c1-64)"
  python3 -I "$ICI/b16-attester.py" verifier "$E" "$(cat "$ICI/cache/cle-publique-attestation.txt")" "$T/ossl" "$T/m.json" > "$T/v.out" 2>&1; local c=$?
  sed 's/^/     /' "$T/v.out"
  [ "$c" = 0 ] && grep -q 'VÉRIFIÉE' "$T/v.out" && grep -q "présent dans l'énoncé" "$T/v.out" \
    && ok "signature de supply-chain-attestation-1 vérifiée, digest du manifeste de Zot présent dans l'énoncé" || ko "vérification (code $c)"
  echo "## lien avec B36 : l'archive convertie est le sujet image de la provenance signée de B37"
  local C=$HOME/.cache/supply-chain-poc/nix-cache/cache-openbao A=/nix/store/95qpcgni6lbx3431792rwp93j2ps9c1h-traefik.tar.gz
  local E37=$C/attestations/95qpcgni6lbx3431792rwp93j2ps9c1h.provenance.dsse.json d nh hex a37
  d=$(jq -r .payload "$E" | base64 -d | jq -r --arg u "nix:$A" '.predicate.buildDefinition.resolvedDependencies[] | select(.uri == $u) | .digest.nixNarSha256')
  nh=$(sed -n 's/^NarHash: //p' "$C/${A:11:32}.narinfo"); hex=$(nix hash convert --hash-algo sha256 --to base16 "$nh")
  a37=$(jq -r .payload "$E37" | base64 -d | jq -r --arg p "$A" '.subject[] | select(.annotations.nixStorePath == $p) | .annotations.nixNarHash')
  a37=$(nix hash convert --hash-algo sha256 --to base16 "$a37")
  echo "     dépendance de B38 : ${d:0:16}… ; narinfo du cache : ${hex:0:16}… ; sujet image de B37 : ${a37:0:16}…"
  [ -n "$d" ] && [ "$d" = "$hex" ] && [ "$d" = "$a37" ] && ok "l'archive $A est une dépendance résolue de B38, de même NarHash que le narinfo et que le sujet signé de B37" \
    || ko "lien avec B36 rompu"
  python3 -I "$ICI/b16-attester.py" verifier "$E37" "$(cat "$ICI/cache/cle-publique-attestation.txt")" "$T/ossl37" "${RSRC_WEBUI:?}$A" > "$T/v37.out" 2>&1; c=$?
  sed 's/^/     B37 : /' "$T/v37.out"
  [ "$c" = 0 ] && grep -q 'VÉRIFIÉE' "$T/v37.out" && grep -q "présent dans l'énoncé" "$T/v37.out" && ok "enveloppe de B37 vérifiée à nouveau" || ko "enveloppe de B37 (code $c)"
}

etape_retour() {
  kubectl delete pod -n "$NS" "$POD" --ignore-not-found --wait=true < /dev/null && kubectl delete ns "$NS" --ignore-not-found --wait=true < /dev/null \
    && ok "pod et espace retirés ($(date -u +%T))" || ko "retrait"
}

case "${1:-}" in banc|pousser|pod|verifier|loki|retour) "etape_$1" ;; *) echo "étape inconnue : ${1:-}"; exit 2 ;; esac
echo "fin : $(date -u +%FT%TZ) ; $([ "$KO" = 0 ] && echo 'aucun KO' || echo 'KO présent(s)')"
exit "$KO"
