#!/usr/bin/env bash
# Jalon B20 (27/11/2026), suite de l'écart Loki : RE-SIGNATURE de la provenance de B19 par supply-chain-attestation-1, pour que la
# signature soit visible dans Loki (les lignes d'audit de la signature du 27/11 à 15:58:48Z, 300 Ko, ont été rejetées par la
# limite de 256 Ko, relevée depuis à 960KB). Accord nommé du propriétaire, mot pour mot : « Re-signer », en réponse à « Que faire
# des deux lignes d'audit de B20 absentes de Loki ? » (option : jeton fils nix-attestation).
# Écritures sur le cluster : un jeton fils de la racine (nix-attestation seule, sans default, 15 min), une signature, la
# révocation du jeton par lui-même. Rien n'est écrit dans cache-openbao : Ed25519 est déterministe, la nouvelle enveloppe doit
# être identique à resultats/b19-provenance.dsse.json et à celle du cache, ce qui est contrôlé.
# Banc : BANC=<dossier> et BANC_ADDR (OpenBao jetable de b20-resigner-banc.sh) ; enveloppe comparée à elle-même (autre clé).
# Usage (racine du dépôt) : poc/benchmarks/nix/b20-resigner.sh   (journal : poc/benchmarks/nix/resultats/b20-resigner.log)
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
DEPOT=$(cd "$ICI/../../.." && pwd)
R=$ICI/resultats
JETON=$HOME/.cache/supply-chain-poc/08/secrets/openbao-root.token
CA=$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt
NOM_TLS=openbao.openbao.svc.cluster.local
PUBC=$(cat "$ICI/cache/cle-publique-openbao.txt")          # supply-chain-nix-1 (narinfo)
PUBA_F=$ICI/cache/cle-publique-attestation.txt              # supply-chain-attestation-1 (provenance), posée par b16-openbao.sh
ANCIENNE=$(cat "$ICI/cache/cle-publique.txt")               # poc-nix-cache-1, détruite en B14
DEST=$HOME/.cache/supply-chain-poc/nix-cache/cache-openbao
W=$HOME/.cache/supply-chain-poc/nix-b20-resigner
S15="local?root=$HOME/.cache/supply-chain-poc/nix-b19/racine"   # store de la construction de référence de B19
R15=$HOME/.cache/supply-chain-poc/nix-b19/racine
PROV=$ICI/resultats/b19-provenance.enonce.json             # écrite par la construction de B19 ; signée octet pour octet
PROV_SHA=$(sed -n 's/^     taille [0-9]* octets, sha256 \([0-9a-f]*\)….*/\1/p' "$ICI/resultats/b19.log")   # 16 caractères notés par b17.sh
SORTIES_JSON=$(jq -c '[.subject[].annotations | {(.nixAttribute): .nixStorePath}] | add' "$PROV")
WEB=$(jq -r .web <<<"$SORTIES_JSON"); APP=$(jq -r .app <<<"$SORTIES_JSON"); IMG=$(jq -r .image <<<"$SORTIES_JSON")
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
O8=$HOME/.cache/supply-chain-poc/08
GRAF=https://192.168.161.13:3001
PF=; PORT=; BASE=; CAB=$CA; NOMC=supply-chain-nix-1
if [ -n "${BANC:-}" ]; then
  R=$BANC/resultats; JETON=$BANC/secrets/racine.token; CAB=$BANC/tls/vault-ca.pem; W=$BANC/travail; DEST=$BANC/cache-openbao
  PUBA_F=$BANC/cle-publique-attestation.txt; PUBC_BANC=$(cat "$BANC/cle-publique-cache.txt"); mkdir -p "$R"
  NOMC=banc-nix-1   # Nix range les clés de confiance par nom : la clé du banc ne peut pas porter le nom de la vraie (banc du 27/11, 10:25)
fi
L=$R/b20-resigner.log
JC=$W/secrets/cache.token; JA=$W/secrets/attestation.token
STAGE=$W/preparation

racine() {
  if [ -n "${BANC:-}" ]; then
    { tr -d '\n' < "$JETON"; echo; cat; } | env PATH="$BANC/bin:$PATH" BAO_ADDR="$BANC_ADDR" BAO_CACERT="$BANC/tls/vault-ca.pem" HOME="$BANC/home" \
      sh -c 'read -r BAO_TOKEN && export BAO_TOKEN && exec sh -s'
  else
    { tr -d '\n' < "$JETON"; echo; cat; } | kubectl exec -i -n openbao openbao-0 -- sh -c 'read -r BAO_TOKEN && export BAO_TOKEN && exec sh -s'
  fi
}
ko() { echo "KO   $*"; }
api() { # api <fichier d'en-tête> <méthode> <chemin> [corps] : code HTTP en dernière ligne
  local e=$1 m=$2 p=$3; shift 3; local corps=(); [ -n "${1:-}" ] && corps=(--data-binary "$1")
  if [ -n "${BANC:-}" ]; then
    curl -s -S -X "$m" --cacert "$CAB" -H @"$e" -H 'Content-Type: application/json' "${corps[@]}" -w '\n%{http_code}\n' "$BANC_ADDR/v1/$p"
  else
    curl -s -S -X "$m" --resolve "$NOM_TLS:$PORT:127.0.0.1" --cacert "$CA" -H @"$e" -H 'Content-Type: application/json' "${corps[@]}" \
      -w '\n%{http_code}\n' "https://$NOM_TLS:$PORT/v1/$p"
  fi
}
code() { tail -1; }
loki() { # compte Loki par étiquette (compte auditeur, lecture seule)
  local t body; t=$(date -u +%s)000
  body=$(jq -nc --arg q "$1" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -sS -K - --cacert "$CA" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" \
    | jq -r --arg l "$2" '[.results.A.frames[]? | select((.data.values | length) > 1) | "\(.schema.fields[1].labels[$l] // "-") \(.data.values[1][0])"] | if length == 0 then "aucune série" else sort | join(",") end'
}
ouvrir() {
  if [ -n "${BANC:-}" ]; then BASE=$BANC_ADDR; echo "OK   banc : $BANC_ADDR"; return 0; fi
  kubectl port-forward -n openbao pod/openbao-0 --address 127.0.0.1 :8200 > "$W/redirection.log" 2>&1 & PF=$!
  for _ in $(seq 75); do
    PORT=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9][0-9]*\) -> 8200$/\1/p' "$W/redirection.log" | head -1)
    [ -n "$PORT" ] && break; kill -0 "$PF" 2>/dev/null || break; sleep 0.2
  done
  [ -n "$PORT" ] && { BASE=https://$NOM_TLS:$PORT; echo "OK   redirection 127.0.0.1:$PORT → openbao-0:8200"; } || { ko "redirection non ouverte"; return 1; }
}
fermer() { [ -n "$PF" ] || return 0; kill "$PF" 2>/dev/null; wait "$PF" 2>/dev/null; echo "OK   redirection fermée"; PF=; }
py() { # py <outil> <args…> : avec la redirection du cluster si besoin
  if [ -n "${BANC:-}" ]; then python3 -I "$@"; else B11_CONNECT=127.0.0.1:$PORT B11_TLS_NAME=$NOM_TLS python3 -I "$@"; fi
}
narinfos_dest() { find "$DEST" -maxdepth 1 -name '*.narinfo' | sort; }
empreinte_dest() { narinfos_dest | xargs cat | sha256sum | cut -c1-16; }
jeton_fils() { # jeton_fils <politique> <nom> <fichier>
  racine <<<"bao token create -policy=$1 -no-default-policy -ttl=15m -explicit-max-ttl=15m -display-name=$2 -field=token" > "$3"
  [ -s "$3" ] && echo "OK   jeton $2 reçu ($(wc -c < "$3") octets, valeur jamais affichée)" || { ko "jeton $2 non reçu"; return 1; }
  printf 'X-Vault-Token: %s\n' "$(tr -d '\n' < "$3")" > "$3.entete"; chmod 600 "$3.entete"
}

etape() {
  local s p n a ENV_REF
  echo "## S1 : préconditions"
  s=$(racine <<<'bao status -format=json || true')
  [ "$(jq -r .sealed <<<"$s")" = false ] && echo "OK   OpenBao $(jq -r .version <<<"$s") descellé" || { ko "OpenBao scellé ou illisible"; return 1; }
  [ -s "$PUBA_F" ] || { ko "${PUBA_F##*/} absent"; return 1; }
  PUBA=$(cat "$PUBA_F")
  p=$(racine <<<'bao read -format=json nix-transit/keys/attestation' | jq -r '"supply-chain-attestation-1:" + .data.keys["1"].public_key')
  [ "$p" = "$PUBA" ] && echo "OK   clé attestation du serveur égale à l'archive" || { ko "clé attestation du serveur différente de l'archive"; return 1; }
  [ "$(sha256sum < "$PROV" | cut -c1-16)" = "$PROV_SHA" ] && echo "OK   provenance de B19 : sha256 $PROV_SHA… égal à celui noté par la construction (b19.log)" || { ko "provenance de B19 différente"; return 1; }
  ENV_REF=$ICI/resultats/b19-provenance.dsse.json
  [ -z "${BANC:-}" ] && { cmp -s "$ENV_REF" "$DEST/attestations/${IMG:11:32}.provenance.dsse.json" && echo "OK   enveloppe de référence (b20-publier) identique à celle du cache" || { ko "enveloppe du dépôt différente de celle du cache"; return 1; }; }
  a=$(( $(wc -c < "$PROV") * 4 / 3 + 4096 ))
  [ "$a" -lt 983040 ] && echo "OK   ligne d'audit estimée à $a octets, sous la limite de Loki (983 040)" || { ko "ligne d'audit estimée trop longue : rien n'est signé"; return 1; }
  [ -z "${BANC:-}" ] && echo "     limite de Loki en service : $(ssh -i "$HOME/.cache/supply-chain-poc/08/ssh/id_ed25519" -o UserKnownHostsFile="$HOME/.cache/supply-chain-poc/08/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes poc@192.168.161.13 "sudo curl -s --cacert /etc/loki/tls/ca-poc.crt --cert /etc/loki/tls/loki-interne.crt --key /etc/loki/tls/loki-interne.key https://192.168.161.13:3100/config" | grep -E '^  max_line_size:' | tr -s ' ')"
  mkdir -p "$W/provenance"; cp -- "$PROV" "$W/provenance/enonce.json"

  echo "## S2 : jeton fils ponctuel (racine), rôle attestation seul"
  jeton_fils nix-attestation nix-b20-resigne "$JA" || return 1
  ouvrir || return 1
  echo "     séparation : jeton attestation sur sign/cache : HTTP $(api "$JA.entete" POST nix-transit/sign/cache "{\"input\":\"$(printf %s B20 | base64)\"}" | code) ; lecture de keys/attestation : HTTP $(api "$JA.entete" GET nix-transit/keys/attestation | code)"
  echo "## S3 : signature de la provenance (supply-chain-attestation-1)"
  py "$ICI/b16-attester.py" signer "$W/provenance/enonce.json" "$BASE" "$CAB" "$JA" supply-chain-attestation-1 "$W/provenance/enveloppe.dsse.json"
  echo "## S4 : révocation"
  echo "     révocation de soi : HTTP $(api "$JA.entete" POST auth/token/revoke-self '{}' | code) ; signature après révocation : HTTP $(api "$JA.entete" POST nix-transit/sign/attestation "{\"input\":\"$(printf %s B20 | base64)\"}" | code)"
  fermer

  echo "## S5 : vérifications"
  python3 -I "$ICI/b16-attester.py" verifier "$W/provenance/enveloppe.dsse.json" "$PUBA" "$W/ossl-a" "$R15$IMG" "$R15$APP/bin/sample-app"
  if [ -z "${BANC:-}" ]; then
    cmp -s "$W/provenance/enveloppe.dsse.json" "$ENV_REF" && echo "OK   nouvelle enveloppe identique octet pour octet à celle de B20 (Ed25519 déterministe)" || ko "nouvelle enveloppe différente de celle de B20"
    { printf '302a300506032b6570032100' | xxd -r -p; cut -d: -f2 "$PUBA_F" | base64 -d; } | openssl pkey -pubin -inform DER -out "$W/attestation.pem"
    echo "     cosign, image : $(cosign verify-blob-attestation --key "$W/attestation.pem" --signature "$W/provenance/enveloppe.dsse.json" --type slsaprovenance1 --insecure-ignore-tlog=true "$R15$IMG" 2>&1 | grep -v -E 'deprecated|WARNING' | tail -1)"
  fi

  echo "## S6 : audit (lecture seule)"
  if [ -n "${BANC:-}" ]; then cp "$BANC/audit.log" "$W/audit.json"; else racine <<<'tail -n 4000 /openbao/data/audit.log' > "$W/audit.json"; fi
  echo "     jeton nix-b20-resigne : $(jq -r 'select(.type=="response" and .request.path=="auth/token/create" and (.response.auth.display_name // "")=="token-nix-b20-resigne") | .response.auth | "politiques \(.policies|join(",")), token_ttl \(.token_ttl // "?")"' "$W/audit.json" | tail -1)"
  echo "     sign/attestation réussies par token-nix-b20-resigne : $(jq -r 'select(.type=="response" and .request.path=="nix-transit/sign/attestation" and ((.error // "")=="") and .auth.display_name=="token-nix-b20-resigne") | .type' "$W/audit.json" | wc -l)"
  a=$(jq -r 'select(.type=="request" and .request.path=="nix-transit/sign/attestation" and .auth.display_name=="token-nix-b20-resigne") | .request.data.input' "$W/audit.json" | grep -v '^hmac-sha256:' | head -1)
  echo "     PAE dans l'audit : $( [ -n "$a" ] && echo "en clair" || echo "absent ou haché") ; égal au PAE de l'énoncé : $( [ "$a" = "$(python3 -I "$ICI/b16-attester.py" pae "$W/provenance/enonce.json")" ] && echo OUI || echo NON)"
  if [ -z "${BANC:-}" ]; then
    echo "## S7 : Loki (après 60 s)"
    sleep 60
    v=$(loki "sum by (auth_display_name) (count_over_time({source=\"pods\", espace=\"openbao\"} | json | type=\"response\" | request_path=\"nix-transit/sign/attestation\" | error=\"\" [1h]))" auth_display_name)
    echo "     sign/attestation réussies (1 h), par identité : $v"
    grep -q 'token-nix-b20-resigne' <<<"$v" && echo "OK   signature visible dans Loki (auditeur, Grafana, | json)" || ko "Loki ne voit pas la signature de token-nix-b20-resigne"
  fi
}

[ ! -e "$L" ] || { echo "REFUS : journal déjà présent : ${L#"$DEPOT"/}"; exit 1; }
[ -n "${BANC:-}" ] || { [ -d "$W" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-b20-resigner"; rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b20-resigner"; }
mkdir -p "$W"; (umask 077 && mkdir -p "$W/secrets")
(umask 077 && : > "$L")
{ echo "début : $(date -u +%FT%TZ) ; b20-resigner.sh $(sha256sum < "${BASH_SOURCE[0]}" | cut -c1-16)…${BANC:+ ; BANC}"; etape; fermer; echo "fin : $(date -u +%FT%TZ)"; } >> "$L" 2>&1
for f in "$JETON" "$JA"; do
  [ -s "$f" ] || continue
  n=$(tr -d '\n' < "$f" | grep -c -F -f - "$L" 2>/dev/null | awk -F: '{s+=$NF} END {print s+0}')
  [ "$n" = 0 ] || { : > "$L"; echo "KO   jeton dans le journal ou la provenance : journal vidé" | tee "$L"; exit 1; }
done
echo "OK   K4, K5 : jeton root et jeton du signataire absents du journal" >> "$L"
k=$(grep -c '^KO' "$L" || true); [ "$k" = 0 ] || echo "bilan : $k ligne(s) KO" >> "$L"
chmod 644 "$L"; cat "$L"
