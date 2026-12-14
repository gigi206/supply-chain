#!/usr/bin/env bash
# Répétition générale de la conception Maven (cadrage-maven-binaire.md, « Conception du code » et son additif ; prédictions MR-1
# à MR-5b commitées avant ce banc), à la main, sans closure : réacteur synthétique avec un .mvn vide, sommes écrites comme closure
# (verrou, .pom dérivés à l'empreinte du complément, greffon, dédoublonnées), greffon en tail, environnement de la section 4.
# Usage : bash maven_repetition.sh <exécutable closure (pour closure read seulement)> <dossier de travail neuf>
set -u
B=$1; W=$2
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/parent/.mvn" "$W/canaris" "$W/construction/canari"
M=$HOME/.local/share/mise/installs/aqua-apache-maven/3.10.2/apache-maven-3.10.2
J=/home/linuxbrew/.linuxbrew/bin
HI=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/maven/scenarios/maven_e2e/in
R=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/img/java-e2e
G=$HOME/.cache/supply-chain-argo-l3/remplacant-go/maven-greffon
ICI=$(cd "$(dirname "$0")" && pwd)
V=$(cat "$ICI/maven-greffon.version")
P=org.apache.maven.plugins:maven-dependency-plugin:$V:resolve
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; greffon $V"
(cd "$G/depot" && sha256sum -c --quiet "$ICI/maven-greffon.sha256") || { echo "ARRÊT : greffon non conforme"; exit 1; }
mkdir -p "$W/greffon"; cp -r "$G/depot/." "$W/greffon/"
# agent canari dans le .mvn du parent
cat > "$W/construction/canari/Agent.java" <<'EOF'
package canari;
public class Agent {
  public static void premain(String a) throws Exception { java.nio.file.Files.writeString(java.nio.file.Path.of(a), "agent\n"); }
}
EOF
printf 'Premain-Class: canari.Agent\n' > "$W/construction/manifest"
"$J/javac" -d "$W/construction" "$W/construction/canari/Agent.java" && "$J/jar" cfm "$W/agent.jar" "$W/construction/manifest" -C "$W/construction" canari/Agent.class
printf -- '-javaagent:%s=%s/mr1-agent\n' "$W/agent.jar" "$W/canaris" > "$W/parent/.mvn/jvm.config"
# réacteur + .mvn vide
"$B" read "$HI" '[{"type": "maven"}]' > "$W/closure-read.json"
python3 -I "$ICI/maven_synthetique.py" "$W/closure-read.json" "$W/parent/projet"
mkdir -p "$W/parent/projet/.mvn"
# MR-2 : sommes comme closure
mkdir -p "$W/sommes"
python3 -I - "$W/parent/entrees.json" "$R/complement.json" "$ICI/maven-greffon.sha256" "$W/sommes/checksums.sha256" <<'EOF'
import json, sys
ver = json.load(open(sys.argv[1]))
comp = {u.split("/maven2/", 1)[1]: v["sha256"] for u, v in json.load(open(sys.argv[2])).items()}
der = {}
for p in ver:
    if p.endswith(".jar"):
        d, f = p.rsplit("/", 1); a, v = d.split("/")[-2], d.split("/")[-1]
        q = f"{d}/{a}-{v}.pom"
        if q not in ver and q not in der:
            der[q] = comp.get(q)
sans = [q for q, h in der.items() if h is None]
sommes = {}; contradictions = []
for src in (ver, {q: h for q, h in der.items() if h}, {l.split()[1]: l.split()[0] for l in open(sys.argv[3])}):
    for p, h in src.items():
        if p in sommes and sommes[p] != h:
            contradictions.append(p)
        sommes[p] = h
with open(sys.argv[4], "w") as o:
    for p in sorted(sommes):
        o.write(f"{sommes[p]}  {p}\n")
print(f"MR-2 sommes : verrou {len(ver)}, .pom dérivés {len(der)} (sans complément : {len(sans)}), greffon, total dédoublonné {len(sommes)} ; contradictions : {len(contradictions)}")
EOF
reglages() { printf '<settings xmlns="http://maven.apache.org/SETTINGS/1.2.0"><mirrors><mirror><id>closure</id><mirrorOf>*</mirrorOf><url>%s</url></mirror></mirrors></settings>\n' "$2" > "$1"; }
lance() {  # $1 cas, $2 projet, $3 réglages, $4 réseau (non|oui), $5… variables en plus
  local c=$1 p=$2 s=$3 r=$4; shift 4; mkdir -p "$W/$c.maison" "$W/$c.depot"
  local pre=(unshare -rn); [ "$r" = oui ] && pre=()
  local t0; t0=$(date +%s.%N)
  (cd "$p" && "${pre[@]}" env -i "HOME=$W/$c.maison" "PATH=$M/bin:$J:/usr/bin:/bin" MAVEN_SKIP_RC=1 "MAVEN_BASEDIR=$p" "$@" \
    /usr/bin/strace -f -qq -s 300 -e trace=%file,execve,connect -o "$W/$c.strace" "$M/bin/mvn" -B -ntp -s "$s" \
    "-Dmaven.repo.local=$W/$c.depot" "-Dmaven.repo.local.tail=$W/greffon" \
    -Daether.artifactResolver.postProcessor.trustedChecksums=true \
    -Daether.artifactResolver.postProcessor.trustedChecksums.checksumAlgorithms=SHA-256 \
    -Daether.artifactResolver.postProcessor.trustedChecksums.failIfMissing=true -Daether.trustedChecksumsSource.summaryFile=true \
    "-Daether.trustedChecksumsSource.summaryFile.basedir=$W/sommes" -Daether.trustedChecksumsSource.summaryFile.originAware=false \
    "$P" < /dev/null > "$W/$c.log" 2>&1); local x=$?
  echo "$x $(echo "$(date +%s.%N) - $t0" | bc | cut -c1-6)"
}
erreur() { grep -E '^\[ERROR\]' "$W/$1.log" | grep -v -E 'BUILD FAILURE|FAILURE \[|^\[ERROR\] *$|-e switch|-X switch|Help 1' | head -2 | cut -c1-220 | sed "s#$W#<W>#g; s#$HOME#~#g" | tr '\n' ' '; }
inventaire() {  # $1 dépôt
  find "$1" -type f | sed 's#.*/##' | sed -E 's/.*\.(jar|pom)$/.\1/; s/.*\.(jar|pom)\.(sha1|md5|sha256|sha512)$/.\1.\2/; s/.*\.lastUpdated$/*.lastUpdated/; s/^maven-metadata.*\.xml$/maven-metadata*.xml/' | sort | uniq -c | tr -s ' ' | tr '\n' ';'
}
reglages "$W/settings.xml" "file://$R/nous/deps/maven"

# MR-1 et MR-2 : hors réseau
set -- $(lance mr1 "$W/parent/projet" "$W/settings.xml" non); echo "MR-1/2 hors réseau : code $1 en $2 s ; $(grep -m1 -o 'Loaded [0-9]* trusted checksums' "$W/mr1.log") ; avertissements duplicate : $(grep -c 'duplicate checksums' "$W/mr1.log") ; $(erreur mr1)"
echo "MR-1 agent du .mvn parent : $([ -e "$W/canaris/mr1-agent" ] && echo DÉCLENCHÉ || echo 'non déclenché') ; statx ou ouvertures du .mvn parent : $(grep -c "\"$W/parent/.mvn" "$W/mr1.strace") ; du .mvn vide du projet : $(grep -c "\"$W/parent/projet/.mvn" "$W/mr1.strace")"
echo "   inventaire du dépôt local : $(inventaire "$W/mr1.depot")"

# MR-3 : réseau ouvert, inventaire complet
reglages "$W/settings3.xml" "https://maven-central.storage-download.googleapis.com/maven2"
set -- $(lance mr3 "$W/parent/projet" "$W/settings3.xml" oui); echo "MR-3 réseau ouvert : code $1 en $2 s ; $(erreur mr3)"
echo "   inventaire du dépôt local : $(inventaire "$W/mr3.depot")"
echo "   connect : $(grep -oE 'inet_addr\("[^"]*"\)|inet_pton\(AF_INET6, "[^"]*"' "$W/mr3.strace" | sed 's/.*"\(.*\)".*/\1/' | sort -u | tr '\n' ' ')"

# MR-4 : sonde
mkdir -p "$W/sonde" "$W/sonde.maison"
(cd "$W/sonde" && env -i "HOME=$W/sonde.maison" "PATH=$M/bin:$J:/usr/bin:/bin" MAVEN_SKIP_RC=1 "MAVEN_BASEDIR=$W/sonde" "$M/bin/mvn" -v < /dev/null > "$W/sonde.log" 2>&1); echo "MR-4 sonde : code $? ; $(grep -E '^Apache Maven|^Java version' "$W/sonde.log" | sed "s#$HOME#~#g" | tr '\n' '|')"

# MR-5a : ${env.X} dans l'adresse du miroir
printf '<settings xmlns="http://maven.apache.org/SETTINGS/1.2.0"><mirrors><mirror><id>closure</id><mirrorOf>*</mirrorOf><url>file://${env.CANARI_MIROIR}</url></mirror></mirrors></settings>\n' > "$W/settings5a.xml"
set -- $(lance mr5a "$W/parent/projet" "$W/settings5a.xml" non "CANARI_MIROIR=$R/nous/deps/maven"); echo "MR-5a \${env.X} dans le miroir : code $1 ; $(erreur mr5a)"
# MR-5b : ${env.X} dans une version de dépendance
mkdir -p "$W/p5b/.mvn"
printf '<project xmlns="http://maven.apache.org/POM/4.0.0"><modelVersion>4.0.0</modelVersion><groupId>closure.synthetique</groupId><artifactId>p5b</artifactId><version>0</version><packaging>pom</packaging><dependencies><dependency><groupId>aopalliance</groupId><artifactId>aopalliance</artifactId><version>${env.CANARI_VERSION}</version><exclusions><exclusion><groupId>*</groupId><artifactId>*</artifactId></exclusion></exclusions></dependency></dependencies></project>\n' > "$W/p5b/pom.xml"
set -- $(lance mr5b "$W/p5b" "$W/settings.xml" non CANARI_VERSION=1.0); echo "MR-5b \${env.X} dans une version : code $1 ; aopalliance-1.0.jar tiré : $([ -f "$W/mr5b.depot/aopalliance/aopalliance/1.0/aopalliance-1.0.jar" ] && echo oui || echo non) ; $(erreur mr5b)"
(cd "$R/nous/deps/maven" && sha256sum -c "$R/nous/maven-sommes/checksums.sha256" 2>/dev/null | grep -c ': OK$' | sed 's/^/nous après le banc : /; s/$/ OK sur 1008/')
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
