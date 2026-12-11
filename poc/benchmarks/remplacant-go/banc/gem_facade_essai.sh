#!/usr/bin/env bash
# Essai de la façade bundler par le vrai gem, sous mandataire (cadrage-bundler-binaire.md, prédictions FE-base à FE-sans écrites
# avant ce script) : propshaft, sous unshare -rn, mandataire de banc en copie sur les captures du vrai Nexus avec index
# (nexus/captures-gem, manifeste contrôlé), variables HERMETO_BUNDLER__PROXY_*. Identifiants CANARIS du banc, jamais réels.
# Usage : bash gem_facade_essai.sh <exécutable closure> <dossier de travail neuf>
set -u
X=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
CAPG=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures-gem
if ! (cd "$CAPG" 2>/dev/null && sha256sum -c --quiet "$BANC/nexus-captures-gem.sha256" > /dev/null 2>&1); then
  echo "ARRÊT : captures-gem absentes ou changées"; exit 1
fi
mkdir -p "$W/h"; cp "$X" "$W/h/hermeto"; H=$W/h
. "$BANC/mandataire_commun.sh" > /dev/null 2>&1
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd; FAUX=canari-faux-2c5e; PLUS='canari+mdp&91bd'
umask 077
printf 'Basic %s' "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)" > "$W/exige"
printf 'Basic %s' "$(printf '%s:%s' "$LOGIN" "$PLUS" | base64 -w0)" > "$W/exige-plus"
umask 022
CHEMIN="$CP/bin:$NODE:$GO_FERMETURE:$CARGO_FERMETURE:$PNPM_FERMETURE:/usr/bin:/bin"
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; binaire $(sha256sum "$W/h/hermeto" | cut -c1-16)"
# cas <nom> "<options du mandataire>" <login> <mot de passe> : la façade sur une copie neuve de propshaft
cas() {
  local n=$1 o=$2 l=$3 p=$4 d=$W/$1; mkdir -p "$d/maison"; source_de bundler "$d/source"
  local v=("HERMETO_BUNDLER__PROXY_URL=$M/rubygems-proxy/")
  [ -n "$l" ] && v+=("HERMETO_BUNDLER__PROXY_LOGIN=$l" "HERMETO_BUNDLER__PROXY_PASSWORD=$p")
  { printf 'cd %q\n' "$d"
    printf '%q ' env -i "HOME=$d/maison" "PATH=$CHEMIN" "SSL_CERT_FILE=$W/tls/ac.pem" SOURCE_DATE_EPOCH=1764547200 "${v[@]}" \
      "$W/bin/hermeto" fetch-deps '{"type": "bundler"}' --source "$d/source" --output "$d/output"
    printf '> %q 2>&1\n' "$d/log"; } > "$d/cmd.sh"
  local t0 t1; t0=$(date +%s.%N)
  unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py $PORT $CAPG $d/journal $W/tls/srv.pem $W/tls/srv.key copie $o > /dev/null 2>&1 &
    sleep 1; bash $d/cmd.sh; r=\$?; kill %1; exit \$r"
  local r=$?; t1=$(date +%s.%N)
  local can; can=$(grep -rlF -e "$LOGIN" -e "$MDP" -e "$FAUX" -e "$PLUS" "$d/output" "$d/log" 2>/dev/null | wc -l)
  echo "== $n : code $r ; $(awk -v a="$t0" -v b="$t1" 'BEGIN {printf "%.1f", b - a}') s ; gems écrites $(find "$d/output/deps" -name '*.gem' 2>/dev/null | wc -l)" \
    "; composants bom.json $(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1])).get("components", [])))' "$d/output/bom.json" 2>/dev/null || echo -) ; canaris (sortie, journal) : $can"
  echo "   demandes : $(awk '{c = ($2 ~ /specs\.4\.8\.gz$/) ? "index" : (($2 ~ /\/quick\//) ? "quick" : (($2 ~ /\/gems\//) ? "gems" : "autre")); print c "/" $1 ($3 == "" ? "" : "/" $3)}' "$d/journal" | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
  echo "   refus « not run with the proxy credentials » : $(grep -c 'not run with the proxy credentials' "$d/log") ; ligne gem : $(grep -o 'gems downloaded by the real gem[^"]*' "$d/log" | head -1)"
  echo "   première erreur : $(grep -m1 -oE '(ERROR|Error:) .*' "$d/log" | cut -c1-300)"
}
cas fe-base "" "" ""
cas fe-juste "--exige-auth $W/exige" "$LOGIN" "$MDP"
echo "   deps/ de fe-juste face à fe-base : $(diff -r -q "$W/fe-base/output/deps" "$W/fe-juste/output/deps" > /dev/null && echo égal || echo DIFFÉRENT)"
cas fe-faux "--exige-auth $W/exige" "$LOGIN" "$FAUX"
cas fe-plus "--exige-auth $W/exige-plus" "$LOGIN" "$PLUS"
cas fe-sans "--exige-auth $W/exige" "" ""
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
