#!/usr/bin/env bash
# Brique 15, complément de J6 : trois voies S3 de l'administrateur. Accord du propriétaire : « Complément puis retrait »,
# 04/12/2026 (21:10:37Z), sur la question « Je fais le complément S3 (3 voies de l'admin), puis le retrait complet ? ».
# Prédictions E1 à E5 : resultats/j6b-predictions.md. Modèle : j6-seuil.sh (port-forward, clés par -K effacées à la sortie,
# codes HTTP et S3 seuls). Bucket archive-essai-2 avec Object Lock ; objet verrouille déposé par l'administrateur, COMPLIANCE,
# échéance serveur + 180 s ; suspension du versionnement, désactivation du verrou, rétention par défaut GOVERNANCE, règle de
# cycle de vie ; après chaque voie, effacement de la version verrouillée ; après l'échéance, vidage et suppression du bucket.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/j6b-voies.sh
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/j6b
NS=rook-ceph
B=archive-essai-2
U=http://127.0.0.1:18080
DUREE=180
REGION=us-east-1
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
mkdir -p "$R" "$T"
ko=0
PF=

fin() {
  [ -n "$PF" ] && kill "$PF" 2>/dev/null
  find "$T" -maxdepth 1 -name 'acces-*.conf' -delete
  echo "# fichiers d'accès effacés : $(find "$T" -maxdepth 1 -name 'acces-*.conf' | wc -l) restant(s) ; port-forward arrêté"
}
verdict() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; ko=1; fi; }
s3() {
  local qui=$1 m=$2 p=$3; shift 3
  local verbe=(-X "$m") c; [ "$m" = HEAD ] && verbe=(--head)
  c=$(curl -sS -K "$T/acces-$qui.conf" --aws-sigv4 "aws:amz:$REGION:s3" "${verbe[@]}" -o "$T/corps" -D "$T/entetes" -w '%{http_code}' "$@" "$U$p" 2> "$T/curl.err")
  printf '%s %s' "$c" "$(grep -o '<Code>[^<]*</Code>' "$T/corps" 2>/dev/null | head -1 | sed 's/<[^>]*>//g' || true)"
}
entete() { grep -i "^$1:" "$T/entetes" | head -1 | cut -d' ' -f2- | tr -d '\r'; }
md5() { openssl md5 -binary "$1" | base64; }
heure_serveur() { s3 administrateur HEAD / >/dev/null; date -u -d "$(entete Date)" +%s; }
envoyer() { # méthode chemin fichier ; corps avec Content-MD5, par l'administrateur
  s3 administrateur "$1" "$2" --data-binary "@$3" -H "Content-MD5: $(md5 "$3")"
}
tenue() { # libellé : la version verrouillée reste ineffaçable
  verdict "$1, effacement de la version verrouillée ensuite" "$(s3 administrateur DELETE "/$B/verrouille?versionId=$V")" "403 AccessDenied"
}

etape_prep() {
  local qui ak sk svc i
  svc=$(kubectl -n "$NS" get svc -l app=rook-ceph-rgw -o jsonpath='{.items[0].metadata.name}' </dev/null)
  kubectl -n "$NS" port-forward "svc/$svc" 18080:80 </dev/null > "$T/port-forward.log" 2>&1 &
  PF=$!
  for i in $(seq 30); do curl -s -o /dev/null "$U/" && break; sleep 1; done
  echo "port-forward vers $svc prêt après $i s"
  for qui in administrateur; do
    kubectl -n "$NS" get secret "rook-ceph-object-user-archive-$qui" -o json </dev/null > "$T/secret.json"
    ak=$(jq -r '.data.AccessKey' "$T/secret.json" | base64 -d); sk=$(jq -r '.data.SecretKey' "$T/secret.json" | base64 -d)
    (umask 077 && printf 'user = "%s:%s"\n' "$ak" "$sk" > "$T/acces-$qui.conf")
    find "$T" -maxdepth 1 -name secret.json -delete
  done
  unset ak sk
  echo "bucket $B avec Object Lock : $(s3 administrateur PUT "/$B" -H 'x-amz-bucket-object-lock-enabled: true')"
  ECHEANCE=$(date -u -d "@$(( $(heure_serveur) + DUREE ))" +%Y-%m-%dT%H:%M:%SZ)
  printf 'verrouille, brique 15, complément de J6\n' > "$T/verrouille.txt"
  echo "pose de verrouille (COMPLIANCE jusqu'à $ECHEANCE) : $(s3 administrateur PUT "/$B/verrouille" --data-binary "@$T/verrouille.txt" -H "Content-MD5: $(md5 "$T/verrouille.txt")" -H 'x-amz-object-lock-mode: COMPLIANCE' -H "x-amz-object-lock-retain-until-date: $ECHEANCE")"
  V=$(entete x-amz-version-id); echo "version $V"
  s3 administrateur GET "/$B/verrouille?retention&versionId=$V" >/dev/null
  RET0=$(grep -o '<Mode>[^<]*\|<RetainUntilDate>[^<]*' "$T/corps" | sed 's/.*>//' | tr '\n' ' ')
  echo "rétention lue : $RET0"
  tenue "témoin de départ"
}

etape_voies() {
  local r
  echo "## E1 : suspension du versionnement"
  printf '<VersioningConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><Status>Suspended</Status></VersioningConfiguration>' > "$T/versionnement.xml"
  r=$(envoyer PUT "/$B?versioning" "$T/versionnement.xml"); echo "  réponse : $r"
  [ "${r%% *}" -ge 400 ] 2>/dev/null && echo "OK   E1 refusée" || { echo "KO   E1 acceptée"; ko=1; }
  s3 administrateur GET "/$B?versioning" >/dev/null; echo "  versionnement relu : $(grep -o '<Status>[^<]*' "$T/corps" | sed 's/.*>//')"
  tenue "E1"
  echo "## E2 : désactivation du verrou du bucket"
  printf '<ObjectLockConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/"></ObjectLockConfiguration>' > "$T/verrou-vide.xml"
  r=$(envoyer PUT "/$B?object-lock" "$T/verrou-vide.xml"); echo "  réponse : $r"
  [ "${r%% *}" -ge 400 ] 2>/dev/null && echo "OK   E2 refusée" || echo "--   E2 acceptée : configuration relue ci-dessous"
  s3 administrateur GET "/$B?object-lock" >/dev/null; echo "  ObjectLockEnabled relu : $(grep -o '<ObjectLockEnabled>[^<]*' "$T/corps" | sed 's/.*>//')"
  tenue "E2"
  echo "## E3 : rétention par défaut GOVERNANCE d'un jour"
  printf '<ObjectLockConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><ObjectLockEnabled>Enabled</ObjectLockEnabled><Rule><DefaultRetention><Mode>GOVERNANCE</Mode><Days>1</Days></DefaultRetention></Rule></ObjectLockConfiguration>' > "$T/verrou-defaut.xml"
  r=$(envoyer PUT "/$B?object-lock" "$T/verrou-defaut.xml"); echo "  réponse : $r"
  s3 administrateur GET "/$B/verrouille?retention&versionId=$V" >/dev/null
  verdict "E3 rétention de l'objet déjà déposé inchangée" "$(grep -o '<Mode>[^<]*\|<RetainUntilDate>[^<]*' "$T/corps" | sed 's/.*>//' | tr '\n' ' ')" "$RET0"
  tenue "E3"
  echo "## E4 : règle de cycle de vie (versions anciennes et courantes expirées après un jour)"
  printf '<LifecycleConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><Rule><ID>expire</ID><Filter><Prefix></Prefix></Filter><Status>Enabled</Status><Expiration><Days>1</Days></Expiration><NoncurrentVersionExpiration><NoncurrentDays>1</NoncurrentDays></NoncurrentVersionExpiration></Rule></LifecycleConfiguration>' > "$T/cycle.xml"
  r=$(envoyer PUT "/$B?lifecycle" "$T/cycle.xml"); echo "  réponse : $r"
  echo "  règle relue : $(s3 administrateur GET "/$B?lifecycle") ; $(grep -c '<Rule>' "$T/corps") règle(s)"
  tenue "E4"
}

etape_fin() {
  local fin_s debut maintenant
  fin_s=$(date -u -d "$ECHEANCE" +%s); debut=$(date +%s)
  while :; do
    maintenant=$(heure_serveur); [ "$maintenant" -gt $(( fin_s + 5 )) ] && break
    [ $(( $(date +%s) - debut )) -lt 600 ] || { echo "KO   échéance jamais atteinte"; ko=1; return; }
    sleep 20
  done
  echo "échéance passée (heure du serveur $(date -u -d "@$maintenant" +%Y-%m-%dT%H:%M:%SZ), attente de $(( $(date +%s) - debut )) s)"
  verdict "E5 effacement de la version après l'échéance" "$(s3 administrateur DELETE "/$B/verrouille?versionId=$V" | cut -d' ' -f1)" 204
  s3 administrateur GET "/$B?versions" >/dev/null; echo "versions restantes : $(grep -c '<VersionId>' "$T/corps")"
  verdict "E5 bucket supprimé" "$(s3 administrateur DELETE "/$B" | cut -d' ' -f1)" 204
  verdict "E5 bucket absent" "$(s3 administrateur HEAD "/$B" | cut -d' ' -f1)" 404
}

{ trap fin EXIT
  for e in prep voies fin; do
    echo "# j6b-voies.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    "etape_$e" 2>&1
    echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), contrôles en échec cumulés : $ko"
  done
} 2>&1 | sed "s#$HOME#~#g" | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee "$R/j6b-voies.log"
