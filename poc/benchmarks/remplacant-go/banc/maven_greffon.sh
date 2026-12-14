#!/usr/bin/env bash
# Tirage unique de maven-dependency-plugin et de ses dépendances (cadrage-maven-binaire.md, décisions « Outil d'origine » et
# « Mesurer (Reco.) » du 2026-12-14T16:00:44Z ; prédictions MT-1 à MT-4 commitées avant). Réseau ouvert vers le dépôt central
# par défaut de Maven (aucun settings.xml), -C (somme du dépôt stricte). Le greffon est exécuté ici une fois depuis le réseau :
# véhicule du banc. Sortie : la liste des .jar et .pom tirés (sha256, chemin relatif), la version, et les fichiers copiés dans
# ~/.cache/supply-chain-argo-l3/remplacant-go/maven-greffon/depot (à garder : lu par maven_binaire2.sh). Puis MT-4 : la même
# commande rejouée sous unshare -rn sur un dépôt fait de la seule liste.
# Usage : bash maven_greffon.sh <dossier de travail neuf>
set -u
W=$1
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/projet" "$W/maison" "$W/maison4"
M=$HOME/.local/share/mise/installs/aqua-apache-maven/3.10.2/apache-maven-3.10.2
J=/home/linuxbrew/.linuxbrew/bin
G=$HOME/.cache/supply-chain-argo-l3/remplacant-go/maven-greffon
if [ -e "$G" ]; then echo "ARRÊT : $G existe déjà (tirage unique)"; exit 1; fi
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
curl -sSf -o "$W/maven-metadata.xml" https://repo.maven.apache.org/maven2/org/apache/maven/plugins/maven-dependency-plugin/maven-metadata.xml
V=$(sed -n 's#.*<release>\([^<]*\)</release>.*#\1#p' "$W/maven-metadata.xml")
echo "version (<release> de maven-metadata.xml) : $V ; lastUpdated $(sed -n 's#.*<lastUpdated>\([^<]*\)</lastUpdated>.*#\1#p' "$W/maven-metadata.xml")"
printf '<project><modelVersion>4.0.0</modelVersion><groupId>closure.tirage</groupId><artifactId>tirage</artifactId><version>0</version><packaging>pom</packaging></project>\n' > "$W/projet/pom.xml"
P=org.apache.maven.plugins:maven-dependency-plugin:$V:resolve
lance() {  # $1 cas, $2 dépôt local, $3 maison, $4… préfixe (unshare -rn ou rien)
  local c=$1 d=$2 h=$3; shift 3
  (cd "$W/projet" && "$@" env -i "HOME=$h" "PATH=$M/bin:$J:/usr/bin:/bin" MAVEN_SKIP_RC=1 "MAVEN_BASEDIR=$W/projet" \
    /usr/bin/strace -f -qq -s 300 -e trace=%file,execve,connect -o "$W/$c.strace" "$M/bin/mvn" -B -C "-Dmaven.repo.local=$d" "$P" \
    < /dev/null > "$W/$c.log" 2>&1); echo $?
}
r=$(lance tirage "$W/depot-tire" "$W/maison")
echo "MT-1 tirage : code $r ; $(grep -c '^Downloaded from' "$W/tirage.log") fichiers téléchargés ; $(grep -m1 -E '^\[ERROR\]' "$W/tirage.log" | cut -c1-160)"
echo "MT-3 hôtes du journal : $(grep -oE '^Download(ing|ed) from [^:]*: https?://[^/]*' "$W/tirage.log" | sed 's#.*://##' | sort | uniq -c | tr -s ' ' | tr '\n' ';') ; adresses connect (inet) : $(grep -oE 'connect\([0-9]+, \{sa_family=AF_INET6?, sin6?_port=htons\([0-9]+\), [^}]*' "$W/tirage.strace" | grep -oE 'htons\([0-9]+\).*' | sort | uniq -c | tr -s ' ' | tr '\n' ';' | cut -c1-300)"
echo "   programmes lancés : $(grep -o 'execve("[^"]*"' "$W/tirage.strace" | sed 's/execve("//; s/"$//' | xargs -r -n1 basename | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
(cd "$W/depot-tire" && find . -type f \( -name '*.jar' -o -name '*.pom' \) | sed 's#^\./##' | LC_ALL=C sort | xargs -r sha256sum) > "$W/maven-greffon.sha256"
printf '%s\n' "$V" > "$W/maven-greffon.version"
echo "MT-1 liste : $(wc -l < "$W/maven-greffon.sha256") fichiers ($(grep -c '\.jar$' "$W/maven-greffon.sha256") .jar, $(grep -c '\.pom$' "$W/maven-greffon.sha256") .pom) ; greffon présent : $(grep -c "maven-dependency-plugin/$V/maven-dependency-plugin-$V\.\(jar\|pom\)$" "$W/maven-greffon.sha256") sur 2 ; autres fichiers du dépôt non retenus : $(find "$W/depot-tire" -type f ! -name '*.jar' ! -name '*.pom' | sed 's#.*/##' | sed 's/.*\(_remote.repositories\|\.lastUpdated\|maven-metadata[^.]*\.xml\|resolver-status.properties\|\.sha1\)$/\1/' | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
echo "MT-2 autres greffons (artefacts *-plugin hors maven-dependency-plugin) : $(grep -oE '/[^/]*-plugin/[^/]*/[^/]*\.jar$' "$W/maven-greffon.sha256" | grep -v maven-dependency-plugin | tr '\n' ' ')"
mkdir -p "$G/depot"
(cd "$W/depot-tire" && cut -c67- "$W/maven-greffon.sha256" | while read -r f; do mkdir -p "$G/depot/$(dirname "$f")"; cp "$f" "$G/depot/$f"; done)
cp "$W/maven-greffon.sha256" "$W/maven-greffon.version" "$G/"
(cd "$G/depot" && sha256sum -c --quiet "$G/maven-greffon.sha256") && echo "copie dans $G/depot : sommes conformes" || echo "copie : SOMMES NON CONFORMES"
# MT-4 : dépôt fait de la seule liste, hors réseau
mkdir -p "$W/depot-mt4"; cp -r "$G/depot/." "$W/depot-mt4/"
r=$(lance mt4 "$W/depot-mt4" "$W/maison4" unshare -rn)
echo "MT-4 rejoué sous unshare -rn sur la seule liste : code $r ; $(grep -m1 -E '^\[ERROR\]' "$W/mt4.log" | cut -c1-200)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
