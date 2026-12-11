#!/usr/bin/env bash
# Témoins MT du chapitre « mandataires » (cadrage-mandataires-identifiants.md, prédictions écrites avant ce script) : identifiants
# des mandataires par la façade et par closure fetch, sur les CAPTURES du vrai Nexus (mandataire de banc en mode copie, qui exige
# l'en-tête des canaris : --exige-auth), sous unshare -rn ; pip réseau ouvert avec HTTPS_PROXY mort, comme konflux_mandataire.sh.
# Identifiants CANARIS du banc, écrits ici, jamais réels.
#   MT-base / MT-juste / MT-sans / MT-faux par type (gomod, pnpm, bundler, cargo, pip, yarn) ; MT-canaris sur chaque cas ;
#   MT-443 (gomod, mandataire sur 127.0.0.1:443) ; MT-url (URL à identifiants) ; MT-fetch-0 (closure fetch sans option, réseau) ;
#   MT-fetch-1 (closure fetch --hermeto-proxies contre la façade : gomod, pnpm, yarn) ; MT-fetch-2 (--hermeto-config) ;
#   MT-fetch-3 (login seul refusé ; identifiants d'un type non demandé ignorés, dans MT-fetch-1 pnpm).
# Après le rejeu 32 (additif de 09:59:08Z) : npm dans les types et MT-fetch-1 ; MT-url sur cinq mots de passe (« / », « @ »,
# « , », « | ») pour pnpm et gomod ; MT-403 (une archive refusée 403 par le mandataire, identifiants justes).
# Usage : bash mandataires_temoins.sh <dossier contenant l'exécutable hermeto (lien vers closure)> <dossier de travail neuf>
set -u
H=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
. "$BANC/mandataire_commun.sh"
if ! (cd "$CAP" 2>/dev/null && sha256sum -c --quiet "$BANC/nexus-captures.sha256" > /dev/null 2>&1); then
  echo "ARRÊT : captures du vrai Nexus absentes ou changées ($CAP ; refaire nexus_capture.sh)"; exit 1
fi
B=$(readlink -f "$H/hermeto")
# cargo par le vrai cargo : captures avec index (nexus_capture_cargo.sh) ; anonyme pour MT-base, authentifiée pour les autres
CAPCA=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures-cargo-anonyme
CAPCB=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures-cargo-auth
for x in anonyme:"$CAPCA" auth:"$CAPCB"; do
  if ! (cd "${x#*:}" 2>/dev/null && sha256sum -c --quiet "$BANC/nexus-captures-cargo-${x%%:*}.sha256" > /dev/null 2>&1); then
    echo "ARRÊT : captures cargo ${x%%:*} absentes ou changées (refaire nexus_capture_cargo.sh)"; exit 1
  fi
done
# bundler par le vrai gem : captures avec index rubygems (nexus_gem.sh)
if ! (cd "$CAPG" 2>/dev/null && sha256sum -c --quiet "$BANC/nexus-captures-gem.sha256" > /dev/null 2>&1); then
  echo "ARRÊT : captures gem absentes ou changées (refaire nexus_gem.sh)"; exit 1
fi
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; binaire $(sha256sum "$B" | cut -c1-16)"
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd; FAUX=canari-faux-2c5e
B64J=$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0); B64F=$(printf '%s:%s' "$LOGIN" "$FAUX" | base64 -w0)
CAN=("$LOGIN" "$MDP" "$FAUX" "$B64J" "$B64F")
umask 077; printf 'Basic %s' "$B64J" > "$W/exige"; umask 022
CHEMIN="$CP/bin:$NODE:$GO_FERMETURE:$CARGO_FERMETURE:$PNPM_FERMETURE:/usr/bin:/bin"
TYPES="gomod pnpm bundler cargo pip yarn npm"  # npm ajouté après le rejeu 32 (closure fetch avec identifiants)

paquets_de() {  # liste de closure fetch
  case $1 in yarn) echo '[{"type": "yarn", "path": "webui"}]' ;; pip) echo '[{"type": "pip", "path": "install"}]' ;; *) echo "[{\"type\": \"$1\", \"path\": \".\"}]" ;; esac
}
majuscule() { echo "$1" | tr a-z A-Z; }
variables_de() {  # $1 type, $2 mot de passe ("" : aucun identifiant), $3 URL du mandataire (défaut : $M) ; une variable par ligne
  local t=$1 u=${3:-$M} x
  for x in $t $([ "$t" = pip ] && echo cargo); do
    echo "HERMETO_$(majuscule "$x")__PROXY_URL=$u/$(depot_de "$x")/"
    if [ -n "$2" ]; then echo "HERMETO_$(majuscule "$x")__PROXY_LOGIN=$LOGIN"; echo "HERMETO_$(majuscule "$x")__PROXY_PASSWORD=$2"; fi
  done
}
# lance : $1 dossier du cas (source déjà en place), $2 port du mandataire, $3 options du mandataire, $4 « strace » ou "", puis la
# commande (après env -i et ses variables). Journal du mandataire : $1/journal ; sortie : $1/log ; code rendu.
lance() {
  local d=$1 port=$2 opts=$3 tr=$4; shift 4
  mkdir -p "$d/maison"
  local e=(env -i "HOME=$d/maison" "PATH=$CHEMIN" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 "SSL_CERT_FILE=$W/tls/ac.pem"
    SOURCE_DATE_EPOCH=1764547200)
  while [ $# -gt 0 ] && [[ $1 =~ ^[A-Z_][A-Z0-9_]*= ]]; do e+=("$1"); shift; done  # variables, puis la commande
  [ "$tr" = strace ] && e+=(/usr/bin/strace -f -v -s 4096 -e trace=execve -o "$d/strace")
  { printf 'cd %q\n' "$d"; printf '%q ' "${e[@]}" "$@"; printf '> %q 2>&1\n' "$d/log"; } > "$d/cmd.sh"
  if [ "${RESEAU:-0}" = 1 ]; then
    python3 -I "$BANC/mandataire_banc.py" "$port" "${CAPX:-$CAP}" "$d/journal" "$W/tls/srv.pem" "$W/tls/srv.key" copie $opts > /dev/null 2>&1 &
    local pid=$!; sleep 1
    bash "$d/cmd.sh"; local r=$?
    kill $pid 2>/dev/null; wait $pid 2>/dev/null
    return $r
  fi
  unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py $port ${CAPX:-$CAP} $d/journal $W/tls/srv.pem $W/tls/srv.key copie $opts > /dev/null 2>&1 &
    sleep 1; bash $d/cmd.sh; r=\$?; kill %1; exit \$r"
}
facade() {  # $1 dossier, $2 type, $3 port, $4 options du mandataire, $5 strace ou "", puis les variables
  local d=$1 t=$2 port=$3 opts=$4 tr=$5; shift 5
  RESEAU=$([ "$t" = pip ] && echo 1 || echo 0) lance "$d" "$port" "$opts" "$tr" "$@" \
    $([ "$t" = pip ] && echo "HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9") \
    "$W/bin/hermeto" fetch-deps "$(entree_de "$t")" --source "$d/source" --output "$d/output"
}
fetch() {  # $1 dossier, $2 type, $3 options de closure fetch (une chaîne), puis les variables
  local d=$1 t=$2 o=$3; shift 3
  local sup=(); [ "$t" = yarn ] && sup=(--supplement "$d/source/webui/closure-supplement.json")
  lance "$d" "$PORT" "--exige-auth $W/exige" "" "$@" "$B" fetch "$d/source" "$d/output" "$(paquets_de "$t")" $o "${sup[@]}"
}
journal() { [ -f "$1/journal" ] && awk '{print $1"/"($3==""?"-":$3)}' "$1/journal" | sort | uniq -c | tr '\n' ' ' | tr -s ' ' || echo "aucune demande"; }
canaris() {  # canaris dans l'arbre de sortie, les journaux, et les execve des enfants (hors celui de closure)
  local n=0 c s=-
  for c in "${CAN[@]}"; do n=$((n + $(grep -rlF -- "$c" "$1/output" "$1/log" "$1/journal" 2>/dev/null | wc -l))); done
  if [ -f "$1/strace" ]; then
    s=$(grep -F 'execve(' "$1/strace" | grep -vF -e "execve(\"$W/bin/hermeto\"" -e "execve(\"$B\"" | grep -cF -e "$LOGIN" -e "$MDP" -e "$FAUX" -e "$B64J" -e "$B64F")
    s="$s (sur $(grep -cF 'execve(' "$1/strace") execve)"
  fi
  echo "canaris : fichiers $n ; execve enfants $s"
}
# egal : deux arbres, fichier par fichier ; le chemin absolu du dossier du cas (avant « /output ») est neutralisé dans le contenu,
# les fichiers d'environnement nommant la sortie (passage 1 : seul écart entre MT-base et MT-juste de cargo et pip).
# « Égal » de pnpm (cadrage-pnpm-binaire.md, additif de 18:34, pnpm_egal.py) : l'index.db du magasin hors comparaison d'octets,
# ses clés comparées ; closure.json comparé une fois retirés la taille et le sha256 d'index.db (memes_cj pour un closure.json seul).
egal() { python3 -I "$BANC/pnpm_egal.py" arbres "$1" "$2"; }
memes_cj() { python3 -I "$BANC/pnpm_egal.py" closure "$1" "$2"; }
memes() { cmp -s "$1" "$2" && echo égal || echo DIFFÉRENT; }
raison() { grep -m1 -oE '(ERROR|REFUSED:|Error:) .*' "$1/log" | sed -E 's/^[0-9-]+ [0-9:]+ //' | cut -c1-170; }
cas() {  # $1 dossier : prépare la source du type $2
  mkdir -p "$1"; source_de "$2" "$1/source"
}

for t in $TYPES; do
  echo "== $t"
  case $t in cargo) CAPX=$CAPCA ;; bundler) CAPX=$CAPG ;; *) CAPX=$CAP ;; esac; export CAPX
  cas "$W/$t-base" "$t"; facade "$W/$t-base" "$t" "$PORT" "" "" $(variables_de "$t" ""); r=$?
  if [ "$t" = cargo ]; then CAPX=$CAPCB; fi
  echo "MT-base $t : code $r ; $(journal "$W/$t-base")"
  cas "$W/$t-juste" "$t"; facade "$W/$t-juste" "$t" "$PORT" "--exige-auth $W/exige" strace $(variables_de "$t" "$MDP"); r=$?
  echo "MT-juste $t : code $r ; $(journal "$W/$t-juste") ; sortie face à MT-base : $(egal "$W/$t-base/output" "$W/$t-juste/output") ; $(canaris "$W/$t-juste")"
  cas "$W/$t-sans" "$t"; facade "$W/$t-sans" "$t" "$PORT" "--exige-auth $W/exige" "" $(variables_de "$t" ""); r=$?
  echo "MT-sans $t : code $r ; bom.json $([ -e "$W/$t-sans/output/bom.json" ] && echo oui || echo non) ; $(journal "$W/$t-sans") ; $(raison "$W/$t-sans")"
  cas "$W/$t-faux" "$t"; facade "$W/$t-faux" "$t" "$PORT" "--exige-auth $W/exige" strace $(variables_de "$t" "$FAUX"); r=$?
  echo "MT-faux $t : code $r ; bom.json $([ -e "$W/$t-faux/output/bom.json" ] && echo oui || echo non) ; $(journal "$W/$t-faux") ; $(canaris "$W/$t-faux") ; $(raison "$W/$t-faux")"
done

CAPX=$CAP
echo "== MT-443"
cas "$W/gomod-443" gomod; facade "$W/gomod-443" gomod 443 "--exige-auth $W/exige" "" $(variables_de gomod "$MDP" https://127.0.0.1/repository); r=$?
echo "MT-443 gomod : code $r ; $(journal "$W/gomod-443") ; sortie face à MT-base (hors marque : mandataire sans port) : deps $(egal "$W/gomod-base/output/deps" "$W/gomod-443/output/deps") ; $(canaris "$W/gomod-443")"

echo "== MT-url"
for t in pnpm gomod; do
  for x in simple:"$MDP" barre:canari/mdp arobase:canari@mdp virgule:canari,mdp tube:'canari|mdp'; do
    nom=${x%%:*}; pw=${x#*:}; d=$W/url-$t-$nom; cas "$d" "$t"
    facade "$d" "$t" "$PORT" "--exige-auth $W/exige" "" "HERMETO_$(majuscule "$t")__PROXY_URL=https://$LOGIN:$pw@127.0.0.1:$PORT/repository/$(depot_de "$t")/"; r=$?
    echo "MT-url $t $nom : code $r ; $(journal "$d") ; « canari » ou « mdp » au journal : $(grep -c -e canari -e mdp "$d/log") ; $(raison "$d")"
  done
done

echo "== MT-403"
# bundler par le vrai gem (cadrage-bundler-binaire.md) : 403 sur une gem (gem s'arrête), puis sur une spec quick/ (gem continue :
# prix validé « 1re seule puis groupes ») ; puis le client de closure sur le porteur pip de 15 sdists (après le rejeu 38) ; puis pnpm
CAPX=$CAPG
d=$W/interdit; cas "$d" bundler; A=/gems/actionpack-8.1.3.gem
facade "$d" bundler "$PORT" "--exige-auth $W/exige --interdit $A" "" $(variables_de bundler "$MDP"); r=$?
echo "MT-403 bundler : code $r ; $(journal "$d") ; demandes après le 403 : $(awk -v a="$A" 'f {n++} index($2, a) {f=1} END {print n+0}' "$d/journal") ; 403 servi sur : $(awk '$1 == 403 {print $2}' "$d/journal" | tr '\n' ' '); refus : $(grep -c 'refused pkg:gem/' "$d/log") ; lignes Forbidden 403 : $(grep -c 'Forbidden 403' "$d/log") ; gems écrites : $(find "$d/output/deps" -name '*.gem' 2>/dev/null | wc -l) ; $(canaris "$d")"
d=$W/interdit-spec; cas "$d" bundler; A=/quick/Marshal.4.8/actionpack-8.1.3.gemspec.rz
facade "$d" bundler "$PORT" "--exige-auth $W/exige --interdit $A" "" $(variables_de bundler "$MDP"); r=$?
echo "MT-403q bundler : code $r ; $(journal "$d") ; demandes « juste » après le 403 : $(awk -v a="$A" 'f && / juste$/ {n++} index($2, a) {f=1} END {print n+0}' "$d/journal") ; gems écrites : $(find "$d/output/deps" -name '*.gem' 2>/dev/null | wc -l) ; $(canaris "$d")"
CAPX=$CAP
d=$W/interdit-client; mkdir -p "$d"; source_de pip-porteur-15 "$d/source"; A=/packages/annotated-types/0.8.0/annotated_types-0.8.0.tar.gz
lance "$d" "$PORT" "--exige-auth $W/exige --interdit $A" "" "HERMETO_PIP__PROXY_URL=$M/pypi-proxy/simple/" "HERMETO_PIP__PROXY_LOGIN=$LOGIN" \
  "HERMETO_PIP__PROXY_PASSWORD=$MDP" "$W/bin/hermeto" fetch-deps '{"type": "pip", "path": "install"}' --source "$d/source" --output "$d/output"; r=$?
echo "MT-403 client (porteur pip) : code $r ; $(journal "$d") ; demandes « juste » après le 403 : $(awk -v a="$A" 'f && / juste$/ {n++} index($2, a) {f=1} END {print n+0}' "$d/journal") ; refus « after … 403 » : $(grep -c "after https://127.0.0.1:$PORT/repository/pypi-proxy$A: 403" "$d/log") ; index servis avant le premier sdist : $(awk '/\/packages\//{exit} /\/simple\//{n++} END {print n+0}' "$d/journal") ; sdists écrits : $(find "$d/output/deps" -name '*.tar.gz' 2>/dev/null | wc -l) ; $(canaris "$d")"
d=$W/interdit-pnpm; cas "$d" pnpm; A=/typescript/-/typescript-6.0.3.tgz
facade "$d" pnpm "$PORT" "--exige-auth $W/exige --interdit $A" "" $(variables_de pnpm "$MDP"); r=$?
echo "MT-403 pnpm : code $r ; $(journal "$d") ; demandes après le 403 : $(awk -v a="$A" 'f {n++} index($2, a) {f=1} END {print n+0}' "$d/journal") ; lignes qui nomment l'archive et 403 : $(grep -cE 'typescript-6\.0\.3\.tgz.*403|403.*typescript-6\.0\.3\.tgz' "$d/log") ; refus qui accusent les identifiants : $(grep -c 'refused the credentials' "$d/log") ; $(canaris "$d") ; $(raison "$d")"

echo "== MT-fetch-0 (réseau, pnpm par le vrai registre)"
# le vrai pnpm prend SSL_CERT_FILE comme seules racines (rejeu 35 : « UnknownIssuer » face à registry.npmjs.org avec l'autorité du
# banc seule ; limite acceptée, « Accepter, nommé », témoin PT16 de pnpm_temoins.sh) : magasin du système plus l'autorité du banc
cat /etc/ssl/certs/ca-certificates.crt "$W/tls/ac.pem" > "$W/tls/systeme-et-banc.pem"
cas "$W/fetch0-sans" pnpm; cas "$W/fetch0-avec" pnpm
RESEAU=1 lance "$W/fetch0-sans" "$PORT" "--exige-auth $W/exige" "" "SSL_CERT_FILE=$W/tls/systeme-et-banc.pem" "$B" fetch "$W/fetch0-sans/source" "$W/fetch0-sans/output" "$(paquets_de pnpm)"; r0=$?
RESEAU=1 lance "$W/fetch0-avec" "$PORT" "--exige-auth $W/exige" "" "SSL_CERT_FILE=$W/tls/systeme-et-banc.pem" $(variables_de pnpm "$MDP") "$B" fetch "$W/fetch0-avec/source" "$W/fetch0-avec/output" "$(paquets_de pnpm)"; r1=$?
echo "MT-fetch-0 : codes $r0 et $r1 ; sorties $(egal "$W/fetch0-sans/output" "$W/fetch0-avec/output") ; demandes au mandataire : $(journal "$W/fetch0-avec") ; $(canaris "$W/fetch0-avec")"

echo "== MT-fetch-1 (closure fetch --hermeto-proxies contre la façade)"
for t in gomod pnpm yarn npm; do
  d=$W/fetch1-$t; cas "$d" "$t"
  extra=(); [ "$t" = pnpm ] && extra=("HERMETO_GOMOD__PROXY_URL=$M/go-proxy/" "HERMETO_GOMOD__PROXY_LOGIN=$LOGIN" "HERMETO_GOMOD__PROXY_PASSWORD=$MDP")
  fetch "$d" "$t" --hermeto-proxies $(variables_de "$t" "$MDP") "${extra[@]}"; r=$?
  f=$W/$t-juste/output
  echo "MT-fetch-1 $t : code $r ; $(journal "$d") ; deps $(egal "$f/deps" "$d/output/deps") ; closure.json $(memes_cj "$f/closure.json" "$d/output/closure.json") ; bom.json/closure.bom.cdx.json $(memes "$f/closure.bom.cdx.json" "$d/output/bom.json") ; bom.spdx.json/closure.bom.spdx.json $(memes "$f/closure.bom.spdx.json" "$d/output/bom.spdx.json") ; $(canaris "$d")"
  [ "$t" = pnpm ] && echo "MT-fetch-3 gomod non demandé : $(grep -c 'proxy credentials of gomod ignored: type not requested' "$d/log") ligne(s) au journal"
done

echo "== MT-fetch-2 (--hermeto-config)"
umask 077
{ echo "closure:"; echo "  hosts:"; echo "  - dl.rockylinux.org"; echo "pnpm:"; echo "  proxy_url: $M/npm-proxy/"; echo "  proxy_login: $LOGIN"
  echo "  proxy_password: $MDP"; } > "$W/hermeto-config.yaml"
umask 022
d=$W/fetch2-pnpm; cas "$d" pnpm; fetch "$d" pnpm "--hermeto-config $W/hermeto-config.yaml"; r=$?
f=$W/fetch1-pnpm/output
echo "MT-fetch-2 : code $r ; $(journal "$d") ; face à MT-fetch-1 pnpm : deps $(egal "$f/deps" "$d/output/deps") ; closure.json $(memes_cj "$f/closure.json" "$d/output/closure.json") ; bom.json $(memes "$f/bom.json" "$d/output/bom.json") ; section closure journalisée : $(grep -c 'section closure ignored' "$d/log") ; $(canaris "$d")"

echo "== MT-fetch-3 (login seul)"
d=$W/fetch3; cas "$d" pnpm; fetch "$d" pnpm --hermeto-proxies "HERMETO_PNPM__PROXY_URL=$M/npm-proxy/" "HERMETO_PNPM__PROXY_LOGIN=$LOGIN"; r=$?
echo "MT-fetch-3 login seul : code $r ; $(journal "$d") ; $(raison "$d")"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
