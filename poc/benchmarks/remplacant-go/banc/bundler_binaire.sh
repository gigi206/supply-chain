#!/usr/bin/env bash
# Mesures du chapitre bundler (cadrage-bundler-binaire.md, section 3), phases 1, 2 et 5 : toutes sous unshare -rn (sans
# réseau), env -i, HOME, GEM_HOME, GEM_PATH, GEM_SPEC_CACHE et XDG_* neufs par lancement, gemrc vide par --config-file.
# Phase 1 : gem seul (BG-1 à BG-3, canaris). Phase 2 : chemins demandés par gem fetch à un mandataire de banc vide (BG-4).
# Phase 5 : bundle3.3 sur un banc minimal (BB-G, verrou BUNDLED WITH 2.5.22 ; BB-V, 4.0.16). Rien n'est installé.
# Usage : bash bundler_binaire.sh <dossier de travail neuf> [<version de BUNDLED WITH>...]
#   avec des versions : phase 5 seule, sur un banc minimal par version (BB-V2).
set -u
W=$1; shift
VERSIONS=${*:-2.5.22 4.0.16}
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/canaris"; C=$W/canaris
PORT=18443; SRC=https://127.0.0.1:$PORT/repository/rubygems-proxy/
bash "$BANC/ac_banc.sh" "$W/tls"
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
canari() { printf "File.write('%s', 'charge')\n" "$C/$1" > "$2"; }  # $1 nom du témoin, $2 fichier Ruby à écrire

# lancer <nom> <strace|-> <dossier courant|vide> <VAR=val>... -- <commande>... : un lancement isolé, sous unshare -rn.
# Avec MANDATAIRE=<journal> dans l'environnement de l'appel, un mandataire de banc vide (mode copie) écoute sur lo.
lancer() {
  local n=$1 s=$2 cwd=$3; shift 3
  local d=$W/$n; mkdir -p "$d/maison" "$d/gemhome" "$d/vide" "$d/xdg"
  [ "$cwd" = vide ] && cwd=$d/vide
  local vars=()
  while [ "$1" != -- ]; do vars+=("$1"); shift; done; shift
  : > "$d/gemrc"
  { printf 'cd %q\n' "$cwd"
    if [ "$s" = strace ]; then printf '%q ' strace -f -qq -e trace=execve,openat -o "$d/strace"; fi
    printf '%q ' env -i "HOME=$d/maison" "GEM_HOME=$d/gemhome" "GEM_PATH=$d/gemhome" "GEM_SPEC_CACHE=$d/speccache" \
      "XDG_CONFIG_HOME=$d/xdg/config" "XDG_CACHE_HOME=$d/xdg/cache" "XDG_DATA_HOME=$d/xdg/data" PATH=/usr/bin:/bin \
      LANG=C.UTF-8 ${vars[@]+"${vars[@]}"} "$@"
    printf '> %q 2>&1\n' "$d/log"; } > "$d/cmd.sh"
  local t0 t1 r
  t0=$(date +%s.%N)
  if [ -n "${MANDATAIRE:-}" ]; then
    mkdir -p "$d/copie-vide"
    unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py $PORT $d/copie-vide $MANDATAIRE $W/tls/srv.pem $W/tls/srv.key copie > /dev/null 2>&1 &
      sleep 1; bash $d/cmd.sh; r=\$?; kill %1; exit \$r"
  else
    unshare -rn bash "$d/cmd.sh"
  fi
  r=$?; t1=$(date +%s.%N)
  echo "== $n : code $r ; durée $(awk -v a="$t0" -v b="$t1" 'BEGIN {printf "%.2f", b - a}') s"
  echo "   commande : $(sed -n 2p "$d/cmd.sh" | sed "s|$W|<W>|g" | cut -c1-400)"
  echo "   sortie (8 dernières lignes) :"; tail -n 8 "$d/log" | sed "s|$W|<W>|g; s|^|     |" | cut -c1-240
  echo "   fichiers .gem écrits : $(find "$d" -name '*.gem' -newer "$d/cmd.sh" 2>/dev/null | sed "s|$W|<W>|g" | tr '\n' ' ')"
  if [ "$s" = strace ]; then
    echo "   execve : $(grep -c 'execve(' "$d/strace") ; programmes : $(grep -o 'execve("[^"]*"' "$d/strace" | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
    echo "   .rb ouverts hors /usr/lib/ruby, /usr/share/rubygems-integration, /usr/lib/x86_64-linux-gnu/ruby : $(grep 'openat(' "$d/strace" \
      | grep -v ENOENT | grep -o '"[^"]*\.rb"' | tr -d '"' | grep -v -e '^/usr/lib/ruby/' -e '^/usr/share/rubygems-integration/' \
      -e '^/usr/lib/x86_64-linux-gnu/ruby/' | sort -u | sed "s|$W|<W>|g" | tr '\n' ' ')"
    echo "   fichiers ouverts sous <W>/$n (hors strace et log) : $(grep 'openat(' "$d/strace" | grep -v ENOENT | grep -o "\"$d/[^\"]*\"" | tr -d '"' \
      | sort -u | sed "s|$W|<W>|g" | tr '\n' ' ' | cut -c1-600)"
  fi
  echo "   canaris écrits : $(ls "$C" | tr '\n' ' ')"
}

if [ $# -eq 0 ]; then
echo "-- Phase 1 : gem seul, sans mandataire"
echo "/etc/gemrc : $(ls /etc/gemrc 2>&1 | sed 's/.*: //')"
lancer bg1-version - vide -- gem --version
lancer bg1-env - vide -- gem env --config-file "$W/bg1-env/gemrc"
for p in $(sed -n '/GEM PATHS:/,/GEM CONFIGURATION:/p' "$W/bg1-env/log" | grep -o '/[^ ]*'); do
  echo "   plugins/ de $p : $(ls "$p/plugins" 2>&1 | tr '\n' ' ' | sed 's/.*: //')"
done
# BG-2 / BG-3 : canaris dans le dossier courant (racine et lib/), puis gem fetch sans réseau, sous strace
mkdir -p "$W/bg2-base/vide/lib"
canari cwd-racine "$W/bg2-base/vide/rubygems_plugin.rb"; canari cwd-lib "$W/bg2-base/vide/lib/rubygems_plugin.rb"
lancer bg2-base strace vide -- gem fetch rake -v 13.4.2 --platform ruby --clear-sources --source https://rubygems.org/ \
  --config-file "$W/bg2-base/gemrc"
# canari dans $GEM_HOME/plugins
mkdir -p "$W/bg2-plugin/gemhome/plugins"; canari gemhome-plugins "$W/bg2-plugin/gemhome/plugins/canari_plugin.rb"
lancer bg2-plugin strace vide -- gem fetch rake -v 13.4.2 --platform ruby --clear-sources --source https://rubygems.org/ \
  --config-file "$W/bg2-plugin/gemrc"
# RUBYOPT et RUBYGEMS_GEMDEPS laissés dans l'environnement
canari rubyopt "$W/canari-rubyopt.rb"
lancer bg2-rubyopt - vide "RUBYOPT=-r$W/canari-rubyopt.rb" -- gem fetch rake -v 13.4.2 --platform ruby --clear-sources \
  --source https://rubygems.org/ --config-file "$W/bg2-rubyopt/gemrc"
canari gemdeps "$W/Gemfile-gemdeps"; printf 'source "https://rubygems.org"\n' >> "$W/Gemfile-gemdeps"
lancer bg2-gemdeps - vide "RUBYGEMS_GEMDEPS=$W/Gemfile-gemdeps" -- gem fetch rake -v 13.4.2 --platform ruby --clear-sources \
  --source https://rubygems.org/ --config-file "$W/bg2-gemdeps/gemrc"

echo "-- Phase 2 : chemins demandés à un mandataire de banc vide (404 partout)"
for x in "rake 13.4.2 ruby" "nokogiri 1.19.4 x86_64-linux-gnu"; do
  set -- $x
  n=bg4-$1; mkdir -p "$W/$n"
  MANDATAIRE=$W/$n/journal lancer "$n" strace vide "SSL_CERT_FILE=$W/tls/ac.pem" -- gem fetch "$1" -v "$2" --platform "$3" \
    --clear-sources --source "$SRC" --config-file "$W/$n/gemrc"
  echo "   journal du mandataire ($(wc -l < "$W/$n/journal") demandes) :"; sed 's/^/     /' "$W/$n/journal" | cut -c1-200
done

fi
echo "-- Phase 5 : bundle3.3 sur un banc minimal (Gemfile à canari)"
for v in $VERSIONS; do
  n=bb-$v; mkdir -p "$W/$n/src"
  canari "bundle-$v" "$W/$n/src/Gemfile"
  printf 'source "https://rubygems.org"\ngem "rake", "13.4.2"\n' >> "$W/$n/src/Gemfile"
  printf 'GEM\n  remote: https://rubygems.org/\n  specs:\n    rake (13.4.2)\n\nPLATFORMS\n  ruby\n\nDEPENDENCIES\n  rake (= 13.4.2)\n\nBUNDLED WITH\n   %s\n' "$v" \
    > "$W/$n/src/Gemfile.lock"
  lancer "$n" strace "$W/$n/src" -- /usr/bin/bundle3.3 cache --no-install --all-platforms
done
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
