#!/usr/bin/env bash
# Banc ponctuel du chapitre C14 (hors rejeu) : noms finals hors de la liste de l'oracle, admis depuis « Tout sauf contrôle ».
# Pour closure fetch natif, la façade (le binaire appelé hermeto) et Hermeto 0.64.0 : code, fichiers rangés, nom et PURL de
# chaque composant du bom.json. Avec réseau. Cas :
#   accent, pourcent, diese, question, esperluette, egal : filename « é.bin », « x%41.bin », « x#1.bin », « x?1.bin »,
#     « x&1.bin », « x=1.bin » (un artefact chacun) ;
#   adresse-encodee : sans filename, adresse dont le dernier segment porte « %2D » (ant%2Dlauncher-1.10.14.jar) ;
#   vrai-doublon : deux lignes identiques (adresse, filename, empreinte).
# Usage : bash c14_noms.sh <binaire closure> <exécutable hermeto> <dossier de travail neuf>
set -u
B=$1; HM=$2; W=$3
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/bin"; ln -s "$B" "$W/bin/hermeto"
NU=https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz
NS=7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e
EU=https://repo1.maven.org/maven2/org/apache/ant/ant-launcher/1.10.14/ant%2Dlauncher-1.10.14.jar
AS=f0909725a7a24e393888f3fbb558347abf506ce2f7ebc581ff26331b94d951a5
verrou() {  # $1 cas, puis le corps des artefacts
  mkdir -p "$W/$1"
  printf 'metadata:\n  version: "1.0"\nartifacts:\n%s' "$2" > "$W/$1/artifacts.lock.yaml"
  (cd "$W/$1" && git init -q && git add -A && git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
}
art() { printf '  - download_url: %s\n    filename: "%s"\n    checksum: "sha256:%s"\n' "$1" "$2" "$3"; }
verrou accent "$(art "$NU" "é.bin" "$NS")"
verrou pourcent "$(art "$NU" "x%41.bin" "$NS")"
verrou diese "$(art "$NU" "x#1.bin" "$NS")"
verrou question "$(art "$NU" "x?1.bin" "$NS")"
verrou esperluette "$(art "$NU" "x&1.bin" "$NS")"
verrou egal "$(art "$NU" "x=1.bin" "$NS")"
verrou adresse-encodee "$(printf '  - download_url: %s\n    checksum: "sha256:%s"\n' "$EU" "$AS")"
verrou vrai-doublon "$(art "$NU" "a/x.bin" "$NS")
$(art "$NU" "a/x.bin" "$NS")"
for c in accent pourcent diese question esperluette egal adresse-encodee vrai-doublon; do
  echo "== $c"
  "$B" fetch "$W/$c" "$W/out-$c-closure" '[{"type": "generic"}]' > "$W/$c-closure.log" 2>&1
  echo "closure : code $? ; $(head -1 "$W/$c-closure.log")"
  [ -f "$W/out-$c-closure/closure.json" ] && python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); [print("   refus", r["reason"]) for r in d["refused"]]; [print("   fichier", f["path"]) for f in d["files"]]' "$W/out-$c-closure/closure.json"
  [ -f "$W/out-$c-closure/bom.json" ] && python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); [print("   composant", repr(c.get("name")), c.get("purl")) for c in d.get("components", [])]' "$W/out-$c-closure/bom.json"
  for outil in facade hermeto; do
    X=$W/bin/hermeto; [ $outil = hermeto ] && X=$HM
    mkdir -p "$W/maison-$c-$outil"
    env -i HOME="$W/maison-$c-$outil" PATH="/usr/bin:/bin" timeout 300 "$X" fetch-deps '{"type": "generic"}' --source "$W/$c" \
      --output "$W/out-$c-$outil" > "$W/$c-$outil.log" 2>&1
    echo "$outil : code $? $(grep -m1 -E '^Error|ERROR' "$W/$c-$outil.log" | sed 's/.*hermeto-source-copy//' | cut -c1-200)"
    [ -d "$W/out-$c-$outil/deps" ] && echo "   deps : $(cd "$W/out-$c-$outil" && find deps \( -type f -o -type l \) -printf '%p:%s\n' | sort | tr '\n' ' ')"
    [ -f "$W/out-$c-$outil/bom.json" ] && python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); [print("   composant", repr(c.get("name")), c.get("purl")) for c in d.get("components", [])]' "$W/out-$c-$outil/bom.json"
  done
done
