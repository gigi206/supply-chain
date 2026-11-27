#!/usr/bin/env bash
# Jalon B16 (27/11/2026) : sample-app de B15 publiée dans cache-openbao, narinfo signés par supply-chain-nix-1, provenance SLSA
# (in-toto, DSSE) signée par supply-chain-attestation-1. Choix du propriétaire : « Signer et attester », puis « Clé dédiée
# (Recommandé) » pour la clé de la provenance. Prédictions : resultats/b16-predictions.md.
# Écritures sur le cluster : deux jetons fils de la racine (nix-signature seule et nix-attestation seule, sans default,
# 15 min), une signature par lot de 3 narinfo, une signature de provenance, la révocation de chaque jeton par lui-même.
# Écritures locales : préparation dans ~/.cache/supply-chain-poc/nix-b16, puis AJOUT de 3 narinfo, de leurs NAR et du
# dossier attestations/ dans cache-openbao (aucun fichier existant n'est réécrit) ; énoncé et enveloppe copiés dans resultats/.
# Jetons jamais affichés ni en argument ; journal contrôlé (K4, K5).
# Banc : BANC=<dossier> et BANC_ADDR (OpenBao jetable préparé par b16-banc.sh) ; cache-openbao est alors une COPIE du banc.
# Usage (racine du dépôt) : poc/benchmarks/nix/b16-signer.sh   (journal : poc/benchmarks/nix/resultats/b16-signer.log)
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
W=$HOME/.cache/supply-chain-poc/nix-b16
S15="local?root=$HOME/.cache/supply-chain-poc/nix-b15/racine"
R15=$HOME/.cache/supply-chain-poc/nix-b15/racine
WEB=/nix/store/vx1fbc8parxv8hiv3nzb9imnfxzmcmyr-sample-app-web-1.0.0
APP=/nix/store/aiwn8favhsp14xs1brxhy732jy0cm6gc-sample-app-1.0.0
IMG=/nix/store/pm32a70mmsr9h1kim28glrq9yh5275jl-sample-app.tar.gz
DRV_IMG=/nix/store/4sjy1wlwqmyq2i369xz62p0jcgzl0kgr-sample-app.tar.gz.drv
REV=4747b2edb6b4c3b044a538a89976e409fd2a9eca               # commit dont l'évaluation redonne ces dérivations (vérifié le 27/11)
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
O8=$HOME/.cache/supply-chain-poc/08
GRAF=https://192.168.161.13:3001
PF=; PORT=; BASE=; CAB=$CA; NOMC=supply-chain-nix-1
if [ -n "${BANC:-}" ]; then
  R=$BANC/resultats; JETON=$BANC/secrets/racine.token; CAB=$BANC/tls/vault-ca.pem; W=$BANC/travail; DEST=$BANC/cache-openbao
  PUBA_F=$BANC/cle-publique-attestation.txt; PUBC_BANC=$(cat "$BANC/cle-publique-cache.txt"); mkdir -p "$R"
  NOMC=banc-nix-1   # Nix range les clés de confiance par nom : la clé du banc ne peut pas porter le nom de la vraie (banc du 27/11, 10:25)
fi
L=$R/b16-signer.log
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
  for x in "$WEB" "$APP" "$IMG"; do
    nix path-info --store "$S15" "$x" > /dev/null 2>&1 || { ko "$x absent du store de B15"; return 1; }
    [ ! -e "$DEST/${x:11:32}.narinfo" ] || { ko "${x##*/} déjà dans le cache : rien n'est réécrit"; return 1; }
  done
  echo "OK   les 3 sorties sont dans le store de B15 et absentes du cache"
  [ ! -e "$DEST/attestations" ] || { ko "attestations/ existe déjà dans le cache"; return 1; }
  avant=$(empreinte_dest); nav=$(narinfos_dest | wc -l); echo "     cache : $nav narinfo, empreinte $avant"

  echo "## S2 : préparation (fermeture des 3 chemins, zstd, puis retrait de ce que le cache a déjà)"
  # nix copy refuse --no-recursive vers un cache binaire où les références manquent (banc du 27/11, 10:24:56Z) :
  # la fermeture est copiée, puis les narinfo déjà présents dans le cache, et leurs NAR, sont retirés de la préparation.
  mkdir -p "$W/xdg-p"
  XDG_CACHE_HOME=$W/xdg-p nix copy --store "$S15" --to "file://$STAGE?compression=zstd" "$WEB" "$APP" "$IMG" 2> "$W/s2.err" \
    || { ko "nix copy : $(grep -m1 error "$W/s2.err" | cut -c1-200)"; return 1; }
  echo "     fermeture copiée : $(ls "$STAGE"/*.narinfo | wc -l) narinfo"
  for f in "$STAGE"/*.narinfo; do
    [ -e "$DEST/${f##*/}" ] || continue
    n=$(sed -n 's|^StorePath: /nix/store/||p' "$f"); rm -f -- "$STAGE/$(sed -n 's/^URL: //p' "$f")" "$f"; echo "     retiré (déjà dans le cache) : $n"
  done
  [ "$(ls "$STAGE"/*.narinfo | wc -l)" = 3 ] && for x in "$WEB" "$APP" "$IMG"; do [ -e "$STAGE/${x:11:32}.narinfo" ] || false; done \
    && echo "OK   préparation : exactement les 3 narinfo de web, app et image" || { ko "préparation : contenu inattendu ($(ls "$STAGE"/*.narinfo | wc -l) narinfo)"; return 1; }
  echo "     $(ls "$STAGE"/*.narinfo | wc -l) narinfo, $(cat "$STAGE"/*.narinfo | grep -c '^Sig:') ligne Sig ; compression $(grep -h '^Compression' "$STAGE"/*.narinfo | sort -u | paste -sd, -)"
  mkdir -p "$W/xdg-t0"; XDG_CACHE_HOME=$W/xdg-t0 nix store verify --store "file://$STAGE" --all --trusted-public-keys "$PUBC" > "$W/t0.out" 2>&1; c=$?
  echo "     T0 avant signature, clé ${PUBC%%:*} seule : code $c ; untrusted $(grep -c 'is untrusted' "$W/t0.out")"

  echo "## S3 : provenance (énoncé in-toto, SLSA provenance v1)"
  mkdir -p "$W/provenance"
  local SHA_IMG SHA_BIN NAR_W NAR_A NAR_I NP_REV NP_NAR
  SHA_IMG=$(sha256sum < "$R15$IMG" | cut -c1-64); SHA_BIN=$(sha256sum < "$R15$APP/bin/sample-app" | cut -c1-64)
  NAR_W=$(nix path-info --store "$S15" --json --json-format 1 "$WEB" | jq -r '.[].narHash'); NAR_A=$(nix path-info --store "$S15" --json --json-format 1 "$APP" | jq -r '.[].narHash'); NAR_I=$(nix path-info --store "$S15" --json --json-format 1 "$IMG" | jq -r '.[].narHash')
  NP_REV=$(jq -r '.nodes.nixpkgs.locked.rev' "$ICI/b15/flake.lock"); NP_NAR=$(jq -r '.nodes.nixpkgs.locked.narHash' "$ICI/b15/flake.lock")
  jq -n --sort-keys --arg img "$IMG" --arg app "$APP" --arg web "$WEB" --arg shaimg "$SHA_IMG" --arg shabin "$SHA_BIN" \
     --arg narw "$NAR_W" --arg nara "$NAR_A" --arg nari "$NAR_I" --arg rev "$REV" --arg nprev "$NP_REV" --arg npnar "$NP_NAR" \
     --arg drv "$DRV_IMG" --arg pubc "$PUBC" --arg nixv "$(nix --version | awk '{print $3}')" \
     --arg b15 "$(git -C "$DEPOT" rev-parse "$REV:poc/benchmarks/nix/b15.sh")" --arg b15p1 "$(git -C "$DEPOT" rev-parse 0692b1f8:poc/benchmarks/nix/b15.sh)" --arg b15p2 "$(git -C "$DEPOT" rev-parse d01b3d4a:poc/benchmarks/nix/b15.sh)" --arg flake "$(git -C "$DEPOT" rev-parse "$REV:poc/benchmarks/nix/b15/flake.nix")" '{
    _type: "https://in-toto.io/Statement/v1",
    subject: [
      {name: ($img | ltrimstr("/nix/store/")), digest: {sha256: $shaimg}, annotations: {nixStorePath: $img, nixNarHash: $nari, description: "image OCI (archive docker) de sample-app 1.0.0"}},
      {name: (($app | ltrimstr("/nix/store/")) + "/bin/sample-app"), digest: {sha256: $shabin}, annotations: {nixStorePath: $app, nixNarHash: $nara, description: "binaire statique de sample-app 1.0.0"}},
      {name: ($web | ltrimstr("/nix/store/")), digest: {sha256: ""}, annotations: {nixStorePath: $web, nixNarHash: $narw, description: "partie web (intégrée au binaire)"}}
    ],
    predicateType: "https://slsa.dev/provenance/v1",
    predicate: {
      buildDefinition: {
        buildType: "urn:supply-chain-poc:nix-flake-build:v1",
        externalParameters: {source: {repository: "dépôt supply-chain du propriétaire (local)", gitCommit: $rev, dir: "poc/benchmarks/nix/b15"}, attributes: ["web", "app", "image"]},
        internalParameters: {nixVersion: $nixv, sandbox: true, sandboxFallback: false, requireSigs: true, hashedMirrors: "",
          substituters: ["file://~/.cache/supply-chain-poc/nix-cache/cache-openbao"], trustedPublicKeys: [$pubc]},
        resolvedDependencies: [
          {name: "nixpkgs", uri: "git+https://github.com/NixOS/nixpkgs?ref=nixos-26.05", digest: {gitCommit: $nprev}, annotations: {nixNarHash: $npnar}},
          {name: "fakeroot-source", uri: "https://salsa.debian.org/clint/fakeroot", digest: {gitCommit: "aa78545fdb4bcc61e485ed81954a7c062f39157b"}, annotations: {nixNarHash: "sha256-tZn0YTTeY+sh1mRYZUDDwwD/t01Ssr+QMSandJ/LOGc="}},
          {name: "derivation-image", uri: ("nix:" + $drv)},
          {name: "b15.sh", uri: "git+file:poc/benchmarks/nix/b15.sh", digest: {gitBlob: $b15}, annotations: {note: "version du commit nommé ; passage 1 lancé avec celle de 0692b1f8, passage 2 (image) avec celle de d01b3d4a", passage1GitBlob: $b15p1, passage2GitBlob: $b15p2}},
          {name: "b15/flake.nix", uri: "git+file:poc/benchmarks/nix/b15/flake.nix", digest: {gitBlob: $flake}}
        ]
      },
      runDetails: {
        builder: {id: "urn:supply-chain-poc:builder:poste-local:b15.sh", version: {nix: $nixv}},
        metadata: {invocationId: "systemd --user nix-b15 puis nix-b15-2 (REPRISE=1)", startedOn: "2026-11-27T08:33:19Z", finishedOn: "2026-11-27T10:10:21Z"}
      }
    }
  }' > "$W/provenance/enonce.json.tmp"
  # sujet web : pas de fichier unique ; son digest sha256 est le NarHash en hexadécimal (calculé ci-dessous, hors jq)
  h=$(printf %s "${NAR_W#sha256-}" | base64 -d | od -An -tx1 | tr -d ' \n')
  jq -c --sort-keys --arg h "$h" '.subject[2].digest = {sha256: $h} | .subject[2].annotations.digestNote = "sha256 = NarHash du chemin (dossier)"' "$W/provenance/enonce.json.tmp" > "$W/provenance/enonce.json"
  rm -f "$W/provenance/enonce.json.tmp"
  echo "     énoncé : $(wc -c < "$W/provenance/enonce.json") octets, sha256 $(sha256sum < "$W/provenance/enonce.json" | cut -c1-16)… ; sujets $(jq -r '[.subject[].name] | join(" ")' "$W/provenance/enonce.json")"
  echo "     image sha256 $SHA_IMG ; binaire sha256 $SHA_BIN"

  echo "## S4 : jetons fils ponctuels (racine), un par rôle"
  jeton_fils nix-signature nix-b16-cache "$JC" || return 1
  jeton_fils nix-attestation nix-b16-attestation "$JA" || return 1
  ouvrir || return 1
  echo "     séparation : jeton attestation sur sign/cache : HTTP $(api "$JA.entete" POST nix-transit/sign/cache "{\"input\":\"$(printf %s B16 | base64)\"}" | code) ; jeton cache sur sign/attestation : HTTP $(api "$JC.entete" POST nix-transit/sign/attestation "{\"input\":\"$(printf %s B16 | base64)\"}" | code)"
  echo "     lecture de sa clé : cache $(api "$JC.entete" GET nix-transit/keys/cache | code) ; attestation $(api "$JA.entete" GET nix-transit/keys/attestation | code) ; croisée (jeton cache sur keys/attestation) $(api "$JC.entete" GET nix-transit/keys/attestation | code)"

  echo "## S5 : signature des 3 narinfo (supply-chain-nix-1)"
  py "$ICI/b11-signer.py" signer "$STAGE" "$NOMC" "$BASE" "$CAB" "$JC" lot 250 "$W/signatures.txt" ecrire
  echo "## S6 : signature de la provenance (supply-chain-attestation-1)"
  py "$ICI/b16-attester.py" signer "$W/provenance/enonce.json" "$BASE" "$CAB" "$JA" supply-chain-attestation-1 "$W/provenance/enveloppe.dsse.json"

  echo "## S7 : révocation"
  echo "     révocation de soi : cache HTTP $(api "$JC.entete" POST auth/token/revoke-self '{}' | code) ; attestation HTTP $(api "$JA.entete" POST auth/token/revoke-self '{}' | code)"
  echo "     après révocation : sign/cache HTTP $(api "$JC.entete" POST nix-transit/sign/cache "{\"input\":\"$(printf %s B16 | base64)\"}" | code) ; sign/attestation HTTP $(api "$JA.entete" POST nix-transit/sign/attestation "{\"input\":\"$(printf %s B16 | base64)\"}" | code)"
  fermer

  echo "## S8 : vérifications hors OpenBao"
  python3 -I "$ICI/b11-signer.py" verifier "$STAGE" "$PUBC" "$W/ossl"
  mkdir -p "$W/xdg-t1"; XDG_CACHE_HOME=$W/xdg-t1 nix store verify --store "file://$STAGE" --all --trusted-public-keys "$PUBC" > "$W/t1.out" 2>&1; c=$?
  echo "     T1 après signature, clé ${PUBC%%:*} seule : code $c ; untrusted $(grep -c 'is untrusted' "$W/t1.out")"
  python3 -I "$ICI/b16-attester.py" verifier "$W/provenance/enveloppe.dsse.json" "$PUBA" "$W/ossl-a" "$R15$IMG" "$R15$APP/bin/sample-app"
  echo "     témoin de clé : même enveloppe vérifiée avec la clé du cache (keyid changé)"
  jq --arg k "${PUBC%%:*}" '.signatures[0].keyid = $k' "$W/provenance/enveloppe.dsse.json" > "$W/provenance/temoin-cle.json"
  python3 -I "$ICI/b16-attester.py" verifier "$W/provenance/temoin-cle.json" "$PUBC" "$W/ossl-t" | head -1

  echo "## S9 : fusion dans le cache (ajouts seulement)"
  for f in "$STAGE"/nar/*; do [ -e "$DEST/nar/${f##*/}" ] || cp -- "$f" "$DEST/nar/"; done
  for f in "$STAGE"/*.narinfo; do [ -e "$DEST/${f##*/}" ] && { ko "${f##*/} apparu dans le cache"; return 1; }; cp -- "$f" "$DEST/"; done
  mkdir -p "$DEST/attestations"
  cp -- "$W/provenance/enveloppe.dsse.json" "$DEST/attestations/${IMG:11:32}.provenance.dsse.json"
  echo "     cache : $(narinfos_dest | wc -l) narinfo ; attestations/ : $(ls "$DEST/attestations" | paste -sd' ' -)"
  n=$(for f in $(narinfos_dest); do b=${f##*/}; [ -e "$STAGE/$b" ] || cat "$f"; done | sha256sum | cut -c1-16)
  [ "$n" = "$avant" ] && echo "OK   les $nav narinfo existants sont inchangés ($avant)" || ko "narinfo existants modifiés ($n au lieu de $avant)"

  echo "## S10 : substitution dans un store vierge"
  local CLES=$PUBC; [ -n "${BANC:-}" ] && CLES="$(cat "$ICI/cache/cle-publique-openbao.txt") $PUBC"
  mkdir -p "$W/xdg-s"
  if XDG_CACHE_HOME=$W/xdg-s nix copy --from "file://$DEST" --to "local?root=$W/racine" --option trusted-public-keys "$CLES" --option require-sigs true "$IMG" "$APP" "$WEB" 2> "$W/s10.err"; then
    echo "     image, app, web : RÉUSSIE ; chemins $(nix path-info --store "local?root=$W/racine" --all | wc -l) ; NarHash égaux à B15 : $( [ "$(nix path-info --store "local?root=$W/racine" --json --json-format 1 "$IMG" | jq -r '.[].narHash')" = "$(nix path-info --store "$S15" --json --json-format 1 "$IMG" | jq -r '.[].narHash')" ] && echo OUI || echo NON)"
  else echo "     ÉCHEC : $(grep -m1 error "$W/s10.err" | cut -c1-200)"; fi
  mkdir -p "$W/xdg-s2"
  XDG_CACHE_HOME=$W/xdg-s2 nix copy --from "file://$DEST" --to "local?root=$W/racine-temoin" --option trusted-public-keys "$ANCIENNE" --option require-sigs true "$APP" 2> "$W/s10b.err" \
    && echo "     témoin, clé poc-nix-cache-1 seule : ACCEPTÉ (anomalie)" || echo "     témoin, clé poc-nix-cache-1 seule : refusé ($(grep -m1 -o -E 'lacks a signature[^;]*|no signature[^;]*|is not valid|untrusted' "$W/s10b.err" | head -1))"
  chmod -R u+w -- "$W/racine" "$W/racine-temoin" 2>/dev/null
  mkdir -p "$W/xdg-v"; t0=$(date +%s); XDG_CACHE_HOME=$W/xdg-v nix store verify --store "file://$DEST" --all --trusted-public-keys "$CLES" > "$W/s10v.out" 2>&1; c=$?
  echo "     verify --all du cache : code $c en $(( $(date +%s) - t0 )) s ; chemins $(grep -c '^checking' "$W/s10v.out") ; untrusted $(grep -c 'is untrusted' "$W/s10v.out")"

  echo "## S11 : audit (lecture seule)"
  if [ -n "${BANC:-}" ]; then cp "$BANC/audit.log" "$W/audit.json"; else racine <<<'tail -n 4000 /openbao/data/audit.log' > "$W/audit.json"; fi
  for nm in nix-b16-cache nix-b16-attestation; do
    echo "     jeton $nm : $(jq -r --arg n "token-$nm" 'select(.type=="response" and .request.path=="auth/token/create" and (.response.auth.display_name // "")==$n) | .response.auth | "politiques \(.policies|join(",")), token_ttl \(.token_ttl // "?")"' "$W/audit.json" | tail -1)"
  done
  for k in cache attestation; do
    echo "     sign/$k réussies, par identité : $(jq -r --arg p "nix-transit/sign/$k" 'select(.type=="response" and .request.path==$p and ((.error // "")=="")) | .auth.display_name' "$W/audit.json" | sort | uniq -c | awk '{print $2 " " $1}' | paste -sd, -) ; refus : $(jq -r --arg p "nix-transit/sign/$k" 'select(.type=="response" and .request.path==$p and ((.error // "")!="")) | (.auth.display_name // "anonyme")' "$W/audit.json" | sort | uniq -c | awk '{print $2 " " $1}' | paste -sd, -)"
  done
  python3 -I "$ICI/b11-signer.py" empreintes "$STAGE" | sort > "$W/empreintes.txt"
  jq -r 'select(.type=="request" and .request.path=="nix-transit/sign/cache" and .auth.display_name=="token-nix-b16-cache") | .request.data.batch_input[]?.input' "$W/audit.json" \
    | grep -v '^hmac-sha256:' | while read -r x; do printf '%s' "$x" | base64 -d; echo; done | sort > "$W/audit-cache.txt"
  echo "     empreintes des narinfo dans l'audit : $(wc -l < "$W/audit-cache.txt") en clair ; égales à la préparation : $( [ "$(sha256sum < "$W/audit-cache.txt")" = "$(sha256sum < "$W/empreintes.txt")" ] && echo OUI || echo NON)"
  a=$(jq -r 'select(.type=="request" and .request.path=="nix-transit/sign/attestation" and .auth.display_name=="token-nix-b16-attestation") | .request.data.input' "$W/audit.json" | grep -v '^hmac-sha256:' | head -1)
  echo "     PAE de la provenance dans l'audit : $( [ -n "$a" ] && echo "en clair" || echo "absent ou haché") ; égal au PAE de l'énoncé : $( [ "$a" = "$(python3 -I "$ICI/b16-attester.py" pae "$W/provenance/enonce.json")" ] && echo OUI || echo NON)"
  if [ -z "${BANC:-}" ]; then
    echo "## S12 : Loki (après 30 s)"
    sleep 30
    for k in cache attestation; do
      echo "     sign/$k réussies (1 h), par identité : $(loki "sum by (auth_display_name) (count_over_time({source=\"pods\", espace=\"openbao\"} | json | type=\"response\" | request_path=\"nix-transit/sign/$k\" | error=\"\" [1h]))" auth_display_name)"
    done
  fi
  cp "$W/provenance/enonce.json" "$R/b16-provenance.enonce.json"; cp "$W/provenance/enveloppe.dsse.json" "$R/b16-provenance.dsse.json"
  echo "     énoncé et enveloppe copiés dans ${R#"$DEPOT"/}"
}

[ ! -e "$L" ] || { echo "REFUS : journal déjà présent : ${L#"$DEPOT"/}"; exit 1; }
[ -n "${BANC:-}" ] || rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b16"
mkdir -p "$W"; (umask 077 && mkdir -p "$W/secrets")
(umask 077 && : > "$L")
{ echo "début : $(date -u +%FT%TZ) ; b16-signer.sh $(sha256sum < "${BASH_SOURCE[0]}" | cut -c1-16)…${BANC:+ ; BANC}"; etape; fermer; echo "fin : $(date -u +%FT%TZ)"; } >> "$L" 2>&1
for f in "$JETON" "$JC" "$JA"; do
  [ -s "$f" ] || continue
  n=$(tr -d '\n' < "$f" | grep -c -F -f - "$L" "$R/b16-provenance.enonce.json" "$R/b16-provenance.dsse.json" 2>/dev/null | awk -F: '{s+=$NF} END {print s+0}')
  [ "$n" = 0 ] || { : > "$L"; echo "KO   jeton dans le journal ou la provenance : journal vidé" | tee "$L"; exit 1; }
done
echo "OK   K4, K5 : jeton root et jetons des signataires absents du journal et de la provenance" >> "$L"
k=$(grep -c '^KO' "$L" || true); [ "$k" = 0 ] || echo "bilan : $k ligne(s) KO" >> "$L"
chmod 644 "$L"; cat "$L"
