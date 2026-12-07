#!/usr/bin/env bash
# Banc yarn 2+ par la CLI hermeto de closure, conduite par konflux-build-cli : Traefik webui (yarn 4.18.0, .yarnrc.yml du
# projet : nodeLinker, enableScripts false), complément du premier banc posé en closure-supplement.json (45 paquets de
# plateforme). yarn tourne au prefetch (décision du propriétaire du 04/12/2026) et télécharge lui-même depuis le vrai registre
# (chapitre « yarn 2+ par le vrai registre », cadrage-yarn-registre.md, 07/12/2026) ; les zips sont comparés à ceux de Hermeto.
#   Y1 : prefetch, puis construction hors réseau (yarn install --immutable) avec prefetch.env seul, sortie déplacée vers le point
#        de montage annoncé, sans registre ;
#   Y2 : somme de yarn.lock contredite (react-icons) : le prefetch doit échouer sans bom.json ;
#   Y3 : zip du miroir changé après generate-env : yarn doit refuser à la construction.
# Usage : bash konflux_yarn.sh <dossier contenant l'exécutable hermeto> <dossier de travail neuf>
set -u
H=$1; W=$2
KBC=$HOME/.cache/supply-chain-poc/outils/konflux-build-cli/bin/konflux-build-cli
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
T=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik
mkdir -p "$W/bin"; ln -s "$H/hermeto" "$W/bin/hermeto"
prefetch() {  # $1 dossier
  local d=$1; mkdir -p "$d/maison"
  env -i HOME="$d/maison" PATH="$W/bin:$CP/bin:$NODE:/usr/bin:/bin" COREPACK_HOME="$CP" COREPACK_ENABLE_NETWORK=0 KBC_LOG_LEVEL=info \
    KBC_PD_INPUT='{"type": "yarn"}' KBC_PD_SOURCE_DIR="$d/source" KBC_PD_OUTPUT_DIR="$d/cachi2/output" KBC_PD_SBOM_FORMAT=spdx \
    KBC_PD_MODE=strict KBC_PD_OUTPUT_DIR_MOUNT_POINT="$d/monte/output" KBC_PD_ENV_FILES="$d/cachi2/prefetch.env $d/cachi2/prefetch-env.json" \
    KBC_PD_ENABLE_PACKAGE_REGISTRY_PROXY=false "$KBC" prefetch-dependencies > "$d/kbc.log" 2>&1
}
source_de() { cp -r "$T/src/webui" "$1/source"; cp "$T/complement.json" "$1/source/closure-supplement.json"; }

# Y1
d=$W/y1; mkdir -p "$d/monte"; source_de "$d"
prefetch "$d"; echo "Y1 prefetch : code $? ; $(grep -o 'yarn cache: [^"]*' "$d/kbc.log" | head -1) ; $(grep -o 'yarn 2+: [0-9]* conditional entries without zip' "$d/kbc.log" | head -1)"
(cd "$d/cachi2/output/deps/yarn/cache" && sha256sum -- *.zip | LC_ALL=C sort -k2) > "$d/zips.sha"
(cd "$T/hermeto/deps/yarn/cache" && sha256sum -- *.zip | LC_ALL=C sort -k2) > "$d/zips-hermeto.sha"
echo "Y1 zips égaux à Hermeto 0.64.0 (noms et octets) : $(comm -12 "$d/zips.sha" "$d/zips-hermeto.sha" | wc -l) sur $(wc -l < "$d/zips-hermeto.sha") ; écarts $(comm -3 "$d/zips.sha" "$d/zips-hermeto.sha" | wc -l) ; deps/ : $(ls "$d/cachi2/output/deps" | tr '\n' ' ')"
grep YARN "$d/cachi2/prefetch.env" | tr '\n' ' '; echo
mv "$d/cachi2/output" "$d/monte/output"
for cas in sain temoin; do
  rm -rf "$d/source/node_modules" "$d/source/.yarn/cache" "$d/source/.yarn/install-state.gz" "$d/maison-$cas"; mkdir -p "$d/maison-$cas"
  if [ $cas = temoin ]; then z=$(ls "$d/monte/output/deps/yarn/cache"/react-icons-npm-*.zip); python3 -I -c "
import sys, os; p = sys.argv[1]; b = bytearray(open(p, 'rb').read()); b[len(b) // 2] ^= 1; os.unlink(p); open(p, 'wb').write(bytes(b))" "$z"; fi
  timeout 900 unshare -rn bash -c ". $d/cachi2/prefetch.env; export HOME=$d/maison-$cas COREPACK_HOME=$CP COREPACK_ENABLE_NETWORK=0 PATH=$CP/bin:$NODE:/usr/bin:/bin; cd $d/source && yarn install --immutable > $d/build-$cas.log 2>&1"
  r=$?
  if [ $cas = sain ]; then echo "Y1 construction : code $r ; $(ls "$d/source/node_modules" 2>/dev/null | wc -l) entrées dans node_modules ; $(tail -1 "$d/build-$cas.log" | cut -c1-80)"
  else grep -q YN0018 "$d/build-$cas.log" && [ $r != 0 ] && echo "Y3 : refus à la construction ($(grep -o 'YN0018.*' "$d/build-$cas.log" | head -1 | cut -c1-120))" || echo "Y3 : NON VU (code $r)"; fi
done
echo "chemin d'écriture dans les fichiers lus à la construction : $(grep -rlF "$d/cachi2/output" "$d/monte/output/deps/yarn" "$d/cachi2/prefetch.env" 2>/dev/null | wc -l)"

# Y2
d=$W/y2; mkdir -p "$d/monte"; source_de "$d"
python3 -I - "$d/source/yarn.lock" <<'EOF'
import re, sys
t = open(sys.argv[1]).read()
i = t.index('"react-icons@npm:')
j = t.index("checksum: 10c0/", i) + len("checksum: 10c0/")
t = t[:j] + ("0" if t[j] != "0" else "1") + t[j + 1:]
open(sys.argv[1], "w").write(t)
EOF
prefetch "$d"; r=$?
[ $r != 0 ] && [ ! -e "$d/cachi2/output/bom.json" ] && echo "Y2 : prefetch refusé (code $r), aucun bom.json ; $(grep -o 'YN0018[^"]*' "$d/kbc.log" | head -1 | cut -c1-120)" || echo "Y2 : NON VU (code $r)"
