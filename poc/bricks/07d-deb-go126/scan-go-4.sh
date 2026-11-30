#!/usr/bin/env bash
# Copie 1.0.0-4 (R8 de resultats/revision-4-predictions.md), écrite à sec le 30/11/2026 par remplacements explicites de
# scan-go.sh, non modifié : cible portée du deb 1.0.0-3 734e2abd (en service depuis le 26/11) au deb 1.0.0-4 17cc214b.
# DI_AVANT = drop-in posé par scan-go.sh fraicheur le 26/11 (b00d83b5…, lu dans scan-go-fraicheur.log, pas relu sur la VM).
# Dossier de travail 07d/scan-go-4 et journaux scan-go-4-<étape> neufs : rien de la 1.0.0-3 n'est réécrit. Les commentaires
# d'origine ci-dessous décrivent la 1.0.0-3 : y lire 60f25f5c → 734e2abd et 734e2abd → 17cc214b.
# Brique 07d, étape 7 de la carte, partie scan : le CronJob scan/scan-sample-app-deb, puis fraicheur-scan et entrees-scan de
# sc-stockage, portés du deb en service 60f25f5c au deb neuf 734e2abd (étape 6). Écrit à sec le 26/11/2026. Modèles : 07c
# (scan-cible.sh pour le CronJob, bascule-scans.sh pour fraicheur-scan), non modifiés. Ordre imposé : le scan d'abord (un
# referrer de scan de 734e2abd doit exister avant que fraicheur-scan le vise), puis fraicheur-scan, puis entrees-scan.sh pose
# de la 07a (relit SCANS dans fraicheur-scan en place) et entrees-scan.sh verif.
#   sec        LECTURE (API en lecture et dry-run serveur, Zot en anonyme ; ni ssh ni écriture) : cible en place, CronJob rendu
#              (seules les valeurs IMAGE des conteneurs d'init changent), replace admis à blanc, référents de 734e2abd dans Zot
#   cible      CLUSTER, ACCORD NOMMÉ : CronJob remplacé (kubectl replace), un Job lancé à la main depuis le CronJob (pod du
#              scanner), lignes VEX|, SCAN|, PUBLIE| du Job ; referrer de scan publié pour 734e2abd
#   fraicheur  VM sc-stockage, ACCORD NOMMÉ (ssh et sudo, changement de configuration) : drop-in s6a-deb.conf relu (attendu : celui
#              posé par la 07c le 24/11), seul le digest du deb change, daemon-reload, un passage de fraicheur-scan ; horodatage
#              du deb = dernier scan de 734e2abd
# Retour arrière : CronJob de $T/avant.json (cible), sans metadata.resourceVersion (kubectl replace refuse une version périmée), et
# drop-in de $T/en-place.conf (fraicheur), reposés de la même façon, au choix du propriétaire. Réserve écrite d'avance : un kubectl replace ne laisse aucune trace dans Loki (pas d'audit de l'API), comme le
# patch de la ConfigMap de l'étape 6 ; le Job du scanner, lui, y écrit (espace scan). Le rejeu de zéro (s6a.sh, rejeu.sh) garde
# 60f25f5c jusqu'à la clôture (décision « Variante dans la 07d ») : il ramènerait ces cibles à 60f25f5c.
# Prédictions : resultats/revision-4-predictions.md (section R8), commitées avant tout lancement.
# Usage (racine du dépôt) : [ACCORD='…'] mise exec -- bash poc/bricks/07d-deb-go126/scan-go-4.sh <étape>   (journal : resultats/scan-go-4-<étape>[-n].log)
set -euo pipefail
export LC_ALL=C KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
h=$(cd "$(dirname "$0")" && pwd)
repo=$(git -C "$h" rev-parse --show-toplevel)
R=$h/resultats
O=$HOME/.cache/supply-chain-poc
T=$O/07d/scan-go-4
CA=$O/08/pki/ca-poc.crt
REG=192.168.161.13:5000
A=734e2abd6ea8db3c937776b58d139a56307b94396dac78ef1e89f87887bf6b97   # deb en service (1.0.0-3, depuis scan-go-cible.log du 26/11)
B=17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6   # deb 1.0.0-4 (construction-go-4-pipeline.log)
APP=f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7 # image sample-app en service (07c)
DI=/etc/systemd/system/fraicheur-scan.service.d/s6a-deb.conf
DI_AVANT=b00d83b510ccd494e6b0b3451bc7c8f681a4fd865a0fc72e47625603479d273c   # drop-in posé par scan-go.sh fraicheur (scan-go-fraicheur.log, 26/11)
SSH_OPTS=(-i "$O/08/ssh/id_ed25519" -o UserKnownHostsFile="$O/08/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
sur() { env -u SSH_AUTH_SOCK ssh "${SSH_OPTS[@]}" poc@192.168.161.13 "$@"; }   # sc-stockage
mkdir -p "$T"
ECARTS=0
attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
court() { sed -E 's/sha256:([0-9a-f]{12})[0-9a-f]*/sha256:\1…/g'; }
accord() { [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }; echo "accord du propriétaire, recopié : « $ACCORD »"; }
images() { kubectl get cronjob -n scan scan-sample-app-deb -o json < /dev/null | jq -r '[.spec.jobTemplate.spec.template.spec.initContainers[].env[]? | select(.name == "IMAGE") | .value | sub(".*@sha256:"; "") | .[0:8]] | join(",")'; }
referrers() { # dépôt digest type : nombre de referrers du type d'énoncé donné (annotation de cosign), lecture anonyme
  curl -fsS --cacert "$CA" "https://$REG/v2/$1/referrers/sha256:$2" | jq --arg t "$3" '[.manifests[]? | select(.annotations["dev.sigstore.bundle.predicateType"] == $t)] | length'; }
dernier_scan() { # digest : created du referrer de scan le plus récent (bascule-scans.sh de la 07c)
  curl -fsS --cacert "$CA" "https://$REG/v2/builds/scan/sample-app-deb/referrers/sha256:$1" | jq -r '[.manifests[]? | select(.annotations["dev.sigstore.bundle.predicateType"] == "https://supply-chain.example/scan/v1")
    | .annotations["org.opencontainers.image.created"]] | sort | .[-1] // "aucun"'; }
scans_en_place() { sur "systemctl show -p Environment --value $1.service" < /dev/null | tr ' ' '\n' | tr -d '"' | sed -n 's/^SCANS=//;/^builds\//p' | tr '\n' ' ' | sed 's/ $//'; }

rendre_cronjob() {
  kubectl get cronjob -n scan scan-sample-app-deb -o json < /dev/null > "$T/avant.json"
  jq --arg a "$A" --arg b "$B" '.spec.jobTemplate.spec.template.spec.initContainers |= map(.env |= (if . == null then . else map(if .name == "IMAGE" then .value |= sub($a; $b) else . end) end))' "$T/avant.json" > "$T/apres.json"
  attendu "C1 différences hors IMAGE" "$(diff <(jq -S 'del(.spec.jobTemplate.spec.template.spec.initContainers[].env)' "$T/avant.json") <(jq -S 'del(.spec.jobTemplate.spec.template.spec.initContainers[].env)' "$T/apres.json") | grep -c '^[<>]' || true)" 0
  attendu "C1 IMAGE rendues" "$(jq -r '[.spec.jobTemplate.spec.template.spec.initContainers[].env[]? | select(.name == "IMAGE") | .value | sub(".*@sha256:"; "") | .[0:8]] | join(",")' "$T/apres.json")" "17cc214b,17cc214b,17cc214b"
  attendu "C1 autres variables des conteneurs d'init inchangées" "$(diff <(jq -S '[.spec.jobTemplate.spec.template.spec.initContainers[].env[]? | select(.name != "IMAGE")]' "$T/avant.json") <(jq -S '[.spec.jobTemplate.spec.template.spec.initContainers[].env[]? | select(.name != "IMAGE")]' "$T/apres.json") | grep -c '^[<>]' || true)" 0
}

etape_sec() {
  attendu "C0 cible en place (analyser, attester, publier)" "$(images)" "734e2abd,734e2abd,734e2abd"
  echo "calendrier : $(kubectl get cronjob -n scan scan-sample-app-deb -o jsonpath='{.spec.schedule} suspendu={.spec.suspend} dernier={.status.lastScheduleTime}' < /dev/null)"
  rendre_cronjob
  kubectl replace --dry-run=server -f "$T/apres.json" < /dev/null > /dev/null; echo "C2 replace à blanc (serveur) : code $?"
  attendu "C3 referrers de scan de 17cc214b dans Zot" "$(referrers builds/scan/sample-app-deb "$B" https://supply-chain.example/scan/v1)" 0
  echo "C3 dernier scan de 734e2abd dans Zot : $(dernier_scan "$A")"
  echo "C3 manifestes de builds/vex/sample-app-deb référant 17cc214b : $(curl -fsS --cacert "$CA" "https://$REG/v2/builds/vex/sample-app-deb/referrers/sha256:$B" | jq '[.manifests[]?] | length')"
  echo "C3 Jobs du CronJob présents : $(kubectl get jobs -n scan -o json < /dev/null | jq -r '[.items[] | select(.metadata.ownerReferences[0].name? == "scan-sample-app-deb") | .metadata.name] | join(" ")')"
}

etape_cible() {
  local j pod
  accord
  attendu "C0 cible en place" "$(images)" "734e2abd,734e2abd,734e2abd"
  rendre_cronjob
  kubectl replace -f "$T/apres.json" < /dev/null > /dev/null; echo "replace : code $?"
  attendu "C4 cible après" "$(images)" "17cc214b,17cc214b,17cc214b"
  j=scan-sample-app-deb-07d-$(date -u +%H%M%S)
  kubectl create job -n scan --from=cronjob/scan-sample-app-deb "$j" < /dev/null > /dev/null; echo "job $j : code $?"
  kubectl wait -n scan "job/$j" --for=condition=complete --timeout=900s < /dev/null > /dev/null || echo "attente : code $?"
  echo "Job : $(kubectl get job -n scan "$j" -o json < /dev/null | jq -r '"début \(.status.startTime), fin \(.status.completionTime // "-"), réussi \(.status.succeeded // 0)"')"
  pod=$(kubectl get pods -n scan -l "job-name=$j" -o jsonpath='{.items[0].metadata.name}' < /dev/null)
  kubectl logs -n scan "$pod" --all-containers < /dev/null 2> /dev/null | grep -E '^(VEX|REPLI|SCAN|PUBLIE)\|' | cut -c1-260 > "$T/lignes" || true
  sed 's/^/  /' "$T/lignes"
  mesure "C5 Job réussi" "$(kubectl get job -n scan "$j" -o jsonpath='{.status.succeeded}' < /dev/null)" 1
  mesure "C5 VEX| : aucun document pour 17cc214b" "$(grep -c '^VEX|0 énoncé(s) vérifié(s), 0 retenu(s), 0 rejeté(s)|sc-stockage.poc.test:5000/builds/vex/sample-app-deb|cosign code 1' "$T/lignes" || true)" 1
  mesure "C6 SCAN| : deb neuf, 5 vulnérabilités, 0 KEV, 0 écartée par un VEX" "$(grep -c "^SCAN|sc-stockage.poc.test:5000/builds/sample-app-deb@sha256:$B, 5 vulnérabilités, 0 KEV, 0 écartée(s) par un VEX" "$T/lignes" || true)" 1
  mesure "C6 PUBLIE| : scan publié, referrer de 17cc214b" "$(grep -c "^PUBLIE|.*referrer de sha256:$B" "$T/lignes" || true)" 1
  mesure "C7 referrers de scan de 17cc214b dans Zot (anonyme)" "$(referrers builds/scan/sample-app-deb "$B" https://supply-chain.example/scan/v1)" 1
  echo "C7 dernier scan de 17cc214b dans Zot : $(dernier_scan "$B")"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

etape_fraicheur() {
  local t
  accord
  attendu "F0 au moins un scan de 17cc214b dans Zot (étape cible faite)" "$( [ "$(dernier_scan "$B")" != aucun ] && echo oui || echo non)" oui
  sur "cat $DI" < /dev/null > "$T/en-place.conf"
  attendu "F1 drop-in en place = celui du 26/11 (scan-go-fraicheur.log)" "$(sha256sum < "$T/en-place.conf" | cut -c1-64)" "$DI_AVANT"
  attendu "F1 SCANS de fraicheur-scan en place" "$(scans_en_place fraicheur-scan)" "builds/scan/sample-app@sha256:$APP builds/scan/sample-app-deb@sha256:$A"
  attendu "F1 SCANS de entrees-scan en place" "$(scans_en_place entrees-scan)" "builds/scan/sample-app@sha256:$APP builds/scan/sample-app-deb@sha256:$A"
  sed "s#builds/scan/sample-app-deb@sha256:$A\"#builds/scan/sample-app-deb@sha256:$B\"#" "$T/en-place.conf" > "$T/s6a-deb.conf"
  diff "$T/en-place.conf" "$T/s6a-deb.conf" | court | sed 's/^/  /' || true
  attendu "F2 lignes changées par le rendu" "$(diff "$T/en-place.conf" "$T/s6a-deb.conf" | grep -c '^>' || true)" 1
  sur "if [ -e /tmp/scan-go ]; then find /tmp/scan-go -delete; fi; mkdir -m 0700 /tmp/scan-go" < /dev/null
  env -u SSH_AUTH_SOCK scp -q "${SSH_OPTS[@]}" "$T/s6a-deb.conf" poc@192.168.161.13:/tmp/scan-go/ < /dev/null
  sur "sudo bash -s" <<'EOS'
set -euo pipefail
install -m 0644 /tmp/scan-go/s6a-deb.conf /etc/systemd/system/fraicheur-scan.service.d/s6a-deb.conf
find /tmp/scan-go -delete
systemctl daemon-reload
systemctl start fraicheur-scan.service
EOS
  mesure "F3 drop-in installé identique au rendu" "$(sur "sha256sum $DI" < /dev/null | cut -c1-64)" "$(sha256sum < "$T/s6a-deb.conf" | cut -c1-64)"
  mesure "F3 SCANS de fraicheur-scan en place" "$(scans_en_place fraicheur-scan)" "builds/scan/sample-app@sha256:$APP builds/scan/sample-app-deb@sha256:$B"
  mesure "F3 résultat du passage de fraicheur-scan" "$(sur "systemctl show -p Result --value fraicheur-scan.service" < /dev/null)" success
  mesure "F3 timer de fraicheur-scan actif" "$(sur "systemctl is-active fraicheur-scan.timer" < /dev/null)" active
  echo "## fraicheur-scan.prom après le passage"
  sur "cat /etc/fichiers-metriques/fraicheur-scan.prom" < /dev/null | court | sed 's/^/  /'
  t=$(sur "cat /etc/fichiers-metriques/fraicheur-scan.prom" < /dev/null | sed -n 's/^scan_dernier_referrer_timestamp_seconds{depot="builds\/scan\/sample-app-deb"} //p')
  mesure "F4 horodatage du deb = dernier scan de 17cc214b" "$(date -u -d "@${t%.*}" +%FT%TZ)" "$(dernier_scan "$B")"
  echo "suite : entrees-scan.sh pose de la 07a (relit SCANS dans fraicheur-scan), puis entrees-scan.sh verif"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

for e in "$@"; do
  j=$R/scan-go-4-$e.log; k=2
  while [ -e "$j" ]; do j=$R/scan-go-4-$e-$k.log; k=$((k + 1)); done
  case $e in
    sec|cible|fraicheur) { echo "# scan-go-4.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), journal ${j##*/}"; "etape_$e"; } 2>&1 \
      | sed -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | tee "$j"
      rc=${PIPESTATUS[0]}; sed -i "s#$HOME#~#g" "$j"; [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
