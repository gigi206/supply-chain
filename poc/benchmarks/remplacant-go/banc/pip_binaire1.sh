#!/usr/bin/env bash
# Phase 1 du chapitre pip (cadrage-pip-binaire.md, section 3, prédictions PI-1 à PI-10c commitées avant ce script) : ce que le
# vrai pip download exécute et écrit, sans réseau (unshare -rn), sur des paquets canaris (pip_canaris.py).
# Usage : bash pip_binaire1.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
MISE=$HOME/.local/share/mise/installs/python/3.13.12
PY=$MISE/bin/python3.13
PYD=/usr/bin/python3
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; $("$PY" -I -B -m pip --version | cut -d' ' -f1-2) sous $("$PY" -I -B --version) ; $("$PYD" -I -B -m pip --version | cut -d' ' -f1-2) sous $("$PYD" -I -B --version)"
python3 -I -B "$BANC/pip_canaris.py" "$W/index" "$W/verrous" "$W/canaris"

# cas ID PYTHON ISOLE(0/1) DEVNULL(0/1) VERROU "VARIABLES EN PLUS" [arguments en plus…]
cas() {
  local id=$1 py=$2 iso=$3 dn=$4 ver=$5 sup=$6; shift 6
  local d=$W/$id
  mkdir -p "$d/maison" "$d/tmp" "$d/out"
  [ -f "$W/pipconf-$id" ] && { mkdir -p "$d/maison/.config/pip"; cp "$W/pipconf-$id" "$d/maison/.config/pip/pip.conf"; }
  rm -f "$W/canaris"/*
  local envs=("HOME=$d/maison" "TMPDIR=$d/tmp" "PATH=$(dirname "$py"):/usr/bin:/bin")
  [ "$dn" = 1 ] && envs+=("PIP_CONFIG_FILE=/dev/null")
  # shellcheck disable=SC2206
  [ -n "$sup" ] && envs+=($sup)
  local opt=()
  [ "$iso" = 1 ] && opt+=(--isolated)
  touch "$d/repere"; sleep 1
  unshare -rn strace -f -qq -e trace=execve -o "$d/strace" env -i "${envs[@]}" "$py" -I -B -m pip "${opt[@]}" download --no-deps \
    --require-hashes --no-index --find-links "$W/index" --no-cache-dir -d "$d/out" -r "$W/verrous/$ver" "$@" > "$d/log" 2>&1
  local r=$?
  local progs
  progs=$(awk '/execve\("/ { match($0, /execve\("[^"]*"/); p = substr($0, RSTART + 8, RLENGTH - 9); if ($0 ~ /unfinished/) pend[$1] = p; else if ($0 ~ / = 0$/) ok[p]++ }
               /execve resumed>/ { if ($0 ~ / = 0$/ && ($1 in pend)) ok[pend[$1]]++ }
               END { for (p in ok) printf "%s×%d ", p, ok[p] }' "$d/strace" | tr ' ' '\n' | sed "s#$MISE#<mise>#; s#$HOME#~#g" | sort | tr '\n' ' ')
  local cn; cn=$(ls "$W/canaris" | sed 's/-[0-9]*$//' | sort | uniq -c | awk '{printf "%s×%s ", $2, $1}')
  local nm nh
  nm=$(find "$d/maison" -newer "$d/repere" -type f ! -path "$d/maison/.config/pip/pip.conf" | wc -l)
  nh=$(find "$MISE" -newer "$d/repere" | wc -l)
  echo "$id : code $r ; sortie : $(ls "$d/out" | tr '\n' ' '); canaris : ${cn:-aucun} ; execve réussis : $progs; HOME écrits : $nm ; dossier de Python de mise écrits : $nh"
  grep -m1 -E 'ERROR|error:' "$d/log" | sed "s#$HOME#~#g" | cut -c1-200 | sed 's/^/    /'
}

cas PI-1 "$PY" 1 1 backend.txt ""
cas PI-2 "$PY" 1 1 backend.txt "" --no-build-isolation
cas PI-3 "$PY" 1 1 setup.txt ""
cas PI-4 "$PY" 1 1 roue.txt "" --only-binary=:all:
cas PI-4b "$PY" 1 1 backend.txt "" --only-binary=:all:
cas PI-5 "$PY" 1 1 plat.txt ""
cas PI-6 "$PY" 1 1 plat.txt "" --only-binary=:all: --platform manylinux_2_17_aarch64 --python-version 3.13 --implementation cp --abi cp313
printf '[global]\nrequire-virtualenv = true\n' > "$W/pipconf-PI-7a"
cp "$W/pipconf-PI-7a" "$W/pipconf-PI-7b"; cp "$W/pipconf-PI-7a" "$W/pipconf-PI-7c"; cp "$W/pipconf-PI-7a" "$W/pipconf-PI-7f"
cas PI-7a "$PY" 0 0 roue.txt "" --only-binary=:all:
cas PI-7b "$PY" 1 0 roue.txt "" --only-binary=:all:
cas PI-7c "$PY" 0 1 roue.txt "" --only-binary=:all:
cas PI-7d "$PY" 0 0 roue.txt "PIP_REQUIRE_VIRTUALENV=1" --only-binary=:all:
cas PI-7e "$PY" 1 0 roue.txt "PIP_REQUIRE_VIRTUALENV=1" --only-binary=:all:
cas PI-7f "$PY" 1 1 roue.txt "PIP_REQUIRE_VIRTUALENV=1" --only-binary=:all:
cas PI-9-4 "$PYD" 1 1 roue.txt "" --only-binary=:all:
cas PI-9-5 "$PYD" 1 1 plat.txt ""
cas PI-10a "$PY" 1 1 abi3.txt "" --only-binary=:all: --python-version 3.9 --implementation cp --abi abi3 --platform manylinux2014_x86_64
cas PI-10b "$PY" 1 1 abi3.txt "" --only-binary=:all: --python-version 3.11 --implementation cp --abi abi3 --platform manylinux2014_x86_64
cas PI-10c "$PY" 1 1 direct.txt "" --only-binary=:all: --python-version 3.11 --implementation cp --abi abi3 --platform manylinux2014_x86_64
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
