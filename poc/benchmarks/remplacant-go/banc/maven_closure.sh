#!/usr/bin/env bash
# Banc du chapitre Maven par le vrai mvn (cadrage-maven-binaire.md, prédictions des bancs commitées avant), sur le binaire :
#   MC1  : closure fetch de maven_e2e (réseau ouvert, complément de java-e2e), sortie sous un .mvn canari (MV-13), .m2 sondés ;
#   MC2  : façade (le binaire appelé hermeto), fetch-deps x-maven, complément closure-supplement.json dans les sources ;
#   MC3  : greffon changé ; MC4 : sans complément ; MC5 : deux bases ; MC6 et MC7 : enveloppe de mvn qui change ou ajoute un
#          fichier du dépôt local ; MC8 : cale de mise ; MC9 : .tmp-maven absent après chaque cas ; MC10 : version ${env.HOME}.
# Usage : bash maven_closure.sh <exécutable closure> <le même, appelé hermeto> <dossier de travail neuf>
set -u
B=$1; H=$2; W=$3
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/canaris" "$W/construction/canari"
MV=$HOME/.local/share/mise/installs/aqua-apache-maven/3.10.2/apache-maven-3.10.2/bin
JH=/home/linuxbrew/.linuxbrew/Cellar/openjdk/27.0.1.1/libexec
J=/home/linuxbrew/.linuxbrew/bin
G=$HOME/.cache/supply-chain-argo-l3/remplacant-go/maven-greffon/depot
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/maven/scenarios/maven_e2e/in
C=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/img/java-e2e/complement.json
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; closure $(sha256sum "$B" | cut -c1-16)"
# agent canari (MV-13) dans le .mvn d'un parent de la sortie de MC1
cat > "$W/construction/canari/Agent.java" <<'EOF'
package canari;
public class Agent {
  public static void premain(String a) throws Exception { java.nio.file.Files.writeString(java.nio.file.Path.of(a), "agent\n"); }
}
EOF
printf 'Premain-Class: canari.Agent\n' > "$W/construction/manifest"
"$J/javac" -d "$W/construction" "$W/construction/canari/Agent.java" && "$J/jar" cfm "$W/agent.jar" "$W/construction/manifest" -C "$W/construction" canari/Agent.class
mkdir -p "$W/parent/.mvn"; printf -- '-javaagent:%s=%s/mc1-agent\n' "$W/agent.jar" "$W/canaris" > "$W/parent/.mvn/jvm.config"
cf() {  # $1 nom, $2 sortie, $3 sources, $4… variables en plus puis -- puis options de closure fetch
  local n=$1 o=$2 s=$3; shift 3; local v=()
  while [ "$1" != "--" ]; do v+=("$1"); shift; done; shift
  mkdir -p "$W/$n-maison"
  env -i "HOME=$W/$n-maison" "PATH=$MV:/usr/bin:/bin" "JAVA_HOME=$JH" "CLOSURE_MAVEN_PLUGINS=$G" "${v[@]}" \
    /usr/bin/strace -f -qq -s 300 -e trace=%file,execve -o "$W/$n.strace" timeout 900 "$B" fetch "$s" "$o" '[{"type": "maven"}]' "$@" > "$W/$n.log" 2>&1
}
mvns() { grep -cE 'execve\("[^"]*/mvn", ' "$W/$1.strace"; }
resume() {  # $1 nom, $2 sortie, $3 code
  echo "$1 : code $3 ; $(grep -m1 -oE '^[0-9]+ files, .*' "$W/$1.log") ; deps/maven : $(find "$2/deps/maven" -type f 2>/dev/null | wc -l) ; lancements de mvn : $(mvns "$1") ; .tmp-maven restants : $(find "$2" -maxdepth 1 -name .tmp-maven 2>/dev/null | wc -l) ; refus : $(grep -m1 -oE 'refused: .*' "$W/$1.log" | sed "s#$W#<W>#g; s#$HOME#~#g" | cut -c1-230)"
}
src() { cp -r "$S" "$W/$1-src"; }

# MC1 : sortie sous le .mvn canari
src mc1; cf mc1 "$W/parent/mc1.out" "$W/mc1-src" -- --supplement "$C"; resume mc1 "$W/parent/mc1.out" $?
echo "   empreinte globale de deps/ : $( (cd "$W/parent/mc1.out" && find deps -type f | LC_ALL=C sort | xargs sha256sum) | sha256sum | cut -c1-16) (attendue 981321dae8f7ca33)"
echo "   MV-13 agent : $([ -e "$W/canaris/mc1-agent" ] && echo DÉCLENCHÉ || echo 'non déclenché') ; accès au .mvn parent : $(grep -c "\"$W/parent/.mvn" "$W/mc1.strace") ; .m2 sondés : $(grep -o '"[^"]*\.m2/[^"]*"' "$W/mc1.strace" | sort -u | sed "s#$W#<W>#g" | tr '\n' ' ')"
echo "   programmes lancés : $(grep -o 'execve("[^"]*"' "$W/mc1.strace" | sed 's/execve("//; s/"$//' | xargs -r -n1 basename | sort | uniq -c | tr -s ' ' | tr '\n' ';')"

# MC2 : façade
src mc2; cp "$C" "$W/mc2-src/closure-supplement.json"; mkdir -p "$W/mc2-maison"
env -i "HOME=$W/mc2-maison" "PATH=$MV:/usr/bin:/bin" "JAVA_HOME=$JH" "CLOSURE_MAVEN_PLUGINS=$G" timeout 900 "$H" fetch-deps '{"type": "x-maven"}' \
  --source "$W/mc2-src" --output "$W/mc2.out" > "$W/mc2.log" 2>&1; r=$?
echo "MC2 façade : code $r ; deps/maven : $(find "$W/mc2.out/deps/maven" -type f 2>/dev/null | wc -l) ; .tmp-maven restants : $(find "$W/mc2.out" -maxdepth 1 -name .tmp-maven | wc -l) ; $(grep -m1 -iE 'error|refus' "$W/mc2.log" | cut -c1-160)"

# MC3 : greffon changé
mkdir -p "$W/greffon-change"; cp -r "$G/." "$W/greffon-change/"
f=$(find "$W/greffon-change" -name 'plexus-utils-*.jar' | head -1); printf x >> "$f"
src mc3; cf mc3 "$W/mc3.out" "$W/mc3-src" "CLOSURE_MAVEN_PLUGINS=$W/greffon-change" -- --supplement "$C"; resume mc3 "$W/mc3.out" $?

# MC4 : sans complément
src mc4; cf mc4 "$W/mc4.out" "$W/mc4-src" --; resume mc4 "$W/mc4.out" $?

# MC5 : deux bases (parent du pom du projet passé sur repo1.maven.org)
src mc5; python3 -I - "$W/mc5-src/lockfile.json" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1]))
p = d["pom"]["parent"]
p["resolved"] = p["resolved"].replace("https://maven-central.storage-download.googleapis.com/", "https://repo1.maven.org/")
json.dump(d, open(sys.argv[1], "w"), indent=2)
EOF
cf mc5 "$W/mc5.out" "$W/mc5-src" -- --supplement "$C"; resume mc5 "$W/mc5.out" $?

# MC6, MC7 : enveloppe de mvn
enveloppe() {  # $1 dossier apache-maven-*, $2 action shell sur le dépôt local $d
  mkdir -p "$1/bin"
  cat > "$1/bin/mvn" <<EOF
#!/bin/bash
"$MV/mvn" "\$@"; rc=\$?
d=
for a in "\$@"; do case \$a in -Dmaven.repo.local=*) d=\${a#*=};; esac; done
if [ -n "\$d" ]; then $2; fi
exit \$rc
EOF
  chmod +x "$1/bin/mvn"
}
enveloppe "$W/apache-maven-change" 'printf x >> "$d/aopalliance/aopalliance/1.0/aopalliance-1.0.jar"'
enveloppe "$W/apache-maven-ajout" 'mkdir -p "$d/g/z/1" && echo z > "$d/g/z/1/z-1.jar"'
src mc6; cf mc6 "$W/mc6.out" "$W/mc6-src" "CLOSURE_MAVEN=$W/apache-maven-change/bin/mvn" -- --supplement "$C"; resume mc6 "$W/mc6.out" $?
src mc7; cf mc7 "$W/mc7.out" "$W/mc7-src" "CLOSURE_MAVEN=$W/apache-maven-ajout/bin/mvn" -- --supplement "$C"; resume mc7 "$W/mc7.out" $?

# MC8 : cale de mise
src mc8; cf mc8 "$W/mc8.out" "$W/mc8-src" "CLOSURE_MAVEN=$HOME/.local/share/mise/shims/mvn" -- --supplement "$C"; resume mc8 "$W/mc8.out" $?

# MC10 : version ${env.HOME}
src mc10; python3 -I - "$W/mc10-src/lockfile.json" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1]))
x = d["dependencies"][0]
v = x["version"]
x["resolved"] = x["resolved"].replace("/" + v + "/", "/${env.HOME}/").replace("-" + v + ".", "-${env.HOME}.")
x["version"] = x["selectedVersion"] = "${env.HOME}"
json.dump(d, open(sys.argv[1], "w"), indent=2)
EOF
cf mc10 "$W/mc10.out" "$W/mc10-src" -- --supplement "$C"; resume mc10 "$W/mc10.out" $?
echo "   MC10 refus de l'entrée (closure.json) : $(grep -o 'coordinates not in a plain form' "$W/mc10.out/closure.json" | head -1)"
echo "MC9 .tmp-maven restants (tous les cas) : $(find "$W" -name .tmp-maven | wc -l)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
