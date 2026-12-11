#!/usr/bin/env bash
# Mesures Y0 à Y12 du chapitre yarn 1 (cadrage-yarn1-binaire.md, prédictions écrites avant ce banc) : yarn 1.22.22 de corepack
# (tâche outils:yarn1, COREPACK_HOME=$POC_OUTILS/corepack), lancé comme closure le lancerait (copie jetable, environnement vidé,
# HOME neuf, corepack sans réseau), sur les scénarios yarn_classic de Hermeto 0.64.0. Chaque blocage a son témoin sans blocage.
# Y6, Y7, Y9 et Y12 joignent le vrai réseau ; les autres tournent sous unshare -rn.
# Usage : bash yarn1_binaire.sh <exécutable closure> <dossier de travail neuf>
set -u
X=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"; touch "$W/debut"
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/yarn_classic/scenarios
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
YARN="corepack yarn@1.22.22"
INSTALL="install --disable-pnp --ignore-engines --no-default-rc --non-interactive --frozen-lockfile --ignore-scripts"
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; closure $(sha256sum "$X" | cut -c1-16)"
# copie <scénario> <nom> : copie neuve du scénario
copie() { cp -rL "$S/$1/in" "$W/$2"; }  # -L : les archives locales de certains scénarios sont des liens relatifs
# y <dossier> <réseau|coupé> <journal> <variables en plus…> -- <arguments de yarn…> : yarn 1 dans l'environnement vidé
y() {
  local d=$1 net=$2 j=$3; shift 3; local v=()
  while [ "$1" != -- ]; do v+=("$1"); shift; done; shift
  mkdir -p "$j.maison"
  local pre=(); [ "$net" = coupé ] && pre=(unshare -rn)
  (cd "$d" && "${pre[@]}" env -i "PATH=$NODE:/usr/bin:/bin" "HOME=$j.maison" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 \
    COREPACK_ENABLE_PROJECT_SPEC=0 COREPACK_ENABLE_DOWNLOAD_PROMPT=0 YARN_NETWORK_TIMEOUT=600000 NODE_USE_SYSTEM_CA=1 "${v[@]}" \
    timeout 900 strace -f -qq -s 300 -e trace=connect,sendto,sendmmsg,execve -o "$j.strace" $YARN "$@" < /dev/null > "$j.log" 2>&1)
}
bloque=(YARN_IGNORE_PATH=true YARN_IGNORE_SCRIPTS=true)
execs() { echo "exécutions $(grep -c 'execve(' "$1.strace") : $(grep -o 'execve("[^"]*"' "$1.strace" | sed 's/execve("//; s/"$//' | sort | uniq -c | tr -s ' ' | tr '\n' ';')"; }

# Y0 : version, fichiers écrits hors du HOME neuf
mkdir -p "$W/y0"; touch "$W/y0.repere"
y "$W/y0" coupé "$W/y0" "${bloque[@]}" -- --version; r=$?
echo "Y0 : code $r ; version $(tail -1 "$W/y0.log") ; fichiers hors du HOME neuf : $(find "$W" -newer "$W/y0.repere" -type f ! -path "$W/y0.maison/*" ! -name 'y0.log' ! -name 'y0.strace' | wc -l)"

# Y1 : yarn-path vers un script canari ; témoin T1 sans --no-default-rc ni YARN_IGNORE_PATH
for c in y1 t1; do
  copie yarn_classic_yarn_path_ignored $c
  printf "require('fs').writeFileSync('%s', 'yarnpath'); process.exit(0);\n" "$W/$c.canari" > "$W/$c/yarn-3.6.1.cjs"
done
y "$W/y1" coupé "$W/y1" "${bloque[@]}" -- $INSTALL --cache-folder "$W/y1.cache"; r=$?
echo "Y1 : code $r ; canari yarn-path $([ -e "$W/y1.canari" ] && echo ÉCRIT || echo absent) ; $(grep -m1 -oE 'yarn install v[0-9.]+' "$W/y1.log")"
y "$W/t1" coupé "$W/t1" -- install --non-interactive --cache-folder "$W/t1.cache"; r=$?
echo "T1 : code $r ; canari yarn-path $([ -e "$W/t1.canari" ] && echo écrit || echo ABSENT)"

# Y2 : scripts du cycle de vie (chacun « exit 1 ») ; témoin T2 sans --ignore-scripts ni YARN_IGNORE_SCRIPTS
copie yarn_classic_lifecycle_scripts y2; copie yarn_classic_lifecycle_scripts t2
y "$W/y2" coupé "$W/y2" "${bloque[@]}" -- $INSTALL --cache-folder "$W/y2.cache"; r=$?
echo "Y2 : code $r ; $(execs "$W/y2")"
y "$W/t2" coupé "$W/t2" YARN_IGNORE_PATH=true -- install --disable-pnp --ignore-engines --no-default-rc --non-interactive --frozen-lockfile --cache-folder "$W/t2.cache"; r=$?
echo "T2 : code $r ; $(grep -m1 -oE 'error Command failed.*|error .*' "$W/t2.log" | cut -c1-120) ; $(execs "$W/t2")"

# Y3 : .yarnrc et .npmrc canaris dans le projet, un parent et le HOME ; témoin T3 sans --no-default-rc
for c in y3 t3; do
  mkdir -p "$W/$c-parent"; copie yarn_classic_corepack_ignored "$c-parent/p"
  printf 'registry "https://canari-yarnrc-projet.invalid/"\n' > "$W/$c-parent/p/.yarnrc"
  printf 'registry=https://canari-npmrc-projet.invalid/\n' > "$W/$c-parent/p/.npmrc"
  printf 'registry "https://canari-yarnrc-parent.invalid/"\n' > "$W/$c-parent/.yarnrc"
  printf 'registry=https://canari-npmrc-parent.invalid/\n' > "$W/$c-parent/.npmrc"
  mkdir -p "$W/$c.maison"
  printf 'registry "https://canari-yarnrc-maison.invalid/"\n' > "$W/$c.maison/.yarnrc"
  printf 'registry=https://canari-npmrc-maison.invalid/\n' > "$W/$c.maison/.npmrc"
done
y "$W/y3-parent/p" coupé "$W/y3" "${bloque[@]}" -- config get registry --no-default-rc; r=$?
echo "Y3 : code $r ; registry yarn : $(tail -1 "$W/y3.log")"
y "$W/y3-parent/p" coupé "$W/y3n" "${bloque[@]}" -- config list --no-default-rc
echo "Y3 : canaris dans « config list » : $(grep -oE 'canari-[a-z-]+' "$W/y3n.log" | sort -u | tr '\n' ' ')"
y "$W/t3-parent/p" coupé "$W/t3" "${bloque[@]}" -- config get registry; r=$?
echo "T3 : code $r ; registry yarn : $(tail -1 "$W/t3.log")"
y "$W/t3-parent/p" coupé "$W/t3n" "${bloque[@]}" -- config list
echo "T3 : canaris dans « config list » : $(grep -oE 'canari-[a-z-]+' "$W/t3n.log" | sort -u | tr '\n' ' ')"

# Y4 : variables de l'appelant (closure les retire : ce banc montre ce que yarn en ferait)
copie yarn_classic_corepack_ignored y4
y "$W/y4" coupé "$W/y4" "${bloque[@]}" YARN_REGISTRY=https://canari-yarn-registry.invalid/ npm_config_registry=https://canari-npm-config.invalid/ \
  -- config list --no-default-rc
echo "Y4 : canaris dans « config list » : $(grep -oE 'canari-[a-z-]+' "$W/y4.log" | sort -u | tr '\n' ' ')"

# Y5 : packageManager yarn@3 ; corepack explicite, puis la cale yarn de corepack (version par défaut)
copie yarn_classic_corepack_ignored y5
y "$W/y5" coupé "$W/y5" "${bloque[@]}" -- --version; r=$?
echo "Y5 corepack yarn@1.22.22 : code $r ; $(tail -1 "$W/y5.log")"
mkdir -p "$W/y5c.maison"
(cd "$W/y5" && unshare -rn env -i "PATH=$CP/bin:$NODE:/usr/bin:/bin" "HOME=$W/y5c.maison" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 \
  COREPACK_ENABLE_PROJECT_SPEC=0 COREPACK_ENABLE_DOWNLOAD_PROMPT=0 YARN_IGNORE_PATH=true yarn --version < /dev/null > "$W/y5c.log" 2>&1); r=$?
echo "Y5 cale yarn : code $r ; $(tail -1 "$W/y5c.log" | cut -c1-150)"
mkdir -p "$W/y5s.maison"
(cd "$W/y5" && unshare -rn env -i "PATH=$CP/v1/yarn/1.22.22/bin:$NODE:/usr/bin:/bin" "HOME=$W/y5s.maison" YARN_IGNORE_PATH=true \
  yarn install --frozen-lockfile --non-interactive --cache-folder "$W/y5s.cache" < /dev/null > "$W/y5s.log" 2>&1); r=$?
echo "Y5 témoin hors corepack : code $r ; $(grep -m1 -oE "This project's package.json defines.*" "$W/y5s.log" | cut -c1-120)"

# Y6, Y12 : yarn_classic_e2e sur le vrai réseau, deux lancements (le second hors ligne, avec le miroir)
lock() { sha256sum < "$1/yarn.lock" | cut -c1-16; }
copie yarn_classic_e2e y6; a=$(lock "$W/y6")
y "$W/y6" réseau "$W/y6a" "${bloque[@]}" -- $INSTALL --cache-folder "$W/y6.cache"; r1=$?
y "$W/y6" réseau "$W/y6b" "${bloque[@]}" YARN_YARN_OFFLINE_MIRROR="$W/y6.miroir" YARN_YARN_OFFLINE_MIRROR_PRUNING=false \
  -- $INSTALL --cache-folder "$W/y6.cache" --skip-integrity-check --offline; r2=$?
echo "Y6 : codes $r1 et $r2 ; fichiers du miroir $(find "$W/y6.miroir" -type f 2>/dev/null | wc -l) ; yarn.lock $( [ "$a" = "$(lock "$W/y6")" ] && echo inchangé || echo CHANGÉ)"
python3 -I "$BANC/yarn1_miroir.py" "$W/y6/yarn.lock" "$W/y6.miroir" "$W/y6.git" | sed 's/^/   /'
echo "Y12 : premier lancement" ; python3 -I "$BANC/hotes_strace.py" "$W/y6a.strace" registry.yarnpkg.com github.com codeload.github.com | sed 's/^/   /'
echo "   $(execs "$W/y6a")"
echo "Y12 : second lancement" ; python3 -I "$BANC/hotes_strace.py" "$W/y6b.strace" registry.yarnpkg.com | sed 's/^/   /'

# Y9 : un seul lancement avec le miroir dès le premier
copie yarn_classic_e2e y9
y "$W/y9" réseau "$W/y9" "${bloque[@]}" YARN_YARN_OFFLINE_MIRROR="$W/y9.miroir" YARN_YARN_OFFLINE_MIRROR_PRUNING=false \
  -- $INSTALL --cache-folder "$W/y9.cache"; r=$?
echo "Y9 : code $r ; fichiers du miroir $(find "$W/y9.miroir" -type f 2>/dev/null | wc -l) ; miroir de Y6 $(diff -r -q "$W/y6.miroir" "$W/y9.miroir" > /dev/null 2>&1 && echo égal || echo DIFFÉRENT)"

# Y7 : empreinte fausse de @colors/colors, sur le vrai réseau
copie yarn_classic_invalid_checksum y7
y "$W/y7" réseau "$W/y7" "${bloque[@]}" -- $INSTALL --cache-folder "$W/y7.cache"; r=$?
echo "Y7 : code $r ; $(grep -m1 -oE 'Integrity check failed for [^ ]+' "$W/y7.log")"

# Y8 : verrou en retard sur package.json, lu par closure avant tout téléchargement
copie yarn_classic_updating_frozen_lockfile_fails y8
timeout 300 unshare -rn "$X" fetch "$W/y8" "$W/y8.out" '[{"type": "yarn"}]' > "$W/y8.log" 2>&1; r=$?
echo "Y8 : code $r ; $(grep -m1 -oE 'yarn.lock does not match package.json[^;]*' "$W/y8.log" | cut -c1-120)"

# Y10 : yarn_classic_e2e sans réseau
copie yarn_classic_e2e y10
y "$W/y10" coupé "$W/y10" "${bloque[@]}" YARN_NETWORK_TIMEOUT=10000 -- $INSTALL --cache-folder "$W/y10.cache"; r=$?
echo "Y10 : code $r ; $(grep -m1 -oE 'error .*' "$W/y10.log" | cut -c1-120) ; archives du cache $(find "$W/y10.cache" -name '*.tgz' -o -name '.yarn-tarball.tgz' 2>/dev/null | wc -l)"

# Y11 : copie sous un parent piégé (.yarnrc yarn-path canari, .npmrc canari, package.json packageManager et workspaces) ; témoin T11
for c in y11 t11; do
  mkdir -p "$W/$c-parent"; copie yarn_classic_corepack_ignored "$c-parent/p"
  printf "require('fs').writeFileSync('%s', 'yarnpath'); process.exit(0);\n" "$W/$c.canari" > "$W/$c-parent/piege.cjs"
  printf 'yarn-path "./piege.cjs"\nregistry "https://canari-yarnrc-parent.invalid/"\n' > "$W/$c-parent/.yarnrc"
  printf 'registry=https://canari-npmrc-parent.invalid/\n' > "$W/$c-parent/.npmrc"
  printf '{"name": "piege", "private": true, "packageManager": "yarn@3.6.1", "workspaces": ["p"]}\n' > "$W/$c-parent/package.json"
done
y "$W/y11-parent/p" coupé "$W/y11" "${bloque[@]}" -- $INSTALL --cache-folder "$W/y11.cache"; r=$?
echo "Y11 : code $r ; canari yarn-path $([ -e "$W/y11.canari" ] && echo ÉCRIT || echo absent) ; $(grep -m1 -oE 'error .*' "$W/y11.log" | cut -c1-120)"
y "$W/t11-parent/p" coupé "$W/t11" -- install --non-interactive --cache-folder "$W/t11.cache"; r=$?
echo "T11 : code $r ; canari yarn-path $([ -e "$W/t11.canari" ] && echo écrit || echo ABSENT)"
echo "Y11 : écrit dans le parent : $(ls -A "$W/y11-parent" | tr '\n' ' ')"
echo "/tmp/.yarn* plus récents que le début : $(find /tmp -maxdepth 1 -name '.yarn*' -newer "$W/debut" | wc -l)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
