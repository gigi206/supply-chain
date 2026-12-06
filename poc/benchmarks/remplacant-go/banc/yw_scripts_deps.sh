#!/usr/bin/env bash
# Chapitre yarn 2+ workspaces, essai ponctuel (hors rejeu, comme c2_mobster.sh) après relecture du conseiller : scripts des
# dépendances par la façade sous « workspaces focus », effet de dependenciesMeta.<paquet>.built, et témoin de l'appel de
# stripScripts. Traefik webui (msw et unrs-resolver ont un postinstall), complément du banc yarn en closure-supplement.json.
#   F1 : façade, workspaces ["traefik-proxy-dashboard"], sous strace : 0 postinstall de dépendance attendu ;
#   F2 : idem, le projet portant dependenciesMeta.msw.built: true (verrou réécrit d'abord par yarn 4.18.0, code 0 exigé) ;
#   F3 : témoin, yarn seul, workspaces focus, enableScripts false, avec built: true (registre du banc, unshare -rn) ;
#   F4 : façade sans option avec built: true (install --mode skip-build) ;
#   F5 : façade sans l'appel de stripScripts (binaire construit hors git), scénario yarn_e2e_workspace_focus changé comme dans
#        yw_apres.sh, workspaces ["app"] : les canaris des espaces de travail doivent se déclencher (sinon W2 ne prouve rien).
# Usage : bash yw_scripts_deps.sh <binaire closure> <binaire closure sans stripScripts> <deps/npm d'une fermeture Traefik> <dossier neuf>
set -u
B=$1; BM=$2; NPM=$3; W=$4
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
BANC=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$W/bin" "$W/binm"; ln -s "$B" "$W/bin/hermeto"; ln -s "$BM" "$W/binm/hermeto"
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
T=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik
ENVY=(env -i "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 CI=1)
RACINE=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["name"])' "$T/src/webui/package.json")
postinstalls() { grep -oE 'napi-postinstall", "unrs-resolver|config/scripts/postinstall' "$1" 2>/dev/null | sort -u | wc -l; }
source_de() { cp -r "$T/src/webui" "$1"; cp "$T/complement.json" "$1/closure-supplement.json"; }
built() {  # $1 dossier : dependenciesMeta.msw.built true, puis verrou réécrit par yarn (update-lockfile) avec le registre du banc
  python3 -I -c 'import json, sys; f = sys.argv[1] + "/package.json"; p = json.load(open(f)); p["dependenciesMeta"] = {"msw": {"built": True}}; open(f, "w").write(json.dumps(p, indent=2) + "\n")' "$1"
  mkdir -p "$1.maison0"
  timeout 600 unshare -rn bash -c "ip link set lo up; python3 -I $BANC/registre_banc.py $NPM 4873 $1.registre0.log & sleep 1; \
    env -i HOME=$1.maison0 PATH=$CP/bin:$NODE:/usr/bin:/bin COREPACK_HOME=$CP COREPACK_ENABLE_NETWORK=0 CI=1 YARN_ENABLE_GLOBAL_CACHE=false \
    YARN_CACHE_FOLDER=$1.cache0 YARN_NPM_REGISTRY_SERVER=http://127.0.0.1:4873 YARN_UNSAFE_HTTP_WHITELIST=127.0.0.1 YARN_ENABLE_SCRIPTS=false \
    bash -c 'cd $1 && yarn install --mode update-lockfile' > $1.lock.log 2>&1; r=\$?; kill %1; exit \$r"
  local r=$?
  echo "   verrou réécrit par yarn (built: true) : code $r ; lignes « built: true » dans yarn.lock : $(grep -c 'built: true' "$1/yarn.lock")"
  rm -rf "$1/node_modules" "$1/.yarn/install-state.gz" "$1.cache0"
}
facade() {  # $1 nom, $2 source, $3 entrée, $4 dossier bin
  local d=$W/$1; mkdir -p "$d.maison"
  "${ENVY[@]}" HOME="$d.maison" timeout 900 strace -f -qq -s 300 -e trace=execve -o "$d.strace" "$4/hermeto" fetch-deps "$3" \
    --source "$2" --output "$d.out" > "$d.log" 2>&1
  echo "$1 : $3 : code $? ; postinstall de dépendances exécutés : $(postinstalls "$d.strace") sur 2 ; $(grep -o 'yarn 4[^,]*, registry' "$d.log" | head -1) ; $(grep -o 'yarn cache: [^"]*' "$d.log" | head -1) $(grep -m1 ERROR "$d.log" | cut -c1-160)"
}

echo "== F1 : façade, workspaces [\"$RACINE\"]"
source_de "$W/f1-src"; facade f1 "$W/f1-src" "{\"type\": \"yarn\", \"workspaces\": [\"$RACINE\"]}" "$W/bin"
echo "== F2 : façade, workspaces [\"$RACINE\"], dependenciesMeta.msw.built: true"
source_de "$W/f2-src"; built "$W/f2-src"; facade f2 "$W/f2-src" "{\"type\": \"yarn\", \"workspaces\": [\"$RACINE\"]}" "$W/bin"
echo "== F3 : témoin, yarn seul, workspaces focus, enableScripts false, built: true"
d=$W/f3; source_de "$d"; built "$d"; mkdir -p "$d.maison"
python3 -I -c 'import json, pathlib, sys
for f in pathlib.Path(sys.argv[1]).rglob("package.json"):
    if "node_modules" in f.parts: continue
    p = json.loads(f.read_text()); p.pop("scripts", None); f.write_text(json.dumps(p, indent=2) + "\n")' "$d"
timeout 600 unshare -rn bash -c "ip link set lo up; python3 -I $BANC/registre_banc.py $NPM 4873 $d.registre.log & sleep 1; \
  env -i HOME=$d.maison PATH=$CP/bin:$NODE:/usr/bin:/bin COREPACK_HOME=$CP COREPACK_ENABLE_NETWORK=0 CI=1 YARN_ENABLE_GLOBAL_CACHE=false \
  YARN_CACHE_FOLDER=$d.cache YARN_NPM_REGISTRY_SERVER=http://127.0.0.1:4873 YARN_UNSAFE_HTTP_WHITELIST=127.0.0.1 YARN_ENABLE_SCRIPTS=false \
  YARN_ENABLE_CONSTRAINTS_CHECKS=false YARN_CHECKSUM_BEHAVIOR=throw YARN_ENABLE_IMMUTABLE_INSTALLS=true \
  strace -f -qq -s 300 -e trace=execve -o $d.strace bash -c 'cd $d && yarn workspaces focus $RACINE' > $d.log 2>&1; kill %1"
echo "f3 : code $? ; postinstall de dépendances exécutés : $(postinstalls "$d.strace") sur 2 ; $(grep -m1 -E 'YN0007|YN0008|built' "$d.log" | cut -c1-160)"
echo "== F4 : façade sans option, built: true"
source_de "$W/f4-src"; built "$W/f4-src"; facade f4 "$W/f4-src" '{"type": "yarn"}' "$W/bin"

echo "== F5 : façade sans l'appel de stripScripts, scénario des espaces de travail, [\"app\"]"
SC=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/yarn/scenarios/yarn_e2e_workspace_focus/in
PM=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["packageManager"])' "$T/src/webui/package.json")
for x in mutant normal; do
  s=$W/f5-$x; cp -r "$SC" "$s"; rm -rf "$s/.yarn"; mkdir -p "$s.canaris"; printf 'nodeLinker: node-modules\n' > "$s/.yarnrc.yml"
  sed -i 's/^  version: 9$/  version: 10/' "$s/yarn.lock"
  python3 -I - "$s" "$PM" "$s.canaris" <<'EOF'
import json, pathlib, sys
root, pm, can = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
for f in [root / "package.json", *sorted((root / "packages").glob("*/package.json"))]:
    p = json.loads(f.read_text()); n = p["name"]
    if f.parent == root:
        p["packageManager"] = pm
    p["scripts"] = {s: f"node -e \"require('fs').writeFileSync('{can}/{n}-{s}', 'x')\"" for s in ("preinstall", "install", "postinstall")}
    f.write_text(json.dumps(p, indent=2) + "\n")
EOF
  bin=$W/bin; [ $x = mutant ] && bin=$W/binm
  mkdir -p "$s.maison"
  "${ENVY[@]}" HOME="$s.maison" timeout 600 "$bin/hermeto" fetch-deps '{"type": "yarn", "workspaces": ["app"]}' --source "$s" --output "$s.out" > "$s.log" 2>&1
  echo "f5 $x : code $? ; canaris $(ls "$s.canaris" | wc -l) [$(ls "$s.canaris" | tr '\n' ' ')]"
done
