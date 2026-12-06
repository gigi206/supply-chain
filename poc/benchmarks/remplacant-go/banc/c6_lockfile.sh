#!/usr/bin/env bash
# Chapitre C6 + C2, volet C6 : clé « lockfile » d'un paquet generic. Pour closure fetch natif, la façade (le binaire appelé
# hermeto) et Hermeto 0.64.0 : code, première erreur, fichiers rangés. Avec réseau (is-number 7.0.0, ant-launcher 1.10.14).
# Verrous : « A » donne is-number sous a.tgz, « B » ant-launcher sous b.jar ; chaque source est un dépôt git avec origin.
# Cas (valeur de « lockfile », fichiers de la source) :
#   defaut        : "artifacts.lock.yaml" (A) ;
#   autre-nom     : "outils.lock.yaml" (B), pas d'artifacts.lock.yaml ;
#   silencieux    : "outils.lock.yaml" (B), et artifacts.lock.yaml (A) présent ;
#   point         : "./outils.lock.yaml" (B) ;
#   sous-dossier  : "lock/outils.lock.yaml" (B) ;
#   chemin-paquet : path "sous", "outils.lock.yaml" (B, dans sous/) ;
#   remonte       : path "sous", "../outils.lock.yaml" (B, à la racine : hors du paquet, dans la source) ;
#   hors-racine   : "../dehors.lock.yaml" (B, hors de la source) ;
#   lien-dedans   : "lien.lock.yaml", lien vers outils.lock.yaml (B) ;
#   lien-dehors   : "lien.lock.yaml", lien vers un fichier hors de la source (B) ;
#   lien-remonte  : path "sous", "lien.lock.yaml" dans sous/, lien vers ../outils.lock.yaml (B, dans la source, hors du paquet) ;
#   nul           : null ;
#   absolu-dedans : chemin absolu de outils.lock.yaml (B) dans la source ;
#   absolu-dehors : chemin absolu d'un fichier hors de la source (B) ;
#   absent        : "rien.lock.yaml" ;
#   dossier       : "lock" (un dossier) ;
#   vide          : "" ;
#   non-chaine    : 3 (un nombre) ;
#   deux-paquets  : deux paquets generic de même path, "a.lock.yaml" (A) et "b.lock.yaml" (B).
# Usage : bash c6_lockfile.sh <binaire closure> <exécutable hermeto> <dossier de travail neuf>
set -u
B=$1; HM=$2; W=$3
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/bin"; ln -s "$B" "$W/bin/hermeto"
NU=https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz
NS=7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e
EU=https://repo1.maven.org/maven2/org/apache/ant/ant-launcher/1.10.14/ant-launcher-1.10.14.jar
AS=f0909725a7a24e393888f3fbb558347abf506ce2f7ebc581ff26331b94d951a5
verrouA() { printf 'metadata:\n  version: "1.0"\nartifacts:\n  - download_url: %s\n    filename: a.tgz\n    checksum: "sha256:%s"\n' "$NU" "$NS" > "$1"; }
verrouB() { printf 'metadata:\n  version: "1.0"\nartifacts:\n  - download_url: %s\n    filename: b.jar\n    checksum: "sha256:%s"\n' "$EU" "$AS" > "$1"; }
depot() { (cd "$1" && git init -q && git add -A && git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git); }
verrouB "$W/dehors.lock.yaml"
declare -A J
for c in defaut autre-nom silencieux point sous-dossier chemin-paquet remonte hors-racine lien-dedans lien-dehors lien-remonte nul absolu-dedans \
  absolu-dehors absent dossier vide non-chaine deux-paquets; do
  s=$W/$c; mkdir -p "$s"; echo p > "$s/README"
  case $c in
    defaut) verrouA "$s/artifacts.lock.yaml"; J[$c]='{"type": "generic", "lockfile": "artifacts.lock.yaml"}' ;;
    autre-nom) verrouB "$s/outils.lock.yaml"; J[$c]='{"type": "generic", "lockfile": "outils.lock.yaml"}' ;;
    silencieux) verrouA "$s/artifacts.lock.yaml"; verrouB "$s/outils.lock.yaml"; J[$c]='{"type": "generic", "lockfile": "outils.lock.yaml"}' ;;
    point) verrouB "$s/outils.lock.yaml"; J[$c]='{"type": "generic", "lockfile": "./outils.lock.yaml"}' ;;
    sous-dossier) mkdir -p "$s/lock"; verrouB "$s/lock/outils.lock.yaml"; J[$c]='{"type": "generic", "lockfile": "lock/outils.lock.yaml"}' ;;
    chemin-paquet) mkdir -p "$s/sous"; verrouB "$s/sous/outils.lock.yaml"; J[$c]='{"type": "generic", "path": "sous", "lockfile": "outils.lock.yaml"}' ;;
    remonte) mkdir -p "$s/sous"; echo p > "$s/sous/README"; verrouB "$s/outils.lock.yaml"; J[$c]='{"type": "generic", "path": "sous", "lockfile": "../outils.lock.yaml"}' ;;
    hors-racine) J[$c]='{"type": "generic", "lockfile": "../dehors.lock.yaml"}' ;;
    lien-dedans) verrouB "$s/outils.lock.yaml"; ln -s outils.lock.yaml "$s/lien.lock.yaml"; J[$c]='{"type": "generic", "lockfile": "lien.lock.yaml"}' ;;
    lien-dehors) ln -s "$W/dehors.lock.yaml" "$s/lien.lock.yaml"; J[$c]='{"type": "generic", "lockfile": "lien.lock.yaml"}' ;;
    lien-remonte) mkdir -p "$s/sous"; verrouB "$s/outils.lock.yaml"; ln -s ../outils.lock.yaml "$s/sous/lien.lock.yaml"
      J[$c]='{"type": "generic", "path": "sous", "lockfile": "lien.lock.yaml"}' ;;
    nul) verrouA "$s/artifacts.lock.yaml"; J[$c]='{"type": "generic", "lockfile": null}' ;;
    absolu-dedans) verrouB "$s/outils.lock.yaml"; J[$c]="{\"type\": \"generic\", \"lockfile\": \"$s/outils.lock.yaml\"}" ;;
    absolu-dehors) J[$c]="{\"type\": \"generic\", \"lockfile\": \"$W/dehors.lock.yaml\"}" ;;
    absent) J[$c]='{"type": "generic", "lockfile": "rien.lock.yaml"}' ;;
    dossier) mkdir -p "$s/lock"; echo p > "$s/lock/README"; J[$c]='{"type": "generic", "lockfile": "lock"}' ;;
    vide) J[$c]='{"type": "generic", "lockfile": ""}' ;;
    non-chaine) J[$c]='{"type": "generic", "lockfile": 3}' ;;
    deux-paquets) verrouA "$s/a.lock.yaml"; verrouB "$s/b.lock.yaml"; J[$c]='{"type": "generic", "lockfile": "a.lock.yaml"}, {"type": "generic", "lockfile": "b.lock.yaml"}' ;;
  esac
  depot "$s"
done
for c in defaut autre-nom silencieux point sous-dossier chemin-paquet remonte hors-racine lien-dedans lien-dehors lien-remonte nul absolu-dedans \
  absolu-dehors absent dossier vide non-chaine deux-paquets; do
  echo "== $c : ${J[$c]//$W/<W>}"
  "$B" fetch "$W/$c" "$W/out-$c-closure" "[${J[$c]}]" > "$W/$c-closure.log" 2>&1
  echo "closure : code $? ; $(head -1 "$W/$c-closure.log" | sed "s#$W#<W>#g" | cut -c1-200)"
  [ -f "$W/out-$c-closure/closure.json" ] && python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); [print("   refus", r["reason"]) for r in d["refused"]]; [print("   fichier", f["path"]) for f in d["files"]]' "$W/out-$c-closure/closure.json"
  for outil in facade hermeto; do
    X=$W/bin/hermeto; [ $outil = hermeto ] && X=$HM
    mkdir -p "$W/maison-$c-$outil"
    env -i HOME="$W/maison-$c-$outil" PATH="/usr/bin:/bin" timeout 300 "$X" fetch-deps "{\"packages\": [${J[$c]}]}" --source "$W/$c" \
      --output "$W/out-$c-$outil" > "$W/$c-$outil.log" 2>&1
    echo "$outil : code $? $(grep -m1 -E '^Error|ERROR' "$W/$c-$outil.log" | sed -e 's/.*hermeto-source-copy[^/]*//' -e "s#$W#<W>#g" | cut -c1-220)"
    [ -d "$W/out-$c-$outil/deps" ] && echo "   deps : $(cd "$W/out-$c-$outil" && find deps \( -type f -o -type l \) -printf '%p:%s\n' | sort | tr '\n' ' ')"
  done
done
