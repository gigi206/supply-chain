#!/usr/bin/env bash
# Mesure avant cadrage du chapitre generic : ce que disent les SBOM de closure (fetch natif), de la façade (le binaire appelé
# hermeto) et de Hermeto 0.64.0 sur les mêmes artifacts.lock.yaml. Avec réseau (téléchargements réels).
#   e2e       : generic_e2e du corpus de Hermeto (v1.0, download_url seul) ;
#   maven     : generic_e2e_maven (v1.0, type maven, filename donné) ;
#   v2-nom    : v2.0, même archive que e2e avec un filename choisi (renomme-7.0.0.tgz) ;
#   champ     : v2.0, e2e avec un champ « version » en plus (Hermeto refuse tout champ hors modèle ?) ;
#   autre-nom : le verrou de e2e sous un autre nom, demandé par la clé « lockfile » de l'entrée JSON ;
#   classifier: maven, même GAV deux fois, le jar et le jar « sources » (empreinte relevée le 2026-12-05 sur Maven Central) ;
#   faute     : e2e avec la clé « artifacts » mal écrite (« artifcts ») ;
#   sources   : le seul jar « sources » de classifier (sans le jar principal) ;
#   sous-dossier : e2e avec filename « outils/is-number.tgz » (sous-chemin de deps/generic chez Hermeto) ;
#   doublon   : l'archive de e2e et le jar ant de maven, tous deux avec filename « x.bin » ;
#   doublon-url : l'archive de e2e et le jar ant-launcher par son adresse, tous deux avec filename « x.bin » ;
#   maven-hors : maven avec filename « ../ant.jar » pour le jar ant ;
#   version-etendue : e2e avec metadata.version « closure-1.0 » (valeur candidate du format étendu) ; l'oracle est lu aussi.
# Pour chaque outil et chaque cas : code, fichiers rangés sous deps/, puis chaque composant du bom.json (CycloneDX) et chaque paquet du SPDX (sauf la racine).
# Usage : bash generic_sbom.sh <binaire closure> <exécutable hermeto> <dossier de travail neuf>
set -u
B=$1; HM=$2; W=$3
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/generic/scenarios
mkdir -p "$W/bin"; ln -s "$B" "$W/bin/hermeto"
cp -r "$S/generic_e2e/in" "$W/e2e"; cp -r "$S/generic_e2e_maven/in" "$W/maven"
mkdir -p "$W/v2-nom"; cat > "$W/v2-nom/artifacts.lock.yaml" <<'EOF'
metadata:
  version: "2.0"
artifacts:
  - download_url: https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz
    filename: renomme-7.0.0.tgz
    checksum: "sha256:7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e"
EOF
mkdir -p "$W/champ"; cat > "$W/champ/artifacts.lock.yaml" <<'EOF2'
metadata:
  version: "2.0"
artifacts:
  - download_url: https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz
    checksum: "sha256:7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e"
    version: "7.0.0"
EOF2
mkdir -p "$W/classifier"; cat > "$W/classifier/artifacts.lock.yaml" <<'EOF2'
metadata:
  version: "1.0"
artifacts:
  - type: "maven"
    filename: ant.jar
    attributes:
      repository_url: "https://repo1.maven.org/maven2"
      group_id: "org.apache.ant"
      artifact_id: "ant"
      version: "1.10.14"
      type: "jar"
    checksum: "sha256:4cbbd9243de4c1042d61d9a15db4c43c90ff93b16d78b39481da1c956c8e9671"
  - type: "maven"
    filename: ant-sources.jar
    attributes:
      repository_url: "https://repo1.maven.org/maven2"
      group_id: "org.apache.ant"
      artifact_id: "ant"
      version: "1.10.14"
      type: "jar"
      classifier: "sources"
    checksum: "sha256:18dcaaf55190521cc19708de939a5633c45c760dd13d9b8787116a7b3a4bb89b"
EOF2
mkdir -p "$W/sources"; python3 -I -c 'import sys; t = open(sys.argv[1]).read(); i = t.index("  - type", t.index("  - type") + 1); print(t[:t.index("  - type")] + t[i:], end="")' "$W/classifier/artifacts.lock.yaml" > "$W/sources/artifacts.lock.yaml"
mkdir -p "$W/sous-dossier"; sed 's|^    - download_url:|    - filename: outils/is-number.tgz\n      download_url:|' "$W/e2e/artifacts.lock.yaml" > "$W/sous-dossier/artifacts.lock.yaml"
mkdir -p "$W/doublon"; cat > "$W/doublon/artifacts.lock.yaml" <<'EOF2'
metadata:
  version: "1.0"
artifacts:
  - download_url: https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz
    filename: x.bin
    checksum: "sha256:7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e"
  - type: "maven"
    filename: x.bin
    attributes:
      repository_url: "https://repo1.maven.org/maven2"
      group_id: "org.apache.ant"
      artifact_id: "ant"
      version: "1.10.14"
      type: "jar"
    checksum: "sha256:4cbbd9243de4c1042d61d9a15db4c43c90ff93b16d78b39481da1c956c8e9671"
EOF2
mkdir -p "$W/doublon-url"; cat > "$W/doublon-url/artifacts.lock.yaml" <<'EOF2'
metadata:
  version: "1.0"
artifacts:
  - download_url: https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz
    filename: x.bin
    checksum: "sha256:7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e"
  - download_url: https://repo1.maven.org/maven2/org/apache/ant/ant-launcher/1.10.14/ant-launcher-1.10.14.jar
    filename: x.bin
    checksum: "sha256:f0909725a7a24e393888f3fbb558347abf506ce2f7ebc581ff26331b94d951a5"
EOF2
mkdir -p "$W/maven-hors"; sed 's|filename: ant.jar|filename: ../ant.jar|' "$W/maven/artifacts.lock.yaml" > "$W/maven-hors/artifacts.lock.yaml"
mkdir -p "$W/version-etendue"; sed 's|version: "1.0"|version: "closure-1.0"|' "$W/e2e/artifacts.lock.yaml" > "$W/version-etendue/artifacts.lock.yaml"
mkdir -p "$W/faute"; sed 's/^artifacts:/artifcts:/' "$W/e2e/artifacts.lock.yaml" > "$W/faute/artifacts.lock.yaml"
mkdir -p "$W/autre-nom"; cp "$W/e2e/artifacts.lock.yaml" "$W/autre-nom/outils.lock.yaml"
for c in e2e maven v2-nom champ autre-nom classifier faute sources sous-dossier doublon doublon-url maven-hors version-etendue; do
  (cd "$W/$c" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
    git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
done
montrer() {  # $1 bom.json, $2 SPDX
  python3 -I - "$1" "$2" <<'EOF'
import json, os, sys
c, s = sys.argv[1], sys.argv[2]
if os.path.exists(c):
    for x in json.load(open(c)).get("components", []):
        print("   CDX", json.dumps({k: x[k] for k in sorted(x) if k not in ("bom-ref",)}, ensure_ascii=False, sort_keys=True))
if os.path.exists(s):
    d = json.load(open(s))
    racines = {r["relatedSpdxElement"] for r in d.get("relationships", []) if r.get("relationshipType") == "DESCRIBES"}
    for p in d.get("packages", []):
        if p["SPDXID"] in racines or p["SPDXID"] == "SPDXRef-DocumentRoot-File-":
            continue
        q = {k: p[k] for k in sorted(p) if k not in ("SPDXID",)}
        print("   SPDX", json.dumps(q, ensure_ascii=False, sort_keys=True))
EOF
}
deps() { [ -d "$1/deps" ] && echo "   deps : $(cd "$1" && find deps \( -type f -o -type l \) | sort | tr '\n' ' ')"; }
for c in e2e maven v2-nom champ autre-nom classifier faute sources sous-dossier doublon doublon-url maven-hors version-etendue; do
  echo "== $c"
  J='{"type": "generic"}'; [ $c = autre-nom ] && J='{"type": "generic", "lockfile": "outils.lock.yaml"}'
  o=$W/out-$c-closure; "$B" fetch "$W/$c" "$o" "[$J]" > "$W/$c-closure.log" 2>&1
  echo "closure : code $? ; $(grep -m1 -iE 'error|refus' "$W/$c-closure.log" | cut -c1-200)"
  deps "$o"
  montrer "$o/bom.json" "$o/bom.spdx.json"
  [ $c = version-etendue ] && (cd "$(dirname "$0")/../../fermetures" && python3 -I -c 'import sys; sys.path.insert(0, "."); from verrous import autres, commun
try:
    print("   oracle :", autres.fichiers(sys.argv[1]))
except commun.Refus as e:
    print("   oracle : refus :", e)' "$W/$c")
  for outil in facade hermeto; do
    X=$W/bin/hermeto; [ $outil = hermeto ] && X=$HM
    for f in cyclonedx spdx; do
      mkdir -p "$W/maison-$c-$outil-$f"
      env -i HOME="$W/maison-$c-$outil-$f" PATH="/usr/bin:/bin" timeout 300 "$X" fetch-deps "$J" --source "$W/$c" \
        --output "$W/out-$c-$outil-$f" --sbom-output-type $f > "$W/$c-$outil-$f.log" 2>&1
      echo "$outil $f : code $? $(grep -m1 -E '^Error' "$W/$c-$outil-$f.log" | sed 's/.*hermeto-source-copy//' | cut -c1-200)"
    done
    deps "$W/out-$c-$outil-cyclonedx"
    montrer "$W/out-$c-$outil-cyclonedx/bom.json" "$W/out-$c-$outil-spdx/bom.json"
  done
done
