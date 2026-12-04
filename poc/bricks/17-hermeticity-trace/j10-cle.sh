#!/usr/bin/env bash
# Brique 17, J10 (voie 1, « Essai signé ») : clé Transit « trace » dans l'OpenBao en service, sa politique et un secret borné.
# Variante d'openbao-lien-go.sh de la 07d (non modifié), selon l'additif à l'ADR 0003 accepté le 04/12/2026
# (« Accepter l'additif ») et l'accord nommé de J10 (« Supprimée (Recommandé) », même réponse, 2026-12-04T12:48:20Z).
# Prédictions : resultats/j10-predictions.md (T1 à T10). Écarts au modèle, tous dans ce fichier : clé, politique
# (politique/trace-signature.hcl de la 17), secret dans 17/secrets (0700, jamais lu par la session) ; essais refusés étendus à
# lien et vex, et à deletion_allowed sur trace (12 refus) ; étape audit (comptes, T9) ; pas de banc ; chrono.
# Mécanisme de la 07a et de la 08 (fonction racine) : le secret root est lu par ce script et passé sur l'entrée standard de
# kubectl exec dans openbao-0 ; il n'est jamais affiché, ni lu par la session.
#   releve       lecture seule : état d'OpenBao, clés Transit, absence de transit/keys/trace
#   cle_trace    refuse si transit/keys/trace existe ; sinon la crée (ecdsa-p256, non exportable, sans sauvegarde en clair),
#                la relit, exporte sa clé publique dans resultats/trace-cle-publique.pem, contrôle les autres clés
#   acces_trace  politique trace-signature et secret de service (cette politique seule, orphelin, 72 h, non renouvelable),
#                essais acceptés et refusés, signature d'essai d'un texte fixe vérifiée sur l'hôte par openssl
#   audit        comptes : fichier d'audit du pod (T9a), Loki par Grafana (témoin T9b, motifs T9c) ; aucune écriture
# La suppression de la clé (sort choisi) n'est pas ici : elle vient après l'enveloppe vérifiée et commitée de J11.
# Usage (racine du dépôt) : ACCORD='…' bash poc/bricks/17-hermeticity-trace/j10-cle.sh <étape>   (journal : resultats/j10-<étape>[-n].log)
# Les lignes de journal évitent les deux mots que le masquage remplace (le secret y est dit « secret trace »).
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
S8=$HOME/.cache/supply-chain-poc/08/secrets
S9=$HOME/.cache/supply-chain-poc/17/secrets
ESSAI=$HOME/.cache/supply-chain-poc/17/j10-essai
O8=$HOME/.cache/supply-chain-poc/08
GRAF=https://192.168.161.13:3001
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
CLE=trace
PEM=$R/trace-cle-publique.pem
ATTENDU_CLE="ecdsa-p256,false,false,false,1,true"   # type, exportable, sauvegarde en clair, suppression, dernière version, signature
POL=$here/politique/trace-signature.hcl
NOM_POL=trace-signature
JL=$S9/openbao-trace.secret
JA=$S9/openbao-trace.accesseur
ENTREE="brique 17, J10 : essai de signature avec le secret trace-signature"
# Résultats attendus des essais, dans l'ordre (libellé|ACCEPTE ou REFUSE)
ESSAIS_ATTENDUS="lecture de transit/keys/trace|ACCEPTE
signature avec la clé trace|ACCEPTE
signature avec la clé chains|REFUSE
signature avec la clé tsa|REFUSE
signature avec la clé scanner|REFUSE
signature avec la clé lien|REFUSE
signature avec la clé vex|REFUSE
lecture de transit/keys/chains|REFUSE
export de la clé trace|REFUSE
suppression autorisée sur trace|REFUSE
lecture de kv/horodatage/zot|REFUSE
liste des politiques|REFUSE
création d'un secret enfant|REFUSE
consultation de soi|REFUSE"

masquer() { sed -E 's/<[^>]*@[^>]*>/<adresse retirée>/g; s/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+/<adresse retirée>/g; /jeton|token/I c\[ligne masquée : motif jeton|token]'; }
ko() { echo "KO   $*"; }
racine() { # script sh sur l'entrée standard, exécuté dans openbao-0 avec le jeton root lu sur l'entrée standard (07a, 08)
  { tr -d '\n' < "$S8/openbao-root.token"; echo; cat; } \
    | kubectl exec -i -n openbao openbao-0 -- sh -c 'read -r BAO_TOKEN && export BAO_TOKEN && exec sh -s'
}
en_trace() { # script sh sur l'entrée standard, exécuté dans openbao-0 avec le jeton trace lu sur l'entrée standard ; refus() comme la 08
  { tr -d '\n' < "$JL"; echo; cat; } | kubectl exec -i -n openbao openbao-0 -- sh -c '
read -r BAO_TOKEN && export BAO_TOKEN
refus() { l=$1; shift; if o=$("$@" 2>&1); then echo "ACCEPTE|$l"; else echo "REFUSE|$l|$(echo "$o" | grep -E "Code:|\* " | tr "\n\t" "  " | sed "s/  */ /g")"; fi; }
eval "$(cat)"'
}
politiques() { racine <<<'bao policy list -format=json' | jq -r '.[]' | sort; }
sans_commentaires() { grep -v -e '^#' -e '^[[:space:]]*$' | sha256sum | cut -c1-16; }
cles() { # une ligne par clé Transit : nom type dernière_version exportable, triée
  local l k
  l=$(racine <<<'bao list -format=json transit/keys') || { echo "ERREUR liste"; return 1; }
  for k in $(jq -r '.[]' <<<"$l"); do
    [[ $k =~ ^[a-z0-9-]+$ ]] || { echo "ERREUR nom de clé inattendu"; return 1; }
    racine <<<"bao read -format=json transit/keys/$k" | jq -r --arg k "$k" '.data | "\($k) \(.type) \(.latest_version) \(.exportable)"'
  done | sort
}
etat_bao() {
  local s
  s=$(racine <<<'bao status -format=json || true')
  echo "OpenBao : $(jq -r '"version \(.version), initialisé \(.initialized), scellé \(.sealed)"' <<<"$s")"
  [ "$(jq -r .sealed <<<"$s")" = false ] && [ "$(jq -r .initialized <<<"$s")" = true ]
}

etape_releve() {
  set +e
  local c
  etat_bao && echo "OK   OpenBao initialisé et descellé" || { ko "OpenBao scellé, non initialisé ou illisible"; return 1; }
  c=$(cles) || { ko "liste des clés Transit illisible"; return 1; }
  echo "clés Transit (nom type dernière_version exportable) :"; sed 's/^/     /' <<<"$c"
  grep -q "^$CLE " <<<"$c" && ko "transit/keys/$CLE existe déjà" || echo "OK   transit/keys/$CLE absente"
  [ ! -e "$PEM" ] && echo "OK   ${PEM#"$here"/} absent" || ko "${PEM#"$here"/} existe déjà"
}

etape_cle_trace() {
  set +e
  local avant apres cle w rc pub
  etat_bao && echo "OK   OpenBao initialisé et descellé" || { ko "OpenBao scellé, non initialisé ou illisible"; return 1; }
  [ ! -e "$PEM" ] || { ko "${PEM#"$here"/} existe déjà : rien n'est écrasé"; return 1; }
  avant=$(cles) || { ko "liste des clés Transit illisible (avant)"; return 1; }
  echo "avant :"; sed 's/^/     /' <<<"$avant"
  if grep -q "^$CLE " <<<"$avant"; then ko "transit/keys/$CLE existe déjà : aucune écriture"; return 1; fi
  echo "### création (seule écriture de l'étape)"
  w=$(racine <<<"bao write -f transit/keys/$CLE type=ecdsa-p256 exportable=false allow_plaintext_backup=false" 2>&1); rc=$?
  sed 's/^/     | /' <<<"$w"
  [ "$rc" = 0 ] && echo "OK   bao write -f transit/keys/$CLE : code 0" || { ko "bao write : code $rc"; return 1; }
  echo "### relecture"
  cle=$(racine <<<"bao read -format=json transit/keys/$CLE")
  local vu
  vu=$(jq -r '.data | [.type, .exportable, .allow_plaintext_backup, .deletion_allowed, .latest_version, .supports_signing] | map(tostring) | join(",")' <<<"$cle")
  [ "$vu" = "$ATTENDU_CLE" ] && echo "OK   clé $CLE (type, exportable, sauvegarde en clair, suppression, version, signature) : $vu" \
    || ko "clé $CLE : $vu (attendu : $ATTENDU_CLE)"
  jq -j '.data.keys["1"].public_key' <<<"$cle" > "$PEM"   # -j : octets de la chaîne d'OpenBao, sans saut de ligne ajouté
  if openssl pkey -pubin -in "$PEM" -noout 2>/dev/null; then
    pub=$(openssl pkey -pubin -in "$PEM" -outform DER | sha256sum | cut -c1-64)
    echo "     $(openssl pkey -pubin -in "$PEM" -noout -text | sed -n '1p;/NIST CURVE/p' | paste -sd ';' -)"
    echo "OK   clé publique exportée : ${PEM#"$here"/} (fichier sha256 $(sha256sum < "$PEM" | cut -c1-64) ; SPKI sha256 $pub)"
  else ko "clé publique illisible par openssl"; fi
  apres=$(cles) || { ko "liste des clés Transit illisible (après)"; return 1; }
  echo "après :"; sed 's/^/     /' <<<"$apres"
  [ "$(printf '%s\n%s\n' "$avant" "$CLE ecdsa-p256 1 false" | sed '/^$/d' | sort)" = "$apres" ] \
    && echo "OK   seule différence : transit/keys/$CLE ajoutée ; les autres clés Transit sont inchangées (type, version, exportable)" \
    || ko "clés Transit : différence autre que l'ajout de $CLE"
}

etape_acces_trace() {
  set +e
  local avant apres cle out vu p lu b64 s attendu_l obtenu ko_essais=0 kavant ttl
  etat_bao && echo "OK   OpenBao initialisé et descellé" || { ko "OpenBao scellé, non initialisé ou illisible"; return 1; }
  [ ! -e "$JL" ] && [ ! -e "$JA" ] && echo "OK   secret trace et accesseur absents de 17/secrets" \
    || { ko "secret trace ou accesseur déjà présent dans 17/secrets : rien n'est écrasé"; return 1; }
  [ -f "$PEM" ] || { ko "${PEM#"$here"/} absent (étape cle_trace)"; return 1; }
  cle=$(racine <<<"bao read -format=json transit/keys/$CLE")
  vu=$(jq -r '.data | [.type, .exportable, .allow_plaintext_backup, .deletion_allowed, .latest_version, .supports_signing] | map(tostring) | join(",")' <<<"$cle")
  [ "$vu" = "$ATTENDU_CLE" ] && echo "OK   clé $CLE toujours conforme : $vu" || { ko "clé $CLE : $vu (attendu : $ATTENDU_CLE)"; return 1; }
  cmp -s <(jq -j '.data.keys["1"].public_key' <<<"$cle") "$PEM" && echo "OK   clé publique de $CLE égale à ${PEM#"$here"/}" \
    || { ko "clé publique de $CLE différente de ${PEM#"$here"/}"; return 1; }
  kavant=$(cles) || { ko "liste des clés Transit illisible (avant)"; return 1; }
  echo "clés Transit avant : $(paste -sd';' <<<"$kavant")"
  avant=$(politiques)
  echo "politiques avant : $(paste -sd' ' <<<"$avant")"
  grep -qx "$NOM_POL" <<<"$avant" && { ko "politique $NOM_POL déjà présente : aucune écriture"; return 1; }
  echo "### écriture 1 : politique $NOM_POL"
  racine <<EOF 2>&1 | sed 's/^/     | /'
bao policy write $NOM_POL - <<'POL'
$(cat "$POL")
POL
EOF
  lu=$(racine <<<"bao policy read $NOM_POL" | sans_commentaires)
  [ "$lu" = "$(sans_commentaires < "$POL")" ] && echo "OK   politique $NOM_POL relue = politique/trace-signature.hcl (hors commentaires et lignes vides : $lu)" \
    || ko "politique $NOM_POL relue ($lu) différente du fichier ($(sans_commentaires < "$POL"))"
  echo "### écriture 2 : secret trace (service, $NOM_POL seule, orphelin, 72 h, non renouvelable)"
  out=$(racine <<<"bao token create -format=json -policy=$NOM_POL -no-default-policy -orphan -ttl=72h -explicit-max-ttl=72h -renewable=false -display-name=brique17-trace" 2>/dev/null)
  mkdir -p -m 700 "$S9"
  (umask 077 && jq -j '.auth.client_token // empty' <<<"$out" > "$JL" && jq -j '.auth.accessor // empty' <<<"$out" > "$JA")
  echo "     réponse : politiques $(jq -c '.auth.policies' <<<"$out"), durée $(jq -r '.auth.lease_duration' <<<"$out") s, renouvelable $(jq -r '.auth.renewable' <<<"$out"), orphelin $(jq -r '.auth.orphan' <<<"$out")"
  out=
  if [ -s "$JL" ] && [ -s "$JA" ]; then
    echo "OK   secret trace écrit dans 17/secrets/openbao-trace.secret : mode $(stat -c %a "$JL"), $(wc -c < "$JL") octets, préfixe « s. » : $([ "$(head -c2 "$JL")" = s. ] && echo oui || echo non) ; accesseur à côté (mode $(stat -c %a "$JA"))"
  else ko "secret trace ou accesseur vide : création refusée ?"; return 1; fi
  [ "$(stat -c %a "$JL")" = 600 ] && [ "$(stat -c %a "$JA")" = 600 ] || ko "mode des fichiers du secret trace différent de 600"
  echo "### relecture par root (accesseur)"
  p=$( { echo "bao token lookup -format=json -accessor $(cat "$JA")"; } | racine | jq -r '.data | [(.policies | sort | join("+")), .type, .orphan, .renewable, .explicit_max_ttl, (.ttl > 259000 and .ttl <= 259200), (.display_name | endswith("brique17-trace")), .num_uses] | map(tostring) | join(",")')
  [ "$p" = "$NOM_POL,service,true,false,259200,true,true,0" ] \
    && echo "OK   secret trace (politiques, type, orphelin, renouvelable, durée maximale, durée restante, nom, usages) : $p" \
    || ko "secret trace : $p (attendu : $NOM_POL,service,true,false,259200,true,true,0)"
  ttl=$( { echo "bao token lookup -format=json -accessor $(cat "$JA")"; } | racine | jq -r '.data.ttl')
  [[ $ttl =~ ^[0-9]+$ ]] && echo "fin du secret trace (au plus tard) : $(date -u -d "@$(( $(date +%s) + ttl ))" +%FT%TZ)" || ko "durée restante du secret trace illisible"
  echo "### essais avec le secret trace"
  b64=$(printf '%s' "$ENTREE" | base64 -w0)
  s=$(en_trace <<EOF
refus "lecture de transit/keys/trace" bao read transit/keys/trace
if o=\$(bao write -field=signature transit/sign/trace/sha2-256 input=$b64 2>&1); then echo "ACCEPTE|signature avec la clé trace"; echo "SIGNATURE|\$o"
else echo "REFUSE|signature avec la clé trace|\$(echo "\$o" | grep -E "Code:|\\* " | tr "\\n\\t" "  ")"; fi
refus "signature avec la clé chains" bao write transit/sign/chains/sha2-256 input=$b64
refus "signature avec la clé tsa" bao write transit/sign/tsa/sha2-256 input=$b64
refus "signature avec la clé scanner" bao write transit/sign/scanner/sha2-256 input=$b64
refus "signature avec la clé lien" bao write transit/sign/lien/sha2-256 input=$b64
refus "signature avec la clé vex" bao write transit/sign/vex/sha2-256 input=$b64
refus "lecture de transit/keys/chains" bao read transit/keys/chains
refus "export de la clé trace" bao read transit/export/signing-key/trace
refus "suppression autorisée sur trace" bao write transit/keys/trace/config deletion_allowed=true
refus "lecture de kv/horodatage/zot" bao read kv/horodatage/zot
refus "liste des politiques" bao policy list
refus "création d'un secret enfant" bao token create -policy=$NOM_POL
refus "consultation de soi" bao token lookup
EOF
)
  grep -v '^SIGNATURE|' <<<"$s" | sed 's/^/     | /'
  obtenu=$(grep -E '^(ACCEPTE|REFUSE)\|' <<<"$s" | cut -d'|' -f1-2 | awk -F'|' '{print $2 "|" $1}')
  while IFS= read -r attendu_l; do
    grep -qxF "$attendu_l" <<<"$obtenu" && echo "OK   essai ${attendu_l%|*} : ${attendu_l##*|}" || { ko "essai ${attendu_l%|*} : ${attendu_l##*|} attendu"; ko_essais=1; }
  done <<<"$ESSAIS_ATTENDUS"
  [ "$(grep -c . <<<"$obtenu")" = "$(grep -c . <<<"$ESSAIS_ATTENDUS")" ] || ko "nombre d'essais : $(grep -c . <<<"$obtenu") lignes ($(grep -c . <<<"$ESSAIS_ATTENDUS") attendues)"
  echo "### signature vérifiée sur l'hôte avec la clé publique archivée"
  [ ! -e "$ESSAI" ] || { ko "$ESSAI existe déjà"; return 1; }
  mkdir -p "$ESSAI"
  printf '%s' "$ENTREE" > "$ESSAI/entree.txt"
  s=$(grep -m1 '^SIGNATURE|' <<<"$s" | cut -d'|' -f2-)
  echo "     signature Transit : préfixe ${s%:*}, $(printf '%s' "${s##*:}" | base64 -d 2>/dev/null | wc -c) octets DER"
  printf '%s' "${s##*:}" | base64 -d > "$ESSAI/signature.der" 2>/dev/null
  echo "     $(openssl version)"
  # sortie standard seule : en cas d'échec, openssl 3 écrit aussi une pile d'erreurs sur stderr, parfois avant
  v=$(openssl dgst -sha256 -verify "$PEM" -signature "$ESSAI/signature.der" "$ESSAI/entree.txt" 2>/dev/null)
  [ "$v" = "Verified OK" ] && echo "OK   openssl : signature de la clé trace vérifiée par ${PEM#"$here"/} (Verified OK)" || ko "openssl : $v"
  printf '%s' "autre $ENTREE" > "$ESSAI/autre.txt"
  v=$(openssl dgst -sha256 -verify "$PEM" -signature "$ESSAI/signature.der" "$ESSAI/autre.txt" 2>/dev/null)
  [ "$v" = "Verification failure" ] && echo "OK   témoin : même signature sur une autre entrée refusée (Verification failure)" || ko "témoin : $v"
  echo "à effacer après archivage (chemin littéral) : $ESSAI"
  apres=$(politiques)
  [ "$(printf '%s\n%s\n' "$avant" "$NOM_POL" | sort)" = "$apres" ] && echo "OK   seule politique ajoutée : $NOM_POL" || ko "politiques : différence autre que l'ajout de $NOM_POL"
  apres=$(cles)
  echo "clés Transit après : $(paste -sd';' <<<"$apres")"
  [ "$apres" = "$kavant" ] && grep -q "^$CLE ecdsa-p256 1 false$" <<<"$apres" \
    && echo "OK   clés Transit inchangées pendant l'étape (trace comprise)" || ko "clés Transit changées pendant l'étape, ou trace absente"
  return $ko_essais
}

loki() { # requête LogQL de compte, par Grafana (compte auditeur), comme j9-pod.sh ; « illisible » sinon. Corps jamais affichés.
  local t=$(date -u +%s)000 body
  body=$(jq -nc --arg q "$1" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -sS -K - --max-time 30 --cacert "$O8/pki/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
    | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo "illisible"
}

etape_audit() { # T9 : comptes seulement, jamais les lignes ; aucune écriture
  set +e
  local m n
  echo "### T9a : fichier d'audit du pod openbao-0 (/openbao/data/audit.log, comme bao_chains de preuves.sh), comptes"
  for m in transit/keys/trace transit/sign/trace trace-signature; do
    n=$(kubectl exec -n openbao openbao-0 -- grep -c -F "$m" /openbao/data/audit.log 2>/dev/null)
    [[ $n =~ ^[0-9]+$ ]] || n=illisible
    echo "     lignes qui citent $m : $n"
    [ "$m" = transit/keys/trace ] && { [[ $n =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && echo "OK   T9a : au moins une ligne pour $m" || echo "ÉCART T9a : $n ligne pour $m (prédiction : au moins une)"; }
  done
  echo "### Loki, par Grafana (30 s d'attente pour l'ingestion)"
  sleep 30
  n=$(loki 'sum(count_over_time({espace="openbao", pod="openbao-0"}[1h]))')
  echo "     T9b : lignes du pod openbao-0 (1 h) : $n"
  [[ $n =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && echo "OK   T9b : témoin positif" || echo "ÉCART T9b : $n (prédiction : au moins une)"
  for m in transit/keys/trace transit/sign/trace trace-signature; do
    n=$(loki "sum(count_over_time({job=~\".+\"} |= \"$m\" [3h]))")
    echo "     T9c : lignes qui citent $m (3 h, toutes sources) : $n"
  done
}

e=${1:-}
case "$e" in
  releve|cle_trace|acces_trace|audit)
    mkdir -p "$R"
    printf '%s\t%s\t%s\n' "17 J10 $e" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "" >> "$R/chrono.tsv"
    L=$R/j10-$e.log; k=2
    if true; then
      [ -n "${ACCORD:-}" ] || { echo "accord nommé absent (ACCORD='…') : même le relevé emploie le jeton root" >&2; exit 1; }
      while [ -e "$L" ]; do L=$R/j10-$e-$k.log; k=$((k + 1)); done
    fi
    set +e
    # Journal écrit d'abord sans affichage (0600), contrôlé par K3, K4 et K5, puis seulement affiché : une valeur secrète
    # n'atteint jamais la sortie standard.
    (umask 077 && : > "$L")
    { echo "étape $e commencée : $(date -u '+%Y-%m-%dT%H:%M:%SZ') ; $(git -C "$here" rev-parse --short=8 HEAD) ; j10-cle.sh $(sha256sum < "$here/j10-cle.sh" | cut -c1-16)…${ACCORD:+ ; accord du propriétaire, recopié : « $ACCORD »}"
      "etape_$e"; echo "étape $e finie : $(date -u '+%Y-%m-%dT%H:%M:%SZ')"; } 2>&1 | masquer >> "$L"; rc=${PIPESTATUS[0]}
    vider() { : > "$L"; echo "$1" > "$L"; chmod 644 "$L"; cat "$L"; exit 1; }
    n=$(grep -c -E -e '-----BEGIN (PGP|[A-Z ]*PRIVATE)' "$L" || true)
    [ "$n" = 0 ] || vider "KO   K3 : $n ligne(s) de bloc privé dans le journal : journal vidé"
    echo "OK   K3 : aucune ligne de bloc privé dans le journal" >> "$L"
    n=$(tr -d '\n' < "$S8/openbao-root.token" | grep -c -F -f - "$L" || true)   # valeur lue par le script, jamais affichée
    [ "$n" = 0 ] || vider "KO   K4 : valeur du jeton root dans le journal : journal vidé"
    echo "OK   K4 : valeur du jeton root absente du journal" >> "$L"
    if [ -s "$JL" ]; then
      n=$(tr -d '\n' < "$JL" | grep -c -F -f - "$L" || true)
      [ "$n" = 0 ] || vider "KO   K5 : valeur du secret trace dans le journal : journal vidé"
      echo "OK   K5 : valeur du secret trace absente du journal" >> "$L"
    fi
    k=$(grep -c '^KO' "$L" || true)
    [ "$k" = 0 ] || { echo "bilan : $k ligne(s) KO" >> "$L"; rc=1; }
    chmod 644 "$L"; cat "$L"
    printf '%s\t%s\t%s\n' "17 J10 $e fait" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "code $rc" >> "$R/chrono.tsv"
    exit "$rc" ;;
  *) echo "usage : $0 releve | cle_trace | acces_trace | audit" >&2; exit 64 ;;
esac
