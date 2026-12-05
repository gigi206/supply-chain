#!/usr/bin/env bash
# Banc du format generic étendu closure-1.0 (cadrage-generic.md, additif : H2 à H6). Avec réseau.
#   1. Témoins du 27/11 : télécharge lodash-4.17.20.tgz (registre npm) et l'archive du tag v1.2.11 de zlib (github.com/madler/zlib ; zlib.net n'est pas dans la liste
#      des hôtes relus de closure) pour relever leur
#      sha256, puis écrit un verrou closure-1.0 : lodash déclaré pkg:npm/lodash@4.17.20, licence MIT ; zlib déclaré
#      pkg:generic/zlib@1.2.11, CPE cpe:2.3:a:zlib:zlib:1.2.11:*:*:*:*:*:*:*, licence Zlib, portée build.
#   2. closure fetch natif : composants CycloneDX et paquets SPDX ; contrôle SPDX (spdx_controle.py) et CycloneDX 1.6
#      (cyclonedx-cli, sans réseau).
#   3. La façade (le binaire appelé hermeto) et Hermeto 0.64.0 sur le même verrou.
#   4. closure read sur des verrous fautifs (un champ étendu ou une clé à la fois) : refus attendu ; puis le même verrou en
#      version 1.0 sans le champ étendu : lecture attendue ; puis en 1.0 avec le champ : refus pour purl, cpe, license et scope
#      (« read only in a closure-1.0 lockfile »), lecture pour une autre clé (ignorée, comme l'oracle).
# Usage : bash generic_etendu.sh <binaire closure> <exécutable hermeto> <spdx-license-list.json> <dossier de travail neuf>
set -u
B=$1; HM=$2; L=$3; W=$4
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/temoins" "$W/bin" "$W/p"; ln -s "$B" "$W/bin/hermeto"
LU=https://registry.npmjs.org/lodash/-/lodash-4.17.20.tgz
ZU=https://github.com/madler/zlib/archive/refs/tags/v1.2.11.tar.gz
curl -s -f -L --max-time 120 -o "$W/temoins/lodash.tgz" "$LU"; echo "lodash : curl code $?"
curl -s -f -L --max-time 120 -o "$W/temoins/zlib.tar.gz" "$ZU"; echo "zlib : curl code $?"
LS=$(sha256sum "$W/temoins/lodash.tgz" | cut -c1-64); ZS=$(sha256sum "$W/temoins/zlib.tar.gz" | cut -c1-64)
echo "sha256 lodash $LS ; zlib $ZS"
CPE='cpe:2.3:a:zlib:zlib:1.2.11:*:*:*:*:*:*:*'
cat > "$W/p/artifacts.lock.yaml" <<EOF
metadata:
  version: "closure-1.0"
artifacts:
  - download_url: $LU
    checksum: "sha256:$LS"
    purl: pkg:npm/lodash@4.17.20
    license: MIT
  - download_url: $ZU
    checksum: "sha256:$ZS"
    purl: pkg:generic/zlib@1.2.11
    cpe: "$CPE"
    license: Zlib
    scope: build
EOF
(cd "$W/p" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
  git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
montrer() {  # $1 bom.json, $2 SPDX
  python3 -I - "$1" "$2" <<'PY'
import json, os, sys
c, s = sys.argv[1], sys.argv[2]
if os.path.exists(c):
    for x in json.load(open(c)).get("components", []):
        print("   CDX", json.dumps({k: x[k] for k in sorted(x) if k != "bom-ref"}, ensure_ascii=False, sort_keys=True))
if os.path.exists(s):
    d = json.load(open(s))
    for p in d.get("packages", []):
        if p.get("name") in ("lodash", "zlib"):
            print("   SPDX", json.dumps({k: p[k] for k in ("name", "versionInfo", "licenseDeclared", "externalRefs", "comment") if k in p}, ensure_ascii=False, sort_keys=True))
PY
}
echo "== closure fetch natif"
o=$W/out-closure; "$B" fetch "$W/p" "$o" '[{"type": "generic"}]' > "$W/closure.log" 2>&1
echo "closure : code $? ; $(head -1 "$W/closure.log")"
montrer "$o/bom.json" "$o/bom.spdx.json"
python3 -I "$BANC/spdx_controle.py" "$L" "$o/bom.spdx.json" | tail -1
docker run --rm --network none -v "$o:/b:ro" cyclonedx/cyclonedx-cli:latest validate --input-file /b/bom.json --input-format json \
  --input-version v1_6 --fail-on-errors > "$W/cdx.log" 2>&1; echo "CycloneDX 1.6 : code $? ($(tail -1 "$W/cdx.log"))"
for outil in facade hermeto; do
  X=$W/bin/hermeto; [ $outil = hermeto ] && X=$HM
  for f in cyclonedx spdx; do
    mkdir -p "$W/maison-$outil-$f"
    env -i HOME="$W/maison-$outil-$f" PATH="/usr/bin:/bin" timeout 300 "$X" fetch-deps '{"type": "generic"}' --source "$W/p" \
      --output "$W/out-$outil-$f" --sbom-output-type $f > "$W/$outil-$f.log" 2>&1
    echo "$outil $f : code $? $(grep -m1 -E '^Error' "$W/$outil-$f.log" | sed 's/.*hermeto-source-copy//' | cut -c1-200)"
  done
  [ -d "$W/out-$outil-cyclonedx/deps" ] && echo "   deps : $(cd "$W/out-$outil-cyclonedx" && find deps \( -type f -o -type l \) | sort | tr '\n' ' ')"
  montrer "$W/out-$outil-cyclonedx/bom.json" "$W/out-$outil-spdx/bom.json"
done
echo "== même PURL déclaré par les deux fichiers (pkg:generic/x@1.0)"
mkdir -p "$W/meme"; sed -e 's|purl: pkg:npm/lodash@4.17.20|purl: pkg:generic/x@1.0|' -e 's|purl: pkg:generic/zlib@1.2.11|purl: pkg:generic/x@1.0|' \
  "$W/p/artifacts.lock.yaml" > "$W/meme/artifacts.lock.yaml"
(cd "$W/meme" && git init -q && git add -A && git -c user.name=banc -c user.email=banc@example.org commit -q -m p)
"$B" fetch "$W/meme" "$W/out-meme" '[{"type": "generic"}]' > "$W/meme.log" 2>&1; echo "closure : code $? ; $(head -1 "$W/meme.log")"
python3 -I -c 'import json, sys; [print("   CDX", c["purl"], c.get("version"), [h["content"][:12] for h in c.get("hashes", [])]) for c in json.load(open(sys.argv[1]))["components"]]' "$W/out-meme/bom.json"
mkdir -p "$W/maison-meme"; env -i HOME="$W/maison-meme" PATH="/usr/bin:/bin" "$W/bin/hermeto" fetch-deps '{"type": "generic"}' --source "$W/meme" \
  --output "$W/out-meme-facade" > "$W/meme-facade.log" 2>&1; echo "facade : code $? ; deps : $(cd "$W/out-meme-facade" && find deps/generic -type f | sort | tr '\n' ' ')"
echo "== closure read, verrous fautifs (refus attendu) puis version 1.0 sans le champ (lecture attendue)"
base="  - download_url: $LU
    checksum: \"sha256:$LS\"
"
mav="  - type: maven
    checksum: \"sha256:$LS\"
    attributes:
      repository_url: https://repo1.maven.org/maven2
      group_id: org.example
      artifact_id: x
      version: \"1.0\"
"
lire() {  # $1 version, $2 corps
  mkdir -p "$W/lire"; printf 'metadata:\n  version: "%s"\nartifacts:\n%s' "$1" "$2" > "$W/lire/artifacts.lock.yaml"
  "$B" read "$W/lire" '[{"type": "generic"}]' | python3 -I -c 'import json, sys
s = json.load(sys.stdin)
r = [pk.get("refusal") for pk in s if "kind" in pk]
print("refus : " + r[0] if r else "lu : %d entrées" % sum(len(pk.get("entries", [])) for pk in s))'
}
while IFS='|' read -r nom corps extra; do
  [ -z "$nom" ] && continue
  c=$base; [ "$corps" = mav ] && c=$mav
  e=$(printf '%b' "$extra")
  echo "$nom : closure-1.0 : $(lire closure-1.0 "$c$e") ; 1.0 sans le champ : $(lire 1.0 "$c") ; 1.0 avec le champ : $(lire 1.0 "$c$e")"
done <<'CAS'
cle-inconnue|base|    flavour: x\n
auth|base|    auth:\n      bearer:\n        value: x\n
purl-illisible|base|    purl: npm/x@1.0\n
purl-sans-version|base|    purl: pkg:npm/x\n
purl-sur-maven|mav|    purl: pkg:maven/org.example/x@1.0\n
cle-sous-attributes|mav|      flavour: x\n
cpe-mal-forme|base|    cpe: "cpe:/a:x:x:1.0"\n
licence-hors-spdx|base|    license: GPLv2+\n
portee-inconnue|base|    scope: test\n
CAS
printf 'metadata:\n  version: "closure-1.0"\n  x: 1\nartifacts: []\n' > "$W/lire/artifacts.lock.yaml"
echo "cle-sous-metadata : $("$B" read "$W/lire" '[{"type": "generic"}]' | tr -d '\n' | cut -c1-200)"
printf 'metadata:\n  version: "closure-1.0"\n' > "$W/lire/artifacts.lock.yaml"
echo "artifacts-absente : $("$B" read "$W/lire" '[{"type": "generic"}]' | tr -d '\n' | cut -c1-200)"
printf 'metadata:\n  version: "closure-1.0"\nartifacts: []\n' > "$W/lire/artifacts.lock.yaml"
echo "liste-vide : $("$B" read "$W/lire" '[{"type": "generic"}]' | tr -d '\n' | cut -c1-200)"
