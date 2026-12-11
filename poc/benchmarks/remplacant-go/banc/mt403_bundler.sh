#!/usr/bin/env bash
# Contrôle de MT-403 bundler (cadrage-pip-binaire.md, « Contrôle de MT-403 bundler et PH7 ») : le cas MT-403 bundler de
# mandataires_temoins.sh, seul, N passages par binaire (une archive refusée 403 par le mandataire, identifiants justes), sur les
# captures du vrai Nexus, sous unshare -rn. Chaque binaire est copié. Identifiants CANARIS du banc, jamais réels.
# Usage : bash mt403_bundler.sh <dossier de travail neuf> <passages> <exécutable hermeto (closure)>...
set -u
BASE=$1; N=$2; shift 2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$BASE" ]; then echo "ARRÊT : $BASE existe déjà"; exit 1; fi
mkdir -p "$BASE"
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd
A=/downloads/actionpack-8.1.3.gem
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
k=0
for X in "$@"; do
  k=$((k + 1)); H=$BASE/h$k; W=$BASE/w$k
  mkdir -p "$H" "$W"; cp "$X" "$H/hermeto"
  . "$BANC/mandataire_commun.sh" > /dev/null 2>&1
  if ! (cd "$CAP" 2>/dev/null && sha256sum -c --quiet "$BANC/nexus-captures.sha256" > /dev/null 2>&1); then
    echo "ARRÊT : captures du vrai Nexus absentes ou changées ($CAP)"; exit 1
  fi
  umask 077; printf 'Basic %s' "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)" > "$W/exige"; umask 022
  CHEMIN="$CP/bin:$NODE:$GO_FERMETURE:$CARGO_FERMETURE:$PNPM_FERMETURE:/usr/bin:/bin"
  echo "binaire $(sha256sum "$H/hermeto" | cut -c1-16)"
  source_de bundler "$W/source0"
  for i in $(seq 1 "$N"); do
    d=$W/p$i; mkdir -p "$d/maison"; cp -r "$W/source0" "$d/source"
    { printf 'cd %q\n' "$d"
      printf '%q ' env -i "HOME=$d/maison" "PATH=$CHEMIN" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 "SSL_CERT_FILE=$W/tls/ac.pem" \
        SOURCE_DATE_EPOCH=1764547200 "HERMETO_BUNDLER__PROXY_URL=$M/rubygems-proxy/" "HERMETO_BUNDLER__PROXY_LOGIN=$LOGIN" \
        "HERMETO_BUNDLER__PROXY_PASSWORD=$MDP" "$W/bin/hermeto" fetch-deps '{"type": "bundler"}' --source "$d/source" \
        --output "$d/output"
      printf '> %q 2>&1\n' "$d/log"; } > "$d/cmd.sh"
    unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py $PORT $CAP $d/journal $W/tls/srv.pem $W/tls/srv.key copie --exige-auth $W/exige --interdit $A > /dev/null 2>&1 &
      sleep 1; bash $d/cmd.sh; r=\$?; kill %1; exit \$r"
    r=$?
    n=$(wc -l < "$d/journal")
    p=$(awk -v a="$A" 'index($2, a) {print NR; exit}' "$d/journal")
    apres=$(awk -v a="$A" 'f {n++} index($2, a) {f=1} END {print n+0}' "$d/journal")
    n403=$(awk '$1 == 403' "$d/journal" | wc -l)
    after=$(grep -c "after https://127.0.0.1:$PORT/repository/rubygems-proxy$A: 403" "$d/log")
    accuse=$(grep -c 'refused the credentials' "$d/log")
    canaris=$(grep -rlF -e "$LOGIN" -e "$MDP" "$d/output" 2>/dev/null | wc -l)
    echo "MB $k p$i : code $r ; demandes $n ; 403 : $n403, en position ${p:--} ; demandes après le 403 : $apres ; refus « after … 403 » : $after ; refus qui accusent les identifiants : $accuse ; canaris : fichiers $canaris"
  done
done
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
