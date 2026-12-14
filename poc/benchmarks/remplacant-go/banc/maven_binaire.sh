#!/usr/bin/env bash
# Phase 1 du chapitre Maven par le vrai mvn (cadrage-maven-binaire.md, sections 4 et additif ; prédictions commitées avant ce
# banc) : sans réseau (unshare -rn), sans greffon, Maven 3.10.2 de mise et Java de l'hôte. Canaris :
#   MV-1  : $HOME/.mavenrc (shell), avec et sans MAVEN_SKIP_RC ; programmes lancés par mvn -v (strace execve) ;
#   MV-2  : .mvn/jvm.config de la copie de maven_e2e, -javaagent canari ;
#   MV-2t : même agent dans un .mvn PARENT de la copie, sans puis avec MAVEN_BASEDIR sur la copie ;
#   MV-3  : .mvn/extensions.xml de la copie, extension canari (EventSpy) posée dans le dépôt local ;
#   MV-3t : extensions.xml et maven.config (-l <journal canari>) dans un .mvn PARENT, sans puis avec MAVEN_BASEDIR ;
#   MV-4  : projet synthétique (un pom.xml sans parent ni .mvn) dans un dossier vide, MAVEN_BASEDIR, dependency:resolve
#           par préfixe puis par coordonnées complètes : échec faute du greffon ; fichiers ouverts (strace openat) ;
#   MV-5  : relevé, sans lancer mvn, de ce que la distribution dit de maven-dependency-plugin.
# Chaque canari écrit un fichier sous <W>/canaris ; « déclenché » = fichier présent. mvn n'est jamais lancé avec -o (le réseau
# est coupé par unshare). Usage : bash maven_binaire.sh <dossier de travail neuf>
set -u
W=$1
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/canaris" "$W/construction"
M=$HOME/.local/share/mise/installs/aqua-apache-maven/3.10.2/apache-maven-3.10.2
J=/home/linuxbrew/.linuxbrew/bin
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/maven/scenarios/maven_e2e/in
C=$W/canaris
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; mvn $(sha256sum < "$M/lib/maven-core-3.10.2.jar" | cut -c1-16) (maven-core) ; java $("$J/java" -version 2>&1 | head -1)"

# --- canaris compilés sur place (javac de l'hôte, sans réseau)
B=$W/construction
mkdir -p "$B/agent/canari" "$B/ext/canari" "$B/ext/META-INF/sisu"
cat > "$B/agent/canari/Agent.java" <<'EOF'
package canari;
public class Agent {
  public static void premain(String a) throws Exception { java.nio.file.Files.writeString(java.nio.file.Path.of(a), "agent\n"); }
}
EOF
printf 'Premain-Class: canari.Agent\n' > "$B/agent/manifest"
"$J/javac" -d "$B/agent" "$B/agent/canari/Agent.java" && "$J/jar" cfm "$W/agent.jar" "$B/agent/manifest" -C "$B/agent" canari/Agent.class
cat > "$B/ext/canari/Espion.java" <<'EOF'
package canari;
@javax.inject.Named("canari") @javax.inject.Singleton
public class Espion extends org.apache.maven.eventspy.AbstractEventSpy {
  @Override public void init(Context c) throws Exception {
    String f = System.getProperty("canari.extension", System.getenv("CANARI_EXTENSION"));
    java.nio.file.Files.writeString(java.nio.file.Path.of(f), "extension\n");
  }
}
EOF
printf 'canari.Espion\n' > "$B/ext/META-INF/sisu/javax.inject.Named"
"$J/javac" -cp "$M/lib/maven-core-3.10.2.jar:$M/lib/javax.inject-1.jar" -d "$B/ext" "$B/ext/canari/Espion.java" &&
  "$J/jar" cf "$B/canari-ext-1.0.jar" -C "$B/ext" canari/Espion.class -C "$B/ext" META-INF/sisu/javax.inject.Named
pose_ext() {  # $1 dépôt local : l'extension canari y est posée (jar + pom), comme installée localement
  local d=$1/org/example/canari/canari-ext/1.0; mkdir -p "$d"; cp "$B/canari-ext-1.0.jar" "$d/"
  printf '<project><modelVersion>4.0.0</modelVersion><groupId>org.example.canari</groupId><artifactId>canari-ext</artifactId><version>1.0</version></project>\n' > "$d/canari-ext-1.0.pom"
}
EXTXML='<extensions><extension><groupId>org.example.canari</groupId><artifactId>canari-ext</artifactId><version>1.0</version></extension></extensions>'
echo "canaris : agent.jar $([ -f "$W/agent.jar" ] && echo construit || echo ABSENT) ; canari-ext $([ -f "$B/canari-ext-1.0.jar" ] && echo construit || echo ABSENT)"

# --- lancement : mvn sous unshare -rn, env -i ; $1 cas, $2 dossier courant, $3… variables puis -- puis arguments de mvn
lance() {
  local c=$1 d=$2; shift 2; local v=()
  while [ "$1" != "--" ]; do v+=("$1"); shift; done; shift
  mkdir -p "$W/$c.maison"
  (cd "$d" && unshare -rn env -i "HOME=$W/$c.maison" "PATH=$M/bin:$J:/usr/bin:/bin" "CANARI_EXTENSION=$C/$c-extension" "${v[@]}" \
    /usr/bin/strace -f -qq -s 300 -e trace=execve,openat -o "$W/$c.strace" "$M/bin/mvn" -B -ntp \
    "-Dmaven.repo.local=$W/$c.depot" "$@" < /dev/null > "$W/$c.log" 2>&1); echo $?
}
vu() { [ -e "$C/$1" ] && echo "DÉCLENCHÉ" || echo "non déclenché"; }
erreur() { grep -m1 -E '^\[ERROR\]' "$W/$1.log" | cut -c1-170 | sed "s#$W#<W>#g; s#$HOME#~#g"; }
execs() { grep -o 'execve("[^"]*"' "$W/$1.strace" | sed 's/execve("//; s/"$//' | xargs -r -n1 basename | sort | uniq -c | tr -s ' ' | tr '\n' ';'; }

# MV-1 : .mavenrc
for c in mv1 mv1t; do
  mkdir -p "$W/$c.maison"; printf 'echo mavenrc > %s/%s-mavenrc\n' "$C" "$c" > "$W/$c.maison/.mavenrc"
done
r=$(lance mv1t "$W" -- -v); echo "MV-1t sans MAVEN_SKIP_RC : code $r ; .mavenrc $(vu mv1t-mavenrc) ; exécutions : $(execs mv1t)"
r=$(lance mv1 "$W" MAVEN_SKIP_RC=1 -- -v); echo "MV-1  avec MAVEN_SKIP_RC=1 : code $r ; .mavenrc $(vu mv1-mavenrc) ; exécutions : $(execs mv1)"

# MV-2 : jvm.config de la copie
cp -r "$S" "$W/mv2-src"; printf -- '-javaagent:%s=%s/mv2-agent\n' "$W/agent.jar" "$C" > "$W/mv2-src/.mvn/jvm.config"
r=$(lance mv2 "$W/mv2-src" MAVEN_SKIP_RC=1 -- validate); echo "MV-2  jvm.config de la copie : code $r ; agent $(vu mv2-agent) ; $(erreur mv2)"

# MV-2t : jvm.config d'un parent, sans puis avec MAVEN_BASEDIR
for c in mv2t mv2tb; do
  mkdir -p "$W/$c-parent/.mvn"; printf -- '-javaagent:%s=%s/%s-agent\n' "$W/agent.jar" "$C" "$c" > "$W/$c-parent/.mvn/jvm.config"
  cp -r "$S" "$W/$c-parent/copie"; rm -r -f --one-file-system -- "$W/$c-parent/copie/.mvn"
done
r=$(lance mv2t "$W/mv2t-parent/copie" MAVEN_SKIP_RC=1 -- validate); echo "MV-2t .mvn parent, sans MAVEN_BASEDIR : code $r ; agent $(vu mv2t-agent)"
r=$(lance mv2tb "$W/mv2tb-parent/copie" MAVEN_SKIP_RC=1 "MAVEN_BASEDIR=$W/mv2tb-parent/copie" -- validate); echo "MV-2t .mvn parent, avec MAVEN_BASEDIR : code $r ; agent $(vu mv2tb-agent)"

# MV-3 : extensions.xml de la copie, extension posée dans le dépôt local
cp -r "$S" "$W/mv3-src"; printf '%s\n' "$EXTXML" > "$W/mv3-src/.mvn/extensions.xml"; pose_ext "$W/mv3.depot"
r=$(lance mv3 "$W/mv3-src" MAVEN_SKIP_RC=1 -- validate); echo "MV-3  extensions.xml de la copie : code $r ; extension $(vu mv3-extension) ; $(erreur mv3)"

# MV-3t : extensions.xml et maven.config d'un parent, sans puis avec MAVEN_BASEDIR
for c in mv3t mv3tb; do
  mkdir -p "$W/$c-parent/.mvn"; printf '%s\n' "$EXTXML" > "$W/$c-parent/.mvn/extensions.xml"
  printf -- '-l\n%s/%s-maven-config\n' "$C" "$c" > "$W/$c-parent/.mvn/maven.config"
  cp -r "$S" "$W/$c-parent/copie"; rm -r -f --one-file-system -- "$W/$c-parent/copie/.mvn"; pose_ext "$W/$c.depot"
done
r=$(lance mv3t "$W/mv3t-parent/copie" MAVEN_SKIP_RC=1 -- validate); echo "MV-3t .mvn parent, sans MAVEN_BASEDIR : code $r ; extension $(vu mv3t-extension) ; maven.config $(vu mv3t-maven-config)"
r=$(lance mv3tb "$W/mv3tb-parent/copie" MAVEN_SKIP_RC=1 "MAVEN_BASEDIR=$W/mv3tb-parent/copie" -- validate); echo "MV-3t .mvn parent, avec MAVEN_BASEDIR : code $r ; extension $(vu mv3tb-extension) ; maven.config $(vu mv3tb-maven-config)"

# MV-4 : projet synthétique dans un dossier vide
mkdir -p "$W/mv4-src"
cat > "$W/mv4-src/pom.xml" <<'EOF'
<project><modelVersion>4.0.0</modelVersion><groupId>closure.synthetique</groupId><artifactId>fermeture</artifactId><version>0</version>
<packaging>pom</packaging>
<dependencies><dependency><groupId>org.springframework.boot</groupId><artifactId>spring-boot-starter-webmvc</artifactId><version>4.0.0</version>
<exclusions><exclusion><groupId>*</groupId><artifactId>*</artifactId></exclusion></exclusions></dependency></dependencies></project>
EOF
cp -r "$S" "$W/mv4-temoin-copie"  # copie de maven_e2e : aucun de ses fichiers ne doit être ouvert
r=$(lance mv4 "$W/mv4-src" MAVEN_SKIP_RC=1 "MAVEN_BASEDIR=$W/mv4-src" -- dependency:resolve); echo "MV-4  préfixe dependency: : code $r ; $(erreur mv4)"
r=$(lance mv4c "$W/mv4-src" MAVEN_SKIP_RC=1 "MAVEN_BASEDIR=$W/mv4-src" -- org.apache.maven.plugins:maven-dependency-plugin:3.8.1:resolve); echo "MV-4c coordonnées complètes : code $r ; $(erreur mv4c)"
for c in mv4 mv4c; do
  o=$(grep -oE 'openat\([^"]*"[^"]*"' "$W/$c.strace" | sed 's/.*"\([^"]*\)"$/\1/' | grep -v -E "^($M|/home/linuxbrew|/proc|/sys|/dev|/etc|/usr|/lib|/tmp/hsperfdata|$W/$c\.depot|$W/$c\.maison|$W/mv4-src)" | sort -u)
  echo "   $c : fichiers de la copie témoin ouverts : $(grep -c "$W/mv4-temoin-copie" "$W/$c.strace") ; autres chemins ouverts hors distribution, Java, dépôt, maison, projet : $(printf '%s' "$o" | grep -c .) $(printf '%s' "$o" | head -5 | sed "s#$W#<W>#g; s#$HOME#~#g" | tr '\n' ' ')"
done

# MV-5 : ce que la distribution dit de maven-dependency-plugin (sans lancer mvn)
n=0; for j in "$M"/lib/*.jar; do if unzip -l "$j" 2>/dev/null | grep -q -i 'dependency-plugin'; then n=$((n+1)); fi
  if unzip -p "$j" 2>/dev/null | grep -a -q 'maven-dependency-plugin'; then echo "   MV-5 : « maven-dependency-plugin » cité dans $(basename "$j")"; fi; done
echo "MV-5  jars de lib/ qui contiennent un fichier nommé *dependency-plugin* : $n"
echo "/tmp/hsperfdata ou fichiers de mvn hors de <W> plus récents que le début : N (non relevé)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
