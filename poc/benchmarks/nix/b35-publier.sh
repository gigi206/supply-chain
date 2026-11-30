#!/usr/bin/env bash
# Jalon B35 (28/11/2026) : publication dans cache-openbao de la FERMETURE DE CONSTRUCTION d'attributs d'un flake du banc,
# sources comprises, narinfo signés par supply-chain-nix-1 ; provenance (facultative) signée telle quelle par
# supply-chain-attestation-1. Version paramétrée de b20-publier.sh (mêmes étapes S1 à S12, mêmes contrôles).
# B35 : la chaîne Rust sans graine (rustc196 et cargo196 de b34/flake.nix, mrustc → 1.90 → … → 1.96.1), construite dans le
# store de banc nix-b25 ; pas de provenance (la chaîne n'a pas de passage de référence). Accord du propriétaire : « ok » à la
# liste des suites de B33 (dont « la mise de la chaîne Rust dans le cache signé »), puis « Ce qui entre en sortie » pour la
# portée de la règle de B29. Prédictions : resultats/b35-predictions.md.
# Écarts voulus avec b20-publier.sh : (1) attributs, flake et store source en paramètres ; (2) refus si l'arbre n'est pas
# propre ou si ce script diffère de sa version au commit (comme b17.sh) ; (3) NAR DÉPLACÉS de la préparation vers le cache
# (même système de fichiers), et non copiés, pour ne pas occuper deux fois la place ; (4) provenance facultative (PROV).
# Écritures sur le cluster : jetons fils de la racine (nix-signature seule ; nix-attestation seule si PROV), 15 min, les
# signatures par lots, la révocation de chaque jeton par lui-même. Écritures locales : préparation dans
# ~/.cache/supply-chain-poc/nix-<NOM>, puis AJOUT des narinfo neufs et de leurs NAR dans cache-openbao (aucun fichier existant
# n'est réécrit). Jetons jamais affichés ni en argument ; journal contrôlé.
# Paramètres : NOM (b35), DOSSIER (b34), ATTRS_PUBLIES (« rustc196 cargo196 »), RSRC (racine du store source,
# nix-b25/racine), PROV et PROV_SHA (énoncé de provenance et ses 16 premiers caractères de sha256), SUJET_PROV (attribut
# dont la sortie est le sujet vérifié de la provenance).
# Banc : BANC=<dossier> et BANC_ADDR (OpenBao jetable préparé par b20-banc.sh) ; cache-openbao est alors une COPIE du banc.
# Usage (racine du dépôt, arbre propre) : poc/benchmarks/nix/b35-publier.sh   (journal : resultats/<NOM>-publier.log)
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
DEPOT=$(git -C "$ICI" rev-parse --show-toplevel)
REL=${ICI#"$DEPOT"/}
NOM=${NOM:-b35}; DOSSIER=${DOSSIER:-b34}; read -r -a ATTRS <<<"${ATTRS_PUBLIES:-rustc196 cargo196}"
PROV=${PROV:-}; PROV_SHA=${PROV_SHA:-}; SUJET_PROV=${SUJET_PROV:-}
R=$ICI/resultats
JETON=$HOME/.cache/supply-chain-poc/08/secrets/openbao-root.token
CA=$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt
NOM_TLS=openbao.openbao.svc.cluster.local
PUBC=$(cat "$ICI/cache/cle-publique-openbao.txt")          # supply-chain-nix-1 (narinfo)
PUBA_F=$ICI/cache/cle-publique-attestation.txt              # supply-chain-attestation-1 (provenance)
ANCIENNE=$(cat "$ICI/cache/cle-publique.txt")               # poc-nix-cache-1, détruite en B14
DEST=$HOME/.cache/supply-chain-poc/nix-cache/cache-openbao
W=$HOME/.cache/supply-chain-poc/nix-$NOM
RSRC=${RSRC:-$HOME/.cache/supply-chain-poc/nix-b25/racine}
SSRC="local?root=$RSRC"
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
O8=$HOME/.cache/supply-chain-poc/08
GRAF=https://192.168.161.13:3001
PF=; PORT=; BASE=; CAB=$CA; NOMC=supply-chain-nix-1
REFUS() { echo "REFUS : $*"; exit 1; }

# Refus d'avance (avant tout fichier) : arbre propre, script identique au commit.
[ -z "$(git -C "$DEPOT" status --porcelain)" ] || REFUS "arbre git non propre : rien n'est publié"
REV=$(git -C "$DEPOT" rev-parse HEAD)
[ "$(git -C "$DEPOT" hash-object "$ICI/b35-publier.sh")" = "$(git -C "$DEPOT" rev-parse "$REV:$REL/b35-publier.sh")" ] \
  || REFUS "b35-publier.sh diffère de sa version au commit $REV"
F="git+file://$DEPOT?dir=$REL/$DOSSIER&rev=$REV"

if [ -n "${BANC:-}" ]; then
  R=$BANC/resultats; JETON=$BANC/secrets/racine.token; CAB=$BANC/tls/vault-ca.pem; W=$BANC/travail; DEST=$BANC/cache-openbao
  PUBA_F=$BANC/cle-publique-attestation.txt; PUBC_BANC=$(cat "$BANC/cle-publique-cache.txt"); mkdir -p "$R"
  NOMC=banc-nix-1   # Nix range les clés de confiance par nom : la clé du banc ne peut pas porter le nom de la vraie
fi
L=$R/$NOM-publier.log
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
libre() { df --output=avail -BG "$HOME" | tail -1 | tr -dc 0-9; }

etape() {
  local s p n c t0 avant nav PUBA="" a x
  local -a RACINES=()
  echo "## S1 : préconditions"
  echo "     commit $REV ; flake ${DOSSIER} ; attributs ${ATTRS[*]} ; store source $RSRC ; provenance ${PROV:-aucune} ; libre : $(libre) G"
  s=$(racine <<<'bao status -format=json || true')
  [ "$(jq -r .sealed <<<"$s")" = false ] && echo "OK   OpenBao $(jq -r .version <<<"$s") descellé" || { ko "OpenBao scellé ou illisible"; return 1; }
  [ -n "${BANC:-}" ] && PUBC=$PUBC_BANC
  p=$(racine <<<'bao read -format=json nix-transit/keys/cache' | jq -r --arg n "$NOMC" '$n + ":" + .data.keys["1"].public_key')
  [ "$p" = "$PUBC" ] && echo "OK   clé cache du serveur égale à l'archive" || { ko "clé cache du serveur différente de l'archive"; return 1; }
  if [ -n "$PROV" ]; then
    [ -s "$PUBA_F" ] || { ko "${PUBA_F##*/} absent : clé de provenance non posée"; return 1; }
    PUBA=$(cat "$PUBA_F")
    p=$(racine <<<'bao read -format=json nix-transit/keys/attestation' | jq -r '"supply-chain-attestation-1:" + .data.keys["1"].public_key')
    [ "$p" = "$PUBA" ] && echo "OK   clé attestation du serveur égale à l'archive" || { ko "clé attestation du serveur différente de l'archive"; return 1; }
    [ "$(sha256sum < "$PROV" | cut -c1-16)" = "$PROV_SHA" ] && echo "OK   provenance : sha256 $PROV_SHA… égal à celui noté par la construction" || { ko "provenance différente de celle notée"; return 1; }
  fi
  for a in "${ATTRS[@]}"; do
    x=$(XDG_CACHE_HOME=$W/xdg-e nix eval --store "$SSRC" --raw "$F#$a.outPath" 2> "$W/eval.err") || { ko "évaluation de $a : $(grep -m1 error "$W/eval.err" | cut -c1-200)"; return 1; }
    nix path-info --store "$SSRC" "$x" > /dev/null 2>&1 || { ko "$x ($a) absent du store source"; return 1; }
    [ ! -e "$DEST/${x:11:32}.narinfo" ] || { ko "${x##*/} ($a) déjà dans le cache : rien n'est réécrit"; return 1; }
    RACINES+=("$x"); echo "     $a : $x"
  done
  echo "OK   sorties racines présentes dans le store source et absentes du cache"
  avant=$(empreinte_dest); nav=$(narinfos_dest | wc -l); echo "     cache : $nav narinfo, empreinte $avant"

  echo "## S2 : préparation (fermeture de construction des sorties racines, zstd, puis retrait de ce que le cache a déjà)"
  local DRVS VALIDES
  mapfile -t DRVS < <(for x in "${RACINES[@]}"; do nix path-info --store "$SSRC" --json --json-format 1 "$x" | jq -r '.[].deriver'; done)
  # -qR --include-outputs ne liste que les sorties VALIDES (constat de B34) : on compte aussi celles qui manquent.
  NIX_REMOTE="$SSRC" nix-store -qR "${DRVS[@]}" 2> "$W/qr.err" | sort -u > "$W/qr.txt"
  grep '\.drv$' "$W/qr.txt" > "$W/drvs.txt"
  { grep -v '\.drv$' "$W/qr.txt"; NIX_REMOTE="$SSRC" nix-store -q --outputs $(cat "$W/drvs.txt") 2>> "$W/qr.err"; } | sort -u > "$W/fermeture.txt"
  # Garde : nix path-info sans argument évaluerait le flake du dossier courant (erreur de B15, refaite à l'estimation de B35).
  [ -s "$W/fermeture.txt" ] && [ -s "$W/drvs.txt" ] || { ko "fermeture vide : rien n'est copié"; return 1; }
  # nix path-info s'arrête au premier chemin invalide (banc de B35, 22:53Z : 1 valide sur 1 292) : --check-validity à la place.
  NIX_REMOTE="$SSRC" nix-store --check-validity --print-invalid $(cat "$W/fermeture.txt") 2>> "$W/qr.err" | sort -u > "$W/absentes.txt"
  mapfile -t VALIDES < <(comm -23 "$W/fermeture.txt" "$W/absentes.txt")
  echo "     dérivations : $(wc -l < "$W/drvs.txt") ; sorties : $(wc -l < "$W/fermeture.txt") ; valides : ${#VALIDES[@]} ; absentes du store source : $(wc -l < "$W/absentes.txt")"
  sed 's|^/nix/store/[a-z0-9]*-|       absente : |' "$W/absentes.txt" | head -40
  # Seuls les chemins valides absents du cache sont copiés (nix copy vers un file:// réécrirait sinon des NAR déjà publiés).
  for x in "${VALIDES[@]}"; do [ -e "$DEST/${x:11:32}.narinfo" ] || echo "$x"; done > "$W/a-copier.txt"
  echo "     à copier (valides, absentes du cache) : $(wc -l < "$W/a-copier.txt") ; libre avant : $(libre) G"
  [ -s "$W/a-copier.txt" ] || { ko "rien à copier"; return 1; }
  # nix copy --no-recursive vers file:// exige que les références soient déjà dans la destination (passage A1, 23:03Z :
  # « cannot add … because the reference … ») : la préparation reçoit d'abord les narinfo du cache (pas leurs NAR) ; ils
  # sont retirés plus bas avec tout narinfo déjà présent dans le cache.
  mkdir -p "$STAGE"; cp -- "$DEST/nix-cache-info" "$STAGE/"; find "$DEST" -maxdepth 1 -name '*.narinfo' -exec cp -t "$STAGE" -- {} +
  echo "     préparation amorcée par $(ls "$STAGE"/*.narinfo | wc -l) narinfo du cache (sans NAR)"
  mkdir -p "$W/xdg-p"
  XDG_CACHE_HOME=$W/xdg-p nix copy --no-recursive --store "$SSRC" --to "file://$STAGE?compression=zstd" $(cat "$W/a-copier.txt") 2> "$W/s2.err" \
    || { ko "nix copy : $(grep -m1 error "$W/s2.err" | cut -c1-200)"; return 1; }
  echo "     copiés : $(grep -c '^copying path' "$W/s2.err") chemins ; narinfo dans la préparation : $(ls "$STAGE"/*.narinfo | wc -l) ; libre après : $(libre) G"
  for f in "$STAGE"/*.narinfo; do [ -e "$DEST/${f##*/}" ] && rm -f -- "$f"; done
  # NAR orphelins seulement : deux chemins de même contenu partagent un NAR (banc de B20, 27/11, 15:57).
  sed -n 's/^URL: //p' "$STAGE"/*.narinfo | sort -u > "$W/nar-gardes.txt"
  for n in "$STAGE"/nar/*; do grep -qxF "nar/${n##*/}" "$W/nar-gardes.txt" || rm -f -- "$n"; done
  echo "     NAR gardés : $(ls "$STAGE/nar" | wc -l) pour $(wc -l < "$W/nar-gardes.txt") URL distinctes"
  for x in "${RACINES[@]}"; do [ -e "$STAGE/${x:11:32}.narinfo" ] || { ko "préparation : ${x##*/} manque"; return 1; }; done
  echo "OK   préparation : $(ls "$STAGE"/*.narinfo | wc -l) narinfo neufs (racines comprises), $(du -sh "$STAGE" | cut -f1) ; à adresse de contenu : $(grep -l '^CA:' "$STAGE"/*.narinfo | wc -l)"
  echo "     lignes Sig copiées du store : $(cat "$STAGE"/*.narinfo | grep -c '^Sig:') ; compression $(grep -h '^Compression' "$STAGE"/*.narinfo | sort -u | paste -sd, -)"
  for f in "$STAGE"/*.narinfo; do grep -q '^Sig: ' "$f" && sed -i '/^Sig: /d' "$f"; done   # la préparation ne porte que la nouvelle signature
  echo "     lignes Sig après nettoyage : $(cat "$STAGE"/*.narinfo | grep -c '^Sig:')"
  mkdir -p "$W/xdg-t0"; XDG_CACHE_HOME=$W/xdg-t0 nix store verify --store "file://$STAGE" --all --trusted-public-keys "$PUBC" > "$W/t0.out" 2>&1; c=$?
  echo "     T0 avant signature, clé ${PUBC%%:*} seule : code $c ; untrusted $(grep -c 'is untrusted' "$W/t0.out") (les chemins CA: sont acceptés sans signature)"

  if [ -n "$PROV" ]; then
    echo "## S3 : provenance (écrite par la construction, signée telle quelle)"
    local estim; estim=$(( $(wc -c < "$PROV") * 4 / 3 + 4096 ))
    [ "$estim" -lt 983040 ] && echo "OK   ligne d'audit estimée à $estim octets, sous la limite de Loki (983 040)" || { ko "ligne d'audit estimée à $estim octets, au-delà de la limite de Loki : rien n'est signé"; return 1; }
    mkdir -p "$W/provenance"; cp -- "$PROV" "$W/provenance/enonce.json"
    echo "     énoncé : $(wc -c < "$W/provenance/enonce.json") octets, sha256 $(sha256sum < "$W/provenance/enonce.json" | cut -c1-16)… ; sujets $(jq -r '[.subject[].name] | join(" ")' "$W/provenance/enonce.json" | cut -c1-200)"
  else
    echo "## S3 : pas de provenance (PROV vide)"
  fi
  echo "## S4 : jetons fils ponctuels (racine), un par rôle"
  jeton_fils nix-signature "nix-$NOM-cache" "$JC" || return 1
  [ -z "$PROV" ] || jeton_fils nix-attestation "nix-$NOM-attestation" "$JA" || return 1
  ouvrir || return 1
  echo "     lecture de sa clé : cache $(api "$JC.entete" GET nix-transit/keys/cache | code) ; croisée (jeton cache sur keys/attestation) $(api "$JC.entete" GET nix-transit/keys/attestation | code) ; jeton cache sur sign/attestation : HTTP $(api "$JC.entete" POST nix-transit/sign/attestation "{\"input\":\"$(printf %s B35 | base64)\"}" | code)"
  [ -z "$PROV" ] || echo "     jeton attestation sur sign/cache : HTTP $(api "$JA.entete" POST nix-transit/sign/cache "{\"input\":\"$(printf %s B35 | base64)\"}" | code)"

  echo "## S5 : signature des narinfo neufs (supply-chain-nix-1)"
  py "$ICI/b11-signer.py" signer "$STAGE" "$NOMC" "$BASE" "$CAB" "$JC" lot 250 "$W/signatures.txt" ecrire
  if [ -n "$PROV" ]; then
    echo "## S6 : signature de la provenance (supply-chain-attestation-1)"
    py "$ICI/b16-attester.py" signer "$W/provenance/enonce.json" "$BASE" "$CAB" "$JA" supply-chain-attestation-1 "$W/provenance/enveloppe.dsse.json"
  fi

  echo "## S7 : révocation"
  echo "     révocation de soi : cache HTTP $(api "$JC.entete" POST auth/token/revoke-self '{}' | code)$( [ -z "$PROV" ] || echo " ; attestation HTTP $(api "$JA.entete" POST auth/token/revoke-self '{}' | code)")"
  echo "     après révocation : sign/cache HTTP $(api "$JC.entete" POST nix-transit/sign/cache "{\"input\":\"$(printf %s B35 | base64)\"}" | code)"
  fermer

  echo "## S8 : vérifications hors OpenBao"
  python3 -I "$ICI/b11-signer.py" verifier "$STAGE" "$PUBC" "$W/ossl"
  mkdir -p "$W/xdg-t1"; XDG_CACHE_HOME=$W/xdg-t1 nix store verify --store "file://$STAGE" --all --trusted-public-keys "$PUBC" > "$W/t1.out" 2>&1; c=$?
  echo "     T1 après signature, clé ${PUBC%%:*} seule : code $c ; untrusted $(grep -c 'is untrusted' "$W/t1.out")"
  if [ -n "$PROV" ]; then
    x=$(XDG_CACHE_HOME=$W/xdg-e nix eval --store "$SSRC" --raw "$F#$SUJET_PROV.outPath")
    fic=$RSRC$x   # B38 : sortie en disposition OCI : le fichier vérifié est le blob du manifeste nommé par index.json
    [ -f "$fic/index.json" ] && fic=$fic/blobs/sha256/$(jq -r '.manifests[0].digest' "$fic/index.json" | cut -d: -f2)
    python3 -I "$ICI/b16-attester.py" verifier "$W/provenance/enveloppe.dsse.json" "$PUBA" "$W/ossl-a" "$fic"
  fi

  echo "## S9 : fusion dans le cache (ajouts seulement ; NAR déplacés, pas copiés)"
  for f in "$STAGE"/nar/*; do [ -e "$DEST/nar/${f##*/}" ] || mv -- "$f" "$DEST/nar/"; done
  for f in "$STAGE"/*.narinfo; do [ -e "$DEST/${f##*/}" ] && { ko "${f##*/} apparu dans le cache"; return 1; }; cp -- "$f" "$DEST/"; done
  if [ -n "$PROV" ]; then
    mkdir -p "$DEST/attestations"
    cp -- "$W/provenance/enveloppe.dsse.json" "$DEST/attestations/${x:11:32}.provenance.dsse.json"
  fi
  echo "     cache : $(narinfos_dest | wc -l) narinfo ; libre : $(libre) G"
  n=$(for f in $(narinfos_dest); do b=${f##*/}; [ -e "$STAGE/$b" ] || cat "$f"; done | sha256sum | cut -c1-16)
  [ "$n" = "$avant" ] && echo "OK   les $nav narinfo existants sont inchangés ($avant)" || ko "narinfo existants modifiés ($n au lieu de $avant)"
  for f in "$STAGE"/*.narinfo; do u=$(sed -n 's/^URL: //p' "$f"); [ -e "$DEST/$u" ] || ko "NAR manquant dans le cache : $u (${f##*/})"; done

  echo "## S10 : substitution dans un store vierge (cache complet)"
  local CLES=$PUBC; [ -n "${BANC:-}" ] && CLES="$(cat "$ICI/cache/cle-publique-openbao.txt") $PUBC"
  mkdir -p "$W/xdg-s"
  if XDG_CACHE_HOME=$W/xdg-s nix copy --from "file://$DEST" --to "local?root=$W/racine" --option trusted-public-keys "$CLES" --option require-sigs true "${RACINES[@]}" 2> "$W/s10.err"; then
    echo "     ${ATTRS[*]} : RÉUSSIE ; chemins $(nix path-info --store "local?root=$W/racine" --all | wc -l)"
    for x in "${RACINES[@]}"; do
      echo "     NarHash de ${x##*/} égal au store source : $( [ "$(nix path-info --store "local?root=$W/racine" --json --json-format 1 "$x" | jq -r '.[].narHash')" = "$(nix path-info --store "$SSRC" --json --json-format 1 "$x" | jq -r '.[].narHash')" ] && echo OUI || echo NON)"
    done
  else echo "     ÉCHEC : $(grep -m1 error "$W/s10.err" | cut -c1-200)"; fi
  mkdir -p "$W/xdg-s2"
  XDG_CACHE_HOME=$W/xdg-s2 nix copy --from "file://$DEST" --to "local?root=$W/racine-temoin" --option trusted-public-keys "$ANCIENNE" --option require-sigs true "${RACINES[0]}" 2> "$W/s10b.err" \
    && echo "     témoin, clé poc-nix-cache-1 seule : ACCEPTÉ (anomalie)" || echo "     témoin, clé poc-nix-cache-1 seule : refusé ($(grep -m1 -o -E 'lacks a signature[^;]*|no signature[^;]*|is not valid|untrusted' "$W/s10b.err" | head -1))"
  chmod -R u+w -- "$W/racine" "$W/racine-temoin" 2>/dev/null; rm -rf --one-file-system -- "$W/racine" "$W/racine-temoin"
  mkdir -p "$W/xdg-v"; t0=$(date +%s); XDG_CACHE_HOME=$W/xdg-v nix store verify --store "file://$DEST" --all --trusted-public-keys "$CLES" > "$W/s10v.out" 2>&1; c=$?
  echo "     verify --all du cache : code $c en $(( $(date +%s) - t0 )) s ; chemins $(grep -c '^checking' "$W/s10v.out") ; untrusted $(grep -c 'is untrusted' "$W/s10v.out")"

  echo "## S11 : audit (lecture seule)"
  if [ -n "${BANC:-}" ]; then cp "$BANC/audit.log" "$W/audit.json"; else racine <<<'tail -n 4000 /openbao/data/audit.log' > "$W/audit.json"; fi
  for nm in "nix-$NOM-cache" ${PROV:+"nix-$NOM-attestation"}; do
    echo "     jeton $nm : $(jq -r --arg n "token-$nm" 'select(.type=="response" and .request.path=="auth/token/create" and (.response.auth.display_name // "")==$n) | .response.auth | "politiques \(.policies|join(",")), token_ttl \(.token_ttl // "?")"' "$W/audit.json" | tail -1)"
  done
  echo "     sign/cache réussies, par identité : $(jq -r 'select(.type=="response" and .request.path=="nix-transit/sign/cache" and ((.error // "")=="")) | .auth.display_name' "$W/audit.json" | sort | uniq -c | awk '{print $2 " " $1}' | paste -sd, -)"
  python3 -I "$ICI/b11-signer.py" empreintes "$STAGE" | sort > "$W/empreintes.txt"
  jq -r --arg n "token-nix-$NOM-cache" 'select(.type=="request" and .request.path=="nix-transit/sign/cache" and .auth.display_name==$n) | .request.data.batch_input[]?.input' "$W/audit.json" \
    | grep -v '^hmac-sha256:' | while read -r x; do printf '%s' "$x" | base64 -d; echo; done | sort > "$W/audit-cache.txt"
  echo "     empreintes des narinfo dans l'audit : $(wc -l < "$W/audit-cache.txt") en clair ; égales à la préparation : $( [ "$(sha256sum < "$W/audit-cache.txt")" = "$(sha256sum < "$W/empreintes.txt")" ] && echo OUI || echo NON)"
  if [ -z "${BANC:-}" ]; then
    echo "## S12 : Loki (après 30 s)"
    sleep 30
    v=$(loki "sum by (auth_display_name) (count_over_time({source=\"pods\", espace=\"openbao\"} | json | type=\"response\" | request_path=\"nix-transit/sign/cache\" | error=\"\" [1h]))" auth_display_name)
    echo "     sign/cache réussies (1 h), par identité : $v"
    grep -q "token-nix-$NOM-cache" <<<"$v" || ko "Loki ne voit pas la signature sign/cache du jeton nix-$NOM-cache"
  fi
  if [ -n "$PROV" ]; then cp "$W/provenance/enveloppe.dsse.json" "$R/$NOM-provenance.dsse.json"; echo "     enveloppe copiée dans resultats/$NOM-provenance.dsse.json"; fi
  rm -rf --one-file-system -- "$STAGE/nar"; echo "     préparation : NAR retirés (déplacés dans le cache), narinfo gardés pour le relevé ; libre : $(libre) G"
}

[ ! -e "$L" ] || REFUS "journal déjà présent : ${L#"$DEPOT"/}"
[ -n "${BANC:-}" ] || { [ -d "$W" ] && chmod -R u+w -- "$W"; rm -rf --one-file-system -- "$W"; }
mkdir -p "$W"; (umask 077 && mkdir -p "$W/secrets")
(umask 077 && : > "$L")
{ echo "début : $(date -u +%FT%TZ) ; b35-publier.sh $(sha256sum < "${BASH_SOURCE[0]}" | cut -c1-16)…${BANC:+ ; BANC} ; ${INVOCATION_ID:+unité $INVOCATION_ID}"; etape; fermer; echo "fin : $(date -u +%FT%TZ)"; } >> "$L" 2>&1
for f in "$JETON" "$JC" "$JA"; do
  [ -s "$f" ] || continue
  n=$(tr -d '\n' < "$f" | grep -c -F -f - "$L" 2>/dev/null | awk -F: '{s+=$NF} END {print s+0}')
  [ "$n" = 0 ] || { : > "$L"; echo "KO   jeton dans le journal : journal vidé" | tee "$L"; exit 1; }
done
echo "OK   K4, K5 : jeton root et jetons des signataires absents du journal" >> "$L"
k=$(grep -c '^KO' "$L" || true); [ "$k" = 0 ] || echo "bilan : $k ligne(s) KO" >> "$L"
chmod 644 "$L"; cat "$L"
