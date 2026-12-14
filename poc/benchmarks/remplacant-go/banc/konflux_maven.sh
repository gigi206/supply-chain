#!/usr/bin/env bash
# Banc Maven par la CLI hermeto de closure, conduite par konflux-build-cli : maven_e2e du corpus de Hermeto (type x-maven),
# complément du premier banc posé dans les sources sous le nom fixe closure-supplement.json (choix du propriétaire du 04/12/2026).
# La sortie est écrite dans cachi2/output, puis déplacée vers le point de montage annoncé (KBC_PD_OUTPUT_DIR_MOUNT_POINT, un
# autre dossier de l'hôte) : la construction (mvn package, hors réseau) ne voit plus le chemin d'écriture. Puis témoin : un jar
# embarqué, changé après generate-env, doit être refusé par les sommes de confiance de MAVEN_ARGS.
# Usage : bash konflux_maven.sh <dossier contenant l'exécutable hermeto> <dossier de travail neuf>
set -u
H=$1; W=$2
O=$HOME/.cache/supply-chain-poc/outils
KBC=$O/konflux-build-cli/bin/konflux-build-cli
MVN=$HOME/.local/share/mise/installs/aqua-apache-maven/3.10.2/apache-maven-3.10.2/bin
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/maven/scenarios/maven_e2e/in
mkdir -p "$W/maison" "$W/bin" "$W/monte"
ln -s "$H/hermeto" "$W/bin/hermeto"
cp -r "$S" "$W/source"
cp "$HOME/.cache/supply-chain-argo-l3/fermetures/reel/img/java-e2e/complement.json" "$W/source/closure-supplement.json"
(cd "$W/source" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
  git -c user.name=bench -c user.email=bench@example.org commit -q -m maven)
M=$W/monte/output
# Maven par le vrai mvn (cadrage-maven-binaire.md) : mvn et Java pour le binaire appelé hermeto, greffon épinglé
env -i HOME="$W/maison" PATH="$W/bin:$MVN:/usr/bin:/bin" JAVA_HOME=/home/linuxbrew/.linuxbrew/Cellar/openjdk/27.0.1.1/libexec \
  CLOSURE_MAVEN_PLUGINS="$HOME/.cache/supply-chain-argo-l3/remplacant-go/maven-greffon/depot" KBC_LOG_LEVEL=info KBC_PD_INPUT='{"type": "x-maven"}' KBC_PD_SOURCE_DIR="$W/source" \
  KBC_PD_OUTPUT_DIR="$W/cachi2/output" KBC_PD_SBOM_FORMAT=spdx KBC_PD_MODE=strict KBC_PD_OUTPUT_DIR_MOUNT_POINT="$M" \
  KBC_PD_ENV_FILES="$W/cachi2/prefetch.env $W/cachi2/prefetch-env.json" KBC_PD_ENABLE_PACKAGE_REGISTRY_PROXY=false \
  "$KBC" prefetch-dependencies > "$W/kbc.log" 2>&1
echo "prefetch : code $? ; $(grep -o 'supplement read[^"]*' "$W/kbc.log" | head -1 | sed "s#$W/##")"
mv "$W/cachi2/output" "$M"
echo "chemin d'écriture encore présent dans la sortie déplacée : $(grep -rlF "$W/cachi2/output" "$M" | wc -l) fichiers"
for cas in sain temoin; do
  if [ $cas = temoin ]; then python3 -I - "$W/source/target/demo-0.0.1-SNAPSHOT.jar" "$M/deps/maven" <<'EOF'
import sys, zipfile, hashlib, pathlib
with zipfile.ZipFile(sys.argv[1]) as z:
    dedans = {pathlib.PurePosixPath(i.filename).name: hashlib.sha256(z.read(i)).hexdigest() for i in z.infolist() if i.filename.endswith(".jar")}
c = [p for p in pathlib.Path(sys.argv[2]).rglob("*.jar") if dedans.get(p.name) == hashlib.sha256(p.read_bytes()).hexdigest()]
p = max(c, key=lambda p: p.stat().st_size)
b = p.read_bytes(); p.unlink(); p.write_bytes(b)
with zipfile.ZipFile(p, "a") as z:
    z.writestr("ALTERED.txt", "altered")
print(f"maven témoin : {p.name} changé")
EOF
  rm -rf "$W/source/target" "$M/closure-env/maven/repository"; fi
  unshare -rn bash -c ". $W/cachi2/prefetch.env; export HOME=$W/maison PATH=$MVN:/home/linuxbrew/.linuxbrew/bin:/usr/bin:/bin; cd $W/source && mvn -B -ntp -Dmaven.test.skip=true package > $W/mvn-$cas.log 2>&1"
  r=$?
  if [ $cas = sain ]; then echo "maven : code $r ; $(grep -o 'Loaded [0-9]* trusted checksums' "$W/mvn-$cas.log") ; $(grep -o 'BUILD [A-Z]*' "$W/mvn-$cas.log")"
  else grep -q 'Checksum validation failed' "$W/mvn-$cas.log" && echo "maven témoin : refus (Checksum validation failed)" || echo "maven témoin : NON VU"; fi
done
