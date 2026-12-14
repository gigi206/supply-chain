#!/usr/bin/env bash
# Pièce E des types mesurés à la demande « ben vérifie » (04/12/2026), sans réseau, avec le binaire d'un rejeu (<dossier>/bin/closure) :
#   état 1, env seul : Maven (maven_e2e du corpus de Hermeto), meson (CLI11, SQLiteCpp) ; CMake (Hexi, ninja) avec $CLOSURE_CMAKE_ARGS ;
#   état 1, env seul : pnpm 12 (antfu/ni) sur le magasin de pnpm (cadrage-pnpm-binaire.md : variables écrites par env, bascule
#   coupée par env, plus d'aide du banc) ; témoin : un fichier du magasin altéré à date remise, refusé par closure env ;
#   yarn 2+ : servi par l'exécution de yarn au prefetch (décision du propriétaire du 04/12/2026), mesuré par konflux_yarn.sh et
#   yarn_canaris.sh ; l'essai d'avant, yarn 4 servi par le registre du banc (registre_banc.py, état 2), est retiré :
#   que l'outil ne fournit pas ; fermetures prises dans <dossier>/f (diff_fermetures.py).
# Chaque cas est suivi de son témoin (archive réellement consommée, changée après env). Les fermetures Maven, meson et CMake sont
# refaites par l'outil, avec le réseau. Outils : mise (outils:remplacant), Java de l'hôte, ninja du premier banc (roue PyPI contrôlée).
# Dossiers neufs sous <dossier>/et, rien n'est effacé.
# Usage : bash pieces_e_types.sh <dossier du rejeu>
set -u
D=$1; B=$D/bin/closure; E=$D/et; mkdir -p "$E"
BANC=$(cd "$(dirname "$0")" && pwd)
F=$HOME/.cache/supply-chain-argo-l3/fermetures
HI=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration
MI=$HOME/.local/share/mise/installs
MVN=$MI/aqua-apache-maven/3.10.2/apache-maven-3.10.2/bin
CM=$MI/aqua-kitware-c-make/4.5.1/cmake-4.5.1-linux-x86_64/bin
PN=$MI/aqua-pnpm-pnpm/12.26.0
NODE=$MI/node/22.22.0/bin
MB=$HOME/.cache/supply-chain-poc/outils/meson/bin
NJ=$F/reel/img/outils/ninja/ninja-1.13.2.data/scripts/ninja
CP=$HOME/.cache/supply-chain-poc/outils/corepack
ok() { echo "$1 : $2"; }

# --- Maven : maven_e2e, complément du premier banc (372 .pom), puis jar embarqué changé
S=$HI/maven/scenarios/maven_e2e/in
PATH="$MVN:$PATH" JAVA_HOME=/home/linuxbrew/.linuxbrew/Cellar/openjdk/27.0.1.1/libexec CLOSURE_MAVEN_PLUGINS=$HOME/.cache/supply-chain-argo-l3/remplacant-go/maven-greffon/depot \
  "$B" fetch "$S" "$E/maven/out" '[{"type": "maven"}]' --supplement "$F/reel/img/java-e2e/complement.json" | tail -1 | sed 's/^/maven fermeture : /'
for cas in sain temoin; do
  W=$E/maven/$cas; mkdir -p "$W/maison"; cp -al "$E/maven/out" "$W/out"; cp -r "$S" "$W/src"
  "$B" env "$W/out" "$W/travail" >/dev/null
  if [ $cas = temoin ]; then python3 -I - "$E/maven/sain/src/target/demo-0.0.1-SNAPSHOT.jar" "$W/out/deps/maven" <<'EOF'
import sys, zipfile, hashlib, pathlib
dedans = {}
with zipfile.ZipFile(sys.argv[1]) as z:
    dedans = {pathlib.PurePosixPath(i.filename).name: hashlib.sha256(z.read(i)).hexdigest() for i in z.infolist() if i.filename.endswith(".jar")}
c = [p for p in pathlib.Path(sys.argv[2]).rglob("*.jar") if dedans.get(p.name) == hashlib.sha256(p.read_bytes()).hexdigest()]
p = max(c, key=lambda p: p.stat().st_size)
b = p.read_bytes(); p.unlink(); p.write_bytes(b)
with zipfile.ZipFile(p, "a") as z:
    z.writestr("ALTERED.txt", "altered")
print(f"maven témoin : {len(c)} jars de la fermeture dans le jar produit, {p.name} changé")
EOF
  fi
  unshare -rn bash -c ". $W/travail/closure.env; export HOME=$W/maison PATH=$MVN:/home/linuxbrew/.linuxbrew/bin:/usr/bin:/bin; cd $W/src && mvn -B -ntp -Dmaven.test.skip=true package > $W/mvn.log 2>&1"
  r=$?
  if [ $cas = sain ]; then [ $r = 0 ] && ok maven "construit par env seul ($(grep -o 'Loaded [0-9]* trusted checksums' "$W/mvn.log"), $(ls "$W"/src/target/*.jar | wc -l) jar)" || ok maven "ÉCHEC ($W/mvn.log)"
  else grep -q 'Checksum validation failed' "$W/mvn.log" && ok "maven témoin" "refus : Checksum validation failed" || ok "maven témoin" "NON VU ($W/mvn.log)"; fi
done

# --- meson : MESON_PACKAGE_CACHE_DIR écrit par env, puis archive source changée
echo '{"hosts": ["sqlite.org", "wrapdb.mesonbuild.com", "www.sqlite.org"]}' > "$E/meson-settings.json"
for c in cli11:-Dtests=enabled:Catch2-2.13.7.zip sqlitecpp:-DSQLITECPP_BUILD_TESTS=true:sqlite-amalgamation-3530200.zip; do
  n=$(echo "$c" | cut -d: -f1); o=$(echo "$c" | cut -d: -f2); arc=$(echo "$c" | cut -d: -f3); src=$F/reel/img/meson-$n/src
  "$B" fetch "$src" "$E/meson-$n/out" '[{"type": "meson"}]' --settings "$E/meson-settings.json" | tail -1 | sed "s/^/meson $n fermeture : /"
  for cas in sain temoin; do
    W=$E/meson-$n/$cas; mkdir -p "$W/maison"; cp -al "$E/meson-$n/out" "$W/out"; cp -r "$src" "$W/src"
    "$B" env "$W/out" "$W/travail" >/dev/null
    [ $cas = temoin ] && python3 -I "$BANC/changer_archive.py" "$W/out/deps/meson/$arc" >/dev/null
    unshare -rn bash -c ". $W/travail/closure.env; export HOME=$W/maison PATH=$MB:/usr/bin:/bin NINJA=$NJ PYTHONDONTWRITEBYTECODE=1; cd $W/src && meson setup $W/build --wrap-mode=forcefallback $o > $W/setup.log 2>&1 && $NJ -C $W/build > $W/ninja.log 2>&1"
    r=$?
    if [ $cas = sain ]; then [ $r = 0 ] && ok "meson $n" "construit par env seul ($(grep -c 'from cache' "$W/setup.log") archives lues du cache, $(tail -1 "$W/ninja.log"))" || ok "meson $n" "ÉCHEC ($W/setup.log)"
    else grep -q 'Incorrect hash' "$W/setup.log" && ok "meson $n témoin" "refus : Incorrect hash for source ($arc)" || ok "meson $n témoin" "NON VU ($W/setup.log)"; fi
  done
done

# --- CMake : déclarations FetchContent écrites par env, passées par $CLOSURE_CMAKE_ARGS ; paquets googletest de l'hôte écartés pour ninja
echo '{"hosts": ["zlib.net"]}' > "$E/cmake-settings.json"
for c in hexi:-DENABLE_TESTING=ON ninja:-DBUILD_TESTING=ON:-DCMAKE_DISABLE_FIND_PACKAGE_GTest=ON; do
  n=${c%%:*}; o=$(echo "${c#*:}" | tr ':' ' '); src=$F/reel/cmake/$n/src
  "$B" fetch "$src" "$E/cmake-$n/out" '[{"type": "cmake"}]' --settings "$E/cmake-settings.json" | tail -1 | sed "s/^/cmake $n fermeture : /"
  for cas in sain temoin; do
    W=$E/cmake-$n/$cas; mkdir -p "$W/maison"; cp -al "$E/cmake-$n/out" "$W/out"; cp -r "$src" "$W/src"
    "$B" env "$W/out" "$W/travail" >/dev/null
    [ $cas = temoin ] && python3 -I "$BANC/changer_archive.py" "$W/out/deps/cmake/googletest/googletest-1.16.0.tar.gz" >/dev/null
    unshare -rn bash -c ". $W/travail/closure.env; export HOME=$W/maison PATH=$CM:/usr/bin:/bin; cd $W/src && cmake -S . -B $W/build -G 'Unix Makefiles' \$CLOSURE_CMAKE_ARGS $o > $W/cmake.log 2>&1 && cmake --build $W/build -j 6 > $W/build.log 2>&1"
    r=$?
    if [ $cas = sain ]; then [ $r = 0 ] && ok "cmake $n" "construit par env et \$CLOSURE_CMAKE_ARGS ($(find "$W/build" -type f -executable -not -path '*/CMakeFiles/*' | wc -l) exécutables)" || ok "cmake $n" "ÉCHEC ($W/cmake.log)"
    else grep -q 'does not match expected value' "$W/cmake.log" && ok "cmake $n témoin" "refus : SHA256 hash does not match expected value" || ok "cmake $n témoin" "NON VU ($W/cmake.log)"; fi
  done
done

# --- pnpm 12 : env seul (magasin de pnpm, variables écrites par env), puis témoin : le fichier du magasin qui porte le package.json
# de tinyexec altéré avec sa date remise (pnpm l'installerait, PB-E c) : closure env doit refuser avant pnpm. Copies par cp -a
# (pas de liens durs : l'altération toucherait la fermeture du rejeu).
for cas in sain temoin; do
  W=$E/pnpm-env/$cas; mkdir -p "$W/maison"; cp -a "$D/f/go-reel-pnpm-ni" "$W/out"; cp -r "$F/reel/pnpm-ni/src" "$W/src"
  if [ $cas = temoin ]; then
    h=$(sha512sum "$(find "$E/pnpm-env/sain/src/node_modules/.pnpm" -path '*/node_modules/tinyexec/package.json' | head -1)" | cut -d' ' -f1)
    mf=$(ls "$W/out/deps/pnpm/store/v11/files/${h:0:2}/${h:2}"* | head -1)
    chmod u+w "$(dirname "$mf")" "$mf"; cp -p "$mf" "$W/date-ref"; printf '\n' >> "$mf"; touch -r "$W/date-ref" "$mf"; chmod a-w "$mf"
    "$B" env "$W/out" "$W/travail" > "$W/env.log" 2>&1; r=$?
    if [ $r != 0 ] && grep -q 'sha256 differs from closure.json' "$W/env.log" && [ ! -e "$W/travail/closure.env" ]; then
      ok "pnpm (env) témoin" "refus de closure env (fichier du magasin altéré, date remise) : $(grep -o 'pnpm/store/v11/files/[0-9a-f]\{2\}/[0-9a-f]\{8\}' "$W/env.log" | head -1)… : sha256 differs from closure.json ; pnpm non lancé"
    else ok "pnpm (env) témoin" "NON VU (code $r, $W/env.log)"; fi
    continue
  fi
  "$B" env "$W/out" "$W/travail" >/dev/null
  timeout 900 unshare -rn bash -c ". $W/travail/closure.env; export HOME=$W/maison XDG_DATA_HOME=$W/x/data XDG_CACHE_HOME=$W/x/cache XDG_STATE_HOME=$W/x/state XDG_CONFIG_HOME=$W/x/config CI=1 PATH=$PN:$NODE:/usr/bin:/bin pnpm_config_fetch_retries=0; cd $W/src && pnpm install --frozen-lockfile --ignore-scripts > $W/install.log 2>&1"
  r=$?
  [ $r = 0 ] && [ -d "$W/src/node_modules/.pnpm/typescript@6.0.3" ] && ok "pnpm (env)" "construit par env seul ($(grep -o 'Packages: +[0-9]*' "$W/install.log"), typescript@6.0.3 installé)" || ok "pnpm (env)" "ÉCHEC ($W/install.log)"
done
