#!/usr/bin/env bash
# Banc du chapitre C13 : deux artefacts generic de même nom final dans deux sous-dossiers (filename a/x.bin et b/x.bin). Avec
# réseau. Cas : deux contenus (is-number 7.0.0 et ant-launcher 1.10.14), puis le même contenu (is-number par deux hôtes relus).
# Pour closure fetch natif, la façade (le binaire appelé hermeto) et Hermeto 0.64.0 : code, fichiers rangés sous deps/, refus.
# Usage : bash c13_sous_dossiers.sh <binaire closure> <exécutable hermeto> <dossier de travail neuf>
set -u
B=$1; HM=$2; W=$3
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/bin"; ln -s "$B" "$W/bin/hermeto"
NU=https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz
YU=https://registry.yarnpkg.com/is-number/-/is-number-7.0.0.tgz
NS=7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e
AU=https://repo1.maven.org/maven2/org/apache/ant/ant-launcher/1.10.14/ant-launcher-1.10.14.jar
AS=f0909725a7a24e393888f3fbb558347abf506ce2f7ebc581ff26331b94d951a5
verrou() {  # $1 cas, $2 $3 premier artefact, $4 $5 second
  mkdir -p "$W/$1"
  printf 'metadata:\n  version: "1.0"\nartifacts:\n  - download_url: %s\n    filename: a/x.bin\n    checksum: "sha256:%s"\n  - download_url: %s\n    filename: b/x.bin\n    checksum: "sha256:%s"\n' \
    "$2" "$3" "$4" "$5" > "$W/$1/artifacts.lock.yaml"
  (cd "$W/$1" && git init -q && git add -A && git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
}
verrou deux-contenus "$NU" "$NS" "$AU" "$AS"
verrou meme-contenu "$NU" "$NS" "$YU" "$NS"
for c in deux-contenus meme-contenu; do
  echo "== $c"
  "$B" fetch "$W/$c" "$W/out-$c-closure" '[{"type": "generic"}]' > "$W/$c-closure.log" 2>&1
  echo "closure : code $? ; $(head -1 "$W/$c-closure.log")"
  python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); [print("   refus", r["reason"]) for r in d["refused"]]; [print("   fichier", f["path"]) for f in d["files"]]' "$W/out-$c-closure/closure.json"
  for outil in facade hermeto; do
    X=$W/bin/hermeto; [ $outil = hermeto ] && X=$HM
    mkdir -p "$W/maison-$c-$outil"
    env -i HOME="$W/maison-$c-$outil" PATH="/usr/bin:/bin" timeout 300 "$X" fetch-deps '{"type": "generic"}' --source "$W/$c" \
      --output "$W/out-$c-$outil" > "$W/$c-$outil.log" 2>&1
    echo "$outil : code $? $(grep -m1 -E '^Error|ERROR' "$W/$c-$outil.log" | sed 's/.*hermeto-source-copy//' | cut -c1-200)"
    [ -d "$W/out-$c-$outil/deps" ] && echo "   deps : $(cd "$W/out-$c-$outil" && find deps \( -type f -o -type l \) | sort | tr '\n' ' ')"
  done
done
