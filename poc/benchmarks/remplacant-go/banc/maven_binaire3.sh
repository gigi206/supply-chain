#!/usr/bin/env bash
# Passe 3 du chapitre Maven par le vrai mvn (cadrage-maven-binaire.md, additif du 2026-12-14T16:16:08Z, prédictions commitées
# avant ce banc) : greffon posé dans un dépôt tail (maven.repo.local.tail), dépôt local vide ; MV-6r, MV-10 (témoin de
# failIfMissing), MV-7b (pom du complément changé), MV-11 (second verrou java-maven-lockfile), sous unshare -rn ; MV-12 (réseau
# ouvert, hôte de resolved). Usage : bash maven_binaire3.sh <exécutable closure> <dossier de travail neuf>
set -u
B=$1; W=$2
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
M=$HOME/.local/share/mise/installs/aqua-apache-maven/3.10.2/apache-maven-3.10.2
J=/home/linuxbrew/.linuxbrew/bin
HI=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/maven/scenarios/maven_e2e/in
RI=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/img
G=$HOME/.cache/supply-chain-argo-l3/remplacant-go/maven-greffon
ICI=$(cd "$(dirname "$0")" && pwd)
V=$(cat "$ICI/maven-greffon.version")
P=org.apache.maven.plugins:maven-dependency-plugin:$V:resolve
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; closure $(sha256sum "$B" | cut -c1-16) ; greffon $V"
(cd "$G/depot" && sha256sum -c --quiet "$ICI/maven-greffon.sha256") && echo "greffon : $(wc -l < "$ICI/maven-greffon.sha256") fichiers conformes" || { echo "ARRÊT : greffon non conforme"; exit 1; }
mkdir -p "$W/tail"; cp -r "$G/depot/." "$W/tail/"
prepare() {  # $1 nom, $2 sources du verrou, $3 dossier reel/img du cas : projet synthétique et sommes
  local n=$1; mkdir -p "$W/$n"
  "$B" read "$2" '[{"type": "maven"}]' > "$W/$n/closure-read.json"
  python3 -I "$ICI/maven_synthetique.py" "$W/$n/closure-read.json" "$W/$n/projet"
  mkdir -p "$W/$n/sommes"; cat "$3/nous/maven-sommes/checksums.sha256" "$ICI/maven-greffon.sha256" > "$W/$n/sommes/checksums.sha256"
}
reglages() { printf '<settings xmlns="http://maven.apache.org/SETTINGS/1.2.0"><mirrors><mirror><id>miroir</id><mirrorOf>*</mirrorOf><url>%s</url></mirror></mirrors></settings>\n' "$2" > "$1"; }
lance() {  # $1 cas, $2 dossier du cas (projet, sommes), $3 réglages, $4 réseau (non|oui), $5… options de mvn en plus
  local c=$1 n=$2 s=$3 r=$4; shift 4; mkdir -p "$W/$c.maison" "$W/$c.depot"
  local pre=(unshare -rn); [ "$r" = oui ] && pre=()
  local t0; t0=$(date +%s.%N)
  (cd "$n/projet" && "${pre[@]}" env -i "HOME=$W/$c.maison" "PATH=$M/bin:$J:/usr/bin:/bin" MAVEN_SKIP_RC=1 "MAVEN_BASEDIR=$n/projet" \
    /usr/bin/strace -f -qq -s 300 -e trace=%file,execve,connect -o "$W/$c.strace" "$M/bin/mvn" -B "$@" -s "$s" \
    "-Dmaven.repo.local=$W/$c.depot" "-Dmaven.repo.local.tail=$W/tail" \
    -Daether.artifactResolver.postProcessor.trustedChecksums=true \
    -Daether.artifactResolver.postProcessor.trustedChecksums.checksumAlgorithms=SHA-256 \
    -Daether.artifactResolver.postProcessor.trustedChecksums.failIfMissing=true -Daether.trustedChecksumsSource.summaryFile=true \
    "-Daether.trustedChecksumsSource.summaryFile.basedir=$n/sommes" -Daether.trustedChecksumsSource.summaryFile.originAware=false \
    "$P" < /dev/null > "$W/$c.log" 2>&1); local x=$?
  echo "$x $(echo "$(date +%s.%N) - $t0" | bc | cut -c1-6)"
}
erreur() { grep -E '^\[ERROR\]' "$W/$1.log" | grep -i -E 'checksum|missing|trusted|could not|failed' | grep -v -E 'BUILD FAILURE|FAILURE \[' | head -2 | cut -c1-260 | sed "s#$W#<W>#g; s#$HOME#~#g" | tr '\n' ' '; }
bilan() {  # $1 cas, $2 dossier du cas, $3 complément
  python3 -I - "$W/$1.depot" "$W/tail" "$2/projet/../entrees.json" "$3" "$ICI/maven-greffon.sha256" <<'EOF'
import hashlib, json, pathlib, sys
from collections import Counter
d, t = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
ver = json.loads(pathlib.Path(sys.argv[3]).read_text())
comp = {u.split("/maven2/", 1)[1]: v["sha256"] for u, v in json.loads(pathlib.Path(sys.argv[4]).read_text()).items()}
gref = {l.split()[1] for l in pathlib.Path(sys.argv[5]).read_text().splitlines()}
h = lambda f: hashlib.sha256(f.read_bytes()).hexdigest()
c = Counter(); hors = []
for f in sorted(d.rglob("*")):
    if not f.is_file() or not (f.name.endswith(".jar") or f.name.endswith(".pom")):
        continue
    r = f.relative_to(d).as_posix()
    if r in ver:
        c["tiré verrou " + r[-3:] + (" égal" if ver[r] == h(f) else " DIFFÉRENT")] += 1
    elif r in comp:
        c["tiré complément" + (" égal" if comp[r] == h(f) else " DIFFÉRENT")] += 1
    elif r in gref:
        c["tiré greffon"] += 1
    else:
        hors.append(r)
for nom, liste in (("verrou", ver), ("complément", comp)):
    tail = [r for r in liste if not (d / r).is_file() and (t / r).is_file()]
    absent = [r for r in liste if not (d / r).is_file() and not (t / r).is_file()]
    c[nom + " servi par le tail"] = len(tail); c[nom + " ni tiré ni tail"] = len(absent)
print("   bilan :", dict(sorted(c.items())), "; hors listes :", len(hors), hors[:4])
EOF
}

# MV-6r, MV-10, MV-7b : maven_e2e
prepare e2e "$HI" "$RI/java-e2e"
reglages "$W/settings.xml" "file://$RI/java-e2e/nous/deps/maven"
set -- $(lance mv6r "$W/e2e" "$W/settings.xml" non -ntp); echo "MV-6r greffon en tail : code $1 en $2 s ; $(grep -m1 -o 'Loaded [0-9]* trusted checksums' "$W/mv6r.log")"; bilan mv6r "$W/e2e" "$RI/java-e2e/complement.json"
mkdir -p "$W/e2e10"; cp -r "$W/e2e/projet" "$W/e2e10/projet"; cp "$W/e2e/entrees.json" "$W/e2e10/"; mkdir -p "$W/e2e10/sommes"
grep -v ' aopalliance/aopalliance/1.0/aopalliance-1.0.jar$' "$W/e2e/sommes/checksums.sha256" > "$W/e2e10/sommes/checksums.sha256"
set -- $(lance mv10 "$W/e2e10" "$W/settings.xml" non -ntp); echo "MV-10 somme d'aopalliance-1.0.jar retirée ($(( $(wc -l < "$W/e2e/sommes/checksums.sha256") - $(wc -l < "$W/e2e10/sommes/checksums.sha256") )) ligne) : code $1 ; $(erreur mv10)"
cp -r "$RI/java-e2e/nous/deps/maven" "$W/miroir-pom"
T=org/apache/tomcat/embed/tomcat-embed-core/11.0.14/tomcat-embed-core-11.0.14.pom
rm -f -- "$W/miroir-pom/$T"; { cat "$RI/java-e2e/nous/deps/maven/$T"; printf '<!-- x -->\n'; } > "$W/miroir-pom/$T"
reglages "$W/settings7b.xml" "file://$W/miroir-pom"
set -- $(lance mv7b "$W/e2e" "$W/settings7b.xml" non -ntp); echo "MV-7b pom du complément changé : code $1 ; $(erreur mv7b)"

# MV-11 : second verrou
prepare jml "$RI/java-maven-lockfile/src" "$RI/java-maven-lockfile"
reglages "$W/settings11.xml" "file://$RI/java-maven-lockfile/nous/deps/maven"
set -- $(lance mv11 "$W/jml" "$W/settings11.xml" non -ntp); echo "MV-11 java-maven-lockfile : code $1 en $2 s ; $(grep -m1 -o 'Loaded [0-9]* trusted checksums' "$W/mv11.log") ; $(erreur mv11)"; bilan mv11 "$W/jml" "$RI/java-maven-lockfile/complement.json"

# MV-12 : réseau ouvert, hôte de resolved
reglages "$W/settings12.xml" "https://maven-central.storage-download.googleapis.com/maven2"
set -- $(lance mv12 "$W/e2e" "$W/settings12.xml" oui); echo "MV-12 réseau ouvert : code $1 en $2 s ; $(erreur mv12)"; bilan mv12 "$W/e2e" "$RI/java-e2e/complement.json"
python3 -I - "$W/mv12.log" "$W/e2e/entrees.json" "$RI/java-e2e/complement.json" <<'EOF'
import json, re, sys
from collections import Counter
ver = set(json.load(open(sys.argv[2]))); comp = {u.split("/maven2/", 1)[1] for u in json.load(open(sys.argv[3]))}
hotes = Counter(); hors = []; n = 0
for l in open(sys.argv[1], errors="replace"):
    m = re.search(r"\] Downloaded from ([^:]+): (https?://([^/]+)/\S+)", l)
    if m:
        n += 1; hotes[m.group(3)] += 1
        r = m.group(2).split("/maven2/", 1)[1] if "/maven2/" in m.group(2) else m.group(2)
        if r not in ver and r not in comp:
            hors.append(r)
print("   MV-12 téléchargements :", n, "; hôtes :", dict(hotes), "; hors verrou et complément :", len(hors), hors[:4])
EOF
echo "   MV-12 connect : $(grep -oE 'inet_addr\("[^"]*"\)|inet_pton\(AF_INET6, "[^"]*"' "$W/mv12.strace" | sed 's/.*"\(.*\)".*/\1/' | sort | uniq -c | tr -s ' ' | tr '\n' ';') ; getent : $(getent ahosts maven-central.storage-download.googleapis.com | awk '{print $1}' | sort -u | tr '\n' ' ')"
for c in mv6r mv11; do echo "   $c connexions inet : $(grep -cE 'connect\([0-9]+, \{sa_family=AF_INET6?' "$W/$c.strace")"; done
(cd "$RI/java-e2e/nous/deps/maven" && sha256sum -c "$RI/java-e2e/nous/maven-sommes/checksums.sha256" 2>/dev/null | grep -c ': OK$' | sed 's/^/nous java-e2e après le banc : /; s/$/ OK sur 1008/')
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
