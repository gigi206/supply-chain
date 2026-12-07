#!/usr/bin/env bash
# Canaris de l'exécution de yarn au prefetch (demande du propriétaire du 04/12/2026 : « il faut s'assurer de bloquer les commandes
# des paquets tiers ! »). Projet : Traefik webui (yarn 4.18.0), dont deux dépendances ont un script d'installation tiers
# (msw : postinstall « node -e import('./config/scripts/postinstall.js') » ; unrs-resolver : « napi-postinstall … »).
#   A. passage protégé : closure hermeto fetch-deps sous strace -f -e execve, projet avec enableScripts: true, augmenté d'un postinstall racine et d'un
#      yarn.config.cjs (contraintes), chacun écrivant un fichier canari ; attendu : code 0, aucune exécution hors yarn lui-même
#      (corepack, node), aucun fichier canari ;
#   B. témoins positifs : yarn seul (registre du banc sur le deps/npm vérifié de fermetures/reel/yarn-traefik/nous, sous unshare -rn :
#      la sortie de A n'a plus de deps/npm depuis le chapitre « yarn 2+ par le vrai registre »), une protection coupée à la fois ;
#      attendu : le canari correspondant se déclenche (sinon le canari de A ne prouve rien) ;
#   C. portes (refus avant toute exécution de yarn) : greffon, yarnPath, protocole exec: ; témoins pour le greffon et yarnPath :
#      yarn lancé directement avec la clé exécute le code canari. La porte des espaces de travail est retirée au chapitre yarn 2+
#      workspaces (cadrage-yarn-workspaces.md, W8) : les espaces de travail sont servis, leurs scripts jugés par yw_apres.sh.
# Usage : bash yarn_canaris.sh <binaire closure> <dossier de travail neuf>
set -u
W=$2; mkdir -p "$W"; ln -s "$1" "$W/closure"; B=$W/closure   # appelé closure, puis « hermeto » en sous-commande
BANC=$(cd "$(dirname "$0")" && pwd)
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
T=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik
mkdir -p "$W/canaris"
CAN=$W/canaris
projet() {  # $1 dossier : copie de webui, complément, postinstall racine et yarn.config.cjs canaris
  cp -r "$T/src/webui" "$1"; cp "$T/complement.json" "$1/closure-supplement.json"
  python3 -I - "$1/package.json" "$CAN" <<'EOF'
import json, sys
p = json.load(open(sys.argv[1]))
p.setdefault("scripts", {})["postinstall"] = f"node -e \"require('fs').writeFileSync('{sys.argv[2]}/racine', 'x')\""
open(sys.argv[1], "w").write(json.dumps(p, indent=2) + "\n")
EOF
  printf "require('fs').writeFileSync('%s/contraintes', 'x');\nmodule.exports = {};\n" "$CAN" > "$1/yarn.config.cjs"
  # le projet demande les scripts : c'est l'outil qui doit les couper (Traefik porte enableScripts: false)
  sed -i 's/^enableScripts: false$/enableScripts: true/' "$1/.yarnrc.yml"; grep -q '^enableScripts: true$' "$1/.yarnrc.yml" || echo "enableScripts: true" >> "$1/.yarnrc.yml"
}
canaris() { ls "$CAN" 2>/dev/null | tr '\n' ' '; }

# A. passage protégé
projet "$W/a-src"
env -i HOME="$W/a-maison" PATH="$CP/bin:$NODE:/usr/bin:/bin" COREPACK_HOME="$CP" COREPACK_ENABLE_NETWORK=0 \
  strace -f -qq -s 300 -e trace=execve -o "$W/a-strace.txt" "$B" hermeto fetch-deps '{"type": "yarn"}' --source "$W/a-src" --output "$W/a-out" > "$W/a.log" 2>&1
r=$?
python3 -I - "$W/a-strace.txt" > "$W/a-execs.txt" <<'EOF'
import re, sys, collections
c = collections.Counter()
for l in open(sys.argv[1]):
    m = re.search(r'execve\("([^"]+)", \[(.*?)\]', l)
    if m and "= 0" in l.rsplit(")", 1)[-1] or (m and "ENOENT" not in l):
        args = re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(2))
        c[" ".join(a[:60] for a in args[:4])] += 1
for k, v in sorted(c.items()):
    print(v, k)
EOF
n=$(grep -ciE 'postinstall|napi|config/scripts|racine|contraintes' "$W/a-execs.txt")
echo "A : code $r ; exécutions vues : $(wc -l < "$W/a-execs.txt") commandes distinctes ; commandes de paquet : $n ; canaris : [$(canaris)]"
sed 's/^/    /' "$W/a-execs.txt" | head -12

# B. témoins positifs : yarn seul, registre du banc sur les archives vérifiées de la fermeture de l'oracle, une protection coupée à la fois
temoin() {  # $1 nom, $2 variables yarn, $3 arguments d'install
  local d=$W/b-$1; projet "$d"
  timeout 600 unshare -rn bash -c "ip link set lo up; python3 -I $BANC/registre_banc.py $T/nous/deps/npm 4873 $d.registre.log & sleep 1; \
    env -i HOME=$d.maison PATH=$CP/bin:$NODE:/usr/bin:/bin COREPACK_HOME=$CP COREPACK_ENABLE_NETWORK=0 YARN_ENABLE_GLOBAL_CACHE=false \
    YARN_CACHE_FOLDER=$d.cache YARN_NPM_REGISTRY_SERVER=http://127.0.0.1:4873 YARN_UNSAFE_HTTP_WHITELIST=127.0.0.1 $2 \
    strace -f -qq -s 300 -e trace=execve -o $d.strace bash -c 'cd $d && yarn install --immutable $3' > $d.log 2>&1; kill %1"
}
rm -f "$CAN"/*; temoin scripts "YARN_ENABLE_SCRIPTS=true YARN_ENABLE_CONSTRAINTS_CHECKS=false" ""
echo "B scripts (enableScripts et construction remis) : postinstall de dépendances exécutés : $(grep -oE 'napi-postinstall", "unrs-resolver|config/scripts/postinstall' "$W/b-scripts.strace" | sort -u | wc -l) sur 2 ; canaris : [$(canaris)]"
rm -f "$CAN"/*; temoin contraintes "YARN_ENABLE_SCRIPTS=false YARN_ENABLE_CONSTRAINTS_CHECKS=true" "--mode skip-build"
echo "B contraintes (enableConstraintsChecks remis) : canaris : [$(canaris)]"

# C. portes
rm -f "$CAN"/*
porte() {  # $1 nom, $2 modification python du projet (variables p : dossier)
  local d=$W/c-$1; projet "$d"
  python3 -I -c "import pathlib, sys; p = pathlib.Path(sys.argv[1]); can = sys.argv[2]
$2" "$d" "$CAN"
  env -i HOME="$d.maison" PATH="$CP/bin:$NODE:/usr/bin:/bin" COREPACK_HOME="$CP" COREPACK_ENABLE_NETWORK=0 \
    strace -f -qq -s 300 -e trace=execve -o "$d.strace" "$B" hermeto fetch-deps '{"type": "yarn"}' --source "$d" --output "$d.out" > "$d.log" 2>&1
  local r=$?
  echo "C $1 : code $r ; yarn lancé : $(grep -c 'execve("[^"]*/yarn"' "$d.strace") ; $(grep -o 'Error: .*' "$d.log" | head -1 | cut -c1-110) ; canaris : [$(canaris)]"
}
porte greffon "(p / 'canari.cjs').write_text(f\"require('fs').writeFileSync('{can}/greffon', 'x'); module.exports = {{name: 'canari', factory: () => ({{}})}};\\n\")
r = p / '.yarnrc.yml'; r.write_text(r.read_text() + 'plugins:\n  - path: canari.cjs\n')"
porte yarnPath "(p / 'canari.cjs').write_text(f\"require('fs').writeFileSync('{can}/yarnpath', 'x');\\n\")
r = p / '.yarnrc.yml'; r.write_text(r.read_text() + 'yarnPath: canari.cjs\n')"
porte exec "l = p / 'yarn.lock'; t = l.read_text(); l.write_text(t + '\n\"canari@exec:./canari.js\":\n  version: 0.0.0\n  resolution: \"canari@exec:./canari.js#./canari.js::hash=0&locator=x\"\n  languageName: node\n  linkType: hard\n')"
# témoins des portes : yarn lancé directement avec la clé (aucun réseau nécessaire pour charger greffon ou yarnPath)
for x in greffon yarnPath; do
  rm -f "$CAN"/*; d=$W/c-$x
  timeout 120 unshare -rn env -i HOME="$d.maison2" PATH="$CP/bin:$NODE:/usr/bin:/bin" COREPACK_HOME="$CP" COREPACK_ENABLE_NETWORK=0 bash -c "cd $d && yarn --version" > "$d.temoin.log" 2>&1
  echo "C $x témoin (yarn lancé directement) : canaris : [$(canaris)]"
done

# scénario yarn_disallowed_protocols de Hermeto (yarn 3.6.1 ; link:, file:, exec:, portal:, patch de fichiers…) : refus avant yarn,
# par la porte packageManager depuis le chapitre yarn 2+ workspaces (avant : par la porte des espaces de travail)
d=$W/c-hermeto; cp -r "$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/yarn/scenarios/yarn_disallowed_protocols/in" "$d"
env -i HOME="$d.maison" PATH="$CP/bin:$NODE:/usr/bin:/bin" COREPACK_HOME="$CP" COREPACK_ENABLE_NETWORK=0 \
  strace -f -qq -s 300 -e trace=execve -o "$d.strace" "$B" hermeto fetch-deps '{"type": "yarn"}' --source "$d" --output "$d.out" > "$d.log" 2>&1
echo "C hermeto-disallowed : code $? ; yarn lancé : $(grep -c 'execve("[^"]*/yarn"' "$d.strace") ; $(grep -o 'Error: .*' "$d.log" | head -1 | cut -c1-120)"
