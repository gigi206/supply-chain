#!/usr/bin/env bash
# Jalon B13 (27/11/2026) : première signature par la clé supply-chain-nix-1 de l'OpenBao du cluster (posée en B12).
# Choix du propriétaire pour l'identité, mot pour mot : « Jeton fils ponctuel ». Prédictions : resultats/b13-predictions.md.
# Le cache de B8 n'est pas modifié : une COPIE sans signature (NAR par liens physiques) est signée dans
# ~/.cache/supply-chain-poc/nix-cache/cache-openbao, qui ne portera que la signature supply-chain-nix-1.
# Écritures sur le cluster : un jeton fils de la racine (nix-signature seule, sans default, 15 min, nom nix-b13), les signatures,
# la révocation de ce jeton par lui-même. Rien d'autre. Jetons jamais affichés ni en argument ; journal contrôlé (K4, K5).
# Usage (racine du dépôt) : poc/benchmarks/nix/b13-signer.sh   (journal : poc/benchmarks/nix/resultats/b13-signer.log)
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
L=$ICI/resultats/b13-signer.log
JETON=$HOME/.cache/supply-chain-poc/08/secrets/openbao-root.token
CA=$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt
NOM_TLS=openbao.openbao.svc.cluster.local
PUB=$(cat "$ICI/cache/cle-publique-openbao.txt")
ANCIENNE=$(cat "$ICI/cache/cle-publique.txt")
B8=$HOME/.cache/supply-chain-poc/nix-cache/cache
DEST=$HOME/.cache/supply-chain-poc/nix-cache/cache-openbao
W=$HOME/.cache/supply-chain-poc/nix-b13
JS=$W/secrets/signataire.token
B7="local?root=$HOME/.cache/supply-chain-poc/nix-b7/racine"
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
O8=$HOME/.cache/supply-chain-poc/08
GRAF=https://192.168.161.13:3001
PF=; PORT=

racine() { { tr -d '\n' < "$JETON"; echo; cat; } | kubectl exec -i -n openbao openbao-0 -- sh -c 'read -r BAO_TOKEN && export BAO_TOKEN && exec sh -s'; }
ko() { echo "KO   $*"; }
api() { # api <méthode> <chemin> [corps] : avec le jeton du signataire, par la redirection ; code HTTP en dernière ligne
  local m=$1 p=$2; shift 2; local corps=(); [ -n "${1:-}" ] && corps=(--data-binary "$1")
  curl -s -S -X "$m" --resolve "$NOM_TLS:$PORT:127.0.0.1" --cacert "$CA" -H @"$W/secrets/signataire.entete" \
    -H 'Content-Type: application/json' "${corps[@]}" -w '\n%{http_code}\n' "https://$NOM_TLS:$PORT/v1/$p"
}
code() { tail -1; }
loki() { # compte Loki par étiquette (calque de vex-openbao-loki.sh, compte auditeur, lecture seule)
  local t body; t=$(date -u +%s)000
  body=$(jq -nc --arg q "$1" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -sS -K - --cacert "$CA" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" \
    | jq -r --arg l "$2" '[.results.A.frames[]? | select((.data.values | length) > 1) | "\(.schema.fields[1].labels[$l] // "-") \(.data.values[1][0])"] | if length == 0 then "aucune série" else sort | join(",") end'
}
ouvrir() {
  kubectl port-forward -n openbao pod/openbao-0 --address 127.0.0.1 :8200 > "$W/redirection.log" 2>&1 & PF=$!
  for _ in $(seq 75); do
    PORT=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9][0-9]*\) -> 8200$/\1/p' "$W/redirection.log" | head -1)
    [ -n "$PORT" ] && break; kill -0 "$PF" 2>/dev/null || break; sleep 0.2
  done
  [ -n "$PORT" ] && echo "OK   redirection 127.0.0.1:$PORT → openbao-0:8200" || { ko "redirection non ouverte"; return 1; }
}
fermer() { [ -n "$PF" ] || return 0; kill "$PF" 2>/dev/null; wait "$PF" 2>/dev/null; echo "OK   redirection fermée"; PF=; }

etape() {
  local s j p n t0 c
  echo "## S1 : préconditions"
  s=$(racine <<<'bao status -format=json || true')
  [ "$(jq -r .sealed <<<"$s")" = false ] && echo "OK   OpenBao $(jq -r .version <<<"$s") descellé" || { ko "OpenBao scellé ou illisible"; return 1; }
  p=$(racine <<<'bao read -format=json nix-transit/keys/cache' | jq -r '"supply-chain-nix-1:" + .data.keys["1"].public_key')
  [ "$p" = "$PUB" ] && echo "OK   clé publique du cluster égale à cache/cle-publique-openbao.txt" || { ko "clé publique du cluster différente de l'archive"; return 1; }
  [ ! -e "$DEST" ] && echo "OK   ${DEST#"$HOME"/} absent" || { ko "${DEST#"$HOME"/} existe déjà : rien n'est réécrit"; return 1; }
  avant=$(cat "$B8"/*.narinfo | sha256sum | cut -c1-16); echo "     cache de B8 : narinfo $avant"

  echo "## Copie sans signature"
  mkdir -p "$DEST"; cp -al "$B8/nar" "$DEST/nar"; cp "$B8/nix-cache-info" "$DEST/"; mkdir -p "$DEST/log" "$DEST/realisations"
  for f in "$B8"/*.narinfo; do grep -v '^Sig: ' "$f" > "$DEST/${f##*/}"; done
  echo "     $(ls "$DEST"/*.narinfo | wc -l) narinfo, $(cat "$DEST"/*.narinfo | grep -c '^Sig:') ligne Sig ; NAR par liens physiques"

  echo "## S2 : jeton fils ponctuel (racine)"
  racine <<<'bao token create -policy=nix-signature -no-default-policy -ttl=15m -explicit-max-ttl=15m -display-name=nix-b13 -field=token' > "$JS"
  [ -s "$JS" ] && echo "OK   jeton du signataire reçu ($(wc -c < "$JS") octets, valeur jamais affichée)" || { ko "jeton non reçu"; return 1; }
  printf 'X-Vault-Token: %s\n' "$(tr -d '\n' < "$JS")" > "$W/secrets/signataire.entete"; chmod 600 "$W/secrets/signataire.entete"
  ouvrir || return 1
  j=$(api GET nix-transit/keys/cache | sed '$d' | jq -r '"supply-chain-nix-1:" + .data.keys["1"].public_key')
  [ "$j" = "$PUB" ] && echo "OK   lecture de la clé par le signataire : clé archivée" || ko "lecture de la clé par le signataire"

  echo "## S3 : signature"
  B11_CONNECT=127.0.0.1:$PORT B11_TLS_NAME=$NOM_TLS python3 -I "$ICI/b11-signer.py" signer "$DEST" supply-chain-nix-1 "https://$NOM_TLS:$PORT" "$CA" "$JS" lot 250 "$W/signatures.txt" ecrire

  echo "## S7 : révocation"
  echo "     révocation de soi : HTTP $(api POST auth/token/revoke-self '{}' | code)"
  echo "     signature après révocation : HTTP $(api POST nix-transit/sign/cache "{\"input\":\"$(printf %s 'B13' | base64)\"}" | code)"
  fermer

  echo "## S4 : OpenSSL"
  python3 -I "$ICI/b11-signer.py" verifier "$DEST" "$PUB" "$W/ossl"
  echo "## S5 : nix store verify --all"
  mkdir -p "$W/xdg-a" "$W/xdg-b" "$W/xdg-c"
  t0=$(date +%s); XDG_CACHE_HOME=$W/xdg-a nix store verify --store "file://$DEST" --all --trusted-public-keys "$PUB" > "$W/s5a.out" 2>&1; c=$?
  echo "     clé supply-chain-nix-1 seule : code $c en $(( $(date +%s) - t0 )) s ; chemins $(grep -c '^checking' "$W/s5a.out") ; untrusted $(grep -c 'is untrusted' "$W/s5a.out") ; modifiés $(grep -c 'was modified' "$W/s5a.out")"
  XDG_CACHE_HOME=$W/xdg-b nix store verify --store "file://$DEST" --all --trusted-public-keys "$ANCIENNE" > "$W/s5b.out" 2>&1; c=$?
  echo "     clé poc-nix-cache-1 seule : code $c ; untrusted $(grep -c 'is untrusted' "$W/s5b.out")"
  echo "## S6 : substitution de Go dans un store vierge"
  G=$(nix path-info --store "$B7" --all | grep -E -- '-go-1\.26\.10$' | tail -1)
  if XDG_CACHE_HOME=$W/xdg-c nix copy --from "file://$DEST" --to "local?root=$W/racine" --option trusted-public-keys "$PUB" --option require-sigs true "$G" 2> "$W/s6.err"; then
    echo "     $G : RÉUSSIE ; chemins dans le store $(nix path-info --store "local?root=$W/racine" --all | wc -l) ; NarHash $(nix path-info --store "local?root=$W/racine" --json --json-format 1 "$G" | jq -r '.[].narHash')"
  else echo "     ÉCHEC : $(grep -m1 error "$W/s6.err" | cut -c1-200)"; fi
  [ -d "$W/racine" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-b13/racine"

  echo "## S8 : audit du cluster (fichier, lecture seule)"
  racine <<<'tail -n 4000 /openbao/data/audit.log' > "$W/audit.json"
  echo "     jeton créé (réponse de auth/token/create, nix-b13) : $(jq -r 'select(.type=="response" and .request.path=="auth/token/create" and .auth.display_name? and (.response.auth.display_name // "")=="token-nix-b13") | .response.auth | "nom \(.display_name), politiques \(.policies|join(",")), durée \(.lease_duration) s, renouvelable \(.renewable)"' "$W/audit.json" | tail -1)"
  echo "     signatures réussies sur nix-transit/sign/cache, par identité : $(jq -r 'select(.type=="response" and .request.path=="nix-transit/sign/cache" and ((.error // "")=="")) | .auth.display_name' "$W/audit.json" | sort | uniq -c | awk '{print $2 " " $1}' | paste -sd, -)"
  echo "     refus sur nix-transit/sign/cache, par identité : $(jq -r 'select(.type=="response" and .request.path=="nix-transit/sign/cache" and ((.error // "")!="")) | .auth.display_name' "$W/audit.json" | sort | uniq -c | awk '{print $2 " " $1}' | paste -sd, -)"
  python3 -I "$ICI/b11-signer.py" empreintes "$DEST" > "$W/empreintes.txt"
  jq -r 'select(.type=="request" and .request.path=="nix-transit/sign/cache") | .request.data.batch_input[]?.input' "$W/audit.json" > "$W/audit-inputs.txt"
  n=$(grep -c -v '^hmac-sha256:' "$W/audit-inputs.txt"); echo "     entrées des lots dans l'audit : $(wc -l < "$W/audit-inputs.txt"), dont $n en clair"
  while read -r x; do printf '%s' "$x" | base64 -d; echo; done < <(grep -v '^hmac-sha256:' "$W/audit-inputs.txt") | sort > "$W/audit-decodees.txt"
  echo "     empreintes de l'audit égales à celles du cache : $( [ "$(sort "$W/empreintes.txt" | sha256sum)" = "$(sha256sum < "$W/audit-decodees.txt")" ] && echo OUI || echo NON)"
  echo "## S9 : Loki (après 30 s)"
  sleep 30
  echo "     signatures réussies sur nix-transit/sign/cache (1 h), par identité : $(loki "sum by (auth_display_name) (count_over_time({source=\"pods\", espace=\"openbao\"} | json | type=\"response\" | request_path=\"nix-transit/sign/cache\" | error=\"\" [1h]))" auth_display_name)"
  echo "## S10 : cache de B8"
  [ "$(cat "$B8"/*.narinfo | sha256sum | cut -c1-16)" = "$avant" ] && echo "OK   cache de B8 inchangé ($avant)" || ko "cache de B8 modifié"
}

[ ! -e "$L" ] || { echo "REFUS : journal déjà présent : ${L#"$ICI"/}"; exit 1; }
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b13"; mkdir -p "$W"; (umask 077 && mkdir -p "$W/secrets")
(umask 077 && : > "$L")
{ echo "début : $(date -u +%FT%TZ) ; b13-signer.sh $(sha256sum < "$0" | cut -c1-16)…"; etape; fermer; echo "fin : $(date -u +%FT%TZ)"; } >> "$L" 2>&1
for f in "$JETON" "$JS"; do
  [ -s "$f" ] || continue
  n=$(tr -d '\n' < "$f" | grep -c -F -f - "$L" || true)
  [ "$n" = 0 ] || { : > "$L"; echo "KO   jeton dans le journal : journal vidé" | tee "$L"; exit 1; }
done
echo "OK   K4, K5 : jeton root et jeton du signataire absents du journal" >> "$L"
k=$(grep -c '^KO' "$L" || true); [ "$k" = 0 ] || echo "bilan : $k ligne(s) KO" >> "$L"
chmod 644 "$L"; cat "$L"
