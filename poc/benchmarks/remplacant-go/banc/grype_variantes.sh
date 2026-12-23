#!/usr/bin/env bash
# Causes des écarts de grype_sbom.sh (revue-adr-0009.md) : variantes des SBOM deb, rpm et lodash, SBOM rpm de la façade et SBOM rpm attendus
# du corpus de Hermeto 0.64.0, lus par Grype 0.104.1 hors réseau. Usage : bash grype_variantes.sh <binaire closure> <sortie de grype_sbom.sh> <dossier neuf>
set -u
B=$1; W=$2; T=$3; [ ! -e "$T" ] || { echo "ARRÊT : $T existe"; exit 1; }
BANC=$(cd "$(dirname "$0")" && pwd); C=$HOME/.cache/supply-chain-argo-l3; RC=$C/remplacant-go/rpm; I=$C/hermeto/src/tests/integration/rpm/scenarios
mkdir -p "$T/m" "$T/bin" "$T/source" "$T/mvn-src"; cp "$B" "$T/bin/hermeto"
python3 -I "$BANC/grype_variantes_1.py" "$W" "$T" > /dev/null; python3 -I "$BANC/grype_variantes_2.py" "$W" "$T"; python3 -I "$BANC/grype_variantes_3.py" "$T"
cp "$W/f-deb/bom.json" "$T/deb-tel.json"; cp "$W/f-rpm/bom.json" "$T/rpm-tel.json"; cp "$W/f-lodash/bom.spdx.json" "$T/lodash-tel.json"
# façade : même commande que konflux-build-cli, sources rpm de banc/konflux_rpm.sh, cache relu
cp -r "$RC/src/." "$T/source/"; printf 'closure:\n  hosts:\n  - dl.rockylinux.org\n' > "$T/config.yaml"
(cd "$T/source" && git init -q && git remote add origin https://example.org/rpm && git add -A && git -c user.name=b -c user.email=b@example.org commit -q -m rpm)
env -i HOME="$T/m" PATH=/usr/bin:/bin CLOSURE_CACHE="$RC/cache" "$T/bin/hermeto" --config-file "$T/config.yaml" fetch-deps --source "$T/source" --output "$T/facade" '[{"type": "rpm"}]' > "$T/facade.log" 2>&1
echo "façade rpm : code $? ; $(tail -1 "$T/facade.log" | cut -c1-160)"; cp "$T/facade/bom.json" "$T/facade-rpm.json"
cp "$I/rpm_e2e_modularity/out/bom.json" "$T/hermeto-modularity.json"; cp "$I/rpm_repo_metadata_compression_type/out/bom.json" "$T/hermeto-el7.json"; cp "$I/rpm_e2e/out/bom.json" "$T/hermeto-e2e.json"
u=https://repo1.maven.org/maven2/org/apache/logging/log4j/log4j-core/2.14.1/log4j-core-2.14.1.jar; h=$(curl -s -f -L --max-time 60 "$u" | sha256sum | cut -c1-64)
printf 'metadata:\n  version: "closure-1.0"\nartifacts:\n  - download_url: %s\n    filename: l.jar\n    checksum: "sha256:%s"\n    purl: pkg:maven/org.apache.logging.log4j/log4j-core@2.14.1\n' "$u" "$h" > "$T/mvn-src/artifacts.lock.yaml"
"$B" fetch "$T/mvn-src" "$T/mvn-out" '[{"type":"generic"}]' > /dev/null 2>&1; cp "$T/mvn-out/bom.json" "$T/mvn.json"; cp "$T/mvn-out/bom.spdx.json" "$T/mvn-spdx.json"
python3 -I - "$T" <<'PY'
import concurrent.futures as cf, json, os, pathlib, subprocess, sys
T = pathlib.Path(sys.argv[1]); H = pathlib.Path.home(); G = H / ".local/share/mise/installs/aqua-anchore-grype/0.104.1/grype"
env = {"PATH": "/usr/bin:/bin", "HOME": str(T / "m"), "GRYPE_DB_CACHE_DIR": str(H / ".cache/supply-chain-argo-l3/cdx-temoins/grype/db"), "GRYPE_DB_AUTO_UPDATE": "false", "GRYPE_CHECK_FOR_APP_UPDATE": "false", "GRYPE_DB_VALIDATE_AGE": "false"}
cas = [(n, d) for n, ds in [("deb-tel", ["", "debian:13"]), ("deb-13", [""]), ("deb-nom", ["", "debian:13"]), ("deb-corrige", [""]), ("rpm-tel", ["", "rockylinux:9"]), ("rpm-rocky9", [""]),
       ("rpm-nom", ["", "rockylinux:9"]), ("rpm-nom-spdx", ["rockylinux:9"]), ("rpm-corrige", [""]), ("rpm-corrige-ns", [""]), ("facade-rpm", ["", "rockylinux:9"]),
       ("hermeto-modularity", ["", "rhel:8"]), ("hermeto-el7", ["", "rhel:7"]), ("hermeto-e2e", ["", "rhel:9"]),
       ("lodash-tel", [""]), ("lodash-racine-depot", [""]), ("mvn", [""]), ("mvn-spdx", [""])] for d in ds]
def lire(c):
    n, d = c
    r = subprocess.run(["unshare", "-rn", str(G), f"sbom:{T}/{n}.json", "-o", "json", *(["--distro", d] if d else [])], env=env, capture_output=True, text=True)
    m = json.loads(r.stdout)["matches"] if r.returncode == 0 else []
    doc = json.loads((T / f"{n}.json").read_text()); noms = [x["name"] for x in doc.get("components", doc.get("packages", []))][:2]
    return f"{n:20} {d or 'sans --distro':14} code {r.returncode} ; {len(m):4} avis, dont {sum(1 for x in m if not x['artifact']['version'])} sans version ; noms : {noms}"
with cf.ThreadPoolExecutor(4) as ex: print(*ex.map(lire, cas), sep="\n")
PY
