#!/usr/bin/env bash
# Y18, répétition générale de la conception yarn 1 (cadrage-yarn1-binaire.md, conception et additif du 2026-12-11T18:16:44Z ;
# prédiction écrite avant ce banc), à la main, sans closure : copie à la place relative des sources (package.json sans scripts,
# yarn.lock, package.json des espaces de travail et des dossiers locaux, archives file:), miroir créé d'avance avec l'archive git
# de fecha posée par « git archive » sous le nom que lit yarn, un seul lancement par node et corepack.js, environnement entier de
# la section 5 (PATH réduit au dossier de node). Vrai réseau pour yarn. Témoin Y18t : archive git sous un mauvais nom.
# Usage : bash yarn1_repetition.sh <dossier de travail neuf>
set -u
W=$1
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"; touch "$W/debut"
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/yarn_classic/scenarios/yarn_classic_e2e/in
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CJS=$(dirname "$NODE")/lib/node_modules/corepack/dist/corepack.js
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; corepack.js $( [ -f "$CJS" ] && echo présent || echo ABSENT)"
# clone de fecha par le vrai git, crochets coupés, au commit du verrou
F=$(grep -oE 'https://github.com/taylorhakes/fecha.git#[0-9a-f]{40}' "$S/yarn.lock" | head -1); FU=${F%%#*}; FC=${F##*#}
env -i PATH=/usr/bin:/bin "HOME=$W" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -c core.hooksPath=/dev/null clone -q --bare "$FU" "$W/fecha.git"
env -i PATH=/usr/bin:/bin "HOME=$W" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -c core.hooksPath=/dev/null --git-dir "$W/fecha.git" archive --format=tar "$FC" > "$W/fecha.tar"
echo "archive git de fecha : $(wc -c < "$W/fecha.tar") octets, sha256 $(sha256sum < "$W/fecha.tar" | cut -c1-16)"
prepare() {  # $1 dossier .tmp-yarn1, $2 nom de l'archive git dans le miroir
  local T=$1 R=$1/src; mkdir -p "$R" "$T/miroir" "$T/cache" "$T/maison" "$T/sonde"
  local f; for f in package.json packages/foo/package.json external-packages/is-number/package.json; do
    mkdir -p "$(dirname "$R/$f")"; python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); d.pop("scripts", None); json.dump(d, open(sys.argv[2], "w"), indent=2)' "$S/$f" "$R/$f"
  done
  cp "$S/yarn.lock" "$R/yarn.lock"; cp "$S/external-packages/boxen-5.1.2.tgz" "$S/external-packages/is-buffer-1.1.6.tgz" "$R/external-packages/"
  cp "$W/fecha.tar" "$T/miroir/$2"
}
lance() {  # $1 dossier .tmp-yarn1, $2 dossier courant, $3 journal, $4… arguments de yarn
  local T=$1 d=$2 j=$3; shift 3
  (cd "$d" && env -i "PATH=$NODE" "HOME=$T/maison" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 COREPACK_ENABLE_PROJECT_SPEC=0 \
    COREPACK_ENABLE_DOWNLOAD_PROMPT=0 COREPACK_ENV_FILE=0 YARN_IGNORE_PATH=true YARN_IGNORE_SCRIPTS=true "YARN_CACHE_FOLDER=$T/cache" \
    "YARN_YARN_OFFLINE_MIRROR=$T/miroir" YARN_YARN_OFFLINE_MIRROR_PRUNING=false YARN_NETWORK_TIMEOUT=600000 NODE_USE_SYSTEM_CA=1 \
    /usr/bin/strace -f -qq -s 200 -e trace=execve -o "$j.strace" "$NODE/node" "$CJS" yarn@1.22.22 "$@" < /dev/null > "$j.log" 2>&1)
}
for c in y18 y18t; do
  T=$W/$c/.tmp-yarn1; n="fecha.git-$FC"; [ $c = y18t ] && n="fecha.git-mauvais-nom"
  prepare "$T" "$n"; a=$(sha256sum < "$T/src/yarn.lock")
  lance "$T" "$T/sonde" "$W/$c-sonde" --version; rs=$?
  lance "$T" "$T/src" "$W/$c" install --disable-pnp --ignore-engines --no-default-rc --non-interactive --frozen-lockfile --ignore-scripts --cache-folder "$T/cache"; r=$?
  echo "${c^^} : sonde code $rs ($(tail -1 "$W/$c-sonde.log")) ; install code $r ; fichiers du miroir $(find "$T/miroir" -type f | wc -l) ; archive git $(cmp -s "$W/fecha.tar" "$T/miroir/$n" && echo inchangée || echo CHANGÉE) ; yarn.lock $([ "$a" = "$(sha256sum < "$T/src/yarn.lock")" ] && echo inchangé || echo CHANGÉ)"
  echo "   exécutions : $(grep -o 'execve("[^"]*"' "$W/$c.strace" | sed 's/execve("//; s/"$//' | xargs -r -n1 basename | sort | uniq -c | tr -s ' ' | tr '\n' ';') ; $(grep -m1 -oE '^error .*' "$W/$c.log" | cut -c1-160)"
done
echo "/tmp/.yarn* plus récents que le début : $(find /tmp -maxdepth 1 -name '.yarn*' -newer "$W/debut" | wc -l)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
