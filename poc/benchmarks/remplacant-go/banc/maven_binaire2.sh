#!/usr/bin/env bash
# Phase 2 du chapitre Maven par le vrai mvn (cadrage-maven-binaire.md, prédictions de la phase 2 et additif du conseiller,
# commités avant ce banc), sous unshare -rn : M-B' (réacteur synthétique, un lancement) sur le miroir file:// de la fermeture
# java-e2e du premier banc, greffon posé d'avance depuis la liste du tirage, sommes de confiance failIfMissing (1008 + greffon) ;
# MV-4r (projet sous un .mvn canari, MAVEN_BASEDIR), MV-6, MV-6b, MV-6c (face au verrou et au complément), demandes en échec,
# MV-7 (jar changé dans une copie du miroir), MV-8 (classes chargées), MV-9 (M-C : 20 dependency:get). Puis contrôle de nous.
# Usage : bash maven_binaire2.sh <exécutable closure> <dossier de travail neuf>
set -u
B=$1; W=$2
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/parent/.mvn" "$W/canaris" "$W/construction/canari"
M=$HOME/.local/share/mise/installs/aqua-apache-maven/3.10.2/apache-maven-3.10.2
J=/home/linuxbrew/.linuxbrew/bin
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/maven/scenarios/maven_e2e/in
R=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/img/java-e2e
N=$R/nous
G=$HOME/.cache/supply-chain-argo-l3/remplacant-go/maven-greffon
ICI=$(cd "$(dirname "$0")" && pwd)
V=$(cat "$ICI/maven-greffon.version")
P=org.apache.maven.plugins:maven-dependency-plugin:$V
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; closure $(sha256sum "$B" | cut -c1-16) ; greffon $V"
# greffon : la liste commitée doit être celle du cache
(cd "$G/depot" && sha256sum -c --quiet "$ICI/maven-greffon.sha256") && echo "greffon : $(wc -l < "$ICI/maven-greffon.sha256") fichiers conformes à la liste" || { echo "ARRÊT : greffon non conforme"; exit 1; }
# agent canari (MV-4r), comme la phase 1
cat > "$W/construction/canari/Agent.java" <<'EOF'
package canari;
public class Agent {
  public static void premain(String a) throws Exception { java.nio.file.Files.writeString(java.nio.file.Path.of(a), "agent\n"); }
}
EOF
printf 'Premain-Class: canari.Agent\n' > "$W/construction/manifest"
"$J/javac" -d "$W/construction" "$W/construction/canari/Agent.java" && "$J/jar" cfm "$W/agent.jar" "$W/construction/manifest" -C "$W/construction" canari/Agent.class
printf -- '-javaagent:%s=%s/mv4r-agent\n' "$W/agent.jar" "$W/canaris" > "$W/parent/.mvn/jvm.config"
# projet synthétique sous le .mvn canari
"$B" read "$S" '[{"type": "maven"}]' > "$W/closure-read.json"
python3 -I "$ICI/maven_synthetique.py" "$W/closure-read.json" "$W/parent/projet"
# sommes de confiance : fermeture du premier banc + greffon
mkdir -p "$W/sommes"; cat "$N/maven-sommes/checksums.sha256" "$ICI/maven-greffon.sha256" > "$W/sommes/checksums.sha256"
reglages() {  # $1 fichier, $2 miroir
  printf '<settings xmlns="http://maven.apache.org/SETTINGS/1.2.0"><mirrors><mirror><id>miroir</id><mirrorOf>*</mirrorOf><url>file://%s</url></mirror></mirrors></settings>\n' "$2" > "$1"
}
reglages "$W/settings.xml" "$N/deps/maven"
depot() { mkdir -p "$1"; cp -r "$G/depot/." "$1/"; }
TC="-Daether.artifactResolver.postProcessor.trustedChecksums=true -Daether.artifactResolver.postProcessor.trustedChecksums.checksumAlgorithms=SHA-256 -Daether.artifactResolver.postProcessor.trustedChecksums.failIfMissing=true -Daether.trustedChecksumsSource.summaryFile=true -Daether.trustedChecksumsSource.summaryFile.basedir=$W/sommes -Daether.trustedChecksumsSource.summaryFile.originAware=false"
lance() {  # $1 cas, $2 dossier du projet, $3 réglages, $4 dépôt local, $5… arguments de mvn
  local c=$1 p=$2 s=$3 d=$4; shift 4; mkdir -p "$W/$c.maison"
  local t0; t0=$(date +%s.%N)
  # shellcheck disable=SC2086
  (cd "$p" && unshare -rn env -i "HOME=$W/$c.maison" "PATH=$M/bin:$J:/usr/bin:/bin" MAVEN_SKIP_RC=1 "MAVEN_BASEDIR=$p" \
    "MAVEN_OPTS=-Xlog:class+load:file=$W/$c.classes" \
    /usr/bin/strace -f -qq -s 300 -e trace=%file,execve,connect -o "$W/$c.strace" "$M/bin/mvn" -B -ntp -s "$s" "-Dmaven.repo.local=$d" \
    $TC "$@" < /dev/null > "$W/$c.log" 2>&1); local r=$?
  echo "$r $(echo "$(date +%s.%N) - $t0" | bc | cut -c1-6)"
}
execs() { grep -o 'execve("[^"]*"' "$W/$1.strace" | sed 's/execve("//; s/"$//' | xargs -r -n1 basename | sort | uniq -c | tr -s ' ' | tr '\n' ';'; }
erreur() { grep -E '^\[ERROR\]' "$W/$1.log" | grep -v -E 'BUILD FAILURE|^\[ERROR\] *$|re-run|Re-run|Help 1|full stack|-X switch' | head -2 | cut -c1-230 | sed "s#$W#<W>#g; s#$HOME#~#g" | tr '\n' ' '; }

# MV-6 et MV-4r
depot "$W/m6.depot"
set -- $(lance m6 "$W/parent/projet" "$W/settings.xml" "$W/m6.depot" "$P:resolve")
echo "MV-6  M-B' : code $1 en $2 s ; $(grep -m1 -o 'Loaded [0-9]* trusted checksums' "$W/m6.log") ; $(grep -c 'Building ' "$W/m6.log") projets construits ; $(erreur m6)"
echo "   programmes lancés : $(execs m6)"
echo "MV-6b connexions réseau tentées (connect inet) : $(grep -cE 'connect\([0-9]+, \{sa_family=AF_INET6?' "$W/m6.strace")"
echo "MV-4r agent du .mvn parent : $([ -e "$W/canaris/mv4r-agent" ] && echo DÉCLENCHÉ || echo 'non déclenché') ; ouvertures ou stat de $W/parent/.mvn : $(grep -c "\"$W/parent/.mvn" "$W/m6.strace")" | sed "s#$W#<W>#g"
python3 -I - "$W/m6.depot" "$W/parent/entrees.json" "$R/complement.json" "$ICI/maven-greffon.sha256" <<'EOF'
import hashlib, json, pathlib, sys
from collections import Counter
d = pathlib.Path(sys.argv[1]); ver = json.loads(pathlib.Path(sys.argv[2]).read_text())
comp = {u.split("/maven2/", 1)[1]: v["sha256"] for u, v in json.loads(pathlib.Path(sys.argv[3]).read_text()).items()}
gref = {l.split()[1]: l.split()[0] for l in pathlib.Path(sys.argv[4]).read_text().splitlines()}
c = Counter(); autres = Counter(); horsliste = []
for f in sorted(d.rglob("*")):
    if not f.is_file():
        continue
    r = f.relative_to(d).as_posix()
    if not (r.endswith(".jar") or r.endswith(".pom")):
        autres[f.name if f.name in ("_remote.repositories", "resolver-status.properties") else f.suffix] += 1
        continue
    h = hashlib.sha256(f.read_bytes()).hexdigest()
    if r in ver:
        c["verrou " + r[-3:] + (" égal" if ver[r] == h else " DIFFÉRENT")] += 1
    elif r in comp:
        c["complément pom" + (" égal" if comp[r] == h else " DIFFÉRENT")] += 1
    elif r in gref:
        c["greffon" + (" égal" if gref[r] == h else " DIFFÉRENT")] += 1
    else:
        horsliste.append(r)
manque = [r for r in ver if not (d / r).is_file()]
print("MV-6c dépôt local :", dict(sorted(c.items())), "; entrées du verrou absentes :", len(manque), manque[:3],
      "; .jar/.pom hors verrou, complément et greffon :", len(horsliste), horsliste[:5], "; autres fichiers :", dict(autres))
print("   complément : %d .pom tirés sur %d" % (c["complément pom égal"] + c["complément pom DIFFÉRENT"], len(comp)))
EOF
python3 -I - "$W/m6.strace" "$N/deps/maven" <<'EOF'
import re, sys
from collections import Counter
m = sys.argv[2].rstrip("/") + "/"
manque = set()
for l in open(sys.argv[1], errors="replace"):
    if "ENOENT" in l and m in l:
        x = re.search(r'"(' + re.escape(m) + r'[^"]*)"', l)
        if x:
            manque.add(x.group(1)[len(m):])
c = Counter(p.rsplit("/", 1)[-1].split(".")[-1] if "." in p.rsplit("/", 1)[-1] else "(dossier)" for p in manque)
print("demandes en échec sous le miroir (ENOENT) :", len(manque), dict(c), sorted(manque)[:6])
EOF
python3 -I - "$W/m6.classes" "$W/m6.depot" "$ICI/maven-greffon.sha256" "$M" <<'EOF'
import re, sys
from collections import Counter
depot = sys.argv[2].rstrip("/") + "/"; maven = sys.argv[4].rstrip("/") + "/"
gref = {l.split()[1] for l in open(sys.argv[3]).read().splitlines()}
c = Counter(); hors = Counter(); plug = 0
for l in open(sys.argv[1], errors="replace"):
    x = re.search(r"source: (?:file:|jar:file:)?(/[^ !]*\.jar)", l)
    if not x:
        c["jdk ou autre"] += 1
        continue
    p = x.group(1)
    if p.startswith(maven):
        c["distribution maven"] += 1
    elif p.startswith(depot):
        r = p[len(depot):]
        if r in gref:
            c["greffon"] += 1
            plug += "maven-dependency-plugin" in r
        else:
            hors[r] += 1
    else:
        hors[p] += 1
print("MV-8 classes chargées :", dict(c), "; dont du jar maven-dependency-plugin :", plug,
      "; venues de jars hors distribution, JDK et greffon :", sum(hors.values()), list(hors)[:4])
EOF

# MV-7 : jar changé dans une copie du miroir (sans liens durs)
cp -r "$N/deps/maven" "$W/miroir-altere"
T=org/apache/tomcat/embed/tomcat-embed-core/11.0.14/tomcat-embed-core-11.0.14.jar
rm -f -- "$W/miroir-altere/$T"; { cat "$N/deps/maven/$T"; printf x; } > "$W/miroir-altere/$T"
reglages "$W/settings7.xml" "$W/miroir-altere"
depot "$W/m7.depot"
set -- $(lance m7 "$W/parent/projet" "$W/settings7.xml" "$W/m7.depot" "$P:resolve")
echo "MV-7  jar changé : code $1 en $2 s ; $(erreur m7)"
echo "   jar à son nom final dans le dépôt local : $([ -f "$W/m7.depot/$T" ] && echo "présent (sha256 $(sha256sum < "$W/m7.depot/$T" | cut -c1-16))" || echo absent) ; sha256 du jar changé $(sha256sum < "$W/miroir-altere/$T" | cut -c1-16)"

# MV-9 : M-C, 20 dependency:get
mkdir -p "$W/m9-vide"; depot "$W/m9.depot"; n=0; ok=0; t=0
for a in $(python3 -I -c '
import json,sys
for r in sorted(json.load(open(sys.argv[1])))[:200]:
    if r.endswith(".jar"):
        p=r.split("/"); g,a,v,f=".".join(p[:-3]),p[-3],p[-2],p[-1]; c=f[len(a)+len(v)+2:-4]
        print(g+":"+a+":"+v+":jar"+(":"+c if c else ""))' "$W/parent/entrees.json" | head -20); do
  set -- $(lance m9 "$W/m9-vide" "$W/settings.xml" "$W/m9.depot" "$P:get" "-Dartifact=$a" -Dtransitive=false)
  n=$((n+1)); [ "$1" = 0 ] && ok=$((ok+1)); t=$(echo "$t + $2" | bc)
done
echo "MV-9  M-C : $ok codes 0 sur $n ; total $t s ; par lancement $(echo "scale=2; $t / $n" | bc) s ; extrapolé à 636 : $(echo "scale=0; $t * 636 / $n" | bc) s"

# nous intact
(cd "$N/deps/maven" && sha256sum -c "$N/maven-sommes/checksums.sha256" 2>/dev/null | grep -c ': OK$' | sed 's/^/nous après le banc : /; s/$/ OK sur 1008/')
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
