#!/usr/bin/env bash
# Chapitre yarn 2+ workspaces, mesures d'avant code. Avec réseau (registre public de yarn, comme Hermeto).
# Source : copie du scénario yarn_e2e_workspace_focus de Hermeto 0.64.0 (racine « root » + quatre espaces de travail : app,
# shared, tooling, unrelated), changée sur trois points, aucun fichier du scénario dans git :
#   - .yarnrc.yml réduit à nodeLinker (yarnPath, refusé par closure, exécuterait le .cjs du dépôt ; supprimé avec .yarn/) ;
#   - packageManager : le yarn 4.18.0 du cache corepack du banc (celui de Traefik) au lieu de 4.14.1, absent du cache ;
#   - yarn.lock : « version: 9 » devient « version: 10 », seule ligne que yarn 4.18.0 change (mesuré : YN0028, diff d'une ligne) ;
#   - scripts preinstall/install/postinstall des espaces de travail (« exit 1 ») et postinstall de la racine : canaris qui
#     écrivent un fichier <espace>-<script> dans un dossier de canaris propre à chaque passage.
# A. yarn 4.18.0 seul, réglages de runYarn (internal/hermeto/yarn.go) mais registre public (pas la boucle locale), sous
#    strace -f -e execve : scripts des espaces de travail, selon la commande (install, workspaces focus) et les protections
#    (--mode skip-build, enableScripts, scripts retirés).
# B. Hermeto 0.64.0 : sans option, puis workspaces ["app"] ; code, composants, propriétés, zips de deps/yarn/cache, canaris.
# C. Formes de l'option : Hermeto (code, première erreur), la façade (le binaire appelé hermeto) et closure read.
# D. closure read et fetch natif sans option, avec ["app"] et ["app", "shared"] : entrées (dev) et fichiers de closure.json.
# E. Scripts des dépendances sous « workspaces focus » : Traefik webui (msw et unrs-resolver ont un postinstall), espace
#    racine focalisé, sous unshare -rn avec le registre du banc sur une fermeture de Traefik déjà vérifiée (deps/npm) ;
#    passage protégé (enableScripts false, scripts retirés) et témoin (enableScripts true).
# Usage : bash yw_avant.sh <binaire closure> <exécutable hermeto> <deps/npm d'une fermeture de Traefik webui> <dossier de travail neuf>
set -u
B=$1; HM=$2; NPM=$3; W=$4
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/bin"; ln -s "$B" "$W/bin/hermeto"
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
SC=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/yarn/scenarios/yarn_e2e_workspace_focus/in
PM=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["packageManager"])' \
  "$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik/src/webui/package.json")
ENVY=(env -i "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 CI=1)

base() {  # $1 dossier, $2 dossier des canaris
  cp -r "$SC" "$1"; rm -rf "$1/.yarn"; mkdir -p "$2"
  printf 'nodeLinker: node-modules\n' > "$1/.yarnrc.yml"
  [ "$(grep -c '^  version: 9$' "$1/yarn.lock")" = 1 ] || { echo "ARRÊT : verrou inattendu"; exit 1; }
  sed -i 's/^  version: 9$/  version: 10/' "$1/yarn.lock"
  python3 -I - "$1" "$PM" "$2" <<'EOF'
import json, pathlib, sys
root, pm, can = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
def canari(name, script):
    return f"node -e \"require('fs').writeFileSync('{can}/{name}-{script}', 'x')\""
for f in [root / "package.json", *sorted((root / "packages").glob("*/package.json"))]:
    p = json.loads(f.read_text())
    name = p["name"]
    if f.parent == root:
        p["packageManager"] = pm
        p["scripts"] = {"postinstall": canari(name, "postinstall")}
    else:
        p["scripts"] = {s: canari(name, s) for s in ("preinstall", "install", "postinstall")}
    f.write_text(json.dumps(p, indent=2) + "\n")
EOF
  (cd "$1" && git init -q && git add -A && git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
}
canaris() { ls "$1" 2>/dev/null | sort | tr '\n' ' '; }
shs() { grep -c 'execve(.*writeFileSync' "$1"; }  # canaris lancés (yarn passe par son propre shell, pas sh)
zips() { find "$1" -name '*.zip' 2>/dev/null | sed 's#.*/##; s/-[0-9a-f]\{10\}-[0-9a-f]*\.zip$//' | sort | tr '\n' ' '; }

echo "== A. yarn 4.18.0 seul (réglages de runYarn), canaris des scripts de la racine et des espaces de travail"
passage() {  # $1 nom, $2 lignes ajoutées à .yarnrc.yml, $3 retirer les scripts (0/1), $4… commande yarn
  local n=$1 rc=$2 strip=$3; shift 3
  local d=$W/a-$n; base "$d" "$d.canaris"
  { cat "$d/.yarnrc.yml"; printf 'enableGlobalCache: true\nglobalFolder: %s\nenableMirror: false\nenableConstraintsChecks: false\nchecksumBehavior: throw\nenableImmutableInstalls: true\nenableTelemetry: false\n%b' "$d.glob" "$rc"; } > "$d.rc"
  mv "$d.rc" "$d/.yarnrc.yml"
  [ "$strip" = 1 ] && python3 -I -c 'import json, pathlib, sys
r = pathlib.Path(sys.argv[1])
for f in [r / "package.json", *(r / "packages").glob("*/package.json")]:
    p = json.loads(f.read_text()); p.pop("scripts", None); f.write_text(json.dumps(p, indent=2) + "\n")' "$d"
  mkdir -p "$d.maison"
  (cd "$d" && "${ENVY[@]}" HOME="$d.maison" timeout 300 strace -f -qq -s 200 -e trace=execve -o "$d.strace" yarn "$@" > "$d.log" 2>&1)
  local r=$?
  git -C "$d" diff --quiet -- yarn.lock && v="verrou inchangé" || v="VERROU CHANGÉ"
  echo "$n : yarn $* : code $r ; $v ; canaris lancés $(shs "$d.strace") ; canaris [$(canaris "$d.canaris")]"
  echo "   zips : $(zips "$d.glob")"
  grep -m1 -E 'YN0(009|028|001)' "$d.log" | cut -c1-200 | sed 's/^/   /'
}
passage install-protege 'enableScripts: false\n' 0 install --immutable --mode skip-build
passage temoin-sans-rien 'enableScripts: true\n' 0 install --immutable
passage install-scripts-faux 'enableScripts: false\n' 0 install --immutable
passage install-skip-seul 'enableScripts: true\n' 0 install --immutable --mode skip-build
passage focus-scripts 'enableScripts: false\n' 0 workspaces focus app
passage focus-retires 'enableScripts: false\n' 1 workspaces focus app

echo "== B. Hermeto 0.64.0 (réseau), puis la façade d'aujourd'hui, sans option et avec [\"app\"]"
outil() {  # $1 nom, $2 exécutable, $3 entrée
  local d=$W/b-$1; base "$d.src" "$d.canaris"; mkdir -p "$d.maison"
  "${ENVY[@]}" HOME="$d.maison" timeout 600 "$2" fetch-deps "$3" --source "$d.src" --output "$d.out" > "$d.log" 2>&1
  local r=$?
  echo "$1 : $3 : code $r ; canaris [$(canaris "$d.canaris")] $(grep -m1 -E '^Error|ERROR' "$d.log" | sed "s#$W#<W>#g" | cut -c1-200)"
  [ -f "$d.out/bom.json" ] && python3 -I -c 'import json, sys
d = json.load(open(sys.argv[1]))
for c in d["components"]:
    p = [x["name"] + "=" + x["value"] for x in c.get("properties", []) if x["name"] != "hermeto:found_by"]
    print("   ", c["purl"], c.get("version", ""), " ".join(p))' "$d.out/bom.json"
  [ -d "$d.out/deps/yarn" ] && echo "    zips : $(zips "$d.out/deps/yarn")"
}
outil hermeto-sans "$HM" '{"type": "yarn"}'
outil hermeto-app "$HM" '{"type": "yarn", "workspaces": ["app"]}'
outil hermeto-app-shared "$HM" '{"type": "yarn", "workspaces": ["app", "shared"]}'
outil facade-sans "$W/bin/hermeto" '{"type": "yarn"}'
outil facade-app "$W/bin/hermeto" '{"type": "yarn", "workspaces": ["app"]}'

echo "== C. formes de l'option (Hermeto, façade, closure read)"
base "$W/c-src" "$W/c-canaris"
for o in '[]' '["nope"]' '"app"' '[3]' 'null' '["@s/x"]' '["root"]'; do
  echo "-- workspaces $o"
  for outil in hermeto facade; do
    X=$W/bin/hermeto; [ $outil = hermeto ] && X=$HM
    mkdir -p "$W/c-maison-$outil"; rm -rf "$W/c-out-$outil"
    "${ENVY[@]}" HOME="$W/c-maison-$outil" timeout 600 "$X" fetch-deps "{\"type\": \"yarn\", \"workspaces\": $o}" --source "$W/c-src" \
      --output "$W/c-out-$outil" > "$W/c-$outil.log" 2>&1
    r=$?
    echo "   $outil : code $r $(grep -m1 -E '^Error|ERROR|must|Input' "$W/c-$outil.log" | sed "s#$W#<W>#g" | cut -c1-200)"
    [ -f "$W/c-out-$outil/bom.json" ] && echo "     composants : $(python3 -I -c 'import json, sys; print(" ".join(sorted(c["name"] for c in json.load(open(sys.argv[1]))["components"])))' "$W/c-out-$outil/bom.json")"
  done
  "$B" read "$W/c-src" "[{\"type\": \"yarn\", \"workspaces\": $o}]" > "$W/c-read.json" 2> "$W/c-read.err"
  r=$?
  echo "   read : code $r $(head -1 "$W/c-read.err" | cut -c1-150) $(python3 -I -c 'import json, sys
for p in json.load(open(sys.argv[1])):
    print(p.get("refusal") or " ".join(e["name"] + ("(dev)" if "dev" in e["props"] else "") for e in p["entries"]) or "(aucune entrée)")' "$W/c-read.json" 2>/dev/null)"
done

echo "== D. closure read et fetch natif"
for o in '[{"type": "yarn"}]' '[{"type": "yarn", "workspaces": ["app"]}]' '[{"type": "yarn", "workspaces": ["app", "shared"]}]'; do
  n=$(echo "$o" | md5sum | cut -c1-6)
  "$B" read "$W/c-src" "$o" > "$W/d-$n.read.json" 2>&1
  echo "$o : read code $? : $(python3 -I -c 'import json, sys
for p in json.load(open(sys.argv[1])):
    print(p.get("refusal") or " ".join(e["name"] + "@" + str(e["version"]) + ("(dev)" if "dev" in e["props"] else "") for e in p["entries"]))' "$W/d-$n.read.json")"
  SOURCE_DATE_EPOCH=1764547200 "$B" fetch "$W/c-src" "$W/d-$n" "$o" > "$W/d-$n.log" 2>&1
  echo "   fetch code $? ; fichiers : $(python3 -I -c 'import json, sys; print(" ".join(sorted(f["path"] for f in json.load(open(sys.argv[1]))["files"])))' "$W/d-$n/closure.json" 2>/dev/null)"
done

echo "== E. scripts des dépendances sous workspaces focus (Traefik webui, hors réseau, registre du banc)"
T=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik/src/webui
RACINE=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["name"])' "$T/package.json")
focus_traefik() {  # $1 nom, $2 variables yarn
  local d=$W/e-$1; cp -r "$T" "$d"; mkdir -p "$d.maison"
  python3 -I -c 'import json, pathlib, sys
for f in pathlib.Path(sys.argv[1]).rglob("package.json"):
    if "node_modules" in f.parts: continue
    p = json.loads(f.read_text()); p.pop("scripts", None); f.write_text(json.dumps(p, indent=2) + "\n")' "$d"
  timeout 600 unshare -rn bash -c "ip link set lo up; python3 -I $BANC/registre_banc.py $NPM 4873 $d.registre.log & sleep 1; \
    env -i HOME=$d.maison PATH=$CP/bin:$NODE:/usr/bin:/bin COREPACK_HOME=$CP COREPACK_ENABLE_NETWORK=0 CI=1 YARN_ENABLE_GLOBAL_CACHE=false \
    YARN_CACHE_FOLDER=$d.cache YARN_NPM_REGISTRY_SERVER=http://127.0.0.1:4873 YARN_UNSAFE_HTTP_WHITELIST=127.0.0.1 \
    YARN_ENABLE_CONSTRAINTS_CHECKS=false YARN_CHECKSUM_BEHAVIOR=throw YARN_ENABLE_IMMUTABLE_INSTALLS=true $2 \
    strace -f -qq -s 300 -e trace=execve -o $d.strace bash -c 'cd $d && yarn workspaces focus $RACINE' > $d.log 2>&1; kill %1"
  local r=$?
  cmp -s "$T/yarn.lock" "$d/yarn.lock" && v="verrou inchangé" || v="VERROU CHANGÉ"
  echo "$1 : code $r ; $v ; postinstall de dépendances exécutés : $(grep -oE 'napi-postinstall", "unrs-resolver|config/scripts/postinstall' "$d.strace" | sort -u | wc -l) sur 2 ; zips $(find "$d.cache" -name '*.zip' | wc -l)"
}
focus_traefik protege "YARN_ENABLE_SCRIPTS=false"
focus_traefik temoin "YARN_ENABLE_SCRIPTS=true"
