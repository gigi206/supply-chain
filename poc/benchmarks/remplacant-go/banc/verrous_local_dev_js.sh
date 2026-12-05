#!/usr/bin/env bash
# Vrais verrous pour cadrage-local-dev-js.md : un projet avec une dépendance locale de production et une de développement, verrou
# écrit par l'outil lui-même hors réseau (unshare -rn, aucune dépendance de registre), puis closure read (propriétés des entrées).
#   npm 10.9.4 (node 22.22.0) : « file: » en dependencies et devDependencies, npm install --package-lock-only ;
#   pnpm 12.26.0 : « file: » (résolution directory), pnpm install --lockfile-only ;
#   yarn 4.18.0 (corepack, sans réseau) : « portal: » en dependencies, « link: » et « file: » (dossier) en devDependencies ;
#   un espace de travail lié aussi en devDependencies (deux entrées de même coordonnée) : npm et yarn 4.
# yarn 1 n'est pas présent : non couvert.
# Puis la façade (le binaire appelé hermeto) et, si un exécutable est donné, Hermeto 0.64.0 : fetch-deps sous unshare -rn sur npm,
# pnpm et yarn 4 ; composants du bom.json (portée, propriétés).
# Usage : bash verrous_local_dev_js.sh <binaire closure> <dossier de travail neuf> [exécutable hermeto|-]
set -u
B=$1; W=$2; HM=${3:--}
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
PNPM=$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0/pnpm
CP=$HOME/.cache/supply-chain-poc/outils/corepack
pj() { printf '%s\n' "$2" > "$1/package.json"; }
lib() { mkdir -p "$1/$2"; pj "$1/$2" "{\"name\": \"$2\", \"version\": \"1.0.0\"}"; }
lire() {  # $1 dossier, $2 type
  "$B" read "$1" "[{\"type\": \"$2\"}]" | python3 -I -c '
import json, sys
for pk in json.load(sys.stdin):
    if pk.get("kind") == "refusal":
        print("  refus du lecteur :", pk["refusal"])
    for e in pk.get("entries", []):
        print("  %s source %s url %r props %s" % (e["name"], e["source"], e.get("url"), e.get("props")))'
}

d=$W/npm; mkdir -p "$d"; lib "$d" prodlib; lib "$d" devlib
pj "$d" '{"name": "p", "version": "1.0.0", "dependencies": {"prodlib": "file:prodlib"}, "devDependencies": {"devlib": "file:devlib"}}'
(cd "$d" && env -i HOME="$W/maison" PATH="$NODE:/usr/bin:/bin" npm_config_update_notifier=false timeout 120 unshare -rn \
  "$NODE/npm" install --package-lock-only --offline --ignore-scripts --no-audit --no-fund > "$W/npm.log" 2>&1); echo "npm : code $?"
python3 -I -c 'import json,sys; [print(" ", k or "(racine)", {x: v[x] for x in ("dev","optional","devOptional","link","resolved") if x in v}) for k, v in json.load(open(sys.argv[1]))["packages"].items()]' "$d/package-lock.json"
lire "$d" npm

d=$W/npm-ws; mkdir -p "$d/packages"; lib "$d/packages" a; lib "$d/packages" b
pj "$d" '{"name": "p", "version": "1.0.0", "workspaces": ["packages/*"]}'
pj "$d/packages/a" '{"name": "a", "version": "1.0.0", "devDependencies": {"b": "1.0.0"}}'
(cd "$d" && env -i HOME="$W/maison" PATH="$NODE:/usr/bin:/bin" npm_config_update_notifier=false timeout 120 unshare -rn \
  "$NODE/npm" install --package-lock-only --offline --ignore-scripts --no-audit --no-fund > "$W/npm-ws.log" 2>&1); echo "npm espaces de travail (b en devDependencies de a) : code $?"
python3 -I -c 'import json,sys; [print(" ", k or "(racine)", {x: v[x] for x in ("dev","optional","devOptional","link","resolved") if x in v}) for k, v in json.load(open(sys.argv[1]))["packages"].items()]' "$d/package-lock.json"
lire "$d" npm

d=$W/pnpm; mkdir -p "$d"; lib "$d" prodlib; lib "$d" devlib
pj "$d" '{"name": "p", "version": "1.0.0", "dependencies": {"prodlib": "file:prodlib"}, "devDependencies": {"devlib": "file:devlib"}}'
(cd "$d" && env -i HOME="$W/maison" PATH="$NODE:/usr/bin:/bin" timeout 120 unshare -rn "$PNPM" install --lockfile-only --offline \
  --ignore-scripts > "$W/pnpm.log" 2>&1); echo "pnpm : code $? ; $(grep -m1 -i 'err' "$W/pnpm.log" | cut -c1-150)"
[ -f "$d/pnpm-lock.yaml" ] && sed 's/^/  | /' "$d/pnpm-lock.yaml" && lire "$d" pnpm

d=$W/yarn4; mkdir -p "$d"; lib "$d" prodlib; lib "$d" devlib; lib "$d" devfile
pj "$d" '{"name": "p", "version": "1.0.0", "packageManager": "yarn@4.18.0", "dependencies": {"prodlib": "portal:prodlib"}, "devDependencies": {"devlib": "link:devlib", "devfile": "file:devfile"}}'
printf 'nodeLinker: node-modules\nenableGlobalCache: false\nenableTelemetry: false\n' > "$d/.yarnrc.yml"
(cd "$d" && env -i HOME="$W/maison" PATH="$CP/bin:$NODE:/usr/bin:/bin" COREPACK_HOME="$CP" COREPACK_ENABLE_NETWORK=0 timeout 300 unshare -rn \
  yarn install --mode=update-lockfile > "$W/yarn4.log" 2>&1); echo "yarn 4 : code $? ; $(grep -m1 -E 'YN0001|Error' "$W/yarn4.log" | cut -c1-150)"
[ -f "$d/yarn.lock" ] && sed 's/^/  | /' "$d/yarn.lock" && lire "$d" yarn

d=$W/yarn4-ws; mkdir -p "$d/packages"; lib "$d/packages" a; lib "$d/packages" b
pj "$d" '{"name": "p", "version": "1.0.0", "packageManager": "yarn@4.18.0", "workspaces": ["packages/*"]}'
pj "$d/packages/a" '{"name": "a", "version": "1.0.0", "devDependencies": {"b": "workspace:^"}}'
printf 'nodeLinker: node-modules\nenableGlobalCache: false\nenableTelemetry: false\n' > "$d/.yarnrc.yml"
(cd "$d" && env -i HOME="$W/maison" PATH="$CP/bin:$NODE:/usr/bin:/bin" COREPACK_HOME="$CP" COREPACK_ENABLE_NETWORK=0 timeout 300 unshare -rn \
  yarn install --mode=update-lockfile > "$W/yarn4-ws.log" 2>&1); echo "yarn 4 espaces de travail (b en devDependencies de a) : code $? ; $(grep -m1 -E 'YN0001|Error' "$W/yarn4-ws.log" | cut -c1-150)"
[ -f "$d/yarn.lock" ] && lire "$d" yarn

mkdir -p "$W/bin"; ln -s "$B" "$W/bin/hermeto"
for t in npm pnpm yarn4; do
  typ=$t; [ $t = yarn4 ] && typ=yarn; s=$W/$t
  (cd "$s" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
    git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
  for outil in facade hermeto; do
    X=$W/bin/hermeto; [ $outil = hermeto ] && X=$HM; [ "$X" = - ] && continue
    mkdir -p "$W/maison-$t-$outil"
    env -i HOME="$W/maison-$t-$outil" PATH="$CP/bin:$NODE:/usr/bin:/bin" COREPACK_HOME="$CP" COREPACK_ENABLE_NETWORK=0 timeout 300 unshare -rn \
      "$X" fetch-deps "{\"type\": \"$typ\"}" --source "$s" --output "$W/out-$t-$outil" > "$W/$t-$outil.log" 2>&1
    echo "$outil $t : code $? $(grep -m1 -E '^Error|ERROR' "$W/$t-$outil.log" | sed -E 's/^[0-9-]+ [0-9:,]+ //' | cut -c1-140)"
    [ -f "$W/out-$t-$outil/bom.json" ] && python3 -I -c 'import json,sys; b=json.load(open(sys.argv[1])); [print("  ", c.get("name"), "portée", c.get("scope"), sorted((p["name"], p["value"]) for p in c.get("properties",[]))) for c in b.get("components",[])]' "$W/out-$t-$outil/bom.json"
  done
done
