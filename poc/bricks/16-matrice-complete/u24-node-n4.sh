#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon N4 : archive de Node amont v26.15.0 (vérifiée en N3) publiée dans Zot sous
# entrees/builders/node:v26.15.0, calque d'entree-go.sh (07d). Prédictions Q1 à Q9 et liste des commandes :
# resultats/u24-node-n4-predictions.md (0bbc6737, retouché en 40bae878). Accord nommé : « Autoriser N4 (Reco.) », question
# 2026-12-11T10:40:48Z, réponse 10:41:07Z (journal de la session).
#   local    hôte seul, sans réseau, sans accord, rejouable (sous-dossier neuf local.XXXXXX) : gpgv rejoué sur
#            SHASUMS256.txt.asc, sha256 et taille de l'archive, témoin négatif, deux layouts OCI locaux, manifeste (Q1-Q5)
#   publier  ACCORD ; une seule fois (journal refusé s'il existe) : nouvelle vérification (sous-dossier publier.XXXXXX),
#            GET anonyme du tag (404 exigé, sinon arrêt sans écrire), deux poussées par poc-ecriture (ÉCRITURE DÉFINITIVE),
#            tirage par digest dans tire.XXXXXX, copie d'authentification effacée (Q6-Q8)
#   grafana  ACCORD ; au moins 5 min après la ligne « # fin » de publier : compte des lignes d'audit de Zot par l'auditeur,
#            comptes seulement (Q9)
# Ni VM, ni kubectl, ni sudo, ni requête externe, ni signature. Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/u24-node-n4,
# du vrai Zot (publier) et du journal resultats/u24-node-n4-<étape>.log (jeton|token, $HOME, IPv4, adresses masqués).
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-node-n4.sh local
#                           ACCORD="Autoriser N4 (Reco.)" DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-node-n4.sh publier
#                           ACCORD="Autoriser N4 (Reco.)" DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-node-n4.sh grafana
set -euo pipefail
export LC_ALL=C
umask 077
e=${1:-}
case $e in local|publier|grafana) ;; *) echo "usage : $0 <local|publier|grafana>" >&2; exit 2 ;; esac
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, P, S, auth_zot
R16=$h/resultats
C16=$HOME/.cache/supply-chain-poc/16
T=$C16/u24-node-n4
N1=$C16/u24-node
N3=$C16/u24-node-n3
N3_LOG=$R16/u24-node-n3-lecture.log
JL=$R16/u24-node-n4-local.log
JP=$R16/u24-node-n4-publier.log
j=$R16/u24-node-n4-$e.log
V=v26.15.0
ARCH=node-$V-linux-x64.tar.xz
NODE_FPR=5BE8A3F6C8A5C01D106C0AD820B1A390B168D356   # empreinte publique, P4 de N1, relue dans signataires.tsv ci-dessous
DEPOT=entrees/builders/node
TAG=$V
TYPE=application/vnd.supply-chain.node-archive.v1
CREE=1970-01-01T00:00:00Z
CA=$P/ca-poc.crt
GRAF=https://${REG_HOTE%:*}:3001
IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")
OCI_MANIFESTE=application/vnd.oci.image.manifest.v1+json
trap 'find ~/.cache/supply-chain-poc/16/u24-node-n4/auth -mindepth 1 -delete 2> /dev/null' EXIT   # copie d'authentification, même en cas d'échec

[ ! -e "$j" ] || { echo "KO   journal existant ${j##*/} : le renommer en -passageN d'abord" >&2; exit 1; }
case $e in
  publier|grafana) [ "${ACCORD:-}" = "Autoriser N4 (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire" >&2; exit 1; } ;;
esac
for x in "$N1/v26.15.0/SHASUMS256.txt.asc" "$N1/gnupg/node.gpg" "$N1/signataires.tsv" "$N3/$ARCH" "$N3_LOG" "$CA"; do
  test -s "$x" || { echo "entrée absente : $x" >&2; exit 1; }
done
grep -q "$NODE_FPR" "$N1/signataires.tsv" || { echo "empreinte de Node absente de signataires.tsv de N1" >&2; exit 1; }
case $e in
  publier)
    test -s "$S/zot-poc-ecriture.password" || { echo "mot de passe de poc-ecriture absent" >&2; exit 1; }
    grep -q '^bilan : tout OK' "$JL" 2> /dev/null || { echo "étape local non tenue : $JL" >&2; exit 1; } ;;
  grafana)
    test -s "$S/grafana-auditeur.password" || { echo "mot de passe de l'auditeur absent" >&2; exit 1; } ;;
esac

attendu() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; exit 1; fi; }
s64() { sha256sum < "$1" | cut -c1-64; }
pousser() { # dossier-source cible [options…] : digest du manifeste (calque d'entree-go.sh, couche en tar+xz)
  local src=$1 cible=$2; shift 2
  (cd "$src" && oras push "$@" --no-tty --format go-template='{{.digest}}' --artifact-type "$TYPE" \
    --annotation "org.opencontainers.image.created=$CREE" "$cible" "$ARCH:$TYPE.tar+xz")
}
verifier() { # dossier du passage : Q1, Q2 ; copie vérifiée de l'archive dans <passage>/src (seul fichier de ce dossier)
  local L=$1 st sha ref
  mkdir -m 700 "$L/gnupg-node" "$L/src"
  cp "$N1/gnupg/node.gpg" "$L/gnupg-node/node.gpg"
  gpgv --homedir "$L/gnupg-node" --keyring "$L/gnupg-node/node.gpg" --output - --status-fd 3 "$N1/v26.15.0/SHASUMS256.txt.asc" \
    3> "$L/statut-node.txt" > "$L/SHASUMS256.verifie" 2> /dev/null || true
  st=$(awk '$2 == "VALIDSIG" {print "VALIDSIG", $NF} $2 ~ /^(NO_PUBKEY|ERRSIG|BADSIG|EXPKEYSIG|REVKEYSIG|EXPSIG)$/ {print $2, $3}' "$L/statut-node.txt")
  attendu "Q1 gpgv sur SHASUMS256.txt.asc : statut unique" "$st" "VALIDSIG $NODE_FPR"
  attendu "Q2 lignes de l'archive dans le texte vérifié" "$(grep -cE "^[0-9a-f]{64}  $ARCH\$" "$L/SHASUMS256.verifie")" 1
  sha=$(awk -v a="$ARCH" '$2 == a {print $1}' "$L/SHASUMS256.verifie")
  cp "$N3/$ARCH" "$L/src/$ARCH"
  attendu "Q2 sha256 de la copie = ligne vérifiée" "$(s64 "$L/src/$ARCH")" "$sha"
  ref=$(sed -n "s/^  archive $ARCH : conforme (sha256 \([0-9a-f]\{16\}\).*/\1/p" "$N3_LOG")
  attendu "Q2 préfixe contre le journal de lecture de N3" "${sha:0:16}" "$ref"
  attendu "Q2 taille" "$(stat -c %s "$L/src/$ARCH")" "$(sed -n "s/^  archive $ARCH : conforme (sha256 [0-9a-f]\{16\}.*, \([0-9]*\) octets)\$/\1/p" "$N3_LOG")"
  echo "$sha" > "$L/sha256"
}

etape_local() { # Q1 à Q5
  local L sha t d1 d2 m
  mkdir -p "$T"; L=$(mktemp -d "$T/local.XXXXXX"); echo "passage : ${L##*/} ; $(oras version | head -1)"
  verifier "$L"; sha=$(cat "$L/sha256")
  mkdir -m 700 "$L/temoin"; cp "$L/src/$ARCH" "$L/temoin/$ARCH"
  python3 -I - "$L/temoin/$ARCH" <<'PY'
import sys
with open(sys.argv[1], "r+b") as f:
    f.seek(0, 2); n = f.tell(); f.seek(n // 2); b = f.read(1); f.seek(n // 2); f.write(bytes([b[0] ^ 0xFF]))
PY
  t=$(s64 "$L/temoin/$ARCH")
  attendu "Q3 témoin négatif (octet du milieu inversé) : refusé, même taille" \
    "$([ "$t" != "$sha" ] && echo refusé || echo accepté) $(stat -c %s "$L/temoin/$ARCH")" "refusé $(stat -c %s "$L/src/$ARCH")"
  d1=$(pousser "$L/src" "$L/l1:$TAG" --oci-layout); d2=$(pousser "$L/src" "$L/l2:$TAG" --oci-layout)
  attendu "Q4 deux layouts locaux, même digest" "$d1" "$d2"
  m=$L/l1/blobs/sha256/${d1#sha256:}
  attendu "Q5 une seule couche" "$(jq '.layers | length' "$m")" 1
  attendu "Q5 digest de la couche = sha256 de l'archive" "$(jq -r '.layers[0].digest' "$m")" "sha256:$sha"
  attendu "Q5 type de la couche" "$(jq -r '.layers[0].mediaType' "$m")" "$TYPE.tar+xz"
  attendu "Q5 titre de la couche" "$(jq -r '.layers[0].annotations["org.opencontainers.image.title"]' "$m")" "$ARCH"
  attendu "Q5 type d'artefact" "$(jq -r '.artifactType' "$m")" "$TYPE"
  echo "digest prédit : $d1"
  echo "bilan : tout OK"
}

etape_publier() { # Q6 à Q8 ; arrêt au premier écart, sans reprise
  local a L code d1 d2 D
  a=$(sed -n 's/^digest prédit : \(sha256:[0-9a-f]\{64\}\)$/\1/p' "$JL" | tail -1)
  attendu "digest attendu, lu dans le journal de local (forme)" "$(grep -cE '^sha256:[0-9a-f]{64}$' <<< "$a")" 1
  mkdir -p "$T"; L=$(mktemp -d "$T/publier.XXXXXX"); echo "passage : ${L##*/} ; $(oras version | head -1)"
  verifier "$L"
  code=$(curl -q -sS --proto '=https' --max-time 30 --cacert "$CA" -H "Accept: $OCI_MANIFESTE" -o /dev/null -D "$L/q6.entetes" \
    -w '%{http_code}' "https://$REG_HOTE/v2/$DEPOT/manifests/$TAG" 2>> "$L/curl-err.txt" || true)
  attendu "Q6 GET anonyme de $DEPOT:$TAG avant écriture (tout autre code arrête sans écrire)" "${code:-000}" 404
  (umask 077 && mkdir -p "$T/auth") && auth_zot "$T/auth/config.json"
  d1=$(pousser "$L/src" "$REG_HOTE/$DEPOT:$TAG" --ca-file "$CA" --registry-config "$T/auth/config.json")
  d2=$(pousser "$L/src" "$REG_HOTE/$DEPOT:$TAG" --ca-file "$CA" --registry-config "$T/auth/config.json")
  attendu "Q7 deux poussées dans Zot, même digest" "$d1" "$d2"
  attendu "Q7 digest Zot égal au digest de local" "$d1" "$a"
  D=$(mktemp -d "$T/tire.XXXXXX")
  (cd "$D" && oras pull --ca-file "$CA" --registry-config "$T/auth/config.json" --no-tty "$REG_HOTE/$DEPOT@$d1" > /dev/null)
  attendu "Q8 archive tirée par digest égale à l'originale" "$(s64 "$D/$ARCH")" "$(cat "$L/sha256")"
  find ~/.cache/supply-chain-poc/16/u24-node-n4/auth -mindepth 1 -delete
  attendu "Q8 copie d'authentification effacée" "$(find "$T/auth" -mindepth 1 | wc -l)" 0
  echo "NODE_ARCHIVE=$REG/$DEPOT@$d1"
  echo "bilan : tout OK"
}

graf() { # expression début fin (secondes) : nombre de lignes dans la fenêtre (jamais de corps de réponse) ; repris de d12-rv-porte.sh
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
    | curl -q -sS -K - --max-time 30 --cacert "$CA" "$GRAF/api/ds/query" -H 'Content-Type: application/json' \
      -d "$(jq -nc --arg e "sum(count_over_time($1 [$(( $3 - $2 + 60 ))s]))" --arg f "$(( ($2 - 60) * 1000 ))" --arg t "$(( ($3 + 60) * 1000 ))" \
        '{queries:[{refId:"A",datasource:{uid:"loki"},expr:$e,queryType:"instant"}],from:$f,to:$t}')" \
    | jq -r '[.results.A.frames[]? | (.data.values[1] // [])[-1]] | add // 0'
}
fenetre() { # journal : « début fin » en secondes (première ligne « # … AAAA-MM-JJTHH:MM:SSZ, … » et ligne « # fin … »)
  local d f
  d=$(sed -n '1s/^# .*, \([0-9-]\{10\}T[0-9:]\{8\}Z\),.*/\1/p' "$1")
  f=$(sed -n 's/^# fin \([0-9-]\{10\}T[0-9:]\{8\}Z\).*/\1/p' "$1" | tail -1)
  [ -n "$d" ] && [ -n "$f" ] || { echo "fenêtre illisible dans ${1##*/}" >&2; return 1; }
  echo "$(date -u -d "$d" +%s) $(date -u -d "$f" +%s)"
}
etape_grafana() { # Q9
  local d f n
  read -r d f < <(fenetre "$JP")
  n=$(graf "{noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$DEPOT\" |= \"poc-ecriture\"" "$d" "$f")
  echo "     $n ligne(s), fenêtre de ${JP##*/} ($(date -u -d "@$d" +%H:%M:%S) à $(date -u -d "@$f" +%H:%M:%S) UTC, ± 60 s)"
  attendu "Q9 lignes d'audit de Zot (poc-ecriture sous $DEPOT), au moins une" "$([ "${n:-0}" -gt 0 ] 2> /dev/null && echo oui || echo "non (${n:-0})")" oui
  echo "bilan : tout OK"
}

if [ "$e" = grafana ]; then   # garde des 5 min AVANT l'ouverture du journal (un lancement trop tôt n'en laisse aucun)
  read -r _ fp < <(fenetre "$JP" || true)
  [ -n "${fp:-}" ] && [ $(( $(date -u +%s) - fp )) -ge 300 ] \
    || { echo "KO   publier sans fin lisible, ou moins de 5 min depuis sa fin : aucun journal écrit" >&2; exit 1; }
fi
set +e   # la ligne « # fin » est écrite même si l'étape échoue
( set -e; echo "# u24-node-n4.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"; "etape_$e" ) 2>&1 \
  | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" \
  | sed -u "s#$IP_RE#[adresse du registre]#g" | sed -u -E 's#\b([0-9]{1,3}\.){3}[0-9]{1,3}\b#[adresse]#g' \
  | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
rc=${PIPESTATUS[0]}
set -e
echo "# fin $(date -u +%FT%TZ), code $rc" | tee -a "$j"
exit "$rc"
