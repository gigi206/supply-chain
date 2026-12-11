#!/usr/bin/env bash
# Mesures Y16, Y9b et Y17 du chapitre yarn 1 (verdicts-yarn1-binaire.md, prédictions du 2026-12-11T17:39:23Z, écrites avant ce
# banc), yarn 1.22.22 de corepack lancé comme dans yarn1_suite.sh :
#   Y16 : miroir créé d'avance et pré-rempli par « git archive » du commit, pour une dépendance git qui porte prepare et une
#         dépendance de registre : yarn prend-il l'archive sans git ni installation imbriquée (unshare -rn) ? Témoin Y16t : miroir vide ;
#   Y9b : yarn_classic_e2e en un seul lancement, dossier du miroir créé d'avance (vrai réseau), face au miroir de Y6 ;
#   Y17 : façade actuelle (closure appelé hermeto) sur yarn_classic_e2e (vrai réseau), generate-env, inject-files, puis
#         construction comme le Containerfile du scénario (yarn install, sans réseau).
# Usage : bash yarn1_formes.sh <exécutable closure> <miroir de Y6> <dossier de travail neuf>
set -u
X=$1; M=$2; W=$3
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"; touch "$W/debut"
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/yarn_classic/scenarios
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
YARN="corepack yarn@1.22.22"
BASE="install --disable-pnp --ignore-engines --no-default-rc --non-interactive --frozen-lockfile --ignore-scripts"
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; closure $(sha256sum "$X" | cut -c1-16)"
# y <dossier> <journal> <réseau|coupé> <variables en plus…> -- <arguments de yarn…>
y() {
  local d=$1 j=$2 net=$3; shift 3; local v=()
  while [ "$1" != -- ]; do v+=("$1"); shift; done; shift
  mkdir -p "$j.maison"; local pre=(); [ "$net" = coupé ] && pre=(unshare -rn)
  (cd "$d" && "${pre[@]}" env -i "PATH=$NODE:/usr/bin:/bin" "HOME=$j.maison" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 \
    COREPACK_ENABLE_PROJECT_SPEC=0 COREPACK_ENABLE_DOWNLOAD_PROMPT=0 COREPACK_ENV_FILE=0 YARN_IGNORE_PATH=true YARN_IGNORE_SCRIPTS=true \
    "YARN_CACHE_FOLDER=$j.cache" YARN_NETWORK_TIMEOUT=10000 NODE_USE_SYSTEM_CA=1 "${v[@]}" \
    timeout 600 strace -f -qq -s 300 -e trace=connect,sendto,sendmmsg,execve -o "$j.strace" $YARN "$@" < /dev/null > "$j.log" 2>&1)
}
execs() { grep -o 'execve("[^"]*"' "$1.strace" | sed 's/execve("//; s/"$//' | grep -v -E '/(node|corepack)$' | xargs -r -n1 basename | sort | uniq -c | tr -s ' ' | tr '\n' ';'; }
erreur() { grep -m1 -oE '^error .*' "$1.log" | cut -c1-140; }

# --- Y16 ---
R=$W/depot-prep; mkdir -p "$R"
cat > "$R/package.json" <<'EOF'
{"name": "dep-git", "version": "1.0.0", "main": "index.js", "dependencies": {"left-pad": "1.3.0"},
 "scripts": {"prepare": "node -e \"require('fs').writeFileSync(process.env.CANARI_DIR + '/prepare', 'x')\""}}
EOF
echo "module.exports = 1;" > "$R/index.js"
git -C "$R" -c init.defaultBranch=main init -q && git -C "$R" add -A && \
  git -C "$R" -c user.name=banc -c user.email=banc@invalid -c core.hooksPath=/dev/null commit -q -m depot
C=$(git -C "$R" rev-parse HEAD); U="git+file://$R#$C"
for c in y16 y16t; do
  d=$W/$c; mkdir -p "$d" "$d.canaris" "$d.miroir"
  printf '{"name": "p", "version": "1.0.0", "private": true, "dependencies": {"dep-git": "%s"}}\n' "$U" > "$d/package.json"
  printf '# yarn lockfile v1\n\n\n"dep-git@%s":\n  version "1.0.0"\n  resolved "%s"\n' "$U" "$U" > "$d/yarn.lock"
done
git -C "$R" -c core.hooksPath=/dev/null archive --format=tar "$C" > "$W/y16.miroir/depot-prep-$C"
for c in y16 y16t; do
  d=$W/$c
  y "$d" "$d" coupé "CANARI_DIR=$d.canaris" "YARN_YARN_OFFLINE_MIRROR=$d.miroir" YARN_YARN_OFFLINE_MIRROR_PRUNING=false -- $BASE; r=$?
  echo "${c^^} : code $r ; canaris [$(ls "$d.canaris" | tr '\n' ' ')] ; miroir $(ls "$d.miroir" | tr '\n' ' ') ; node_modules/dep-git $(ls "$d/node_modules/dep-git" 2>/dev/null | tr '\n' ' ') ; exécutions : $(execs "$d") ; $(erreur "$d")"
done

# --- Y9b : un seul lancement, miroir créé d'avance ---
d=$W/y9b; cp -rL "$S/yarn_classic_e2e/in" "$d"; mkdir -p "$d.miroir"
y "$d" "$d" réseau "YARN_YARN_OFFLINE_MIRROR=$d.miroir" YARN_YARN_OFFLINE_MIRROR_PRUNING=false -- $BASE; r=$?
echo "Y9b : code $r ; fichiers du miroir $(find "$d.miroir" -type f | wc -l) ; face au miroir de Y6 : $(diff -r -q "$M" "$d.miroir" > /dev/null 2>&1 && echo égal || echo DIFFÉRENT) ; $(erreur "$d")"

# --- Y17 : façade actuelle, puis construction comme le Containerfile ---
mkdir -p "$W/h"; ln -s "$X" "$W/h/hermeto"
d=$W/y17; cp -rL "$S/yarn_classic_e2e/in" "$d"
CU=https://github.com/sindresorhus/camelcase/archive/2f1e273fc50281098d99627fef0853aa431139b5.tar.gz
mkdir -p "$W/dl"; curl -sSfL -o "$W/dl/a.tgz" "$CU" && echo "{\"$CU\": {\"sha256\": \"$(sha256sum < "$W/dl/a.tgz" | cut -c1-64)\"}}" > "$d/closure-supplement.json"
mkdir -p "$W/y17.maison"
env -i "HOME=$W/y17.maison" PATH=/usr/bin:/bin timeout 900 "$W/h/hermeto" fetch-deps '{"type": "yarn"}' --source "$d" --output "$d.out" > "$W/y17-fetch.log" 2>&1; r=$?
echo "Y17 fetch-deps : code $r ; deps/ : $(ls "$d.out/deps" 2>/dev/null | tr '\n' ' ') ; archives $(find "$d.out/deps" -type f 2>/dev/null | wc -l) ; $(grep -m1 -E '^Error' "$W/y17-fetch.log" | cut -c1-140)"
"$W/h/hermeto" generate-env "$d.out" --for-output-dir "$d.out" -o "$W/y17.env" > "$W/y17-env.log" 2>&1; r=$?
echo "Y17 generate-env : code $r ; variables : $(grep -oE '^export [A-Za-z_]+' "$W/y17.env" | sed 's/export //' | tr '\n' ' ')"
"$W/h/hermeto" inject-files "$d.out" --for-output-dir "$d.out" > "$W/y17-inject.log" 2>&1; r=$?
echo "Y17 inject-files : code $r ; yarn.lock réécrit : $(cmp -s "$S/yarn_classic_e2e/in/yarn.lock" "$d/yarn.lock" && echo non || echo oui)"
mkdir -p "$W/y17b.maison"
(cd "$d" && unshare -rn env -i "HOME=$W/y17b.maison" "YARN_CACHE_FOLDER=$W/y17b.cache" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 \
  COREPACK_ENABLE_PROJECT_SPEC=0 COREPACK_ENV_FILE=0 "PATH=$NODE:/usr/bin:/bin" \
  bash -c ". '$W/y17.env'; exec strace -f -qq -s 300 -e trace=connect,sendto,sendmmsg,execve -o '$W/y17b.strace' $YARN install" < /dev/null > "$W/y17b.log" 2>&1); r=$?
echo "Y17 construction (yarn install, sans réseau) : code $r ; node_modules $(ls "$d/node_modules" 2>/dev/null | wc -l) ; exécutions : $(execs "$W/y17b") ; $(erreur "$W/y17b")"
echo "/tmp/.yarn* plus récents que le début : $(find /tmp -maxdepth 1 -name '.yarn*' -newer "$W/debut" | wc -l)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
