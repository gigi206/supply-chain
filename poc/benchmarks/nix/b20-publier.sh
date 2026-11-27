#!/usr/bin/env bash
# Jalon B20 (27/11/2026) : publication dans cache-openbao de la FERMETURE DE CONSTRUCTION des trois sorties de B19 (web, app,
# image non root en Go 1.26.11), sources comprises, narinfo signés par supply-chain-nix-1 ; provenance écrite par la
# construction de B19 (resultats/b19-provenance.enonce.json), signée telle quelle par supply-chain-attestation-1.
# Accord nommé du propriétaire, mot pour mot : « Oui, sources comprises », en réponse à « Publier la fermeture et les produits
# de B19 en un passage, sources comprises ? » (deux jetons fils annoncés). Prédictions : resultats/b20-predictions.md.
# Témoin préalable des sources : resultats/b20-temoin-ca.log (NAR de source réécrit refusé par un store vierge).
# Écritures sur le cluster : deux jetons fils de la racine (nix-signature seule et nix-attestation seule, sans default,
# 15 min), les signatures par lots, une signature de provenance, la révocation de chaque jeton par lui-même.
# Écritures locales : préparation dans ~/.cache/supply-chain-poc/nix-b20, puis AJOUT des narinfo neufs, de leurs NAR et d'une
# enveloppe dans cache-openbao/attestations/ (aucun fichier existant n'est réécrit) ; enveloppe copiée dans resultats/.
# Publication par la fermeture des dérivations des trois sorties (jamais --all), depuis le store de la construction de
# référence nix-b19 (jamais depuis le store d'itération nix-b18). Jetons jamais affichés ni en argument ; journal contrôlé.
# Banc : BANC=<dossier> et BANC_ADDR (OpenBao jetable préparé par b20-banc.sh) ; cache-openbao est alors une COPIE du banc.
# Usage (racine du dépôt) : poc/benchmarks/nix/b20-publier.sh   (journal : poc/benchmarks/nix/resultats/b20-publier.log)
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
W=$HOME/.cache/supply-chain-poc/nix-b20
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
L=$R/b20-publier.log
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
  local s p n c t0 avant nav PUBA h
  echo "## S1 : préconditions"
  s=$(racine <<<'bao status -format=json || true')
  [ "$(jq -r .sealed <<<"$s")" = false ] && echo "OK   OpenBao $(jq -r .version <<<"$s") descellé" || { ko "OpenBao scellé ou illisible"; return 1; }
  [ -s "$PUBA_F" ] || { ko "${PUBA_F##*/} absent : clé de provenance non posée (b16-openbao.sh pose)"; return 1; }
  PUBA=$(cat "$PUBA_F")
  [ -n "${BANC:-}" ] && PUBC=$PUBC_BANC
  p=$(racine <<<'bao read -format=json nix-transit/keys/cache' | jq -r --arg n "$NOMC" '$n + ":" + .data.keys["1"].public_key')
  [ "$p" = "$PUBC" ] && echo "OK   clé cache du serveur égale à l'archive" || { ko "clé cache du serveur différente de l'archive"; return 1; }
  p=$(racine <<<'bao read -format=json nix-transit/keys/attestation' | jq -r '"supply-chain-attestation-1:" + .data.keys["1"].public_key')
  [ "$p" = "$PUBA" ] && echo "OK   clé attestation du serveur égale à l'archive" || { ko "clé attestation du serveur différente de l'archive"; return 1; }
  [ "$(sha256sum < "$PROV" | cut -c1-16)" = "$PROV_SHA" ] && echo "OK   provenance de B19 : sha256 $PROV_SHA… égal à celui noté par la construction (b19.log)" || { ko "provenance de B19 différente de celle notée dans b19.log"; return 1; }
  for x in "$WEB" "$APP" "$IMG"; do
    nix path-info --store "$S15" "$x" > /dev/null 2>&1 || { ko "$x absent du store de B19"; return 1; }
  done
  for x in "$APP" "$IMG"; do [ ! -e "$DEST/${x:11:32}.narinfo" ] || { ko "${x##*/} déjà dans le cache : rien n'est réécrit"; return 1; }; done
  echo "OK   web, app et image dans le store de B19 ; app et image absentes du cache ; web $( [ -e "$DEST/${WEB:11:32}.narinfo" ] && echo "déjà publié (B16)" || echo absent)"
  [ ! -e "$DEST/attestations/${IMG:11:32}.provenance.dsse.json" ] || { ko "attestation de l'image déjà présente"; return 1; }
  avant=$(empreinte_dest); nav=$(narinfos_dest | wc -l); echo "     cache : $nav narinfo, empreinte $avant"

  echo "## S2 : préparation (fermeture de construction des 3 sorties, zstd, puis retrait de ce que le cache a déjà)"
  local DRVS
  mapfile -t DRVS < <(for x in "$WEB" "$APP" "$IMG"; do nix path-info --store "$S15" --json --json-format 1 "$x" | jq -r '.[].deriver'; done)
  NIX_REMOTE="$S15" nix-store -qR --include-outputs "${DRVS[@]}" 2> "$W/qr.err" | grep -v '\.drv$' | sort -u > "$W/fermeture.txt"
  mapfile -t VALIDES < <(nix path-info --store "$S15" $(cat "$W/fermeture.txt") 2> /dev/null)
  echo "     dérivations racines : $(printf '%s\n' "${DRVS[@]##*/}" | paste -sd' ' -) ; fermeture hors .drv : $(wc -l < "$W/fermeture.txt") ; valides : ${#VALIDES[@]}"
  mkdir -p "$W/xdg-p"
  XDG_CACHE_HOME=$W/xdg-p nix copy --store "$S15" --to "file://$STAGE?compression=zstd" "${VALIDES[@]}" 2> "$W/s2.err" \
    || { ko "nix copy : $(grep -m1 error "$W/s2.err" | cut -c1-200)"; return 1; }
  echo "     fermeture copiée : $(ls "$STAGE"/*.narinfo | wc -l) narinfo"
  for f in "$STAGE"/*.narinfo; do
    [ -e "$DEST/${f##*/}" ] || continue
    rm -f -- "$f"
  done
  # NAR orphelins seulement : deux chemins de même contenu partagent un NAR (banc du 27/11, 15:57, T1 en code 4).
  sed -n 's/^URL: //p' "$STAGE"/*.narinfo | sort -u > "$W/nar-gardes.txt"
  for n in "$STAGE"/nar/*; do grep -qxF "nar/${n##*/}" "$W/nar-gardes.txt" || rm -f -- "$n"; done
  echo "     NAR gardés : $(ls "$STAGE/nar" | wc -l) pour $(wc -l < "$W/nar-gardes.txt") URL distinctes"
  for x in "$APP" "$IMG"; do [ -e "$STAGE/${x:11:32}.narinfo" ] || { ko "préparation : ${x##*/} manque"; return 1; }; done
  echo "OK   préparation : $(ls "$STAGE"/*.narinfo | wc -l) narinfo neufs (app et image compris), $(du -sh "$STAGE" | cut -f1) ; à adresse de contenu : $(grep -l '^CA:' "$STAGE"/*.narinfo | wc -l)"
  echo "     lignes Sig copiées du store : $(cat "$STAGE"/*.narinfo | grep -c '^Sig:') ; compression $(grep -h '^Compression' "$STAGE"/*.narinfo | sort -u | paste -sd, -)"
  for f in "$STAGE"/*.narinfo; do grep -q '^Sig: ' "$f" && sed -i '/^Sig: /d' "$f"; done   # la préparation ne porte que la nouvelle signature
  echo "     lignes Sig après nettoyage : $(cat "$STAGE"/*.narinfo | grep -c '^Sig:')"
  mkdir -p "$W/xdg-t0"; XDG_CACHE_HOME=$W/xdg-t0 nix store verify --store "file://$STAGE" --all --trusted-public-keys "$PUBC" > "$W/t0.out" 2>&1; c=$?
  echo "     T0 avant signature, clé ${PUBC%%:*} seule : code $c ; untrusted $(grep -c 'is untrusted' "$W/t0.out") (les chemins CA: sont acceptés sans signature)"

  echo "## S3 : provenance de B19 (écrite par la construction, signée telle quelle)"
  # Écart Loki de B20 (27/11/2026) : la ligne d'audit de la signature porte le PAE en clair (base64, environ 4/3 de l'énoncé, plus
  # environ 2 Ko) ; au-delà de max_line_size de Loki (960KB = 983 040 octets depuis b20-loki), Loki la rejette : refus de signer.
  local estim; estim=$(( $(wc -c < "$PROV") * 4 / 3 + 4096 ))
  [ "$estim" -lt 983040 ] && echo "OK   ligne d'audit estimée à $estim octets, sous la limite de Loki (983 040)" || { ko "ligne d'audit estimée à $estim octets, au-delà de la limite de Loki : rien n'est signé"; return 1; }
  mkdir -p "$W/provenance"; cp -- "$PROV" "$W/provenance/enonce.json"
  echo "     énoncé : $(wc -c < "$W/provenance/enonce.json") octets, sha256 $(sha256sum < "$W/provenance/enonce.json" | cut -c1-16)… ; sujets $(jq -r '[.subject[].name] | join(" ")' "$W/provenance/enonce.json" | cut -c1-200)"
  echo "## S4 : jetons fils ponctuels (racine), un par rôle"
  jeton_fils nix-signature nix-b20-cache "$JC" || return 1
  jeton_fils nix-attestation nix-b20-attestation "$JA" || return 1
  ouvrir || return 1
  echo "     séparation : jeton attestation sur sign/cache : HTTP $(api "$JA.entete" POST nix-transit/sign/cache "{\"input\":\"$(printf %s B20 | base64)\"}" | code) ; jeton cache sur sign/attestation : HTTP $(api "$JC.entete" POST nix-transit/sign/attestation "{\"input\":\"$(printf %s B20 | base64)\"}" | code)"
  echo "     lecture de sa clé : cache $(api "$JC.entete" GET nix-transit/keys/cache | code) ; attestation $(api "$JA.entete" GET nix-transit/keys/attestation | code) ; croisée (jeton cache sur keys/attestation) $(api "$JC.entete" GET nix-transit/keys/attestation | code)"

  echo "## S5 : signature des narinfo neufs (supply-chain-nix-1)"
  py "$ICI/b11-signer.py" signer "$STAGE" "$NOMC" "$BASE" "$CAB" "$JC" lot 250 "$W/signatures.txt" ecrire
  echo "## S6 : signature de la provenance (supply-chain-attestation-1)"
  py "$ICI/b16-attester.py" signer "$W/provenance/enonce.json" "$BASE" "$CAB" "$JA" supply-chain-attestation-1 "$W/provenance/enveloppe.dsse.json"

  echo "## S7 : révocation"
  echo "     révocation de soi : cache HTTP $(api "$JC.entete" POST auth/token/revoke-self '{}' | code) ; attestation HTTP $(api "$JA.entete" POST auth/token/revoke-self '{}' | code)"
  echo "     après révocation : sign/cache HTTP $(api "$JC.entete" POST nix-transit/sign/cache "{\"input\":\"$(printf %s B20 | base64)\"}" | code) ; sign/attestation HTTP $(api "$JA.entete" POST nix-transit/sign/attestation "{\"input\":\"$(printf %s B20 | base64)\"}" | code)"
  fermer

  echo "## S8 : vérifications hors OpenBao"
  python3 -I "$ICI/b11-signer.py" verifier "$STAGE" "$PUBC" "$W/ossl"
  mkdir -p "$W/xdg-t1"; XDG_CACHE_HOME=$W/xdg-t1 nix store verify --store "file://$STAGE" --all --trusted-public-keys "$PUBC" > "$W/t1.out" 2>&1; c=$?
  echo "     T1 après signature, clé ${PUBC%%:*} seule : code $c ; untrusted $(grep -c 'is untrusted' "$W/t1.out")"
  python3 -I "$ICI/b16-attester.py" verifier "$W/provenance/enveloppe.dsse.json" "$PUBA" "$W/ossl-a" "$R15$IMG" "$R15$APP/bin/sample-app"
  if [ -z "${BANC:-}" ]; then   # vérification indépendante (cosign 3.1.4, mise.toml), comme b16-cosign.sh
    { printf '302a300506032b6570032100' | xxd -r -p; cut -d: -f2 "$PUBA_F" | base64 -d; } | openssl pkey -pubin -inform DER -out "$W/attestation.pem"
    echo "     cosign, image : $(cosign verify-blob-attestation --key "$W/attestation.pem" --signature "$W/provenance/enveloppe.dsse.json" --type slsaprovenance1 --insecure-ignore-tlog=true "$R15$IMG" 2>&1 | grep -v -E 'deprecated|WARNING' | tail -1)"
  fi
  echo "     témoin de clé : même enveloppe vérifiée avec la clé du cache (keyid changé)"
  jq --arg k "${PUBC%%:*}" '.signatures[0].keyid = $k' "$W/provenance/enveloppe.dsse.json" > "$W/provenance/temoin-cle.json"
  python3 -I "$ICI/b16-attester.py" verifier "$W/provenance/temoin-cle.json" "$PUBC" "$W/ossl-t" | head -1

  echo "## S9 : fusion dans le cache (ajouts seulement)"
  for f in "$STAGE"/nar/*; do [ -e "$DEST/nar/${f##*/}" ] || cp -- "$f" "$DEST/nar/"; done
  for f in "$STAGE"/*.narinfo; do [ -e "$DEST/${f##*/}" ] && { ko "${f##*/} apparu dans le cache"; return 1; }; cp -- "$f" "$DEST/"; done
  mkdir -p "$DEST/attestations"   # existe depuis B16
  cp -- "$W/provenance/enveloppe.dsse.json" "$DEST/attestations/${IMG:11:32}.provenance.dsse.json"
  echo "     cache : $(narinfos_dest | wc -l) narinfo ; attestations/ : $(ls "$DEST/attestations" | paste -sd' ' -)"
  n=$(for f in $(narinfos_dest); do b=${f##*/}; [ -e "$STAGE/$b" ] || cat "$f"; done | sha256sum | cut -c1-16)
  [ "$n" = "$avant" ] && echo "OK   les $nav narinfo existants sont inchangés ($avant)" || ko "narinfo existants modifiés ($n au lieu de $avant)"

  echo "## S10 : substitution dans un store vierge (cache complet)"
  local CLES=$PUBC; [ -n "${BANC:-}" ] && CLES="$(cat "$ICI/cache/cle-publique-openbao.txt") $PUBC"
  mkdir -p "$W/xdg-s"
  if XDG_CACHE_HOME=$W/xdg-s nix copy --from "file://$DEST" --to "local?root=$W/racine" --option trusted-public-keys "$CLES" --option require-sigs true "$IMG" "$APP" "$WEB" 2> "$W/s10.err"; then
    echo "     image, app, web : RÉUSSIE ; chemins $(nix path-info --store "local?root=$W/racine" --all | wc -l) ; NarHash de l'image égal à B19 : $( [ "$(nix path-info --store "local?root=$W/racine" --json --json-format 1 "$IMG" | jq -r '.[].narHash')" = "$(nix path-info --store "$S15" --json --json-format 1 "$IMG" | jq -r '.[].narHash')" ] && echo OUI || echo NON)"
  else echo "     ÉCHEC : $(grep -m1 error "$W/s10.err" | cut -c1-200)"; fi
  mkdir -p "$W/xdg-s2"
  XDG_CACHE_HOME=$W/xdg-s2 nix copy --from "file://$DEST" --to "local?root=$W/racine-temoin" --option trusted-public-keys "$ANCIENNE" --option require-sigs true "$APP" 2> "$W/s10b.err" \
    && echo "     témoin, clé poc-nix-cache-1 seule : ACCEPTÉ (anomalie)" || echo "     témoin, clé poc-nix-cache-1 seule : refusé ($(grep -m1 -o -E 'lacks a signature[^;]*|no signature[^;]*|is not valid|untrusted' "$W/s10b.err" | head -1))"
  chmod -R u+w -- "$W/racine" "$W/racine-temoin" 2>/dev/null
  mkdir -p "$W/xdg-v"; t0=$(date +%s); XDG_CACHE_HOME=$W/xdg-v nix store verify --store "file://$DEST" --all --trusted-public-keys "$CLES" > "$W/s10v.out" 2>&1; c=$?
  echo "     verify --all du cache : code $c en $(( $(date +%s) - t0 )) s ; chemins $(grep -c '^checking' "$W/s10v.out") ; untrusted $(grep -c 'is untrusted' "$W/s10v.out")"

  echo "## S11 : audit (lecture seule)"
  if [ -n "${BANC:-}" ]; then cp "$BANC/audit.log" "$W/audit.json"; else racine <<<'tail -n 4000 /openbao/data/audit.log' > "$W/audit.json"; fi
  for nm in nix-b20-cache nix-b20-attestation; do
    echo "     jeton $nm : $(jq -r --arg n "token-$nm" 'select(.type=="response" and .request.path=="auth/token/create" and (.response.auth.display_name // "")==$n) | .response.auth | "politiques \(.policies|join(",")), token_ttl \(.token_ttl // "?")"' "$W/audit.json" | tail -1)"
  done
  for k in cache attestation; do
    echo "     sign/$k réussies, par identité : $(jq -r --arg p "nix-transit/sign/$k" 'select(.type=="response" and .request.path==$p and ((.error // "")=="")) | .auth.display_name' "$W/audit.json" | sort | uniq -c | awk '{print $2 " " $1}' | paste -sd, -) ; refus : $(jq -r --arg p "nix-transit/sign/$k" 'select(.type=="response" and .request.path==$p and ((.error // "")!="")) | (.auth.display_name // "anonyme")' "$W/audit.json" | sort | uniq -c | awk '{print $2 " " $1}' | paste -sd, -)"
  done
  python3 -I "$ICI/b11-signer.py" empreintes "$STAGE" | sort > "$W/empreintes.txt"
  jq -r 'select(.type=="request" and .request.path=="nix-transit/sign/cache" and .auth.display_name=="token-nix-b20-cache") | .request.data.batch_input[]?.input' "$W/audit.json" \
    | grep -v '^hmac-sha256:' | while read -r x; do printf '%s' "$x" | base64 -d; echo; done | sort > "$W/audit-cache.txt"
  echo "     empreintes des narinfo dans l'audit : $(wc -l < "$W/audit-cache.txt") en clair ; égales à la préparation : $( [ "$(sha256sum < "$W/audit-cache.txt")" = "$(sha256sum < "$W/empreintes.txt")" ] && echo OUI || echo NON)"
  a=$(jq -r 'select(.type=="request" and .request.path=="nix-transit/sign/attestation" and .auth.display_name=="token-nix-b20-attestation") | .request.data.input' "$W/audit.json" | grep -v '^hmac-sha256:' | head -1)
  echo "     PAE de la provenance dans l'audit : $( [ -n "$a" ] && echo "en clair" || echo "absent ou haché") ; égal au PAE de l'énoncé : $( [ "$a" = "$(python3 -I "$ICI/b16-attester.py" pae "$W/provenance/enonce.json")" ] && echo OUI || echo NON)"
  if [ -z "${BANC:-}" ]; then
    echo "## S12 : Loki (après 30 s)"
    sleep 30
    for k in cache attestation; do
      v=$(loki "sum by (auth_display_name) (count_over_time({source=\"pods\", espace=\"openbao\"} | json | type=\"response\" | request_path=\"nix-transit/sign/$k\" | error=\"\" [1h]))" auth_display_name)
      echo "     sign/$k réussies (1 h), par identité : $v"
      grep -q "token-nix-b20-$k" <<<"$v" || ko "Loki ne voit pas la signature sign/$k du jeton nix-b20-$k"   # écart Loki de B20 : plus jamais silencieux
    done
  fi
  cp "$W/provenance/enveloppe.dsse.json" "$R/b19-provenance.dsse.json"
  echo "     enveloppe copiée dans ${R#"$DEPOT"/} (b19-provenance.dsse.json)"
}

[ ! -e "$L" ] || { echo "REFUS : journal déjà présent : ${L#"$DEPOT"/}"; exit 1; }
[ -n "${BANC:-}" ] || { [ -d "$W" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-b20"; rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b20"; }
mkdir -p "$W"; (umask 077 && mkdir -p "$W/secrets")
(umask 077 && : > "$L")
{ echo "début : $(date -u +%FT%TZ) ; b20-publier.sh $(sha256sum < "${BASH_SOURCE[0]}" | cut -c1-16)…${BANC:+ ; BANC}"; etape; fermer; echo "fin : $(date -u +%FT%TZ)"; } >> "$L" 2>&1
for f in "$JETON" "$JC" "$JA"; do
  [ -s "$f" ] || continue
  n=$(tr -d '\n' < "$f" | grep -c -F -f - "$L" "$R/b19-provenance.dsse.json" 2>/dev/null | awk -F: '{s+=$NF} END {print s+0}')
  [ "$n" = 0 ] || { : > "$L"; echo "KO   jeton dans le journal ou la provenance : journal vidé" | tee "$L"; exit 1; }
done
echo "OK   K4, K5 : jeton root et jetons des signataires absents du journal et de la provenance" >> "$L"
k=$(grep -c '^KO' "$L" || true); [ "$k" = 0 ] || echo "bilan : $k ligne(s) KO" >> "$L"
chmod 644 "$L"; cat "$L"
