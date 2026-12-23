#!/usr/bin/env bash
# Témoins des deux retouches SPDX (cadrage-trois-retouches.md) : aucun corpus du rejeu ne porte ni « provided », ni les identifiants
# ajoutés par la liste 3.29.0, donc le rejeu seul ne les verrait pas.
#   1. portées Maven lues dans un verrou synthétique (compile, runtime, test, provided, system), sans réseau ;
#   2. licences des artefacts generic closure-1.0 : 11 licences et 1 exception neuves, 3 déjà connues, 2 fausses, sans réseau ;
#   3. corpus maven_e2e dont une dépendance compile et ses descendantes passent en provided : relations du SPDX natif et de la
#      façade, contrôle spdx_controle.py et schéma officiel SPDX 2.3 (avec réseau : Maven Central).
# Usage : bash retouches_spdx.sh <binaire closure> <liste de licences.json> <schéma SPDX 2.3> <dossier de travail neuf>
set -u
B=$1; L=$2; S=$3; W=$4
BANC=$(cd "$(dirname "$0")" && pwd); C=$HOME/.cache/supply-chain-argo-l3; R=$C/remplacant-go
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
echo "== 1. portées Maven lues"
python3 -I - "$B" "$W" <<'PY'
import json, pathlib, subprocess, sys
b, w = sys.argv[1], pathlib.Path(sys.argv[2]) / "portees"
w.mkdir()
def art(s):
    return {"groupId": "g", "artifactId": "a-" + s, "version": "1", "scope": s, "checksumAlgorithm": "SHA-256", "checksum": "a" * 64,
            "resolved": f"https://repo.maven.apache.org/maven2/g/a-{s}/1/a-{s}-1.jar"}
(w / "lockfile.json").write_text(json.dumps({"lockFileVersion": 1, "pom": {"groupId": "g", "artifactId": "app", "version": "1"},
                                            "dependencies": [art(s) for s in ("compile", "runtime", "test", "provided", "system")]}))
x = json.loads(subprocess.run([b, "read", str(w), '[{"type": "maven", "path": "."}]'], capture_output=True).stdout)[0]
print("  ", x.get("refusal") or " ; ".join(f"{t.split('a-')[1].split()[0].split('@')[0]} -> {p}" for f, t, p in x["edges"]))
PY
echo "== 2. licences déclarées d'un artefact generic"
python3 -I - "$B" "$W" <<'PY'
import json, pathlib, subprocess, sys
b, w = sys.argv[1], pathlib.Path(sys.argv[2]) / "licences"
w.mkdir()
G = {"neuves": ["BSD-2-Clause-pos-unchanged", "BSD-3-Clause-OpenWebUI", "BSD-Source-Code-no-disclaimer", "BSD-Source-alt-GPL", "BSD-ask-to-endorse",
                "Bugroff", "CC-BY-NC-3.0-IGO", "FDK-MPEG-H", "Hippocratic-3.0-core", "Informatica", "atc-game",
                "LGPL-2.1-only WITH Spelling-Provider-LGPL-exception"],
     "connues": ["MIT", "GPL-2.0+", "Apache-2.0 WITH LLVM-exception"],
     "fausses": ["Bugroff-9.9", "MIT WITH Pas-une-exception"]}
for g, l in G.items():
    lues = []
    for x in l:
        (w / "artifacts.lock.yaml").write_text('metadata:\n  version: "closure-1.0"\nartifacts:\n  - download_url: https://registry.npmjs.org/lodash/-/lodash-4.17.20.tgz\n'
                                               f'    checksum: "sha256:{"a" * 64}"\n    license: "{x}"\n')
        r = json.loads(subprocess.run([b, "read", str(w), '[{"type": "generic", "path": "."}]'], capture_output=True).stdout)[0]
        if "refusal" not in r:
            lues.append(x)
        elif "not an SPDX expression" not in r["refusal"]:
            print("   refus inattendu :", r["refusal"])
    print(f"   {g} : {len(lues)} lues sur {len(l)}")
PY
echo "== 3. maven_e2e, une dépendance compile et ses descendantes en provided"
cp -r "$C/hermeto/src/tests/integration/maven/scenarios/maven_e2e/in" "$W/src"
python3 -I - "$W/src/lockfile.json" <<'PY'
import json, sys
p = sys.argv[1]; l = json.load(open(p)); n = 0
def w(x):
    global n
    x["scope"] = "provided"; n += 1
    for c in x.get("children", []):
        w(c)
d = next(d for d in l["dependencies"] if d["scope"] == "compile")
w(d); json.dump(l, open(p, "w")); print("   passés en provided :", n, "nœuds sous", d["groupId"] + ":" + d["artifactId"] + ":" + d["version"])
PY
mkdir -p "$W/bin" "$W/maison"; ln -s "$B" "$W/bin/hermeto"; cp -r "$W/src" "$W/src-facade"
# la façade lit le complément dans les sources, sous un nom fixe (choix du 04/12/2026, konflux_maven.sh)
cp "$C/fermetures/reel/img/java-e2e/complement.json" "$W/src-facade/closure-supplement.json"
(cd "$W/src-facade" && git init -q && git add -A && git -c user.name=banc -c user.email=banc@example.org commit -q -m p)
(HOME="$W/maison" timeout 300 "$W/bin/hermeto" fetch-deps '{"type": "x-maven"}' --source "$W/src-facade" --output "$W/out-facade" --sbom-output-type spdx > "$W/facade.log" 2>&1
  echo "   façade : code $?" > "$W/facade.code") &
timeout 300 "$B" fetch "$W/src" "$W/out" '[{"type":"maven"}]' --supplement "$C/fermetures/reel/img/java-e2e/complement.json" > "$W/fetch.log" 2>&1
echo "   closure : code $?"; wait; cat "$W/facade.code"
python3 -I - "$W" <<'PY'
import collections, json, pathlib, sys
w = pathlib.Path(sys.argv[1]); l = json.load(open(w / "src/lockfile.json")); a = collections.Counter()
def noeud(x): return f'{x["groupId"]}:{x["artifactId"]}:{x["version"]}'
P = set()
def v(x):
    if x["scope"] == "provided": P.add(noeud(x))
    for c in x.get("children", []): v(c)
for d in l["dependencies"]: v(d)
print("   artefacts distincts en provided :", len(P))
for nom, f, j in (("natif", "out/bom.spdx.json", "fetch.log"), ("façade", "out-facade/bom.json", "facade.log")):
    if not (w / f).exists():
        print(f"   {nom} : pas de SPDX :", (w / j).read_text()[-300:]); continue
    r = collections.Counter(x["relationshipType"] for x in json.load(open(w / f))["relationships"])
    print(f"   {nom}, relations :", " ; ".join(f"{k} {n}" for k, n in sorted(r.items())), "; type vide :", r.get("", 0))
PY
python3 -I "$BANC/spdx_controle.py" "$L" "$W/out/bom.spdx.json" | tail -1 | sed 's/^/   /'
[ "$(sha256sum "$S" | cut -c1-64)" = 239208b7ac287b3cf5d9a9af23f9d69863971102a5e1587a27a398b43490b89b ] || echo "   KO : schéma inattendu"
/usr/bin/python3 -I -W ignore "$BANC/spdx_schema.py" "$S" "$W/out/bom.spdx.json" "$W/out-facade/bom.json" | grep -E '^(OK|KO|témoins|bilan)' | sed "s#$W/##; s/^/   /"
