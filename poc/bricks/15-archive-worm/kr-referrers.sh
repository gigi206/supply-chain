#!/usr/bin/env bash
# Brique 15, lecture des referrers de Rook. Accord du propriétaire : « Lis les referrers », 04/12/2026 (19:45:13Z), sur la question
# « Je lis les 2 referrers de l'index de Rook sur docker.io ? ». Prédictions M1 à M4 : resultats/kr-predictions.md.
#   liste       referrers de l'index (sha256:3956e9b9…) et du manifeste amd64 (sha256:bf09f463…) de docker.io/rook/ceph:v1.21.3
#   manifestes  manifeste de chaque referrer : type d'artefact, sujet, types et tailles des couches, clés d'annotations
#   contenu     pour chaque couche Sigstore ou cosign : champs choisis par jq (types, sujet, type de prédicat) ; certificat lu par
#               openssl -noout (identité SAN, émetteur OIDC), jamais imprimé ; autres couches : type et taille seulement
# oras 1.3.6 (mise) sans identifiants, docker.io seul (auth.docker.io, registry-1.docker.io). Aucune vérification cryptographique
# (pas de cosign verify) ; rien d'écrit hors de ~/.cache/supply-chain-poc/15/kr et des journaux.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/kr-referrers.sh liste manifestes contenu
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/kr
DEPOT=docker.io/rook/ceph
INDEX=sha256:3956e9b95a3c1803e5ae5db12d28b61f937faba753fcc50c3d068e08a1f0ecbe
AMD64=sha256:bf09f463b8cdeaed8db300c277f9adce7220e573e1ad64cd61cbd1801e26d9bc
mkdir -p "$R" "$T/docker" "$T/blobs"
printf '{}\n' > "$T/docker/config.json"
oras() { command oras "$@" --registry-config "$T/docker/config.json" </dev/null; }

etape_liste() {
  local n d
  for n in index amd64; do
    d=$INDEX; [ "$n" = amd64 ] && d=$AMD64
    oras discover --format json "$DEPOT@$d" > "$T/ref-$n.json" 2> "$T/ref-$n.err"
    echo "## referrers de $n ($d)"
    jq -r '(.referrers // .manifests // [])[] | "  \(.digest)\t\(.artifactType // "-")\t\(.mediaType)\t\(.size) octets"' "$T/ref-$n.json" 2>/dev/null \
      || head -c 200 "$T/ref-$n.err"
    echo "  total : $(jq '(.referrers // .manifests // []) | length' "$T/ref-$n.json" 2>/dev/null || echo illisible)"
  done
}

etape_manifestes() {
  # passage 1 : la dernière expression de jq n'était pas entre parenthèses, la virgule liait plus fort que le tube (erreur jq)
  local d k=0
  for d in $(jq -r '(.referrers // .manifests // [])[].digest' "$T/ref-index.json" "$T/ref-amd64.json"); do
    k=$((k + 1))
    oras manifest fetch "$DEPOT@$d" > "$T/manifeste-${d#sha256:}.json" 2> "$T/manifeste.err" || { echo "  $d : $(head -c 200 "$T/manifeste.err")"; continue; }
    echo "## referrer $d (sha256 du fichier lu : $(sha256sum < "$T/manifeste-${d#sha256:}.json" | cut -c1-64))"
    jq -r '"  type de média : \(.mediaType // "-") ; type d'"'"'artefact : \(.artifactType // "-") ; configuration : \(.config.mediaType // "-")",
           "  sujet : \(.subject.digest // "aucun") (\(.subject.mediaType // "-"))",
           "  clés d'"'"'annotations : \(.annotations // {} | keys | join(", "))",
           ((.layers // [])[] | "  couche : \(.mediaType) ; \(.size) octets ; \(.digest) ; clés d'"'"'annotations : \(.annotations // {} | keys | join(", "))")' \
      "$T/manifeste-${d#sha256:}.json"
  done
  echo "manifestes lus : $k"
}

certificat() { # $1 = fichier DER ou PEM ; identité et émetteur seulement
  local f=$1 x
  x=$(openssl x509 -in "$f" -noout -ext subjectAltName 2>/dev/null | tail -n +2 | tr -d ' ')
  echo "    certificat : SAN $x ; émetteur du certificat : $(openssl x509 -in "$f" -noout -issuer 2>/dev/null | sed 's/^issuer=//')"
  echo "    émetteur OIDC (extensions 1.3.6.1.4.1.57264.1.1 et .1.8) : $(openssl x509 -in "$f" -noout -text 2>/dev/null \
    | grep -A1 -E '1\.3\.6\.1\.4\.1\.57264\.1\.(1|8):' | grep -v -E '57264|^--' | tr -d ' .' | tr '\n' ' ')"
  echo "    validité : $(openssl x509 -in "$f" -noout -startdate -enddate 2>/dev/null | tr '\n' ' ')"
}

etape_contenu() {
  local m c t s b
  for m in "$T"/manifeste-*.json; do
    echo "## $(basename "$m" .json)"
    while IFS=$'\t' read -r c t s; do
      b=$T/blobs/${c#sha256:}
      case $t in
        application/vnd.dev.sigstore.bundle*|application/vnd.dev.cosign.simplesigning*|application/vnd.in-toto+json|application/vnd.dsse.envelope*)
          [ -s "$b" ] || oras blob fetch --output "$b" "$DEPOT@$c" 2> "$T/blob.err" || { echo "  $c : $(head -c 200 "$T/blob.err")"; continue; }
          echo "  couche $t ($s octets), sha256 relu $(sha256sum < "$b" | cut -c1-64) (attendu ${c#sha256:})"
          jq -r '"    bundle : \(.mediaType // "-") ; contenu : \(if .dsseEnvelope then "DSSE, \(.dsseEnvelope.payloadType)" elif .messageSignature then "signature de message, \(.messageSignature.messageDigest.algorithm // "-")" else "autre" end)",
                 "    matériel : \(.verificationMaterial // {} | keys | join(", ")) ; entrées du journal de transparence : \(.verificationMaterial.tlogEntries // [] | length)"' "$b" 2>/dev/null \
            || echo "    pas un bundle JSON : $(head -c 120 "$b" | tr -c '[:print:]' '.')"
          if jq -e '.dsseEnvelope.payload' "$b" >/dev/null 2>&1; then
            jq -r '.dsseEnvelope.payload' "$b" | base64 -d > "$b.charge" 2>/dev/null
            jq -r '"    énoncé : \(._type // "-") ; prédicat : \(.predicateType // "-") ; sujets : \([.subject[]? | "\(.name // "-")@\(.digest | to_entries | map("\(.key):\(.value)") | join(","))"] | join(" ; "))"' "$b.charge" 2>/dev/null \
              || echo "    charge non JSON"
          fi
          if jq -e '.verificationMaterial.certificate.rawBytes // .verificationMaterial.x509CertificateChain.certificates[0].rawBytes' "$b" >/dev/null 2>&1; then
            jq -r '.verificationMaterial.certificate.rawBytes // .verificationMaterial.x509CertificateChain.certificates[0].rawBytes' "$b" | base64 -d > "$b.der"
            openssl x509 -inform DER -in "$b.der" -out "$b.pem" 2>/dev/null
            certificat "$b.pem"
          elif jq -e '.verificationMaterial.publicKey' "$b" >/dev/null 2>&1; then
            echo "    clé publique nommée (pas de certificat) : indice $(jq -r '.verificationMaterial.publicKey.hint // "-"' "$b")"
          fi ;;
        *) echo "  couche $t ($s octets) : non lue" ;;
      esac
    done < <(jq -r '(.layers // [])[] | [.digest, .mediaType, (.size | tostring)] | @tsv' "$m")
    # signature cosign à l'ancienne : certificat dans l'annotation dev.sigstore.cosign/certificate de la couche
    if jq -e '(.layers // [])[] | .annotations["dev.sigstore.cosign/certificate"] // empty' "$m" >/dev/null 2>&1; then
      jq -r '[(.layers // [])[] | .annotations["dev.sigstore.cosign/certificate"] // empty][0]' "$m" > "$m.pem"
      certificat "$m.pem"
    fi
  done
}

for e in "$@"; do
  echo "# kr-referrers.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/kr-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | sed -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' \
    | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee -a "$R/kr-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/kr-$e.log"
done
