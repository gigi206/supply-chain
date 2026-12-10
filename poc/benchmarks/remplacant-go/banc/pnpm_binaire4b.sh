#!/usr/bin/env bash
# Phase 4b du chapitre pnpm (cadrage-pnpm-binaire.md, prédictions écrites avant ce script), hors ligne, sur le dossier de la
# phase 4 : PB-L2 (URL du mandataire dans l'index de M-juste), PB-E d (frozen_store, fichier altéré à date neuve), PB-K4 à K6
# (clés comparées au verrou : overrides et autoInstallPeers de pnpm-workspace.yaml, pnpm.overrides de package.json), PB-X4
# (execve de PB-RP1 et PB-A3, demandes /pnpm du journal de PB-A3).
# Usage : bash pnpm_binaire4b.sh <dossier de la phase 4>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
[ -d "$W/L-a" ] || { echo "ARRÊT : $W/L-a absent"; exit 1; }
REP=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "début $REP"
NI=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/pnpm-ni/depot
envde() { local d=$1; mkdir -p "$d"/{home,config,cache,data,state,pnpm-home}
  echo "PATH=$W/bin HOME=$d/home XDG_CONFIG_HOME=$d/config XDG_CACHE_HOME=$d/cache XDG_DATA_HOME=$d/data XDG_STATE_HOME=$d/state PNPM_HOME=$d/pnpm-home"; }
lance() {  # toujours sans réseau
  local n=$1 cwd=$2; shift 2; local d=$W/$n
  local e=(env -i $(envde "$d") pnpm_config_fetch_retries=0)
  while [ $# -gt 0 ] && [[ $1 =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do e+=("$1"); shift; done
  (cd "$cwd" && unshare -rn timeout 300 strace -f -o "$d/strace" -e trace=execve "${e[@]}" "$W/bin/pnpm" "$@" > "$d/log" 2>&1)
}
fin() { grep -v '^\s*$' "$W/$1/log" | tail -2 | tr '\n' ' ' | sed "s#$HOME#~#g; s#$W#<W>#g" | cut -c1-260; }
execs() { grep -oE 'execve\("[^"]*".*= ?-?[0-9]+' "$W/$1/strace" | sed -E 's/^execve\("([^"]*)".*= ?(-?[0-9]+)$/\1 (\2)/' | sed "s#$HOME#~#g; s#$W#<W>#g" | sort | uniq -c | tr -s ' ' | tr '\n' ';'; }
TL=PNPM_CONFIG_TRUST_LOCKFILE=true
INST=(install --frozen-lockfile --ignore-scripts --ignore-pnpmfile --pm-on-fail=ignore)

# PB-L2
echo "PB-L2 : « 127.0.0.1:18443 » dans index.db de M-juste : $(grep -a -c -F '127.0.0.1:18443' "$W/M-juste/store/v11/index.db") ; « npm-proxy » : $(grep -a -c -F 'npm-proxy' "$W/M-juste/store/v11/index.db")"

# PB-E d : L-a, frozen_store, fichier altéré avec une date neuve
mkdir -p "$W/E-d"; (cd "$NI" && tar --exclude=./.git -cf - .) | (cd "$W/E-d" && tar -xf -)
pj=$(find "$W/E-a/node_modules/.pnpm" -path '*/node_modules/tinyexec/package.json' | head -1)
h=$(sha512sum "$pj" | cut -d' ' -f1); mf=$W/L-a/v11/files/${h:0:2}/${h:2}
chmod u+w "$(dirname "$mf")" "$mf"; printf '\n' >> "$mf"; touch "$mf"; chmod a-w "$mf" "$(dirname "$mf")"
lance PB-E-d "$W/E-d" pnpm_config_store_dir="$W/L-a" pnpm_config_offline=true $TL pnpm_config_frozen_store=true \
  pnpm_config_manage_package_manager_versions=false install --frozen-lockfile --ignore-scripts; r=$?
pd=$(find "$W/E-d/node_modules/.pnpm" -path '*/node_modules/tinyexec/package.json' 2>/dev/null | head -1)
echo "PB-E d : code $r ; package.json de tinyexec installé : $([ -n "$pd" ] && { [ "$(sha512sum "$pd" | cut -d' ' -f1)" = "$h" ] && echo intact || echo ALTÉRÉ; } || echo absent) ; fin : $(fin PB-E-d)"

# PB-K4 à K6 : verrous écrits par pnpm hors ligne, dépendances locales seulement
projet() {  # $1 dossier : racine -> lib (file:lib), lib -> lib2 (^1.0.0, servie par l'override seulement)
  mkdir -p "$1/lib" "$1/lib2"
  printf '{"name": "lib2", "version": "1.0.0"}\n' > "$1/lib2/package.json"
  printf '{"name": "lib", "version": "1.0.0", "dependencies": {"lib2": "^1.0.0"}}\n' > "$1/lib/package.json"
  printf '{"name": "racine", "version": "1.0.0", "dependencies": {"lib": "file:lib"}}\n' > "$1/package.json"
}
projet "$W/K4-src"; printf 'packages: []\noverrides:\n  lib2: "file:lib2"\n' > "$W/K4-src/pnpm-workspace.yaml"
projet "$W/K5-src"; printf '{"name": "lib", "version": "1.0.0"}\n' > "$W/K5-src/lib/package.json"; printf 'packages: []\nautoInstallPeers: false\n' > "$W/K5-src/pnpm-workspace.yaml"
projet "$W/K6-src"; python3 -I -c 'import json,sys; p=json.load(open(sys.argv[1])); p["pnpm"]={"overrides": {"lib2": "file:lib2"}}; json.dump(p, open(sys.argv[1],"w"), indent=2)' "$W/K6-src/package.json"
for k in K4 K5 K6; do
  lance "PB-$k-verrou" "$W/$k-src" install --lockfile-only --ignore-scripts --pm-on-fail=ignore --store-dir "$W/PB-$k-verrou/store"; r=$?
  echo "PB-$k verrou : code $r ; $(grep -E '^(settings|overrides):' -A3 "$W/$k-src/pnpm-lock.yaml" 2>/dev/null | tr '\n' ' ' | tr -s ' ' | cut -c1-200) ; fin : $(fin "PB-$k-verrou")"
  [ -f "$W/$k-src/pnpm-lock.yaml" ] || continue
  mkdir -p "$W/$k"; (cd "$W/$k-src" && tar --exclude=./node_modules -cf - .) | (cd "$W/$k" && tar -xf -)
  echo "  réduction : $(python3 -I "$BANC/pnpm_reduire.py" "$W/$k-src/pnpm-workspace.yaml" "$W/$k/pnpm-workspace.yaml")"
  lance "PB-$k" "$W/$k" $TL "${INST[@]}" --store-dir "$W/PB-$k/store"; echo "PB-$k (copie réduite) : code $? ; fin : $(fin "PB-$k")"
done

# PB-X4
for n in PB-RP1 PB-A3; do echo "PB-X4 $n : $(grep -oE 'execve\("[^"]*"' "$W/$n/strace" | sed -E 's/execve\("//; s/"$//' | sed "s#$HOME#~#g; s#$W#<W>#g" | sort | uniq -c | tr -s ' ' | tr '\n' ';') ; ENOENT : $(grep -c 'execve(.*ENOENT' "$W/$n/strace")"; done
echo "PB-X4 demandes /pnpm (PB-A3, amont) : $(grep -E ' /repository/npm-proxy/pnpm($|[/ ])' "$W/a3.journal" | awk '{print $1" "$2}' | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
