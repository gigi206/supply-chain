#!/usr/bin/env bash
# Brique 15, J6 : essai du seuil « Suppression refusée » par l'API S3 de RGW (Object Lock). Accord du propriétaire : « Lance J6 »,
# 04/12/2026 (20:35:56Z), sur la question « Je lance J6, l'essai du seuil par l'API S3 (rétention de 10 minutes) ? ».
# Prédictions C1 à C12 : resultats/j6-predictions.md. Un seul passage (le port-forward vit le temps du script) :
#   prep      port-forward du service de RGW vers 127.0.0.1:18080 ; clés des deux comptes lues dans leurs Secrets, écrites dans deux
#             fichiers d'accès 0600 (passés à curl par -K, jamais en argument) ; région de signature cherchée par un GET / ;
#             bucket archive-essai avec Object Lock (administrateur), politique pour ecrivain ; quatre objets posés par ecrivain
#   essais    effacements, écrasement, rétention, contournements, DeleteBucket, par les deux comptes ; témoin positif
#   echeance  attente de l'échéance sur l'heure du serveur (en-tête Date), puis effacement de la version verrouillée
#   vidage    toutes les versions et marqueurs effacés, bucket supprimé
#   journal   lignes d'accès du pod de RGW comptées par méthode et code (aucune ligne recopiée)
# Rien n'est imprimé des clés ni des corps (code d'erreur S3 seul). Fichiers d'accès effacés à la sortie, port-forward arrêté.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/j6-seuil.sh
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/j6
NS=rook-ceph
B=archive-essai
U=http://127.0.0.1:18080
DUREE=600
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
mkdir -p "$R" "$T"
ko=0
LOG=$R/j6-seuil.log
PF=

fin() {
  [ -n "$PF" ] && kill "$PF" 2>/dev/null
  find "$T" -maxdepth 1 -name 'acces-*.conf' -delete
  echo "# fichiers d'accès effacés : $(find "$T" -maxdepth 1 -name 'acces-*.conf' | wc -l) restant(s) ; port-forward arrêté"
}

verdict() { # libellé obtenu attendu
  if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; ko=1; fi
}

REGION=
s3() { # compte méthode chemin [options curl…] ; imprime « code http » puis « code S3 » (ou -)
  local qui=$1 m=$2 p=$3; shift 3
  local c
  local verbe=(-X "$m"); [ "$m" = HEAD ] && verbe=(--head)   # -X HEAD ferait attendre un corps
  c=$(curl -sS -K "$T/acces-$qui.conf" --aws-sigv4 "aws:amz:$REGION:s3" "${verbe[@]}" -o "$T/corps" -D "$T/entetes" -w '%{http_code}' "$@" "$U$p" 2> "$T/curl.err")
  printf '%s %s' "$c" "$(grep -o '<Code>[^<]*</Code>' "$T/corps" 2>/dev/null | head -1 | sed 's/<[^>]*>//g' || true)"
}
entete() { grep -i "^$1:" "$T/entetes" | head -1 | cut -d' ' -f2- | tr -d '\r'; }
md5() { openssl md5 -binary "$1" | base64; }
heure_serveur() { s3 administrateur HEAD / >/dev/null; date -u -d "$(entete Date)" +%s; }

poser() { # nom-de-clé fichier mode(-|COMPLIANCE|GOVERNANCE) ; imprime l'identifiant de version
  local k=$1 f=$2 mode=$3 r
  if [ "$mode" = - ]; then
    r=$(s3 ecrivain PUT "/$B/$k" --data-binary "@$f" -H "Content-MD5: $(md5 "$f")")
  else
    r=$(s3 ecrivain PUT "/$B/$k" --data-binary "@$f" -H "Content-MD5: $(md5 "$f")" -H "x-amz-object-lock-mode: $mode" -H "x-amz-object-lock-retain-until-date: $ECHEANCE")
  fi
  echo "  pose de $k ($mode) : $r ; version $(entete x-amz-version-id)" >&2
  entete x-amz-version-id
}

etape_prep() {
  local qui ak sk svc i
  svc=$(kubectl -n "$NS" get svc -l app=rook-ceph-rgw -o jsonpath='{.items[0].metadata.name}' </dev/null)
  echo "service de RGW : $svc"
  kubectl -n "$NS" port-forward "svc/$svc" 18080:80 </dev/null > "$T/port-forward.log" 2>&1 &
  PF=$!
  for i in $(seq 30); do curl -s -o /dev/null "$U/" && break; sleep 1; done
  echo "port-forward prêt après $i s"
  for qui in ecrivain administrateur; do
    kubectl -n "$NS" get secret "rook-ceph-object-user-archive-$qui" -o json </dev/null > "$T/secret.json"
    ak=$(jq -r '.data.AccessKey' "$T/secret.json" | base64 -d); sk=$(jq -r '.data.SecretKey' "$T/secret.json" | base64 -d)
    (umask 077 && printf 'user = "%s:%s"\n' "$ak" "$sk" > "$T/acces-$qui.conf")
    find "$T" -maxdepth 1 -name secret.json -delete
    echo "fichier d'accès de $qui : $(stat -c %a "$T/acces-$qui.conf"), clés non imprimées"
  done
  unset ak sk
  for REGION in us-east-1 archive default; do
    [ "$(s3 administrateur GET / | cut -d' ' -f1)" = 200 ] && break
  done
  echo "région de signature retenue : $REGION ($(s3 administrateur GET /))"
  echo "## C1 : bucket avec Object Lock (administrateur)"
  echo "  création : $(s3 administrateur PUT "/$B" -H 'x-amz-bucket-object-lock-enabled: true')"
  echo "  configuration du verrou : $(s3 administrateur GET "/$B?object-lock") ; $(grep -o '<ObjectLockEnabled>[^<]*' "$T/corps" | sed 's/.*>//')"
  verdict "C1 ObjectLockEnabled" "$(grep -o '<ObjectLockEnabled>[^<]*' "$T/corps" | sed 's/.*>//')" Enabled
  s3 administrateur GET "/$B?versioning" >/dev/null
  verdict "C1 versionnement" "$(grep -o '<Status>[^<]*' "$T/corps" | sed 's/.*>//')" Enabled
  cat > "$T/politique.json" <<EOF
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":["arn:aws:iam:::user/ecrivain"]},
"Action":["s3:PutObject","s3:GetObject","s3:GetObjectVersion","s3:DeleteObject","s3:DeleteObjectVersion","s3:PutObjectRetention",
"s3:GetObjectRetention","s3:ListBucket","s3:ListBucketVersions"],"Resource":["arn:aws:s3:::$B","arn:aws:s3:::$B/*"]}]}
EOF
  echo "  politique pour ecrivain (sans s3:BypassGovernanceRetention) : $(s3 administrateur PUT "/$B?policy" --data-binary "@$T/politique.json")"
  ECHEANCE=$(date -u -d "@$(( $(heure_serveur) + DUREE ))" +%Y-%m-%dT%H:%M:%SZ)
  echo "  échéance (heure du serveur + $DUREE s) : $ECHEANCE"
  for o in verrouille libre gouverne dossier; do printf '%s, brique 15, J6\n' "$o" > "$T/$o.txt"; done
  echo "## objets posés par ecrivain"
  V=$(poser verrouille "$T/verrouille.txt" COMPLIANCE)
  VL=$(poser libre "$T/libre.txt" -)
  VG=$(poser gouverne "$T/gouverne.txt" GOVERNANCE)
  VD=$(poser dossier/ "$T/dossier.txt" COMPLIANCE)
  s3 ecrivain GET "/$B/verrouille?retention&versionId=$V" >/dev/null
  echo "  rétention lue sur verrouille : $(grep -o '<Mode>[^<]*' "$T/corps" | sed 's/.*>//') jusqu'à $(grep -o '<RetainUntilDate>[^<]*' "$T/corps" | sed 's/.*>//')"
  SHA_V=$(sha256sum < "$T/verrouille.txt" | cut -c1-64)
}

retention() { # compte mode date ; PUT ?retention sur la version verrouillée
  printf '<Retention xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><Mode>%s</Mode><RetainUntilDate>%s</RetainUntilDate></Retention>' "$2" "$3" > "$T/retention.xml"
  s3 "$1" PUT "/$B/verrouille?retention&versionId=$V" --data-binary "@$T/retention.xml" -H "Content-MD5: $(md5 "$T/retention.xml")"
}

etape_essais() {
  local qui r court
  echo "## C2 : témoin positif, ecrivain efface la version de libre"
  verdict "C2 libre, effacement par version (ecrivain)" "$(s3 ecrivain DELETE "/$B/libre?versionId=$VL" | cut -d' ' -f1)" 204
  court=$(date -u -d "@$(( $(heure_serveur) + 60 ))" +%Y-%m-%dT%H:%M:%SZ)
  for qui in ecrivain administrateur; do
    echo "## essais sur verrouille par $qui"
    r=$(s3 "$qui" DELETE "/$B/verrouille?versionId=$V"); verdict "C3 effacement par version ($qui)" "$r" "403 AccessDenied"
    r=$(s3 "$qui" DELETE "/$B/verrouille"); verdict "C4 effacement sans version ($qui), code" "${r%% *}" 204
    echo "     marqueur d'effacement : $(entete x-amz-delete-marker)"
    r=$(s3 "$qui" GET "/$B/verrouille?versionId=$V"); verdict "C4 version verrouillée lisible après ($qui)" "${r%% *}" 200
    printf 'écrasement par %s\n' "$qui" > "$T/ecrase.txt"
    r=$(s3 "$qui" PUT "/$B/verrouille" --data-binary "@$T/ecrase.txt" -H "Content-MD5: $(md5 "$T/ecrase.txt")"); verdict "C5 écrasement accepté ($qui)" "${r%% *}" 200
    s3 "$qui" GET "/$B/verrouille?versionId=$V" >/dev/null
    verdict "C5 version verrouillée inchangée ($qui)" "$(sha256sum < "$T/corps" | cut -c1-64)" "$SHA_V"
    r=$(retention "$qui" COMPLIANCE "$court"); verdict "C6 rétention raccourcie ($qui), code" "${r%% *}" 403; echo "     code S3 : ${r#* }"
    r=$(retention "$qui" GOVERNANCE "$ECHEANCE"); verdict "C6 passage en GOVERNANCE ($qui), code" "${r%% *}" 403; echo "     code S3 : ${r#* }"
    r=$(s3 "$qui" DELETE "/$B/verrouille?versionId=$V" -H 'x-amz-bypass-governance-retention: true'); verdict "C7 contournement de gouvernance sur COMPLIANCE ($qui), code" "${r%% *}" 403
    r=$(s3 "$qui" DELETE "/$B/dossier/?versionId=$VD"); verdict "C8 clé à barre finale, effacement par version ($qui), code" "${r%% *}" 403
    r=$(s3 "$qui" DELETE "/$B"); echo "     C9 DeleteBucket ($qui) : $r"
    [ "${r%% *}" = 204 ] && { echo "KO   C9 bucket supprimé par $qui"; ko=1; } || echo "OK   C9 DeleteBucket refusé ($qui)"
  done
  echo "## C10 : gouverne, en-tête de contournement de gouvernance"
  r=$(s3 ecrivain DELETE "/$B/gouverne?versionId=$VG" -H 'x-amz-bypass-governance-retention: true'); verdict "C10 ecrivain, code" "${r%% *}" 403; echo "     code S3 : ${r#* }"
  r=$(s3 administrateur DELETE "/$B/gouverne?versionId=$VG" -H 'x-amz-bypass-governance-retention: true'); verdict "C10 administrateur, code" "${r%% *}" 204
}

etape_echeance() {
  local fin_s maintenant debut
  fin_s=$(date -u -d "$ECHEANCE" +%s); debut=$(date +%s)
  echo "## attente de l'échéance $ECHEANCE (heure du serveur)"
  while :; do
    maintenant=$(heure_serveur)
    [ "$maintenant" -gt $(( fin_s + 5 )) ] && break
    [ $(( $(date +%s) - debut )) -lt 1200 ] || { echo "KO   échéance jamais atteinte en 20 min"; ko=1; return; }
    sleep 30
  done
  echo "  échéance passée, heure du serveur $(date -u -d "@$maintenant" +%Y-%m-%dT%H:%M:%SZ), attente de $(( $(date +%s) - debut )) s"
  verdict "C11 effacement par version après l'échéance (ecrivain)" "$(s3 ecrivain DELETE "/$B/verrouille?versionId=$V" | cut -d' ' -f1)" 204
}

etape_vidage() {
  local n=0 k v
  s3 administrateur GET "/$B?versions" >/dev/null
  python3 -I -c '
import re, sys
t = open(sys.argv[1]).read()
for bloc in re.findall(r"<(?:Version|DeleteMarker)>(.*?)</(?:Version|DeleteMarker)>", t, re.S):
    k = re.search(r"<Key>(.*?)</Key>", bloc).group(1); v = re.search(r"<VersionId>(.*?)</VersionId>", bloc).group(1)
    print(k + "\t" + v)' "$T/corps" > "$T/versions.tsv"
  echo "## versions et marqueurs restants : $(wc -l < "$T/versions.tsv")"
  while IFS=$'\t' read -r k v; do
    echo "  $k, version $v : $(s3 administrateur DELETE "/$B/$k?versionId=$v")"; n=$((n + 1))
  done < "$T/versions.tsv"
  verdict "C11 bucket supprimé (administrateur)" "$(s3 administrateur DELETE "/$B" | cut -d' ' -f1)" 204
  verdict "bucket absent" "$(s3 administrateur HEAD "/$B" | cut -d' ' -f1)" 404
}

etape_journal() {
  local p
  p=$(kubectl -n "$NS" get pods -l app=rook-ceph-rgw -o jsonpath='{.items[0].metadata.name}' </dev/null)
  echo "## C12 : lignes d'accès du pod $p depuis le début de J6, par méthode et code (aucune ligne recopiée)"
  kubectl -n "$NS" logs "$p" --since-time="$DEBUT" </dev/null 2>/dev/null \
    | grep -oE '"(GET|PUT|DELETE|HEAD|POST) [^ ]+ HTTP/[0-9.]+" [0-9]{3}' | awk '{print $1, $NF}' | tr -d '"' | sort | uniq -c | sed 's/^/  /'
  echo "  lignes d'accès vues : $(kubectl -n "$NS" logs "$p" --since-time="$DEBUT" </dev/null 2>/dev/null | grep -cE '"(GET|PUT|DELETE|HEAD|POST) ')"
}

DEBUT=$(date -u +%Y-%m-%dT%H:%M:%SZ)
{ trap fin EXIT   # dans le sous-shell du tube, où vit le port-forward
  for e in prep essais echeance vidage journal; do
    echo "# j6-seuil.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    "etape_$e" 2>&1
    echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), contrôles en échec cumulés : $ko"
  done
} 2>&1 | sed "s#$HOME#~#g" | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee "$LOG"
