#!/usr/bin/env bash
# Banc du chapitre C14 : artefacts generic dont le filename porte un sous-dossier. Avec réseau (is-number 7.0.0 par deux
# hôtes, ant-launcher 1.10.14). Pour closure fetch natif, la façade (le binaire appelé hermeto) et Hermeto 0.64.0 : code,
# refus, fichiers rangés sous deps/. Cas :
#   seul          : un artefact, filename outils/sous/x.bin ;
#   deux-contenus : a/x.bin et b/x.bin, deux contenus ;
#   meme-contenu  : a/x.bin et b/x.bin, même contenu par deux hôtes ;
#   meme-url      : la même adresse deux fois, filename a/x.bin et b/x.bin ;
#   plat-et-sous  : x.bin et a/x.bin, deux contenus ;
#   fichier-dossier : a et a/x.bin, deux contenus (un fichier et un dossier de même chemin) ;
#   points        : a/./x.bin et a/x.bin, deux contenus (même chemin une fois nettoyé) ;
#   double-barre  : a//x.bin seul ;
#   point         : filename « . » seul (nom vide une fois nettoyé) ;
#   espace-dossier : « a b/x.bin » seul (espace dans un dossier) ; espace-nom : « x b.bin » seul (espace dans le nom final) ;
#   egal-dossier : « a=b/x.bin » ; accent-dossier : « é/x.bin » ; parenthese-nom : « x(1).bin » ; tab-nom : nom final avec une tabulation.
# Usage : bash c14_sous_dossiers.sh <binaire closure> <exécutable hermeto> <dossier de travail neuf>
set -u
B=$1; HM=$2; W=$3
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/bin"; ln -s "$B" "$W/bin/hermeto"
NU=https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz
YU=https://registry.yarnpkg.com/is-number/-/is-number-7.0.0.tgz
NS=7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e
AU=https://repo1.maven.org/maven2/org/apache/ant/ant-launcher/1.10.14/ant-launcher-1.10.14.jar
AS=f0909725a7a24e393888f3fbb558347abf506ce2f7ebc581ff26331b94d951a5
verrou() {  # $1 cas, puis des triplets nom adresse empreinte
  local c=$1; shift
  mkdir -p "$W/$c"
  printf 'metadata:\n  version: "1.0"\nartifacts:\n' > "$W/$c/artifacts.lock.yaml"
  while [ $# -ge 3 ]; do
    printf '  - download_url: %s\n    filename: "%s"\n    checksum: "sha256:%s"\n' "$2" "$1" "$3" >> "$W/$c/artifacts.lock.yaml"
    shift 3
  done
  (cd "$W/$c" && git init -q && git add -A && git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
}
verrou seul outils/sous/x.bin "$NU" "$NS"
verrou deux-contenus a/x.bin "$NU" "$NS" b/x.bin "$AU" "$AS"
verrou meme-contenu a/x.bin "$NU" "$NS" b/x.bin "$YU" "$NS"
verrou meme-url a/x.bin "$NU" "$NS" b/x.bin "$NU" "$NS"
verrou plat-et-sous x.bin "$NU" "$NS" a/x.bin "$AU" "$AS"
verrou fichier-dossier a "$NU" "$NS" a/x.bin "$AU" "$AS"
verrou points a/./x.bin "$NU" "$NS" a/x.bin "$AU" "$AS"
verrou double-barre a//x.bin "$NU" "$NS"
verrou point . "$NU" "$NS"
verrou espace-dossier "a b/x.bin" "$NU" "$NS"
verrou espace-nom "x b.bin" "$NU" "$NS"
verrou egal-dossier "a=b/x.bin" "$NU" "$NS"
verrou accent-dossier "é/x.bin" "$NU" "$NS"
verrou parenthese-nom "x(1).bin" "$NU" "$NS"
verrou tab-nom "x\\tb.bin" "$NU" "$NS"
for c in seul deux-contenus meme-contenu meme-url plat-et-sous fichier-dossier points double-barre point espace-dossier espace-nom egal-dossier accent-dossier parenthese-nom tab-nom; do
  echo "== $c"
  "$B" fetch "$W/$c" "$W/out-$c-closure" '[{"type": "generic"}]' > "$W/$c-closure.log" 2>&1
  echo "closure : code $? ; $(head -1 "$W/$c-closure.log")"
  [ -f "$W/out-$c-closure/closure.json" ] && python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); [print("   refus", r["reason"]) for r in d["refused"]]; [print("   fichier", f["path"], f["sha256"][:12], " ".join(f["purls"])) for f in d["files"]]' "$W/out-$c-closure/closure.json"
  for outil in facade hermeto; do
    X=$W/bin/hermeto; [ $outil = hermeto ] && X=$HM
    mkdir -p "$W/maison-$c-$outil"
    env -i HOME="$W/maison-$c-$outil" PATH="/usr/bin:/bin" timeout 300 "$X" fetch-deps '{"type": "generic"}' --source "$W/$c" \
      --output "$W/out-$c-$outil" > "$W/$c-$outil.log" 2>&1
    echo "$outil : code $? $(grep -m1 -E '^Error|ERROR' "$W/$c-$outil.log" | sed 's/.*hermeto-source-copy//' | cut -c1-200)"
    [ -d "$W/out-$c-$outil/deps" ] && echo "   deps : $(cd "$W/out-$c-$outil" && find deps \( -type f -o -type l \) -printf '%p:%s\n' | sort | tr '\n' ' ')"
    [ -f "$W/out-$c-$outil/bom.json" ] && python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); [print("   composant", c.get("name"), c.get("purl")) for c in d.get("components", [])]' "$W/out-$c-$outil/bom.json"
  done
done
