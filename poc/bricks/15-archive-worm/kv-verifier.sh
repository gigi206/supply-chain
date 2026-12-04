#!/usr/bin/env bash
# Brique 15, vérification des signatures de Rook. Accord du propriétaire : « Vérifie », 04/12/2026 (19:53:21Z), sur la question
# « Je vérifie les signatures de Rook (cosign verify) et lis son workflow ? ». Prédictions W1 à W5 : resultats/kv-predictions.md.
# Modèle : j6-releve.sh de la 17 (configuration Docker vide, TUF_ROOT neuf, variables de Sigstore retirées).
#   signature  cosign verify par digest de l'index et du manifeste amd64 de docker.io/rook/ceph:v1.21.3, identité exacte du
#              workflow push-build.yaml à refs/tags/v1.21.3, émetteur de GitHub Actions (verdict d'égalité, jamais imprimé) ;
#              témoin négatif (identité à refs/tags/v1.21.2), compté seulement si la vraie vérification de l'index passe ;
#              hôtes joints relevés par un passage en mode verbeux dont seuls les noms d'hôtes sont gardés
#   workflow   push-build.yaml de rook/rook, blob eb0e0f0b… de l'arbre gardé, par api.github.com (gh sans GITHUB_TOKEN, avec
#              les identifiants enregistrés de gh : les requêtes partent sous le compte GitHub du propriétaire) ; empreinte git
#              recalculée ; lignes qui citent cosign, sigstore, sign, rook/ceph, docker.io
# Rien n'est copié dans Zot (K3) ; aucun certificat imprimé.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/kv-verifier.sh signature workflow
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
D=$HOME/.cache/supply-chain-poc/15/kv
DEPOT=docker.io/rook/ceph
INDEX=sha256:3956e9b95a3c1803e5ae5db12d28b61f937faba753fcc50c3d068e08a1f0ecbe
AMD64=sha256:bf09f463b8cdeaed8db300c277f9adce7220e573e1ad64cd61cbd1801e26d9bc
IDENTITE=https://github.com/rook/rook/.github/workflows/push-build.yaml@refs/tags/v1.21.3
FAUSSE=https://github.com/rook/rook/.github/workflows/push-build.yaml@refs/tags/v1.21.2
OIDC=https://token.actions.githubusercontent.com
BLOB=eb0e0f0b11646b2f8c59e0f021c801696b698bb0
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@" </dev/null; }

mkdir -p "$R" "$D/vide" "$D/tuf" "$D/cosign"
echo '{}' > "$D/vide/config.json"
export DOCKER_CONFIG=$D/vide TUF_ROOT=$D/tuf
unset COSIGN_REPOSITORY COSIGN_EXPERIMENTAL SIGSTORE_ROOT_FILE SIGSTORE_REKOR_PUBLIC_KEY SIGSTORE_CT_LOG_PUBLIC_KEY_FILE
ko=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; ko=1; fi; }

# passage 1 : la sortie JSON de cosign 3.1.4 ne porte que les champs critical (ni émetteur ni sujet) ; le verdict d'égalité de
# l'émetteur lisait des champs absents (faux KO). Remplacé par un témoin négatif d'émetteur (W1b) ; motif du refus imprimé.
verifier() { # libellé digest identité fichier [émetteur] ; code de retour de cosign
  local rc=0
  cosign verify --certificate-identity "$3" --certificate-oidc-issuer "${5:-$OIDC}" "$DEPOT@$2" > "$D/cosign/$4.json" 2> "$D/cosign/$4.err" < /dev/null || rc=$?
  echo "$1 : cosign verify, code $rc"
  if [ "$rc" = 0 ]; then
    jq -r '"  signatures vérifiées : \(length)",
           (.[] | "  type \(.critical.type) ; digest signé \(.critical.image."docker-manifest-digest") ; référence \(.critical.identity."docker-reference" // "?")")' "$D/cosign/$4.json"
  else
    echo "  motif : $(grep -o -m1 -E 'expected SAN value "[^"]*", got "[^"]*"|expected issuer[^,]*|no matching signatures[^,]*|no signatures found[^,]*' "$D/cosign/$4.err" || echo non classé)"
  fi
  return "$rc"
}

etape_signature() {
  local w1=1
  echo "cosign : $(cosign version 2>&1 | awk '/^GitVersion/ {print $2}') ; ~/.sigstore : $([ -e "$HOME/.sigstore" ] && echo présent || echo absent) (non utilisé : TUF_ROOT neuf)"
  echo "## W1 : index"
  if verifier "W1 index $INDEX" "$INDEX" "$IDENTITE" index; then
    w1=0
    egal "W1 digest signé" "$(jq -r '[.[].critical.image."docker-manifest-digest"] | unique | join(",")' "$D/cosign/index.json")" "$INDEX"
  else ko=1; fi
  echo "## W2 : manifeste amd64"
  if verifier "W2 amd64 $AMD64" "$AMD64" "$IDENTITE" amd64; then
    egal "W2 digest signé" "$(jq -r '[.[].critical.image."docker-manifest-digest"] | unique | join(",")' "$D/cosign/amd64.json")" "$AMD64"
  else ko=1; fi
  echo "## W1b : témoin négatif d'émetteur (identité exacte, émetteur https://accounts.google.com)"
  if verifier "W1b index, émetteur faux" "$INDEX" "$IDENTITE" emetteur https://accounts.google.com; then
    echo "KO   W1b : émetteur faux accepté"; ko=1
  elif [ "$w1" != 0 ]; then
    echo "--   W1b : refus non compté, W1 a échoué dans ce passage"
  elif grep -q -i 'issuer' "$D/cosign/emetteur.err"; then
    echo "OK   W1b : refusé pour l'émetteur (l'émetteur exigé à W1 est donc contrôlé par cosign)"
  else
    echo "KO   W1b : refusé pour une autre cause"; ko=1
  fi
  echo "## W3 : témoin négatif, identité à refs/tags/v1.21.2"
  if verifier "W3 index, identité fausse" "$INDEX" "$FAUSSE" negatif; then
    echo "KO   W3 : identité fausse acceptée"; ko=1
  elif [ "$w1" != 0 ]; then
    echo "--   W3 : refus non compté, W1 a échoué dans ce passage"
  elif grep -q 'expected SAN value' "$D/cosign/negatif.err"; then
    echo "OK   W3 : refusé pour l'identité"
  else
    echo "KO   W3 : refusé pour une autre cause"; ko=1
  fi
  echo "## W5 : racine TUF et hôtes joints"
  echo "  TUF_ROOT : $(find "$D/tuf" -type f | wc -l) fichiers ; dossiers : $(find "$D/tuf" -mindepth 1 -maxdepth 1 -printf '%f ' 2>/dev/null)"
  echo "  hôtes nommés par cosign en mode verbeux (passage de l'index, seuls les noms gardés) :"
  cosign verify --verbose --certificate-identity "$IDENTITE" --certificate-oidc-issuer "$OIDC" "$DEPOT@$INDEX" < /dev/null 2>&1 \
    | grep -oE 'https?://[A-Za-z0-9.-]+' | sort | uniq -c | sed 's/^/    /'
}

etape_workflow() {
  local f=$D/push-build.yaml
  [ -s "$f" ] || gh api "repos/rook/rook/git/blobs/$BLOB" --jq .content | base64 -d > "$f" 2>/dev/null
  egal "empreinte git de push-build.yaml" "$(git hash-object "$f")" "$BLOB"
  echo "  $(wc -l < "$f") lignes ; lignes du motif : $(grep -c -i -E 'cosign|sigstore|sign|rook/ceph|docker\.io' "$f")"
  grep -n -i -E 'cosign|sigstore|sign|rook/ceph|docker\.io' "$f" | cut -c1-200 | sed 's/^/    /'
}

for e in "$@"; do
  echo "# kv-verifier.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/kv-$e.log"
  ko=0
  "etape_$e" > "$D/sortie.txt" 2>&1
  sed "s#$HOME#~#g" "$D/sortie.txt" | sed -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' \
    | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee -a "$R/kv-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), contrôles en échec : $ko" | tee -a "$R/kv-$e.log"
done
