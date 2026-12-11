#!/usr/bin/env bash
# Phase 4 du chapitre bundler (cadrage-bundler-binaire.md, prédictions G4-T à G4-403 écrites avant ce script) : gem fetch 3.6.7
# hors réseau (unshare -rn), mandataire de banc en mode copie sur les captures du vrai Nexus (nexus/captures-gem, manifeste
# contrôlé), mêmes isolements qu'aux phases 1 à 3 (env -i, GEM_HOME neuf, gemrc vide sauf G4-C, dossier courant vide).
# Identifiants CANARIS du banc, jamais réels.
# Usage : bash gem_temoins.sh <dossier de travail neuf> [g5|g6|g7]
#   g7 : G6 avec --no-suggestions.
#   g6 : groupe de 83 avec mot de passe faux, et groupe avec un 403 sur une spec quick/ (garde).
#   g5 : les seules mesures G5 (mot de passe à caractères spéciaux, groupe sur une plateforme autre que ruby).
set -u
W=$1; MODE=${2:-}
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
CAPG=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures-gem
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/ruby
if ! (cd "$CAPG" 2>/dev/null && sha256sum -c --quiet "$BANC/nexus-captures-gem.sha256" > /dev/null 2>&1); then
  echo "ARRÊT : captures absentes ou changées ($CAPG)"; exit 1
fi
mkdir -p "$W"
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd; FAUX=canari-faux-2c5e
PORT=18443; SRC=https://127.0.0.1:$PORT/repository/rubygems-proxy/
SRCJ=https://$LOGIN:$MDP@127.0.0.1:$PORT/repository/rubygems-proxy/
SRCF=https://$LOGIN:$FAUX@127.0.0.1:$PORT/repository/rubygems-proxy/
bash "$BANC/ac_banc.sh" "$W/tls"
umask 077; printf 'Basic %s' "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)" > "$W/exige"; umask 022
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"

# entrées ruby de propshaft (« nom version sha256 ») et liste des arguments nom:version
python3 -I - "$F/propshaft/src/Gemfile.lock" > "$W/propshaft-ruby" <<'PY'
import re, sys
sec, specs, cks, out = None, False, {}, []
for l in open(sys.argv[1]).read().splitlines():
    if l and not l.startswith(" "):
        sec, specs = l, False
        continue
    if sec == "CHECKSUMS":
        m = re.match(r"^  (\S+) \(([^)]+)\)(?: (.+))?$", l)
        if m and m.group(3):
            for x in m.group(3).split(","):
                a, _, v = x.partition("=")
                if a == "sha256":
                    cks[(m.group(1), m.group(2))] = v
    elif sec == "GEM":
        if l.strip() == "specs:":
            specs = True
        elif specs and (m := re.match(r"^    (\S+) \(([^)]+)\)$", l)) and "-" not in m.group(2):
            out.append((m.group(1), m.group(2)))
for n, v in out:
    print(n, v, cks.get((n, v), "-"))
PY
GROUPE=$(awk '{printf "%s:%s ", $1, $2}' "$W/propshaft-ruby")

canaris() {  # nombre de fichiers (hors cmd.sh et gemrc) dont le contenu ou le nom porte un canari
  local d=$1 b1 b2
  b1=$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0); b2=$(printf '%s:%s' "$LOGIN" "$FAUX" | base64 -w0)
  echo "contenus $(grep -rlF -e "$LOGIN" -e "$MDP" -e "$FAUX" -e "$b1" -e "$b2" "$d" 2>/dev/null | grep -v -e '/cmd\.sh$' -e '/gemrc$' | wc -l)," \
    "noms $(find "$d" \( -name "*$LOGIN*" -o -name "*$MDP*" -o -name "*$FAUX*" \) | wc -l)"
}
# cas <nom> "<options du mandataire>" "<options d'un second mandataire sur 18444, ou vide>" <arguments de gem fetch>...
cas() {
  local n=$1 o1=$2 o2=$3; shift 3
  local d=$W/$n; mkdir -p "$d/maison" "$d/gemhome" "$d/vide" "$d/xdg"
  [ -f "$d/gemrc" ] || : > "$d/gemrc"
  { printf 'cd %q\n' "$d/vide"
    printf '%q ' env -i "HOME=$d/maison" "GEM_HOME=$d/gemhome" "GEM_PATH=$d/gemhome" "GEM_SPEC_CACHE=$d/speccache" \
      "XDG_CONFIG_HOME=$d/xdg/config" "XDG_CACHE_HOME=$d/xdg/cache" "XDG_DATA_HOME=$d/xdg/data" PATH=/usr/bin:/bin LANG=C.UTF-8 \
      "SSL_CERT_FILE=$W/tls/ac.pem" timeout 900 gem fetch "$@" --config-file "$d/gemrc"
    printf '< /dev/null > %q 2>&1\n' "$d/log"; } > "$d/cmd.sh"
  { echo "ip link set lo up"
    echo "python3 -I $BANC/mandataire_banc.py $PORT $CAPG $d/journal $W/tls/srv.pem $W/tls/srv.key copie $o1 > /dev/null 2>&1 &"
    [ -n "$o2" ] && echo "python3 -I $BANC/mandataire_banc.py 18444 $CAPG $d/journal2 $W/tls/srv.pem $W/tls/srv.key copie $o2 > /dev/null 2>&1 &"
    echo 'sleep 1; t0=$(date +%s.%N); bash '"$d/cmd.sh"'; r=$?; t1=$(date +%s.%N)'
    echo "awk -v a=\"\$t0\" -v b=\"\$t1\" 'BEGIN {printf \"%.2f\", b - a}' > $d/duree"
    echo 'kill $(jobs -p) 2>/dev/null; exit $r'; } > "$d/ns.sh"
  unshare -rn bash "$d/ns.sh"; local r=$?
  local ok=0 tot=0 f s ck
  for f in "$d"/vide/*.gem; do
    [ -e "$f" ] || continue
    tot=$((tot + 1)); s=$(sha256sum "$f" | cut -c1-64)
    ck=$(awk -v x="$(basename "$f")" '$1 "-" $2 ".gem" == x {print $3}' "$W/propshaft-ruby")
    [ "$s" = "$ck" ] && ok=$((ok + 1))
  done
  echo "== $n : code $r ; durée $(cat "$d/duree") s ; .gem écrits $tot, dont sha256 = CHECKSUMS $ok ; canaris : $(canaris "$d")"
  echo "   journal : $(awk '{c = ($2 ~ /specs\.4\.8\.gz$/) ? "index" : (($2 ~ /\/quick\//) ? "quick" : (($2 ~ /\/gems\//) ? "gems" : "autre")); print c "/" $1 ($3 == "" ? "" : "/" $3)}' "$d/journal" | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
  [ -n "$o2" ] && echo "   journal du second (18444) : $(sed 's/^/ /' "$d/journal2" | tr '\n' ';')"
  grep -E '^(302|403|401) ' "$d/journal" | head -3 | sed 's/^/   /'
  echo "   sortie (3 dernières lignes) : $(tail -n 3 "$d/log" | tr '\n' ' ' | sed "s|$W|<W>|g" | cut -c1-400)"
}

if [ -z "$MODE" ]; then
echo "-- G4-T : une gem, hors réseau"
cas g4-t "" "" rake:13.4.2 --platform ruby --clear-sources --source "$SRC"
echo "-- G4-G : les $(wc -l < "$W/propshaft-ruby") entrées ruby de propshaft en une invocation"
# shellcheck disable=SC2086
cas g4-g "" "" $GROUPE --platform ruby --clear-sources --source "$SRC"
echo "-- G4-U : identifiants justes dans l'URL de --source"
cas g4-u "--exige-auth $W/exige" "" rake:13.4.2 --platform ruby --clear-sources --source "$SRCJ"
echo "-- G4-C : identifiants justes dans :sources: du --config-file (0600), sans --source"
mkdir -p "$W/g4-c"; umask 077; printf -- ':sources:\n- %s\n' "$SRCJ" > "$W/g4-c/gemrc"; umask 022
cas g4-c "--exige-auth $W/exige" "" rake:13.4.2 --platform ruby
echo "-- G4-F : mot de passe faux"
cas g4-f "--exige-auth $W/exige" "" rake:13.4.2 --platform ruby --clear-sources --source "$SRCF"
echo "-- G4-R : redirections (le mandataire note l'en-tête sans l'exiger)"
cas g4-r1 "--note-auth $W/exige --redirige gems/rake-13.4.2.gem" "" rake:13.4.2 --platform ruby --clear-sources --source "$SRCJ"
cas g4-r2 "--note-auth $W/exige --redirige-vers https://127.0.0.1:18444 gems/rake-13.4.2.gem" "--note-auth $W/exige" rake:13.4.2 \
  --platform ruby --clear-sources --source "$SRCJ"
echo "-- G4-403 : invocation groupée, 403 de politique sur actionpack-8.1.3"
# shellcheck disable=SC2086
cas g4-403 "--exige-auth $W/exige --interdit gems/actionpack-8.1.3.gem" "" $GROUPE --platform ruby --clear-sources --source "$SRCJ"
d=$W/g4-403
echo "   403 en position $(awk '$1 == 403 {print NR; exit}' "$d/journal") sur $(wc -l < "$d/journal") demandes ; demandes après le 403 : $(awk 'f {n++} $1 == 403 {f = 1} END {print n + 0}' "$d/journal") ; position d'actionpack parmi les arguments : $(awk '$1 == "actionpack" {print NR}' "$W/propshaft-ruby")"
fi
if [ "$MODE" = g6 ]; then
  mkdir -p "$W/g6-f"; umask 077; printf -- ':sources:\n- %s\n' "$SRCF" > "$W/g6-f/gemrc"; umask 022
  # shellcheck disable=SC2086
  cas g6-f "--exige-auth $W/exige" "" $GROUPE --platform ruby
  echo "   demandes « fausse » : $(grep -c ' fausse$' "$W/g6-f/journal")"
  mkdir -p "$W/g6-q"; umask 077; printf -- ':sources:\n- %s\n' "$SRCJ" > "$W/g6-q/gemrc"; umask 022
  # shellcheck disable=SC2086
  cas g6-q "--exige-auth $W/exige --interdit quick/Marshal.4.8/actionpack-8.1.3.gemspec.rz" "" $GROUPE --platform ruby
  d=$W/g6-q
  echo "   403 en position $(awk '$1 == 403 {print NR; exit}' "$d/journal") sur $(wc -l < "$d/journal") demandes ; demandes après le 403 : $(awk 'f {n++} $1 == 403 {f = 1} END {print n + 0}' "$d/journal") ; « juste » après le 403 : $(awk 'f && / juste$/ {n++} $1 == 403 {f = 1} END {print n + 0}' "$d/journal")"
fi
if [ "$MODE" = g7 ]; then
  mkdir -p "$W/g7-f"; umask 077; printf -- ':sources:\n- %s\n' "$SRCF" > "$W/g7-f/gemrc"; umask 022
  cas g7-f "--exige-auth $W/exige" "" rake:13.4.2 --platform ruby --no-suggestions
  echo "   demandes « fausse » : $(grep -c ' fausse$' "$W/g7-f/journal")"
  mkdir -p "$W/g7-q"; umask 077; printf -- ':sources:\n- %s\n' "$SRCJ" > "$W/g7-q/gemrc"; umask 022
  # shellcheck disable=SC2086
  cas g7-q "--exige-auth $W/exige --interdit quick/Marshal.4.8/actionpack-8.1.3.gemspec.rz" "" $GROUPE --platform ruby --no-suggestions
  d=$W/g7-q
  echo "   403 en position $(awk '$1 == 403 {print NR; exit}' "$d/journal") sur $(wc -l < "$d/journal") demandes ; demandes après le 403 : $(awk 'f {n++} $1 == 403 {f = 1} END {print n + 0}' "$d/journal") ; « juste » après le 403 : $(awk 'f && / juste$/ {n++} $1 == 403 {f = 1} END {print n + 0}' "$d/journal")"
fi
if [ "$MODE" = g5 ]; then
  SPE='canari/mdp@91bd:x%y'; SPEF='canari/mdp@91bd:x%z'
  esc() { python3 -I -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$1"; }
  umask 077; printf 'Basic %s' "$(printf '%s:%s' "$LOGIN" "$SPE" | base64 -w0)" > "$W/exige-spe"; umask 022
  for x in "g5-p-juste $SPE" "g5-p-faux $SPEF"; do
    set -- $x
    mkdir -p "$W/$1"; umask 077
    printf -- ':sources:\n- https://%s:%s@127.0.0.1:%s/repository/rubygems-proxy/\n' "$LOGIN" "$(esc "$2")" "$PORT" > "$W/$1/gemrc"; umask 022
    cas "$1" "--exige-auth $W/exige-spe" "" rake:13.4.2 --platform ruby
    echo "   mot de passe dans la sortie : brut $(grep -cF -e "$2" "$W/$1/log"), échappé $(grep -cF -e "$(esc "$2")" "$W/$1/log"), morceau « mdp@91bd » $(grep -cF -e 'mdp@91bd' "$W/$1/log"), morceau « mdp%4091bd » $(grep -cF -e 'mdp%4091bd' "$W/$1/log")"
    echo "   fichiers écrits (hors cmd.sh, gemrc, log) qui portent un morceau : $(grep -rlF -e 'mdp@91bd' -e 'mdp%4091bd' "$W/$1" | grep -v -e '/cmd\.sh$' -e '/gemrc$' -e '/log$' | wc -l)"
  done
  cas g5-x "" "" nokogiri:1.19.4 rake:13.4.2 --platform x86_64-linux-gnu --clear-sources --source "$SRC"
  for f in "$W"/g5-x/vide/*.gem; do
    [ -e "$f" ] || continue; b=$(basename "$f"); o=$F/propshaft/nous/deps/gem/$b
    echo "   $b : sha256 $([ -f "$o" ] && { [ "$(sha256sum "$f" | cut -c1-64)" = "$(sha256sum "$o" | cut -c1-64)" ] && echo "égal à l'oracle" || echo "différent de l'oracle"; } || echo "absent de l'oracle")"
  done
fi
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
