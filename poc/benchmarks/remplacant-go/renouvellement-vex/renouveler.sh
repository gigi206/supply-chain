#!/usr/bin/env bash
# Renouveler les VEX de sample-app (f5e6bcb0) et sample-app-deb (17cc214b). Une étape par appel. Rien n'est écrit sur la branche
# principale : ses scripts sont lus dans une archive du commit PRINCIPALE.
#
#   controle          hôte seulement : documents, juge, présence des fichiers d'accès (test -s)
#   releve            ACCORD (sudo sur sc-stockage, en lecture). Rien n'est écrit, VM allumées : VEX et scans publiés, base Grype, comptes et configuration de Zot, OpenBao
#   bao               client bao 2.7.2 repris de l'image copiée dans Zot (07b-p2-bao.sh, lecture anonyme)
#   mdp-bao           ACCORD. Mot de passe de « proprietaire » changé par la racine, puis essai de connexion et révocation
#   mdp-zot           ACCORD. Seule la ligne poc-vex de /etc/zot/htpasswd est remplacée (redémarrage de Zot seulement s'il ne la relit pas)
#   scan image|deb    ACCORD. Un passage du CronJob de scan lancé à la main ; affiche les entrées et celles qu'un VEX écarte
#   signer <document> <sha256, 16 premiers>   ACCORD. Date le document (copie dans signes/), signe, publie, relit
#
# Ordre : controle, releve, bao, mdp-bao, mdp-zot, scan image, scan deb, signer (deux fois), scan image, scan deb.
# Les secrets sont lus par le script, passés sur l'entrée standard ou par fichier 0600, jamais en argument ni affichés.
set -uo pipefail
export LC_ALL=C
ici=$(cd "$(dirname "$0")" && pwd)
P=${P:-$HOME/Documents/git/github/gigi206/supply-chain}
PRINCIPALE=${PRINCIPALE:-56b6d199}
C=$HOME/.cache/supply-chain-poc
REG=192.168.161.13:5000
CA=$C/08/pki/ca-poc.crt; CA_BAO=$CA
NOM_TLS=openbao.openbao.svc.cluster.local
RACINE_BAO=$C/08/secrets/openbao-root.token
MDP_BAO=$C/07a/secrets/openbao-proprietaire.password
MDP_VEX=$C/07a/secrets/zot-poc-vex.password
HT_VEX=$C/07a/secrets/zot-poc-vex.htpasswd
BAO=$C/07a/bao-2.7.2/bao
BAO_SHA=9c5f36287c673f386e1533e9c044169a248e4ee50dd54810fa766e95bd41b788
HTPASSWD=/etc/zot/htpasswd
ZOT_CONF=/etc/zot/config.json
JOURNAUX=$ici/resultats
SIGNES=$ici/signes
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
sur() { ssh -i "$C/08/ssh/id_ed25519" -o UserKnownHostsFile="$C/08/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=8 poc@192.168.161.13 "$@"; }
# BANC : fichier du banc qui remplace les valeurs ci-dessus (et sur) par celles de serveurs jetables
# shellcheck disable=SC1090
[ -z "${BANC:-}" ] || . "$BANC"

E=${1:-}; A2=${2:-}; A3=${3:-}
case $E in controle | releve | bao | mdp-bao | mdp-zot | scan | signer) ;; *) sed -n '2,16p' "$0" >&2; exit 64 ;; esac
case $E in releve | mdp-bao | mdp-zot | scan | signer) [ -n "${ACCORD:-}" ] || { echo "$E : ACCORD (phrase du propriétaire) absent, rien n'est fait" >&2; exit 2; } ;; esac
W=$(umask 077 && mktemp -d "$C/vex-renouveler.XXXXXX")
PF=; PORT=; N=0; KO=0
att() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
masquer() { sed -E '/jeton|token/I c\[ligne masquée : motif jeton|token]'; }
fermer() { [ -n "$PF" ] || return 0; kill "$PF" 2> /dev/null; wait "$PF" 2> /dev/null; PF=; }
fin() { fermer; [ ! -s "$W/secret" ] || echo "ATTENTION : session OpenBao non révoquée (15 min au plus)"; rm -r -f --one-file-system -- "${W:?}"; }
trap fin EXIT
ouvrir() {
  kubectl port-forward -n openbao pod/openbao-0 --address 127.0.0.1 :8200 > "$W/redirection" 2>&1 & PF=$!
  for _ in $(seq 75); do PORT=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> 8200$/\1/p' "$W/redirection" | head -1); [ -n "$PORT" ] && return 0; sleep 0.2; done
  return 1
}
client() { # programme d'OpenBao ou cosign, avec la session du propriétaire si elle existe
  ( if [ -s "$W/secret" ]; then VAULT_TOKEN=$(cat "$W/secret"); BAO_TOKEN=$VAULT_TOKEN; export VAULT_TOKEN BAO_TOKEN; fi
    export VAULT_ADDR=https://127.0.0.1:$PORT VAULT_CACERT=$CA_BAO VAULT_TLS_SERVER_NAME=$NOM_TLS
    export BAO_ADDR=$VAULT_ADDR BAO_CACERT=$CA_BAO BAO_TLS_SERVER_NAME=$NOM_TLS HOME=$W/home; mkdir -p "$HOME"
    exec "$@" < /dev/null )
}
racine() { { tr -d '\n' < "$RACINE_BAO"; echo; cat; } | kubectl exec -i -n openbao openbao-0 -- sh -c 'read -r BAO_TOKEN && export BAO_TOKEN && exec sh -s'; }
connexion() { # ouvre la session du propriétaire ; « code,politiques,durée »
  local c=0
  client "$BAO" login -method=userpass -no-store -format=json username=proprietaire password=@"$MDP_BAO" > "$W/connexion" 2> "$W/connexion.err" || c=$?
  (umask 077; jq -j '.auth.client_token // empty' "$W/connexion" > "$W/secret" 2> /dev/null)
  echo "$c,$(jq -r '"\(.auth.policies | sort | join("+")),\(.auth.lease_duration)"' "$W/connexion" 2> /dev/null)"; rm -f "$W/connexion"
}
revoquer() { local c=0; client "$BAO" token revoke -self > /dev/null 2>&1 || c=$?; rm -f "$W/secret"; echo "$c"; }
spki() { openssl pkey -pubin -outform DER 2> /dev/null | sha256sum | cut -c1-64; }
code_vex() { printf 'user = "poc-vex:%s"\n' "$(cat "$MDP_VEX")" | curl -s -o /dev/null -w '%{http_code}' --cacert "$CA" -K - "https://$REG/v2/"; }
archive() {
  git -C "$P" archive "$PRINCIPALE" poc/bricks/07a-sbom-grype poc/bricks/08-trust-plane/stockage/zot.json | tar -x -C "$W" || return 1
  R7=$W/poc/bricks/07a-sbom-grype; GO=$(mise -C "$P" which go)
  export CA CLE_SCANNER=${CLE_SCANNER_BANC:-$R7/resultats/scanner-cle-publique.pem} CLE_PUBLIQUE=${CLE_VEX_BANC:-$R7/resultats/vex-cle-publique.pem} SCAN_OUTIL=$W/scan-outil
  (cd "$R7/outil" && CGO_ENABLED=0 GOTOOLCHAIN=local GOPROXY=off GOCACHE=$W/cache GOFLAGS=-mod=mod "$GO" build -trimpath -buildvcs=false -ldflags "-s -w -buildid=" -o "$W/scan-outil" .)
  att "juge scan-outil (empreinte de l'image en service)" "$(sha256sum < "$W/scan-outil" | cut -c1-16)" 7dde1a8ed457f254
}
cible() { # document : référence de l'image, lue dans son produit unique
  local p; p=$(jq -r '[.statements[].products[]."@id"] | unique | if length == 1 then .[0] else "" end' "$1")
  [[ $p =~ ^pkg:oci/[a-z0-9-]+@sha256:[0-9a-f]{64}$ ]] && echo "$REG/builds/${p#pkg:oci/}"
}
referents() { # famille image : nombre de référents publiés
  local r=${2#"$REG"/builds/}; curl -sS --cacert "$CA" "https://$REG/v2/builds/$1/${r%@*}/referrers/${r#*@}" | jq -r '.manifests | length'
}
hors_dates() { jq -S 'del(.timestamp) | .statements |= map(del(.timestamp))' "$1" | sha256sum | cut -c1-16; }

etape_controle() {
  archive || return 1
  local d
  for d in "$ici"/documents/*.json; do
    att "$(basename "$d") : dates vides, exemptions seulement" "$(jq -c '[.timestamp, .statements[].timestamp, (.statements[] | select(.status != "not_affected") | .status)] | unique' "$d")" '[""]'
    echo "     sha256 $(sha256sum < "$d" | cut -c1-16), $(jq '.statements | length' "$d") énoncé(s), cible $(cible "$d" | cut -c1-70)…"
  done
  for d in "$RACINE_BAO" "$MDP_BAO" "$MDP_VEX" "$HT_VEX"; do att "présent (non lu) : $(basename "$d")" "$(test -s "$d" && stat -c %a "$d")" 600; done
  att "client bao 2.7.2" "$(sha256sum < "$BAO" 2> /dev/null | cut -c1-64)" "$BAO_SHA"
}
travaux() { # Jobs de scan actifs et runs Tekton non terminés ; « illisible » si le cluster ne répond pas
  local a b
  a=$(kubectl get jobs -n scan -o json < /dev/null 2> /dev/null | jq '[.items[] | select((.status.active // 0) > 0)] | length') || a=
  b=$(kubectl get pipelineruns.tekton.dev,taskruns.tekton.dev -A -o json < /dev/null 2> /dev/null | jq '[.items[] | select(.status.completionTime == null)] | length') || b=
  echo "${a:-illisible} ${b:-illisible}"
}
etape_releve() {
  archive || return 1
  local d i s
  for d in "$ici"/documents/sample-app-f5e6bcb0.json "$ici"/documents/sample-app-deb-17cc214b.json; do i=$(cible "$d")
    echo "$(basename "$d" .json) : $(referents vex "$i") VEX publié(s), $(referents scan "$i") scan(s) publié(s)"
  done
  # étiquette = date de construction (fetch-db.sh) ; au-delà de 3 jours (base_age_max_jours) la porte refuserait le scan neuf
  s=$(curl -sS --cacert "$CA" "https://$REG/v2/vulndb/grype/tags/list" | jq -r '.tags // [] | sort | last // empty')
  att "base Grype la plus récente, $s : 3 jours au plus (au jour près)" "$([ -n "$s" ] && [ $((($(date -u +%s) - $(date -u -d "$s" +%s)) / 86400)) -le 3 ] && echo oui || echo non)" oui
  att "Jobs de scan actifs, runs Tekton en cours" "$(travaux)" "0 0"
  att "copie .avant-vex absente de sc-stockage" "$(sur "sudo test -e $HTPASSWD.avant-vex && echo présente || echo absente" < /dev/null)" absente
  s=$(sur "sudo sha256sum $ZOT_CONF" < /dev/null | cut -c1-64)
  att "configuration de Zot en service = dépôt" "$s" "$(sha256sum < "$W/poc/bricks/08-trust-plane/stockage/zot.json" | cut -c1-64)"
  att "ligne poc-vex dans les comptes de Zot" "$(sur "sudo cut -d: -f1 $HTPASSWD" < /dev/null | grep -c -x poc-vex)" 1
  echo "poc-vex, mot de passe de l'hôte : HTTP $(code_vex) (401 attendu avant mdp-zot)"
  s=$(kubectl exec -n openbao openbao-0 -- sh -c 'bao status -format=json || true' < /dev/null | jq -r .sealed); att "OpenBao descellé (scellé)" "$s" false
}
etape_bao() { [ ! -e "$BAO" ] || { echo "déjà présent"; return 0; }; archive && mise -C "$P" exec -- bash "$R7/resultats/07b-p2-bao.sh"; att "client bao 2.7.2" "$(sha256sum < "$BAO" | cut -c1-64)" "$BAO_SHA"; }
utilisateur() { racine <<< 'bao read -format=json auth/userpass/users/proprietaire' | jq -r '.data | [(.token_policies | sort | join("+")), .token_no_default_policy, .token_ttl, .token_max_ttl] | map(tostring) | join(",")'; }
etape_mdp_bao() {
  archive || return 1
  local k; k=$(racine <<< 'bao read -format=json transit/keys/vex' | jq -r '.data | "\(.latest_version) \(.keys["1"].public_key)"')
  att "clé vex du cluster = clé publique du dépôt (SPKI)" "$(sed '1s/^[0-9]* //' <<< "$k" | spki)" "$(spki < "$CLE_PUBLIQUE")"
  att "utilisateur proprietaire (politiques, sans default, durées)" "$(utilisateur)" vex-signature,true,900,900
  [ "$KO" = 0 ] || { echo "arrêt : rien n'est écrit"; return 1; }
  { tr -d '\n' < "$RACINE_BAO"; echo; tr -d '\n' < "$MDP_BAO"; } | kubectl exec -i -n openbao openbao-0 -- \
    sh -c 'read -r BAO_TOKEN && export BAO_TOKEN && exec bao write auth/userpass/users/proprietaire/password password=-' > "$W/ecrit" 2>&1
  att "écriture du mot de passe : code" "$?" 0
  att "utilisateur inchangé hors mot de passe" "$(utilisateur)" vex-signature,true,900,900
  ouvrir || { att "redirection" non oui; return 1; }
  att "connexion avec le mot de passe de l'hôte" "$(connexion)" 0,vex-signature,900
  att "révocation de soi : code" "$(revoquer)" 0
}
etape_mdp_zot() {
  att "ligne du compte (forme)" "$(grep -c -x -E 'poc-vex:\$2b\$12\$[./A-Za-z0-9]{53}' "$HT_VEX") $(wc -l < "$HT_VEX")" "1 1"
  local av; av=$(sur "sudo grep -v '^poc-vex:' $HTPASSWD | sha256sum; sudo grep -c '^poc-vex:' $HTPASSWD" < /dev/null)
  att "une seule ligne poc-vex en service" "$(tail -1 <<< "$av")" 1
  att "copie .avant-vex absente (sinon la relance écraserait le retour)" "$(sur "sudo test -e $HTPASSWD.avant-vex && echo présente || echo absente" < /dev/null)" absente
  # l'écriture en place vide le fichier un instant : aucun client de Zot ne doit travailler
  att "Jobs de scan actifs, runs Tekton en cours" "$(travaux)" "0 0"
  [ "$KO" = 0 ] || { echo "arrêt : rien n'est écrit"; return 1; }
  # la ligne neuve arrive par l'entrée standard ; écriture en place (Zot relit ce fichier seul, mesuré au banc) ; copie .avant-vex
  sur "sudo sh -c 'set -e; umask 077; f=$HTPASSWD; read -r l; case \$l in poc-vex:*) ;; *) exit 9 ;; esac; cp -p \$f \$f.avant-vex; { grep -v ^poc-vex: \$f.avant-vex; printf \"%s\\n\" \"\$l\"; } > \$f'" < "$HT_VEX"
  att "remplacement de la ligne : code" "$?" 0
  local c; for _ in $(seq 30); do c=$(code_vex); [ "$c" = 200 ] && break; sleep 1; done
  if [ "$c" != 200 ]; then echo "comptes non relus en 30 s : redémarrage de Zot"; sur "sudo systemctl restart zot" < /dev/null; for _ in $(seq 60); do c=$(code_vex); [ "$c" = 200 ] && break; sleep 1; done; fi
  att "Zot répond en anonyme" "$(curl -s -o /dev/null -w '%{http_code}' --cacert "$CA" "https://$REG/v2/")" 200
  att "autres comptes inchangés, octet pour octet" "$(sur "sudo grep -v '^poc-vex:' $HTPASSWD | sha256sum" < /dev/null)" "$(head -1 <<< "$av")"
  att "droits du fichier inchangés" "$(sur "sudo stat -c '%a %U %G' $HTPASSWD" < /dev/null)" "$(sur "sudo stat -c '%a %U %G' $HTPASSWD.avant-vex" < /dev/null)"
  att "poc-vex accepté avec le mot de passe de l'hôte" "$(code_vex)" 200
}
etape_scan() {
  local cj j pod l
  case $A2 in image) cj=scan-sample-app ;; deb) cj=scan-sample-app-deb ;; *) echo "scan image|deb"; return 2 ;; esac
  j=$cj-vex-$(date -u +%H%M%S)
  kubectl create job -n scan --from="cronjob/$cj" "$j" > /dev/null; att "job $j créé : code" "$?" 0
  kubectl wait -n scan "job/$j" --for=condition=complete --timeout=900s > /dev/null 2>&1
  att "job réussi" "$(kubectl get job -n scan "$j" -o jsonpath='{.status.succeeded}')" 1
  pod=$(kubectl get pods -n scan -l "job-name=$j" -o jsonpath='{.items[0].metadata.name}')
  l=$(kubectl logs -n scan "$pod" --all-containers 2> /dev/null | grep -E '^(BASE|VEX|REJET|REPLI|SCAN|PUBLIE)\|' | cut -c1-260); echo "$l"
  att "scan publié" "$(grep -c '^PUBLIE|' <<< "$l")" 1
  att "aucun repli sans VEX" "$(grep -c '^REPLI|' <<< "$l")" 0
}
etape_signer() {
  local doc=$A2 nom h img o c av
  [ -f "$doc" ] || doc=$ici/documents/$doc.json
  [ -f "$doc" ] || { echo "document introuvable"; return 2; }
  archive || return 1
  nom=$(basename "$doc" .json); img=$(cible "$doc"); [ -n "$img" ] || { att "produit unique et lisible" non oui; return 1; }
  att "document : sha256 (16) attendu" "$(sha256sum < "$doc" | cut -c1-16)" "$A3"
  att "document : dates vides" "$(jq -c '[.timestamp, .statements[].timestamp] | unique' "$doc")" '[""]'
  att "client bao" "$(sha256sum < "$BAO" | cut -c1-64)" "$BAO_SHA"
  att "poc-vex accepté par Zot" "$(code_vex)" 200
  mkdir -p "$SIGNES"; h=$(date -u +%FT%TZ)
  jq --arg h "$h" '.timestamp = $h | .statements |= map(.timestamp = $h)' "$doc" > "$W/date.json"
  att "seules les dates changent" "$(hors_dates "$W/date.json")" "$(hors_dates "$doc")"
  o=$(timeout 120 bash "$R7/signer-vex.sh" verifier "$W/date.json" "$img" 2>&1); c=$?; cut -c1-260 <<< "$o" | masquer
  att "document daté $h : accepté" "$c" 0
  att "aucun avis (le document est plus récent que tout VEX publié)" "$(grep -c '^AVIS|' <<< "$o")" 0
  av=$(sed -n 's/^PUBLIES|\([0-9]*\) .*/\1/p' <<< "$o"); echo "énoncés déjà publiés et vérifiés : $av"
  [ "$KO" = 0 ] || { echo "arrêt : rien n'est signé"; return 1; }
  ouvrir || { att "redirection" non oui; return 1; }
  att "connexion du propriétaire" "$(connexion)" 0,vex-signature,900
  [ "$KO" = 0 ] || { echo "arrêt : rien n'est signé"; return 1; }
  (umask 077; printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$REG" "$({ printf 'poc-vex:'; tr -d '\n' < "$MDP_VEX"; } | base64 -w0)" > "$W/oras.json")
  o=$(CONFIG_REGISTRE=$W/oras.json client timeout 300 bash "$R7/signer-vex.sh" signer "$W/date.json" "$img" 2>&1); c=$?
  grep -E '^(SIGNE|PUBLIE|REFUS)\|' <<< "$o" | cut -c1-300 | masquer
  rm -f "$W/oras.json"; att "révocation de soi : code" "$(revoquer)" 0
  att "signature et publication : code" "$c" 0
  att "ligne PUBLIE" "$(grep -c '^PUBLIE|' <<< "$o")" 1
  [ "$c" = 0 ] || { echo "$o" | tail -5 | masquer; return 1; }
  cp "$W/date.json" "$SIGNES/$nom.json"; echo "document signé gardé : signes/$nom.json, sha256 $(sha256sum < "$W/date.json" | cut -c1-16)"
  o=$(timeout 120 bash "$R7/signer-vex.sh" verifier "$W/date.json" "$img" 2>&1)
  att "relecture : énoncés publiés et vérifiés = avant + document" "$(sed -n 's/^PUBLIES|\([0-9]*\) .*/\1/p' <<< "$o")" "$((av + $(jq '.statements | length' "$doc")))"
  grep '^ECHEANCE|énoncé 0' <<< "$o"
}

L=$JOURNAUX/reel-$E${A2:+-$(basename "$A2" .json)}-$(date -u +%Y%m%dT%H%M%SZ).txt; mkdir -p "$JOURNAUX"
{ echo "# renouveler.sh $E $(basename "$A2"), $(date -u +%FT%TZ), principale $PRINCIPALE${BANC:+, BANC}"
  [ -z "${ACCORD:-}" ] || echo "accord du propriétaire, recopié : « $ACCORD »"
  "etape_${E//-/_}"; r=$?; [ "$r" = 0 ] || KO=$((KO + (KO == 0)))
  echo "## bilan : $N contrôle(s), $KO écart(s), $(date -u +%FT%TZ)"; echo "$KO" > "$W/ko"; } > "$L" 2>&1
sed -i "s#$HOME#~#g" "$L"; cat "$L"
KO=$(cat "$W/ko"); [ "$KO" = 0 ]
