#!/usr/bin/env bash
# Banc du chapitre yarn 1 par le vrai yarn (cadrage-yarn1-binaire.md ; prédictions du rejeu 39 écrites avant), sur le binaire :
#   YC1 : closure fetch de yarn_classic_e2e (vrai réseau, complément de l'URL camelcase) : forme actuelle, 0 refus ;
#   YC2 : façade (le binaire appelé hermeto), generate-env, inject-files, puis construction comme le Containerfile (sans réseau) ;
#   YC3 : sortie sous un package.json à workspaces : refus de l'ancêtre ;
#   YC4 : COREPACK_HOME sans yarn 1.22.22 : refus par la sonde ;
#   YC5 à YC8 : témoins du contrôle après yarn, par CLOSURE_COREPACK vers une enveloppe qui lance le vrai corepack puis change le
#               miroir ou la copie (archive du registre changée, fichier en trop, archive git changée, yarn.lock changé).
# Usage : bash yarn1_closure.sh <exécutable closure> <le même, appelé hermeto> <dossier de travail neuf>
set -u
B=$1; H=$2; W=$3
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"; touch "$W/debut"
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/yarn_classic/scenarios/yarn_classic_e2e/in
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CJS=$(dirname "$NODE")/lib/node_modules/corepack/dist/corepack.js
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; closure $(sha256sum "$B" | cut -c1-16)"
CU=https://github.com/sindresorhus/camelcase/archive/2f1e273fc50281098d99627fef0853aa431139b5.tar.gz
mkdir -p "$W/dl"; curl -sSfL -o "$W/dl/a.tgz" "$CU"
echo "{\"$CU\": {\"sha256\": \"$(sha256sum < "$W/dl/a.tgz" | cut -c1-64)\"}}" > "$W/complement.json"
cf() {  # $1 nom, $2 sortie, $3… variables en plus : closure fetch de yarn_classic_e2e
  local n=$1 o=$2; shift 2; local s=$W/$n-src; cp -rL "$S" "$s"; mkdir -p "$W/$n-maison"
  env -i "HOME=$W/$n-maison" "PATH=$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" "$@" timeout 900 "$B" fetch "$s" "$o" '[{"type": "yarn"}]' \
    --supplement "$W/complement.json" > "$W/$n.log" 2>&1
}
resume() {  # $1 nom, $2 sortie, $3 code
  echo "$1 : code $3 ; $(grep -m1 -oE '^[0-9]+ files, .*' "$W/$1.log") ; deps : $(find "$2/deps" -type f 2>/dev/null | sed "s#$2/deps/##" | cut -d/ -f1 | sort | uniq -c | tr -s ' ' | tr '\n' ';') ; refus : $(grep -m1 -oE 'refused: yarn 1: .*' "$W/$1.log" | sed "s#^refused: ##; s#$W#<W>#g; s#$HOME#~#g" | cut -c1-230)"
}

cf yc1 "$W/yc1.out"; resume yc1 "$W/yc1.out" $?
echo "   ligne de yarn : $(grep -m1 -oE 'yarn 1: [^"]*by corepack[^"]*' "$W/yc1.log")"

# YC2 : façade, puis construction comme le Containerfile de yarn_classic_e2e
s=$W/yc2-src; cp -rL "$S" "$s"; cp "$W/complement.json" "$s/closure-supplement.json"
env -i "HOME=$W/yc2-maison" "PATH=$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" timeout 900 "$H" fetch-deps '{"type": "yarn"}' --source "$s" --output "$W/yc2.out" > "$W/yc2.log" 2>&1; r=$?
echo "YC2 fetch-deps : code $r ; deps : $(find "$W/yc2.out/deps" -type f 2>/dev/null | sed "s#$W/yc2.out/deps/##" | cut -d/ -f1 | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
"$H" generate-env "$W/yc2.out" --for-output-dir "$W/yc2.out" -o "$W/yc2.env" > /dev/null 2>&1; r1=$?
"$H" inject-files "$W/yc2.out" --for-output-dir "$W/yc2.out" > /dev/null 2>&1; r2=$?
mkdir -p "$W/yc2b.maison"
(cd "$s" && unshare -rn env -i "HOME=$W/yc2b.maison" "YARN_CACHE_FOLDER=$W/yc2b.cache" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 \
  COREPACK_ENABLE_PROJECT_SPEC=0 COREPACK_ENV_FILE=0 "PATH=$NODE:/usr/bin:/bin" \
  bash -c ". '$W/yc2.env'; exec '$NODE/node' '$CJS' yarn@1.22.22 install" < /dev/null > "$W/yc2b.log" 2>&1); r3=$?
echo "YC2 generate-env code $r1, inject-files code $r2, construction code $r3 ; node_modules $(ls "$s/node_modules" 2>/dev/null | wc -l) ; $(grep -m1 -oE '^error .*' "$W/yc2b.log" | cut -c1-120)"

# YC3 : sortie sous un package.json à workspaces
mkdir -p "$W/piege"; printf '{"private": true, "workspaces": ["autre/*"]}\n' > "$W/piege/package.json"
cf yc3 "$W/piege/out"; resume yc3 "$W/piege/out" $?

# YC4 : COREPACK_HOME sans yarn 1.22.22
mkdir -p "$W/corepack-vide"
cf yc4 "$W/yc4.out" "COREPACK_HOME=$W/corepack-vide"; resume yc4 "$W/yc4.out" $?

# YC5 à YC8 : enveloppes de corepack.js (le vrai corepack, puis un changement après « install »)
enveloppe() {  # $1 fichier, $2 code JavaScript lancé après install (m : miroir, d : dossier courant)
  cat > "$1" <<EOF
const fs = require('fs'), path = require('path'), { spawnSync } = require('child_process');
const r = spawnSync(process.execPath, ['$CJS', ...process.argv.slice(2)], { stdio: 'inherit', env: process.env });
if (process.argv.includes('install')) { const m = process.env.YARN_YARN_OFFLINE_MIRROR, d = process.cwd(); $2 }
process.exit(r.status === null ? 1 : r.status);
EOF
}
enveloppe "$W/yc5.js" "const f = fs.readdirSync(m).find(n => n.startsWith('ansi-align-')); fs.appendFileSync(path.join(m, f), 'x');"
enveloppe "$W/yc6.js" "fs.writeFileSync(path.join(m, 'intrus-1.0.0.tgz'), 'x');"
enveloppe "$W/yc7.js" "const f = fs.readdirSync(m).find(n => n.startsWith('fecha.git-')); fs.appendFileSync(path.join(m, f), 'x');"
enveloppe "$W/yc8.js" "fs.appendFileSync(path.join(d, 'yarn.lock'), '\\n');"
for c in yc5 yc6 yc7 yc8; do
  cf $c "$W/$c.out" "CLOSURE_COREPACK=$W/$c.js"; resume $c "$W/$c.out" $?
done
echo "/tmp/.yarn* plus récents que le début : $(find /tmp -maxdepth 1 -name '.yarn*' -newer "$W/debut" | wc -l) ; .tmp-yarn1 restants : $(find "$W" -name .tmp-yarn1 | wc -l)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
