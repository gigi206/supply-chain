#!/usr/bin/env bash
# Chapitre C6 + C2, volet C2 : annotation « hermeto:backend:… » quand deux backends donnent le même PURL. Source : un paquet npm
# (a/, package-lock.json v3) et un paquet pnpm (b/, pnpm-lock.yaml v9), tous deux avec is-number 7.0.0 du registre npm ; plus
# un artefact maven d'artifacts.lock.yaml à la racine (generic). Pour la façade (le binaire appelé hermeto) et Hermeto 0.64.0,
# en SPDX et en CycloneDX : code, puis, par paquet SPDX, son nom et ses annotations backend dans l'ordre ; par annotation
# CycloneDX, son texte, son annotateur et ses sujets. Avec réseau.
# Usage : bash c2_backends.sh <binaire closure> <exécutable hermeto> <dossier de travail neuf>
set -u
B=$1; HM=$2; W=$3
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/bin" "$W/src/a" "$W/src/b"; ln -s "$B" "$W/bin/hermeto"
I=sha512-41Cifkg6e8TylSpdtTpeLVMqvSBEVzTttHvERD741+pnZ8ANv0004MRL43QKPDlK9cGvNp6NZWZUBlbGXYxxng==
cat > "$W/src/a/package.json" <<'EOF'
{"name": "a", "version": "1.0.0", "dependencies": {"is-number": "7.0.0"}}
EOF
cat > "$W/src/a/package-lock.json" <<EOF
{"name": "a", "version": "1.0.0", "lockfileVersion": 3, "requires": true, "packages": {
  "": {"name": "a", "version": "1.0.0", "dependencies": {"is-number": "7.0.0"}},
  "node_modules/is-number": {"version": "7.0.0", "resolved": "https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz", "integrity": "$I", "engines": {"node": ">=0.12.0"}}}}
EOF
cat > "$W/src/b/package.json" <<'EOF'
{"name": "b", "version": "1.0.0", "dependencies": {"is-number": "7.0.0"}}
EOF
cat > "$W/src/b/pnpm-lock.yaml" <<EOF
lockfileVersion: '9.0'

settings:
  autoInstallPeers: true
  excludeLinksFromLockfile: false

importers:

  .:
    dependencies:
      is-number:
        specifier: 7.0.0
        version: 7.0.0

packages:

  is-number@7.0.0:
    resolution: {integrity: $I}
    engines: {node: '>=0.12.0'}

snapshots:

  is-number@7.0.0: {}
EOF
cat > "$W/src/artifacts.lock.yaml" <<'EOF'
metadata:
  version: "1.0"
artifacts:
  - type: maven
    filename: ant-launcher.jar
    attributes:
      repository_url: https://repo1.maven.org/maven2
      group_id: org.apache.ant
      artifact_id: ant-launcher
      version: 1.10.14
      type: jar
    checksum: "sha256:f0909725a7a24e393888f3fbb558347abf506ce2f7ebc581ff26331b94d951a5"
EOF
(cd "$W/src" && git init -q && git add -A && git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
J='{"packages": [{"type": "npm", "path": "a"}, {"type": "pnpm", "path": "b"}, {"type": "generic"}]}'
for outil in facade hermeto; do
  X=$W/bin/hermeto; [ $outil = hermeto ] && X=$HM
  for f in spdx cyclonedx; do
    mkdir -p "$W/maison-$outil-$f"
    # npm par le vrai npm (cadrage-npm-binaire.md) : le node du banc pour la façade seule ; Hermeto garde son PATH d'avant
    P=/usr/bin:/bin; [ $outil = facade ] && P=$HOME/.local/share/mise/installs/node/22.22.0/bin:$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0:/usr/bin:/bin
    env -i HOME="$W/maison-$outil-$f" PATH="$P" SOURCE_DATE_EPOCH=1764547200 timeout 300 "$X" fetch-deps "$J" --source "$W/src" \
      --output "$W/out-$outil-$f" --sbom-output-type $f > "$W/$outil-$f.log" 2>&1
    echo "== $outil $f : code $? $(grep -m1 -E '^Error|ERROR' "$W/$outil-$f.log" | cut -c1-200)"
    [ -f "$W/out-$outil-$f/bom.json" ] && python3 -I - "$W/out-$outil-$f/bom.json" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1]))
if "spdxVersion" in d:
    for p in d["packages"]:
        b = [a["annotator"] + " | " + a["comment"] for a in p.get("annotations", []) if "backend" in a["annotator"]]
        print("   paquet", repr(p["name"]), p.get("versionInfo"), b)
else:
    print("   clés", list(d))
    for c in d.get("components", []):
        print("   composant", c.get("bom-ref"))
    for a in d.get("annotations", []):
        print("   annotation", a["text"], json.dumps(a["annotator"]), a["timestamp"], a["subjects"])
EOF
  done
done
