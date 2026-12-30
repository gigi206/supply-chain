#!/usr/bin/env bash
# shellcheck disable=SC2154   # REG, REG_HOTE… : commun.sh de la 08
# Brique 21, étape D : scan de caddy dans le cluster, une fois. Job et scanner.sh corrigé rendus par caddy-scan.sh (rendre). La ConfigMap
# scan-config, celle des scans planifiés, est lue et jamais modifiée : le job de caddy a la sienne, scan-config-caddy-N.
# Prédictions : resultats/d8-cluster-predictions.md. Étapes, chacune sur ACCORD nommé, sauf sec :
#   sec      hôte seul : objets relus, rien n'est envoyé
#   lancer   avant toute création : âge de la base Grype, et relecture jouée en témoin sur le dernier scan de sample-app ; puis
#            ConfigMap scan-config-caddy-N et Job scan-caddy-N créés (gardés ; le Job s'efface seul après une heure) ; journaux
#   verifier rien n'est créé, rejouable : attestation nommée par le job, relue en anonyme dans Zot, vérifiée par la clé du scanner,
#            puis règles de la porte sur le scan, sur l'hôte
#   grafana  journaux du job et écriture de poc-scan ; filtre témoin des Events (réserve Y-13 de d7-pose-predictions.md)
# Usage (racine du dépôt) : ACCORD='…' DISTRO=rke2 mise exec -- bash poc/bricks/21-applications/caddy-scan-cluster.sh <étape>
#   journal : resultats/caddy-scan-cluster-<étape>.log, refusé s'il existe (le renommer en -passageN) ; reprise de lancer : PASSAGE=N
#   crée scan-caddy-N et scan-config-caddy-N ; les lectures suivantes prennent le même PASSAGE
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
P07=$h/../07a-sbom-grype
. "$here/commun.sh"
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
R=$h/resultats
C=$HOME/.cache/supply-chain-poc
T=$C/21/caddy-scan          # job.yaml, job.json, scanner.sh rendus ; travail de ce script
CA=$C/08/pki/ca-poc.crt
GRAF=https://${REG_HOTE%:*}:3001
IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")
[[ ${PASSAGE:-1} =~ ^[1-9][0-9]*$ ]] || { echo "PASSAGE : chiffres seulement" >&2; exit 2; }
N=${PASSAGE:-1}                                   # reprise : objets de noms neufs, ceux du passage raté sont gardés
JOB=scan-caddy-$N CM=scan-config-caddy-$N DEPOT=builds/scan/caddy PREDICAT=https://supply-chain.example/scan/v1
IMG=$(sed -n "s#^IMAGE : $REG/\(builds/caddy@sha256:[0-9a-f]\{64\}\)\$#\1#p" "$R/caddy-plateforme-construire.log")
D=${IMG#*@}
TEMOIN=sha256:f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7   # sample-app f5e6bcb0 : scans signés du calendrier, pour jouer la relecture
ECARTS=0
echec() { echo "KO   $*" >&2; exit 1; }
attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || echec "$1 : $2 (attendu : $3)"; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
accord() { [ -n "${ACCORD:-}" ] || echec "accord nommé absent (ACCORD='…')"; echo "accord du propriétaire, recopié : « $ACCORD »"; }
bilan() { [ "$ECARTS" = 0 ] && echo "bilan : tout OK" || echec "$ECARTS écart(s)"; }
sha() { sha256sum | cut -c1-16; }
lire() { curl -q -fsS --max-time 30 --cacert "$CA" "$@"; }   # lecture anonyme de Zot

rendus() { # ce qui sera envoyé vient bien du rendu consigné
  local l
  l=$(grep -h '^# fin .*bilan : tout OK' "$R"/caddy-scan-rendre*.log | sort | tail -1)   # la ligne commence par sa date
  attendu "job.yaml : empreinte du dernier rendu consigné" "$(sha < "$T/job.yaml")" "$(sed -n 's/.*job\.yaml, sha256 \([0-9a-f]\{16\}\).*/\1/p' <<< "$l")"
  attendu "scanner.sh : empreinte du dernier rendu consigné" "$(sha < "$T/scanner.sh")" "$(sed -n 's/.*scanner\.sh \([0-9a-f]\{16\}\)$/\1/p' <<< "$l")"
  sed -e "s/^  name: scan-caddy-1\$/  name: $JOB/" -e "s/^          name: scan-config-caddy\$/          name: $CM/" "$T/job.yaml" > "$T/job-$N.yaml"
  yq -o=json "$T/job-$N.yaml" > "$T/job-$N.json"
  attendu "job : ConfigMap montée" "$(jq -r '[.spec.template.spec.volumes[] | .configMap.name // empty] | join(",")' "$T/job-$N.json")" "$CM"
  attendu "job : nom, espace, image" "$(jq -r '[.metadata.name, .metadata.namespace, (.spec.template.spec.initContainers[] | select(.name == "analyser") | .env[] | select(.name == "IMAGE") | .value)] | join(" ")' "$T/job-$N.json")" "$JOB scan $REG/$IMG"
  attendu "job : dépôt de sortie" "$(jq -r '.spec.template.spec.initContainers[] | select(.name == "publier") | .env[] | select(.name == "DEPOT") | .value' "$T/job-$N.json")" "$REG/$DEPOT"
}
nb_scans() { # dépôt digest : attestations de scan listées par Zot (0 si le dépôt n'existe pas encore)
  curl -q -sS --max-time 30 --cacert "$CA" "https://$REG_HOTE/v2/$1/referrers/$2" | jq --arg p "$PREDICAT" '[(.manifests // [])[] | select(.annotations["dev.sigstore.bundle.predicateType"] == $p)] | length'
}
verif() { # bundle clé digest
  cosign verify-blob-attestation --bundle "$1" --new-bundle-format --key "$2" --insecure-ignore-tlog --type "$PREDICAT" --digest "${3#sha256:}" --digestAlg sha256 > "$T/v.out" 2>&1 && echo acceptée || echo refusée
}
relire() { # dépôt, digest de l'image, digest du manifeste, dossier neuf ou vidé : attestation relue et vérifiée ; énoncé dans <dossier>/enonce.json
  local dep=$1 img=$2 man=$3 o=$4 couche
  mkdir -p "$o"
  lire "https://$REG_HOTE/v2/$dep/referrers/$img" > "$o/referrers.json"
  attendu "manifeste listé parmi les référents de l'image" "$(jq --arg d "$man" --arg p "$PREDICAT" '[.manifests[] | select(.digest == $d and .annotations["dev.sigstore.bundle.predicateType"] == $p)] | length' "$o/referrers.json")" 1
  lire -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$REG_HOTE/v2/$dep/manifests/$man" > "$o/manifeste.json"
  attendu "empreinte du manifeste" "sha256:$(sha256sum < "$o/manifeste.json" | cut -c1-64)" "$man"
  attendu "sujet du manifeste" "$(jq -r .subject.digest "$o/manifeste.json")" "$img"
  couche=$(jq -r '.layers[0].digest' "$o/manifeste.json")
  lire "https://$REG_HOTE/v2/$dep/blobs/$couche" > "$o/scan.bundle.json"
  attendu "empreinte du bundle" "sha256:$(sha256sum < "$o/scan.bundle.json" | cut -c1-64)" "$couche"
  attendu "signature, clé du scanner" "$(verif "$o/scan.bundle.json" "$P07/resultats/scanner-cle-publique.pem" "$img")" acceptée
  attendu "contre-épreuve, autre digest" "$(verif "$o/scan.bundle.json" "$P07/resultats/scanner-cle-publique.pem" "$(printf '0%.0s' {1..64})")" refusée
  attendu "contre-épreuve, clé de Chains" "$(verif "$o/scan.bundle.json" "$here/resultats/chains-cle-publique.pem" "$img")" refusée
  jq -r .dsseEnvelope.payload "$o/scan.bundle.json" | base64 -d > "$o/enonce.json"
  jq -r '.predicate | "scan du \(.scannedAt) ; base du \(.scanner.db.built) ; \(.vulnerabilities | length) avis ; KEV \([.vulnerabilities[] | select(.kev)] | length) ; malveillants \(.malicious | length)"' "$o/enonce.json"
}
base_recente() { # âge de la base que scanner.sh prendra (tag daté le plus récent) : la porte refuse au-delà de 3 jours
  local t c a
  t=$(lire "https://$REG_HOTE/v2/vulndb/grype/tags/list" | jq -r '.tags[]' | grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' | sort | tail -1)
  c=$(lire -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$REG_HOTE/v2/vulndb/grype/manifests/$t" | jq -r '.annotations["org.opencontainers.image.created"]')
  a=$(( ($(date -u +%s) - $(date -u -d "$c" +%s)) / 3600 ))
  attendu "base $t, construite le $c, il y a $a h : 71 h au plus" "$([ "$a" -le 71 ] && echo oui || echo non)" oui
}
cm_caddy() { # ConfigMap de caddy (stdout) depuis scan-config ($1, JSON) : même contenu, scanner.sh corrigé
  jq --rawfile s "$T/scanner.sh" --arg n "$CM" '{apiVersion: "v1", kind: "ConfigMap", metadata: {name: $n, namespace: "scan"}, data: (.data | .["scanner.sh"] = $s)}' "$1"
}
juger_scan() { # énoncé [digest jugé] : codes de refus des règles de la porte sur le scan (scan.rego et ses seuils), ec sur l'hôte
  local j=$T/juger dj=${2:-$D}
  mkdir -p "$j"
  jq --arg d "${dj#sha256:}" '{digest: $d, statements: [.]}' "$1" > "$j/input.json"
  yq -o=json '.sources[0].ruleData | {"rule_data__configuration__": .}' "$P07/politique/porte/policy-scan.yaml" > "$j/data.json"
  ec opa eval -f json -d "$P07/politique/porte/scan.rego" -d "$j/data.json" -i "$j/input.json" 'data.scan.deny' \
    | jq -r '[.result[0].expressions[0].value[]?.code] | unique | join(",")'
}

etape_sec() {
  local x
  rendus
  jq -n --rawfile s "$P07/politique/scanner.sh" '{data: {"scanner.sh": $s, "ca-poc.crt": "x", "scanner.pub": "y", "vex.pub": "z"}}' > "$T/faux-cm.json"
  cm_caddy "$T/faux-cm.json" > "$T/faux-cm-caddy.json"
  attendu "ConfigMap de caddy : clés" "$(jq -r '.data | keys | join(",")' "$T/faux-cm-caddy.json")" "ca-poc.crt,scanner.pub,scanner.sh,vex.pub"
  attendu "ConfigMap de caddy : scanner.sh corrigé" "$(jq -j '.data["scanner.sh"]' "$T/faux-cm-caddy.json" | sha)" "$(sha < "$T/scanner.sh")"
  for x in $LIGNES ABSENTE; do attendu "expression pour $x" "$(expr_job "$x")" '{espace="scan", conteneur=~"source|analyser|attester|publier"} |~ "'"$x"'[|]"'; done
  # règles de la porte sur un vrai prédicat de scan (sample-app, archivé par la 07a) : trop ancien et autre sujet, puis cas fabriqués
  jq -n --slurpfile p "$P07/resultats/g4-scan-predicat.json" --arg d "${D#sha256:}" --arg t "$(date -u +%FT%TZ)" \
    '{predicateType: "https://supply-chain.example/scan/v1", subject: [{digest: {sha256: $d}}], predicate: ($p[0] | .scannedAt = $t | .scanner.db.built = $t)}' > "$T/bon.json"
  attendu "règles : prédicat récent, sans KEV" "$(juger_scan "$T/bon.json")" ""
  jq '.predicate.vulnerabilities[0].kev = true' "$T/bon.json" > "$T/kev.json"
  attendu "règles : une KEV" "$(juger_scan "$T/kev.json")" scan.kev_without_vex
  jq '.predicate.scanner.db.built = "2026-12-01T00:00:00Z"' "$T/bon.json" > "$T/base.json"
  attendu "règles : base trop ancienne" "$(juger_scan "$T/base.json")" scan.base_recente
  jq '.subject[0].digest.sha256 = "0"' "$T/bon.json" > "$T/sujet.json"
  attendu "règles : autre sujet" "$(juger_scan "$T/sujet.json")" scan.scan_present
  bilan
}

etape_lancer() {
  local e="" c nb tem
  accord; rendus
  kubectl get cm -n scan scan-config -o json < /dev/null > "$T/cm.json"
  attendu "scan-config en service : scanner.sh du dépôt" "$(jq -j '.data["scanner.sh"]' "$T/cm.json" | sha)" "$(git -C "$h" show HEAD:poc/bricks/07a-sbom-grype/politique/scanner.sh | sha)"
  attendu "$CM et $JOB absents" "$(kubectl get cm,job -n scan -o name < /dev/null | grep -cE "/($CM|$JOB)\$" || true)" 0
  base_recente
  echo "## témoin : relecture jouée sur le dernier scan de sample-app"
  lire "https://$REG_HOTE/v2/builds/scan/sample-app/referrers/$TEMOIN" > "$T/temoin.json"
  tem=$(jq -r --arg p "$PREDICAT" '[.manifests[] | select(.annotations["dev.sigstore.bundle.predicateType"] == $p)] | sort_by(.annotations["org.opencontainers.image.created"]) | last | .digest' "$T/temoin.json")
  relire builds/scan/sample-app "$TEMOIN" "$tem" "$T/temoin"
  echo "règles de la porte sur ce scan (relevé) : refus « $(juger_scan "$T/temoin/enonce.json" "$TEMOIN") »"
  echo "## caddy"
  nb=$(nb_scans "$DEPOT" "$D"); [[ $nb =~ ^[0-9]+$ ]] || echec "attestations de scan de caddy illisibles dans Zot"
  echo "attestations de scan de caddy dans Zot, avant : $nb"; echo "$nb" > "$T/nb-avant-$N"
  jq -r '.data | to_entries[] | "\(.key) \(.value | @base64)"' "$T/cm.json" | sha > "$T/cm.avant"
  cm_caddy "$T/cm.json" > "$T/cm-caddy.json"
  kubectl create --dry-run=server -f "$T/cm-caddy.json" > /dev/null || echec "dry-run de la ConfigMap refusé"
  kubectl create --dry-run=server -f "$T/job-$N.yaml" > /dev/null || echec "dry-run du Job refusé"
  echo "OK   dry-run serveur : ConfigMap et Job admis"
  kubectl create -f "$T/cm-caddy.json"; kubectl create -f "$T/job-$N.yaml"
  echo "$JOB créé à $(date -u +%FT%TZ), uid $(kubectl get job -n scan "$JOB" -o jsonpath='{.metadata.uid}')"
  set +e
  for _ in $(seq 360); do   # 30 min : durée maximale du job
    e=$(kubectl get job -n scan "$JOB" -o jsonpath='{.status.succeeded}/{.status.failed}' < /dev/null)
    case $e in 1/*|*/1) break ;; esac
    sleep 5
  done
  for c in source analyser jetons attester publier revocation; do
    kubectl logs -n scan "job/$JOB" -c "$c" < /dev/null > "$T/$c-$N.log" 2>&1
    case $c in
      jetons|revocation) echo "### $c : $(wc -l < "$T/$c-$N.log") ligne(s), non recopiées" ;;
      *) echo "### $c"; cut -c1-300 "$T/$c-$N.log" | sed 's/^/  /' ;;
    esac
  done
  mesure "scan-config inchangée" "$(kubectl get cm -n scan scan-config -o json < /dev/null | jq -r '.data | to_entries[] | "\(.key) \(.value | @base64)"' | sha)" "$(cat "$T/cm.avant")"
  echo "gardés : ConfigMap $CM ; Job $JOB (effacé seul après une heure)"
  mesure "job en succès" "${e%%/*}" 1
  set -e
  bilan
}
etape_verifier() { # rien n'est créé ; journaux du job relevés par lancer
  local man
  accord
  attendu "commit de la source" "$(sed -n 's/^SOURCE|commit \([0-9a-f]*\),.*/\1/p' "$T/source-$N.log")" "$(cd "$repo" && python3 -I poc/bricks/21-applications/applications.py source caddy | jq -r .git.revision)"
  attendu "version de caddy exigée et trouvée au SBOM" "$(grep -c '^VERSION|pkg:golang/github.com/caddyserver/caddy@v2.11.9#v2 présente' "$T/analyser-$N.log" || true)" 1
  attendu "attestations de scan de caddy : une de plus" "$(nb_scans "$DEPOT" "$D")" "$(( $(cat "$T/nb-avant-$N") + 1 ))"
  man=$(sed -n 's/^PUBLIE|[^@]*@\(sha256:[0-9a-f]*\),.*/\1/p' "$T/publier-$N.log")
  relire "$DEPOT" "$D" "$man" "$T/relue-$N"
  jq -r '.predicate.vulnerabilities[] | "  \(.id) \(.severity) kev=\(.kev)"' "$T/relue-$N/enonce.json" | sort | uniq
  mesure "règles de la porte sur le scan (hôte) : refus" "$(juger_scan "$T/relue-$N/enonce.json")" ""
  cp "$T/relue-$N/scan.bundle.json" "$R/caddy-scan.bundle.json"
  bilan
}

graf() { # expression début fin (secondes) : nombre de lignes, jamais le corps de la réponse (reprise de caddy-porte-reelle.sh)
  printf 'user = "auditeur:%s"\n' "$(cat "$C/08/secrets/grafana-auditeur.password")" \
    | curl -q -sS -K - --max-time 30 --cacert "$CA" "$GRAF/api/ds/query" -H 'Content-Type: application/json' \
      -d "$(jq -nc --arg e "sum(count_over_time($1 [$(( $3 - $2 + 60 ))s]))" --arg f "$(( ($2 - 60) * 1000 ))" --arg t "$(( ($3 + 60) * 1000 ))" \
        '{queries:[{refId:"A",datasource:{uid:"loki"},expr:$e,queryType:"instant"}],from:$f,to:$t}')" \
    | jq -r 'if .results.A.status == 200 then ([.results.A.frames[]? | (.data.values[1] // [])[-1]] | add // 0) else "illisible" end'
}
fenetre() { # journal : « début fin » en secondes
  local d f
  d=$(sed -n '1s/^# .*, \([0-9-]\{10\}T[0-9:]\{8\}Z\),.*/\1/p' "$1"); f=$(sed -n 's/^# fin \([0-9-]\{10\}T[0-9:]\{8\}Z\).*/\1/p' "$1" | tail -1)
  [ -n "$d" ] && [ -n "$f" ] || echec "fenêtre illisible dans ${1##*/}"
  echo "$(date -u -d "$d" +%s) $(date -u -d "$f" +%s)"
}
LIGNES="SOURCE VERSION SCAN ATTESTATION PUBLIE"
expr_job() { echo "{espace=\"scan\", conteneur=~\"source|analyser|attester|publier\"} |~ \"$1[|]\""; }   # [|] : aucun échappement à compter ; pas d'ancre, sans précédent ici
positif() { [[ $1 =~ ^[0-9]+$ ]] && [ "$1" -gt 0 ] && echo oui || echo non; }
etape_grafana() {
  local d f n x
  accord
  read -r d f < <(fenetre "$R/caddy-scan-cluster-lancer.log")
  for x in $LIGNES; do
    n=$(graf "$(expr_job "$x")" "$d" "$f")
    mesure "ligne $x du job lue ($n)" "$(positif "$n")" oui
  done
  mesure "lignes du job, filtre témoin (mot absent)" "$(graf "$(expr_job ABSENTE)" "$d" "$f")" 0
  n=$(graf "{noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$DEPOT\" |= \"poc-scan\"" "$d" "$f"); mesure "écriture de poc-scan sous $DEPOT, audit de Zot ($n)" "$(positif "$n")" oui
  read -r d f < <(fenetre "$R/caddy-pose-pose.log")
  n=$(graf '{source="evenements-k8s"} |= "porte-21-pose-"' "$d" "$f"); mesure "Events de la pose, filtre réel ($n)" "$(positif "$n")" oui
  mesure "Events de la pose, filtre témoin (chaîne absente)" "$(graf '{source="evenements-k8s"} |= "porte-21-absente-"' "$d" "$f")" 0
  bilan
}

e=${1:-}
case $e in sec|lancer|verifier|grafana) ;; *) echo "usage : $0 <sec|lancer|verifier|grafana>" >&2; exit 2 ;; esac
j=$R/caddy-scan-cluster-$e.log
[ ! -e "$j" ] || { echo "KO   journal existant ${j##*/} : le renommer en -passageN d'abord" >&2; exit 1; }
set +e   # la ligne « # fin » est écrite même si l'étape échoue
( set -e; echo "# caddy-scan-cluster.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"; "etape_$e" ) 2>&1 \
  | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" | sed -u "s#$IP_RE#[adresse du registre]#g" | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
rc=${PIPESTATUS[0]}
set -e
echo "# fin $(date -u +%FT%TZ), code $rc" | tee -a "$j"
exit "$rc"
