#!/usr/bin/env bash
# Restes, deuxième passe : Hermeto face au serveur de remplacement (H1 à H6), 01/12/2026. Image locale de Hermeto 0.65.1
# (233158d87822, jamais tirée ici : --pull=never), sur le réseau de l'hôte pour joindre 127.0.0.1. Les quatre scénarios
# generic restants du corpus 0.64.0 sont repris, URL réécrites vers 18443 et 18445, car le port 8443 du poste est pris par un
# service non identifié. Le script s'arrête si une copie garde une URL hors de 127.0.0.1:18443 et 127.0.0.1:18445. Le
# certificat du témoin est monté, jamais sa clé. Toute la sortie passe par masquer(). Les copies sont des dépôts git locaux,
# comme les scénarios des essais de Hermeto. Prédictions, commitées avant le lancement :
#   H1 (contrôle positif) : basique, autorité du témoin par SSL_CERT_FILE : code 0 ; le serveur reçoit 1 GET, identifiant
#      juste, 200, agent hermeto/0.65.1 ; SBOM : 1 composant ; 0 identifiant dans la sortie et dans le journal de Hermeto.
#   H2 : porteur, même montage : code 0 ; 1 GET juste, 200, sur 18445 ; 0 identifiant.
#   H3 : basique, sans l'autorité du témoin : échec « Could not download » ; 0 requête HTTP au serveur, qui note un refus TLS.
#   H4 : identifiants faux : échec « Could not download » ; GET faux, 401, une seule fois (401 n'est pas dans les statuts
#      relancés ; incertain).
#   H5 : URL injoignable : échec ; GET, 404, une seule fois (incertain). (Après le journal 1 : l'URL est http://example.com/…,
#      la requête se lit donc au journal de Hermeto, pas à celui du serveur.)
#   H6 : basique, verrou réduit aux références $HERMETO_TEMOIN_U et $HERMETO_TEMOIN_P, valeurs passées par l'environnement du
#      conteneur : 0 identifiant dans le verrou ; code 0 ; 1 GET juste, 200 ; 0 identifiant dans la sortie.
source "$(dirname "$0")/commun.sh"
IMG=233158d87822
EMPREINTE=ghcr.io/hermetoproject/hermeto@sha256:5ac14e12034100cee2fa267226ab5e9c4ec67f0078e7931efe16fbe5c806a832
OSSL=/home/linuxbrew/.linuxbrew/bin/openssl
T=$W/restes2-hermeto; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"

preparer() { # scénario copie : copie de travail, ports réécrits, dépôt git local
  assembler generic "$1" "$2" > /dev/null
  sed -i 's|127\.0\.0\.1:8443/|127.0.0.1:18443/|; s|127\.0\.0\.1:8445/|127.0.0.1:18445/|' "$2/artifacts.lock.yaml"
}
deposer() { # copie : dépôt git local, identité neutre
  (cd "$1" && git init -q && git add -A && git -c user.name=temoin -c user.email=temoin@example.invalid commit -q -m temoin)
}
for s in generic_e2e_basic_auth generic_e2e_bearer_auth generic_e2e_auth_wrong_creds generic_file_not_reachable; do
  preparer "$s" "$T/$s"; yq -o=json . "$T/$s/artifacts.lock.yaml" > "$T/$s.json"
done
JB=$T/generic_e2e_basic_auth.json; JP=$T/generic_e2e_bearer_auth.json; JF=$T/generic_e2e_auth_wrong_creds.json
U=$(jq -r '.artifacts[0].auth.basic.username' "$JB"); PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB")
UF=$(jq -r '.artifacts[0].auth.basic.username' "$JF"); PWF=$(jq -r '.artifacts[0].auth.basic.password' "$JF")
TOK=$(jq -r '.artifacts[0].auth.bearer.value' "$JP")
B64=$(printf '%s:%s' "$U" "$PW" | base64 -w0)
esc() { printf '%s' "$1" | sed 's/[^^]/[&]/g; s/\^/\\^/g'; }
masquer() { sed -e "s#$(esc "$PW")#<masqué>#g; s#$(esc "$PWF")#<masqué>#g; s#$(esc "$TOK")#<masqué>#g; s#$(esc "${TOK#Bearer }")#<masqué>#g; s#$(esc "$B64")#<masqué>#g; s#$(esc "$U")#<nom>#g; s#$(esc "$UF")#<nom>#g"; }
compte() { # fichier ou dossier : occurrences des identifiants du corpus (mot de passe juste, faux, jeton, basique encodé)
  local k r=""
  for k in "$PW" "$PWF" "${TOK#Bearer }" "$B64"; do r="$r $(grep -r -F -c -- "$k" "$1" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}')"; done
  set -- $r; echo "mot de passe $1 | faux $2 | jeton $3 | basique encodé $4"
}

principal() {
h "H0 : image, copies, garde-fous"
echo "  image : $(podman image inspect $IMG --format '{{index .RepoDigests 0}}') ; version $(podman run --rm --network none --pull=never $IMG --version 2>&1 | head -1)"
[ "$(podman image inspect $IMG --format '{{index .RepoDigests 0}}')" = "$EMPREINTE" ] || { echo "  empreinte de l'image inattendue : arrêt"; exit 1; }
for f in "$T"/*.json; do
  echo "  $(basename "$f" .json) : $(jq -r '.artifacts[] | "\(.download_url) | authentification \((.auth // {}) | keys | join(",") | if . == "" then "aucune" else . end)"' "$f")"
done
# (corrigé après le journal cdx-temoin-restes2-hermeto-1 : le garde-fou arrêtait sur l'URL de generic_file_not_reachable,
#  http://example.com/…, que le cadrage croyait locale. Il ne vise plus que les artefacts qui portent des identifiants. H5
#  interroge donc example.com sans identifiant, comme GA6, et ses requêtes ne passent pas par le serveur du témoin.)
# (Ajouté au même moment : Hermeto tourne en --log-level debug, pour compter ses tentatives au journal, « Downloading ».)
n=$(jq -r '.artifacts[] | select(.auth != null) | .download_url' "$T"/*.json | grep -c -v -E '^https://127\.0\.0\.1:1844[35]/')
m=$(grep -c -E '127\.0\.0\.1:844[35]' "$T"/*/artifacts.lock.yaml | awk -F: '{s+=$NF} END {print s+0}')
echo "  URL avec identifiants hors de 127.0.0.1:18443 et 18445 : $n ; restes de 8443 ou 8445 dans les verrous : $m"
[ "$n" = 0 ] && [ "$m" = 0 ] || { echo "  garde-fou : arrêt"; exit 1; }
for p in 18443 18445; do [ "$(ss -ltn | grep -cE ":$p ")" = 0 ] || { echo "  port $p déjà pris : arrêt"; exit 1; }; done
for s in generic_e2e_basic_auth generic_e2e_bearer_auth generic_e2e_auth_wrong_creds generic_file_not_reachable; do deposer "$T/$s"; done
preparer generic_e2e_basic_auth "$T/basic-env"
yq -i '.artifacts[0].auth.basic.username = "$HERMETO_TEMOIN_U" | .artifacts[0].auth.basic.password = "$HERMETO_TEMOIN_P"' "$T/basic-env/artifacts.lock.yaml"
deposer "$T/basic-env"
echo "  copie de H6 : auth.basic = $(yq -o=json '.artifacts[0].auth.basic' "$T/basic-env/artifacts.lock.yaml" | jq -c .) ; identifiants dans la copie (fichiers et dépôt git) : $(compte "$T/basic-env")"

h "préparation : certificat auto-signé, roue six, serveurs"
"$OSSL" req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 \
  -days 2 -keyout "$T/cle.pem" -out "$T/cert.pem" > "$O/openssl.log" 2>&1
echo "  certificat : code $? ; $("$OSSL" x509 -in "$T/cert.pem" -noout -subject -ext subjectAltName 2> /dev/null | tr -s ' \n' ' ')"
K=$(jq -r '.artifacts[0].checksum' "$JB")
R0=$(nix build --impure --no-link --print-out-paths --expr "(builtins.getFlake \"$NP\").legacyPackages.x86_64-linux.fetchurl { url = \"https://files.pythonhosted.org/packages/py2.py3/s/six/six-1.17.0-py2.py3-none-any.whl\"; hash = \"$K\"; name = \"ga-source-six-1.17.0-py2.py3-none-any.whl\"; }" 2> "$O/source.log")
echo "  roue : ${R0:-aucune} ; sha256 $(sha256sum < "$R0" 2> /dev/null | cut -c1-64) ; verrou ${K#sha256:}"
: > "$O/serveur.jsonl"
python3 -I "$D/serveur-auth.py" 18443 "$JB" "$R0" "$T/cert.pem" "$T/cle.pem" "$O/serveur.jsonl" > "$O/serveur-18443.out" 2>&1 & P1=$!
python3 -I "$D/serveur-auth.py" 18445 "$JP" "$R0" "$T/cert.pem" "$T/cle.pem" "$O/serveur.jsonl" > "$O/serveur-18445.out" 2>&1 & P2=$!
trap 'kill $P1 $P2 2> /dev/null' EXIT
timeout 20 bash -c 'until ss -ltn | grep -q ":18443 " && ss -ltn | grep -q ":18445 "; do sleep 0.2; done'
echo "  serveurs : $(head -1 "$O/serveur-18443.out") | $(head -1 "$O/serveur-18445.out")"

lancer() { # nom copie [options podman en plus…]
  local n=$1 c=$2; shift 2
  local out=$T/out-$n; mkdir -p "$out"
  local a; a=$(wc -l < "$O/serveur.jsonl")
  local e; e=$(cat "$O"/serveur-1844?.out | grep -c -i 'ssl')
  podman run --rm --pull=never --network host -v "$c:/src" -v "$out:/out" "$@" $IMG --log-level debug fetch-deps --source /src --output /out generic > "$O/$n.log" 2>&1
  echo "  $n : code $?"
  grep -iE 'error|could not|ssl|certificate|401|404|unauthorized|not found' "$O/$n.log" | grep -v '^\s*$' | head -6 | cut -c1-220 | sed 's/^/    /'
  echo "    requêtes reçues : $(tail -n +$((a + 1)) "$O/serveur.jsonl" | jq -s -r 'if length == 0 then "aucune" else group_by([.port, .methode, .auth, .statut, .agent]) | map("\(.[0].port) \(.[0].methode) auth \(.[0].auth) statut \(.[0].statut) agent \(.[0].agent) ×\(length)") | join(" ; ") end')"
  echo "    tentatives au journal de Hermeto (« Downloading », niveau debug) : $(grep -c 'Downloading ' "$O/$n.log")"
  echo "    lignes « ssl » ajoutées à la sortie des serveurs : $(( $(cat "$O"/serveur-1844?.out | grep -c -i 'ssl') - e ))"
  echo "    fichiers de sortie : $(find "$out" -type f | sed "s|$out/||" | sort | tr '\n' ' ')"
  if [ -f "$out/bom.json" ]; then
    echo "    SBOM : $(stats "$out/bom.json")"
    jq -r '.components[] | "      \(.purl) | distribution \([.externalReferences[]? | select(.type == "distribution") | .url] | join(","))"' "$out/bom.json"
  fi
  echo "    identifiants : sortie $(compte "$out") ; journal de Hermeto $(compte "$O/$n.log")"
}
CA=(-v "$T/cert.pem:/ca/cert.pem:ro" -e SSL_CERT_FILE=/ca/cert.pem)

h "H1 (contrôle positif) : basique, autorité du témoin par SSL_CERT_FILE"; lancer h1 "$T/generic_e2e_basic_auth" "${CA[@]}"
h "H2 : porteur, autorité du témoin"; lancer h2 "$T/generic_e2e_bearer_auth" "${CA[@]}"
h "H3 : basique, sans l'autorité du témoin"; lancer h3 "$T/generic_e2e_basic_auth"
h "H4 : identifiants faux, autorité du témoin"; lancer h4 "$T/generic_e2e_auth_wrong_creds" "${CA[@]}"
h "H5 : URL injoignable, autorité du témoin"; lancer h5 "$T/generic_file_not_reachable" "${CA[@]}"
h "H6 : basique par références à l'environnement du conteneur"
(export HERMETO_TEMOIN_U="$U" HERMETO_TEMOIN_P="$PW"; lancer h6 "$T/basic-env" "${CA[@]}" -e HERMETO_TEMOIN_U -e HERMETO_TEMOIN_P)

kill $P1 $P2 2> /dev/null; wait $P1 $P2 2> /dev/null
h "fin : requêtes reçues au total $(wc -l < "$O/serveur.jsonl") ; ports 18443 et 18445 encore à l'écoute : $(ss -ltn | grep -cE ':1844[35] ')"
}

principal 2>&1 | masquer
