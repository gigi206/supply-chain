#!/usr/bin/env bash
# Chapitre yarn 2+ workspaces, banc d'après code (cadrage-yarn-workspaces.md, W1 à W7 et W11). Avec réseau (registre public de
# yarn pour Hermeto et les témoins). Même source que yw_avant.sh : copie du scénario yarn_e2e_workspace_focus de Hermeto 0.64.0,
# changée sur les mêmes points (yarnPath retiré, packageManager du yarn 4.18.0 du cache corepack, verrou « version: 10 »,
# scripts des espaces de travail et de la racine en canaris) ; aucun fichier du scénario dans git.
#   W1, W2 : façade (le binaire appelé hermeto, sous strace) et Hermeto 0.64.0 sans option, avec ["app"], avec ["app", "shared"] :
#            composants comparés (nom, version, development, PURL sans qualificatifs), zips égaux, aucun canari ;
#   W3     : témoins, yarn 4.18.0 seul : focus sans retrait des scripts, install sans skip-build ni retrait ;
#   W4, W5 : formes de l'option (façade, closure read) ;
#   W6     : construction hors réseau avec les seules variables de generate-env, puis node packages/app/index.js ;
#   W7     : espace de travail hors de la source (motif « ../w7-x », verrou réécrit par yarn 4.18.0 en update-lockfile, avec
#            réseau), espace de travail en lien symbolique ; façade, natif et Hermeto ;
#   W11    : prefetch par konflux-build-cli avec l'option.
# Usage : bash yw_apres.sh <binaire closure> <exécutable hermeto> <dossier de travail neuf>
set -u
B=$1; HM=$2; W=$3
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/bin"; ln -s "$B" "$W/bin/hermeto"
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
KBC=$HOME/.cache/supply-chain-poc/outils/konflux-build-cli/bin/konflux-build-cli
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
zips() { find "$1" -name '*.zip' 2>/dev/null | sed 's#.*/##; s/-[0-9a-f]\{10\}-[0-9a-f]*\.zip$//' | sort | tr '\n' ' '; }
ok() { if [ "$1" = 1 ]; then echo "OK $2"; else echo "KO $2"; fi; }

echo "== W1, W2 : façade et Hermeto 0.64.0"
fetch() {  # $1 nom, $2 exécutable, $3 entrée, $4 strace (0/1) ; code dans $d.code
  local d=$W/$1; base "$d.src" "$d.canaris"; mkdir -p "$d.maison"
  local pre=(); [ "$4" = 1 ] && pre=(strace -f -qq -s 200 -e trace=execve -o "$d.strace")
  "${ENVY[@]}" HOME="$d.maison" timeout 600 "${pre[@]}" "$2" fetch-deps "$3" --source "$d.src" --output "$d.out" > "$d.log" 2>&1
  echo $? > "$d.code"
}
compare() {  # $1 nom du cas, $2 entrée
  fetch "h-$1" "$HM" "$2" 0; fetch "f-$1" "$W/bin/hermeto" "$2" 1
  local h=$W/h-$1 f=$W/f-$1
  echo "-- $1 : $2 : Hermeto code $(cat "$h.code"), façade code $(cat "$f.code") $(grep -m1 ERROR "$f.log" | cut -c1-160)"
  python3 -I - "$h.out/bom.json" "$f.out/bom.json" <<'EOF'
import json, sys
def comps(p):
    r = {}
    for c in json.load(open(p))["components"]:
        props = {x["name"]: x["value"] for x in c.get("properties", [])}
        r[(c["name"], c.get("version", ""))] = (props.get("cdx:npm:package:development") == "true", c["purl"].split("?")[0], c["purl"])
    return r
try:
    h, f = comps(sys.argv[1]), comps(sys.argv[2])
except Exception as e:
    print("KO   SBOM illisible :", e); sys.exit()
for k in sorted(set(h) | set(f)):
    a, b = h.get(k), f.get(k)
    same = a is not None and b is not None and a[:2] == b[:2]
    print(("   =" if same else "KO  ≠"), k[0], k[1] or "-", "dev" if (b or a)[0] else "", "| Hermeto", a[2] if a else None, "| façade", b[2] if b else None)
EOF
  local zh zf; zh=$(zips "$h.out/deps/yarn"); zf=$(zips "$f.out/deps/yarn")
  echo "   zips façade : $zf"
  ok "$([ "$(cat "$f.code")" = 0 ] && [ -n "$zf" ] && [ "$zh" = "$zf" ] && echo 1)" "$1 : code 0, zips égaux à ceux de Hermeto"
  local n; n=$(grep -c 'execve(.*writeFileSync' "$f.strace")
  ok "$([ "$n" = 0 ] && [ -z "$(canaris "$f.canaris")" ] && echo 1)" "$1 : aucun canari (exécutions $n, fichiers [$(canaris "$f.canaris")])"
  grep -m1 -o 'yarn cache: [^"]*' "$f.log" | sed 's/^/   /'
}
compare sans '{"type": "yarn"}'
compare app '{"type": "yarn", "workspaces": ["app"]}'
compare app-shared '{"type": "yarn", "workspaces": ["app", "shared"]}'

echo "== W3 : témoins, yarn 4.18.0 seul (registre public), protections de la façade coupées une à une"
temoin() {  # $1 nom, $2 retirer les scripts (0/1), $3 attendu, $4… commande yarn
  local n=$1 strip=$2 want=$3; shift 3
  local d=$W/t-$n; base "$d" "$d.canaris"
  printf 'nodeLinker: node-modules\nenableGlobalCache: true\nglobalFolder: %s\nenableMirror: false\nenableScripts: false\nenableConstraintsChecks: false\nchecksumBehavior: throw\nenableImmutableInstalls: true\nenableTelemetry: false\n' "$d.glob" > "$d/.yarnrc.yml"
  [ "$strip" = 1 ] && python3 -I -c 'import json, pathlib, sys
for f in pathlib.Path(sys.argv[1]).rglob("package.json"):
    p = json.loads(f.read_text()); p.pop("scripts", None); f.write_text(json.dumps(p, indent=2) + "\n")' "$d"
  mkdir -p "$d.maison"
  (cd "$d" && "${ENVY[@]}" HOME="$d.maison" timeout 300 yarn "$@" > "$d.log" 2>&1)
  local c; c=$(ls "$d.canaris" | wc -l)
  ok "$([ "$c" = "$want" ] && echo 1)" "témoin $n : yarn $* : $c canaris ($want attendus)"
}
temoin focus-sans-retrait 0 9 workspaces focus app
temoin install-sans-protection 0 13 install --immutable
temoin focus-retrait 1 0 workspaces focus app

echo "== W4 : formes de l'option à la façade"
base "$W/c-src" "$W/c-canaris"
forme() {  # $1 option, $2 code attendu
  local d=$W/c-$(echo "$1" | md5sum | cut -c1-8); mkdir -p "$d.maison"
  "${ENVY[@]}" HOME="$d.maison" timeout 600 "$W/bin/hermeto" fetch-deps "{\"type\": \"yarn\", \"workspaces\": $1}" --source "$W/c-src" --output "$d.out" > "$d.log" 2>&1
  local r=$? t; t=$(find "$d.out/deps" -type f 2>/dev/null | wc -l)
  [ "$2" = 0 ] && t=0
  ok "$([ "$r" = "$2" ] && [ "$t" = 0 ] && echo 1)" "workspaces $1 : code $r ($2 attendu), fichiers téléchargés $t ; $(grep -m1 ERROR "$d.log" | sed 's/^[0-9: -]*ERROR //' | cut -c1-120)"
}
forme '[]' 4; forme '"app"' 4; forme '[3]' 4; forme '["-x"]' 4; forme '["--all"]' 4; forme '["nope"]' 5; forme 'null' 0

echo "== W5 : formes de l'option au natif (closure read)"
for o in 'null' '[]' '["app"]'; do
  "$B" read "$W/c-src" "[{\"type\": \"yarn\", \"workspaces\": $o}]" > "$W/r.json" 2> "$W/r.err"; r=$?
  echo "   $o : code $r $(head -1 "$W/r.err" | cut -c1-100) $(python3 -I -c 'import json, sys
for p in json.load(open(sys.argv[1])):
    print(p.get("refusal") or " ".join(e["name"] + ("(dev)" if "dev" in e["props"] else "") for e in p["entries"]))' "$W/r.json" 2>/dev/null)"
done

echo "== W6 : construction hors réseau après le prefetch de [\"app\"]"
d=$W/f-app; base "$W/w6-src" "$W/w6-canaris"
"$W/bin/hermeto" generate-env "$d.out" --for-output-dir "$d.out" -o "$W/w6.env" > "$W/w6-env.log" 2>&1
echo "   generate-env : code $? ; $(grep -c . "$W/w6.env") lignes"
mkdir -p "$W/w6-maison"
timeout 600 unshare -rn bash -c ". $W/w6.env; export HOME=$W/w6-maison COREPACK_HOME=$CP COREPACK_ENABLE_NETWORK=0 PATH=$CP/bin:$NODE:/usr/bin:/bin; cd $W/w6-src && yarn workspaces focus app > $W/w6-build.log 2>&1 && node packages/app/index.js > $W/w6-run.log 2>&1"
r=$?
ok "$([ "$r" = 0 ] && grep -q '^workspace focus works!$' "$W/w6-run.log" && echo 1)" "W6 : construction hors réseau code $r ; $(tr '\n' ' ' < "$W/w6-run.log" | cut -c1-120) ; canaris de la construction [$(canaris "$W/w6-canaris")]"

echo "== W7 : espace de travail hors de la source, espace de travail en lien symbolique"
for c in motif lien; do
  s=$W/w7-$c; base "$s" "$s.canaris"
  if [ $c = motif ]; then
    mkdir -p "$W/w7-x"; printf '{"name": "x", "version": "1.0.0"}\n' > "$W/w7-x/package.json"
    python3 -I -c 'import json, sys; f = sys.argv[1] + "/package.json"; p = json.load(open(f)); p["workspaces"] = ["packages/*", "../w7-x"]; open(f, "w").write(json.dumps(p, indent=2) + "\n")' "$s"
    mkdir -p "$s.maison0"; (cd "$s" && "${ENVY[@]}" HOME="$s.maison0" timeout 300 yarn install --mode update-lockfile > "$s.lock.log" 2>&1)
    echo "   verrou réécrit par yarn : code $? ; $(grep -c 'workspace:../w7-x' "$s/yarn.lock") entrée(s) x@workspace:../w7-x"
  else
    mv "$s/packages/unrelated" "$W/w7-dehors"; ln -s "$W/w7-dehors" "$s/packages/unrelated"
  fi
  (cd "$s" && git add -A && git -c user.name=banc -c user.email=banc@example.org commit -q -m w7)
  "$B" read "$s" '[{"type": "yarn"}]' > "$s.read" 2>&1; rn=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))[0].get("refusal", "admis"))' "$s.read" 2>/dev/null || head -1 "$s.read")
  for outil in facade hermeto; do
    X=$W/bin/hermeto; [ $outil = hermeto ] && X=$HM
    mkdir -p "$s.maison-$outil"
    "${ENVY[@]}" HOME="$s.maison-$outil" timeout 600 "$X" fetch-deps '{"type": "yarn"}' --source "$s" --output "$s.out-$outil" > "$s.log-$outil" 2>&1
    echo $? > "$s.code-$outil"
  done
  r=$(cat "$s.code-facade")
  ok "$([ "$r" != 0 ] && [ "$rn" != admis ] && echo 1)" "W7 $c : façade code $r ($(grep -m1 ERROR "$s.log-facade" | sed 's/^[0-9: -]*ERROR //' | sed "s#$W#<W>#g" | cut -c1-110)) ; natif : $(echo "$rn" | sed "s#$W#<W>#g" | cut -c1-90) ; Hermeto code $(cat "$s.code-hermeto") $(grep -m1 -E '^Error|ERROR' "$s.log-hermeto" | sed 's/.*ERROR //' | sed "s#$W#<W>#g" | cut -c1-110)"
done

echo "== W11 : konflux-build-cli, workspaces [\"app\"]"
k=$W/kbc; mkdir -p "$k/maison" "$k/monte"; base "$k/source" "$k.canaris"
env -i HOME="$k/maison" PATH="$W/bin:$CP/bin:$NODE:/usr/bin:/bin" COREPACK_HOME="$CP" COREPACK_ENABLE_NETWORK=0 KBC_LOG_LEVEL=info \
  KBC_PD_INPUT='{"type": "yarn", "workspaces": ["app"]}' KBC_PD_SOURCE_DIR="$k/source" KBC_PD_OUTPUT_DIR="$k/cachi2/output" KBC_PD_SBOM_FORMAT=spdx \
  KBC_PD_MODE=strict KBC_PD_OUTPUT_DIR_MOUNT_POINT="$k/monte/output" KBC_PD_ENV_FILES="$k/cachi2/prefetch.env $k/cachi2/prefetch-env.json" \
  KBC_PD_ENABLE_PACKAGE_REGISTRY_PROXY=false "$KBC" prefetch-dependencies > "$k/kbc.log" 2>&1
r=$?; zk=$(zips "$k/cachi2/output/deps/yarn"); zf=$(zips "$W/f-app.out/deps/yarn")
ok "$([ "$r" = 0 ] && [ "$zk" = "$zf" ] && [ -z "$(canaris "$k.canaris")" ] && echo 1)" "W11 : prefetch code $r ; zips [$zk] ; canaris [$(canaris "$k.canaris")] ; $(grep -o 'workspaces focus[^,"]*' "$k/kbc.log" | head -1)"
